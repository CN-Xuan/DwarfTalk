--@ module = true
-- Original pack/encode/read-back/validate/backup/commit, cooperatively budgeted.
local A={};async_history=A
function A.worker(native,fn)
    return {native=native,thread=coroutine.create(fn),slices=0,max_slice_ms=0}
end
function A.resume(job,unlimited)
    if not unlimited then assert(job.native.arm(job.thread,4),'History coroutine has a foreign or busy hook')end
    local started=os.clock()
    local result=table.pack(coroutine.resume(job.thread))
    if not unlimited then assert(job.native.disarm(job.thread),'History coroutine hook changed externally')end
    local elapsed=(os.clock()-started)*1000
    if unlimited then job.drain_ms=(job.drain_ms or 0)+elapsed
    else job.slices=job.slices+1;job.max_slice_ms=math.max(job.max_slice_ms,elapsed)end
    if not result[1] then return false,false,result[2]end
    if coroutine.status(job.thread)=='dead' then return false,table.unpack(result,2,result.n)end
    return true
end
function A.install(mod,deps)
    assert(mod and mod.state and type(mod.save_history)=='function')
    deps=deps or {};local core=assert(deps.core);local journal=assert(deps.journal)
    local native=deps.native
    if not native then
        local path=deps.native_path
        if not path then
            local script=assert(dfhack.findScript('internal/dwarf-talk/async-history'))
            path=assert(script:match('^(.*)[/\\][^/\\]+$'))..'/history-budget.dll'
        end
        local found,helper=pcall(reqscript,'internal/dwarf-talk/package')
        local loader=found and helper.package_paths and helper.package_paths.load_native or package.loadlib
        native=assert(loader(path,'luaopen_dwarf_talk_history_budget'))()
    end
    assert(native and native.arm and native.disarm,'History coroutine budget unavailable')
    if mod._history_async then
        local prior=mod._history_async
        if mod.save_history==prior.wrapper then return prior end
        assert(prior.flush,'Restart before upgrading an older live history worker')
        prior.flush()
        mod._history_async=nil
    end
    local original=mod.save_history
    local manager={version=5,stats={jobs=0,slices=0,max_slice_ms=0,failures=0,max_snapshot_ms=0,superseded_preparations=0},native=native,original=original}
    mod._history_async=manager
    manager.snapshot_owner=setmetatable({},{__mode='v'})
    local function same_set(a,b)
        for k,v in pairs(a)do if b[k]~=v then return false end end
        for k,v in pairs(b)do if a[k]~=v then return false end end
        return true
    end
    local function current(job)
        local state=mod.state
        local unchanged=job.history_revision~=nil and state.history_revision==job.history_revision
            or job.history_revision==nil and state.revision==job.revision
        return state.model==job.model and state.store_key==job.key and unchanged and same_set(state.unread,job.unread)
    end
    local function finish(job,ok,err)
        if manager.job~=job then return end
        manager.job=nil;manager.stats.jobs=manager.stats.jobs+1
        manager.stats.slices=manager.stats.slices+job.slices
        manager.stats.max_slice_ms=math.max(manager.stats.max_slice_ms,job.max_slice_ms)
        local state=mod.state
        state.last_store_wall=dfhack.getTickCount()
        if ok then
            if mod.history_committed then mod.history_committed(job.key,job.tick,job.recovery_id)end
            if current(job)then state.history_dirty=false end
            state.journal_error=nil
        else
            manager.stats.failures=manager.stats.failures+1
            local message=core.error_text and core.error_text(err) or tostring(err)
            if state.journal_error~=message then dfhack.printerr('DwarfTalk history: '..message)end
            state.journal_error=message
        end
    end
    local function drive(job,unlimited)
        if manager.job~=job then return end
        local called,running,ok,err=pcall(A.resume,job,unlimited)
        if not called then finish(job,false,running);return false end
        if running then
            if not unlimited then dfhack.timeout(1,'frames',function()drive(job)end)end
        else finish(job,ok,err)end
        return running
    end
    manager.flush=function()if manager.job then while drive(manager.job,true)do end end end
    mod.save_history=function(force)
        local state=mod.state
        if force then
            local job=manager.job
            -- Only supersede an obsolete, pure preparation for this session.
            -- No borrowed state or open IO may be abandoned. Keep flush()
            -- itself strict for retry, reload and explicit transaction drains.
            if job and job.phase=='preparing' and state.history_dirty and state.model==job.model
                and state.store_key==job.key and state.store_path==job.path and not current(job)then
                manager.job=nil
                manager.stats.superseded_preparations=manager.stats.superseded_preparations+1
                manager.stats.slices=manager.stats.slices+job.slices
                manager.stats.max_slice_ms=math.max(manager.stats.max_slice_ms,job.max_slice_ms)
            end
            -- Finish any open transactional IO before world/UI teardown. Never
            -- abandon a coroutine that may own a temporary file or backup step.
            manager.flush()
            return original(true)
        end
        if manager.job or not state.history_dirty or not state.store_key or not state.store_tick then return true end
        local now=dfhack.getTickCount()
        if now-(state.last_store_wall or -math.huge)<5000 then return true end
        state.last_store_wall=now
        -- Freeze plain Lua history/read markers; no native objects cross frames.
        local snapshot_started=os.clock()
        local previous=manager.snapshot_owner[1]==state.model and manager.snapshot_key==state.store_key and manager.snapshot_sources or nil
        local history,sources
        if core.snapshot_history then history,sources=core.snapshot_history(state.model.history,previous)
        else history=core.copy(state.model.history)end
        local unread=core.copy(state.unread)
        manager.snapshot_owner[1]=state.model;manager.snapshot_key=state.store_key;manager.snapshot_sources=sources
        manager.stats.max_snapshot_ms=math.max(manager.stats.max_snapshot_ms,(os.clock()-snapshot_started)*1000)
        local key,tick,path=state.store_key,state.store_tick,state.store_path
        local store=assert(deps.store or reqscript('internal/dwarf-talk/store').store)
        local job
        job=A.worker(native,function()
            local packed,err=journal.pack(history,key,tick,{unread=unread,compact=true})
            if not packed then return false,err end
            if store.PREPARE_BOUNDARY~=true then job.phase='io' end
            return store.save(path,packed,function(data)return journal.restore(data,key,tick)end,
                {before_io=function()job.phase='io'end})
        end)
        job.phase='preparing';job.path=path
        job.model=state.model;job.key=key;job.revision=state.revision;job.unread=unread
        job.tick=tick;job.recovery_id=state.recovery_id
        job.history_revision=state.history_revision
        manager.job=job
        -- Snapshot and first work slice belong to separate frames.
        dfhack.timeout(1,'frames',function()drive(job)end)
        return true
    end
    manager.wrapper=mod.save_history
    mod.state.history_async_error=nil
    return manager
end
return A
