-- Offline dialogue and observed self-talk from real social/speech activity.
--@ module = true
--@ enable = true
local VERSION='0.79.2-alpha.1'
local UI_VERSION=30
local compatibility=reqscript('internal/dwarf-talk/compatibility').compatibility
local support,ready=compatibility.resolve(dfhack)
function is_supported() return support.supported end
function compatibility_status() return (compatibility.resolve(dfhack)) end
if not support.supported then
    -- Stop old closures before returning from an unsupported hot reload.
    -- Nothing below this branch may inspect game structures or start a timer.
    if _anvilweave then _anvilweave.retire();_anvilweave=nil end
    -- Report a rejected host without opening a fortress client or loading GUI.
    if type(dfhack)=='table' and rawget(dfhack,'findScript') then
        pcall(function()
            if dfhack.findScript('anvilweave') then
                reqscript('internal/dwarf-talk/anvilweave').report_blocked(VERSION,compatibility.aw_rule(support))
            end
        end)
    end
    if state then
        state.enabled=false;state.generation=(state.generation or 0)+1
        if state.timer and dfhack.timeout_active then dfhack.timeout_active(state.timer,nil) end
        state.timer=nil
    end
    if view then pcall(function() view:dismiss() end);view=nil end
    if player_view then pcall(function() player_view:dismiss() end);player_view=nil end
    if settings_view then pcall(function() settings_view:dismiss() end);settings_view=nil end
    if ai_settings_view then pcall(function() ai_settings_view:dismiss() end);ai_settings_view=nil end
    if dfhack.onStateChange then pcall(function() dfhack.onStateChange.dwarf_talk=nil end) end
    local function blocked()
        if dfhack.printerr then dfhack.printerr(support.message) end
        return false
    end
    function isEnabled() return false end
    function status() return {version=VERSION,enabled=false,supported=false,compatibility=support} end
    diagnostic_report=status
    enable=blocked;show_window=blocked;show_settings=blocked;preview_records=blocked
    scan_once=function() return false end
    disable=function() return true end
    if not dfhack_flags.module then
        local args={...}
        if args[1]=='status' or args[1]=='diagnose' then print(require('json').encode(status()))
        else blocked() end
    end
    return
end
local core=reqscript('internal/dwarf-talk/core').core
local social=reqscript('internal/dwarf-talk/social').social
local dialogue=reqscript('internal/dwarf-talk/semantics').semantics
local procedural=reqscript('internal/dwarf-talk/procedural').procedural
assert(procedural and procedural.generate and procedural.generate_mutter,'DwarfTalk procedural runtime is incomplete.')
local presentation=reqscript('internal/dwarf-talk/presentation').presentation
local journal=reqscript('internal/dwarf-talk/journal').journal
local identity=reqscript('internal/dwarf-talk/identity').identity
local inbox=reqscript('internal/dwarf-talk/inbox').inbox
local localization=reqscript('internal/dwarf-talk/localization').localization
local orders_loaded,orders_module=pcall(reqscript,'internal/dwarf-talk/player-orders')
local gui=require('gui')
local widgets=require('gui.widgets')
local function ui_label(args)return localization.label(widgets,args)end
local function ui_hotkey(args)return localization.hotkey(widgets,gui,args)end
local json=require('json')
local CONFIG=dfhack.getDFPath()..'/dfhack-config/dwarf-talk.json'
local BUBBLE_DEFAULT_SECONDS=3
local BUBBLE_MIN_SECONDS,BUBBLE_MAX_SECONDS=2,30
local function workshop_install()
    if type(dfhack.findScript)~='function' then return false end
    local path=dfhack.findScript('dwarf-talk')
    return type(path)=='string' and path:gsub('\\','/'):find('/scripts_modinstalled/',1,true)~=nil
end
-- reqscript environments survive reloads. Retire every old callback/model
-- before introducing the incompatible social-scene schema.
if state and state.schema~=4 then
    if state.timer then dfhack.timeout_active(state.timer,nil) end
    if view then view:dismiss();view=nil end
    state=nil
end
state=state or {schema=4,enabled=false,generation=0,scope='all',preview=nil,show_source=false,
    max_scan_ms=0,last_scan_ms=0,error_count=0,revision=0}
state.unread=state.unread or {}
state.history_revision=state.history_revision or 0
for _,key in ipairs{'error','journal_error','procedural_error','history_async_error'}do
    state[key]=core.error_text(state[key])
end
function history_save_degraded() return _history_async==nil end
function history_save_notice()
    if history_save_degraded()then return 'May pause play. Update & restart.' end
end
local function mark_history_dirty()
    state.history_dirty=true
    state.history_revision=state.history_revision+1
end
-- Rebuild only the view on a UI upgrade; keep live history and the collector.
if view and view.ui_version~=UI_VERSION then
    state.ui_frame=nil;state.show_source=false
    view:dismiss();view=nil
end
if settings_view then settings_view:dismiss();settings_view=nil end
if ai_settings_view then ai_settings_view:dismiss();ai_settings_view=nil end
if clear_history_view then clear_history_view:dismiss();clear_history_view=nil end
if player_view then player_view:dismiss();player_view=nil end
local function bubble_seconds(value)
    if type(value)~='number' or value%1~=0 then return BUBBLE_DEFAULT_SECONDS end
    return math.max(BUBBLE_MIN_SECONDS,math.min(BUBBLE_MAX_SECONDS,value))
end
local function load_config()
    local ok,c=pcall(json.decode_file,CONFIG)
    if not ok or type(c)~='table' then c={} end
    local followed={}
    if type(c.followed)=='table' then for id,v in pairs(c.followed) do
        if tonumber(id) and v==true then followed[tostring(id)]=true end
    end end
    return {followed=followed,follow_world=type(c.follow_world)=='string' and c.follow_world or nil,
        pacing=core.profiles[c.pacing] and c.pacing or 'balanced',show_mutters=c.show_mutters~=false,
        auto_start=c.auto_start~=false,speech_bubbles=c.speech_bubbles~=false,
        speech_bubble_seconds=bubble_seconds(c.speech_bubble_seconds),generation_mode='procedural',
        ai=type(c.ai)=='table' and c.ai or {}}
end
config=config or load_config()
config.pacing=core.profiles[config.pacing] and config.pacing or 'balanced'
config.show_mutters=config.show_mutters~=false
config.auto_start=config.auto_start~=false
config.speech_bubbles=config.speech_bubbles~=false
config.speech_bubble_seconds=bubble_seconds(config.speech_bubble_seconds)
config.generation_mode='procedural'
config.ai=type(config.ai)=='table' and config.ai or {}
local function ai_module() return reqscript('internal/dwarf-talk/player-ai').player_ai end
local function cooperation_status()
    if _anvilweave then return _anvilweave.status() end
    return {connected=false,state='unavailable'}
end
local function game_paused() return df and df.global and df.global.pause_state or false end
function ai_chinese()
    if config.ai.language=='zh' then return true end
    if config.ai.language=='en' then return false end
    return localization.names_enabled()==true
end
function ai_force_simplified()
    return config.ai.language=='zh'
end
local function fortress_uses_api() return config.ai.fortress=='api' end
local function cancel_fortress_ai()
    local active=state.fortress_request
    if active then active.ai.cancel(active.request);state.fortress_request=nil end
    state.fortress_retry=nil
end
cancel_fortress_ai()
local function update_fortress_ai(now)
    local active=state.fortress_request
    if not active then return end
    if not fortress_uses_api() then cancel_fortress_ai();return end
    local ok,result=pcall(active.ai.poll_fortress,active.request,now)
    if not ok then active.ai.cancel(active.request);result=false end
    if result==nil then return end
    state.fortress_request=nil
    active.pending.api_lines=result
    if result==false then state.fortress_retry=now+10000 end
end
local function prepare_fortress_ai(pending)
    if pending.api_lines then
        for i,line in ipairs(pending.api_lines) do
            local turn=pending.message.turns[i]
            turn.ai_text,turn.ai_zh=line.en,line.zh
        end
        return true
    end
    local now=dfhack.getTickCount()
    if pending.api_lines==false then
        state.fortress_ai_skipped=(state.fortress_ai_skipped or 0)+1
        return false
    end
    if state.fortress_request or now<(state.fortress_retry or 0) then return end
    local ai=ai_module()
    local ok,request=pcall(ai.start_fortress,ai.options(config.ai),now,pending,ai_chinese())
    if ok and request then
        state.fortress_request={ai=ai,request=request,pending=pending}
        return
    end
    state.fortress_retry=now+10000
    state.fortress_ai_skipped=(state.fortress_ai_skipped or 0)+1
    return false
end
-- Queue deadlines and cooldowns use elapsed active time. Paused/stalled polls
-- and native pause events reset the wall anchor without consuming that time.
local function delivery_time(wall,running)
    local c=state.delivery_clock
    if not c then
        c={time=state.model and state.model.diagnostic_wall or wall,wall=wall,running=running}
        state.delivery_clock=c;return c.time
    end
    if c.running and running then c.time=c.time+math.max(0,wall-c.wall) end
    c.wall=wall;c.running=running
    return c.time
end
local function save_config()
    local ok,err=pcall(json.encode_file,config,CONFIG)
    state.settings_save_failed=not ok
    if not ok then dfhack.printerr('DwarfTalk settings: '..tostring(err)) end
    return ok
end
function set_speech_bubbles(enabled)
    if type(enabled)~='boolean' then qerror('Speech bubble visibility must be true or false.') end
    config.speech_bubbles=enabled
    if not enabled then state.speech_turn=nil end
    return save_config()
end
function set_speech_bubble_seconds(seconds)
    if type(seconds)~='number' or seconds%1~=0 then qerror('Speech bubble duration must be a whole number.') end
    config.speech_bubble_seconds=bubble_seconds(seconds)
    return save_config()
end
function set_auto_start(enabled)
    if type(enabled)~='boolean' then qerror('Auto-start must be true or false.') end
    config.auto_start=enabled
    return save_config()
end
function set_generation(name)
    if name~='procedural' then qerror('DwarfTalk now uses procedural English only; fixed dialogue has been removed.')end
    if config.generation_mode~=name then
        config.generation_mode=name
        -- Waiting text keeps its original generator/evidence; only new
        -- encounters use the selected mode. Historical words never change.
        state.revision=state.revision+1;save_config()
    end
end
local writer={}
local function once(lookup)
    if not lookup then return end
    local queried,row=false,nil
    return function(a,b)
        if not queried then queried=true;row=lookup(a,b) end
        return row
    end
end
local function generated(method,scene,options)
        local ok,result,reason
        if method=='generate_mutter' then ok,result,reason=pcall(procedural.generate_mutter,scene,state.model.world)
        else
            options=options or {};options.world=options.world or state.model.world
            options.now=options.now or core.tick(df.global.cur_year,df.global.cur_year_tick)
            -- core.queue reuses this scene's options for up to two wording
            -- retries. Cache a miss too, and release the row with the options.
            if scene.kind=='chat' and _anvilweave and _anvilweave.relationship and
                    not fortress_uses_api() and not options.relationship then
                options.relationship=once(_anvilweave.relationship)
                options.prior=once(_anvilweave.prior)
                options.shared_room=once(_anvilweave.shared_room)
                options.pair_needs=once(_anvilweave.pair_needs)
                options.pair_interests=once(_anvilweave.pair_interests)
                options.pair_skills=once(_anvilweave.pair_skills)
            end
            ok,result,reason=pcall(procedural.generate,scene,options)
        end
        if ok and result then state.procedural_generated=(state.procedural_generated or 0)+1;return result end
        state.procedural_skipped=(state.procedural_skipped or 0)+1
        if not ok then state.procedural_failures=(state.procedural_failures or 0)+1;state.procedural_error=core.error_text(result)end
    return nil,reason or 'outside_procedural_scope'
end
writer.generate=function(scene,options)return generated('generate',scene,options)end
writer.generate_mutter=function(scene)return generated('generate_mutter',scene)end
writer.context=function(history,scene,world,now)
    if config.generation_mode=='procedural' and procedural then return procedural.context(history,scene,world,now)end
end
function set_pacing(name)
    if not core.profiles[name] then qerror('Pace must be quiet, balanced, or lively.') end
    config.pacing=name
    core.apply_profile(state.model,name,state.delivery_clock and state.delivery_clock.time or dfhack.getTickCount())
    save_config()
end
local function cycle_pacing()
    set_pacing(config.pacing=='quiet' and 'balanced' or config.pacing=='balanced' and 'lively' or 'quiet')
end
local function fortress_context()
    local site=df and df.global and df.global.plotinfo and df.global.plotinfo.site_id or -1
    local world_name=''
    if df and df.global and df.global.world and df.global.world.world_data then
        world_name=dfhack.translation.translateName(df.global.world.world_data.name,true)
    end
    local data=df and df.global and df.global.world and df.global.world.world_data
    return {site=site,name=world_name,ref=data and tostring(data) or ''}
end
local function history_context(world,context)
    context=context or fortress_context()
    local key=world..'|site:'..context.site..'|world:'..context.name
    local hash=5381
    for i=1,#key do hash=(hash*33+key:byte(i))%4294967296 end
    local folder=(world:match('([^/\\]+)$') or 'world'):gsub('[^%w_-]','_'):sub(1,40)
    local base=dfhack.getDFPath()..'/dfhack-config/dwarf-talk-history/'..folder..'-'..string.format('%08x',hash)
    return key,base..'-procedural-v2.json',base..'-procedural.json',base..'.json'
end
local function history_error(err)
    err=core.error_text(err)
    if state.journal_error~=err then dfhack.printerr('DwarfTalk history: '..err) end
    state.journal_error=err
end
-- Failed sessions contain immutable byte-safe journal envelopes, never DF
-- objects. At capacity retain the current session and stop rather than evict.
state.unsaved_history=state.unsaved_history or {}
local RECOVERY_LIMIT=4
function recovery_count() return #state.unsaved_history end
local function same_value(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~='table' then return a==b end
    for k,v in pairs(a)do if not same_value(v,b[k])then return false end end
    for k in pairs(b)do if a[k]==nil then return false end end
    return true
end
local function compatible_history(a,b)
    local by_serial={}
    for _,m in ipairs(a)do by_serial[m.serial]=m end
    for _,m in ipairs(b)do if by_serial[m.serial] and not same_value(by_serial[m.serial],m)then return false end end
    return true
end
function history_committed(key,tick,recovery_id)
    if recovery_id then for i=#state.unsaved_history,1,-1 do local row=state.unsaved_history[i]
        if row.id==recovery_id and row.key==key and tick>=row.tick then table.remove(state.unsaved_history,i)end
    end end
    if state.recovery_id==recovery_id then state.recovery_id=nil end
end
local function retain_failed_history()
    if not state.history_dirty or not state.store_key or not state.store_tick then return true end
    if #state.model.history==0 then return true end
    local failed=state.failed_history
    local packed=failed and failed.key==state.store_key and failed.tick==state.store_tick and
        failed.revision==state.history_revision and failed.packed or nil
    if not packed then packed=journal.pack(state.model.history,state.store_key,state.store_tick,{unread=state.unread,compact=true})end
    if not packed then history_error('Cannot retain invalid history; retry before changing worlds.');return false end
    local index
    for i,row in ipairs(state.unsaved_history)do if row.id==state.recovery_id then index=i;break end end
    if not index and #state.unsaved_history>=RECOVERY_LIMIT then
        history_error('Unsaved history limit reached. Retry saves before changing worlds.');return false
    end
    state.recovery_sequence=(state.recovery_sequence or 0)+1
    local row={id=state.recovery_sequence,key=state.store_key,path=state.store_path,tick=state.store_tick,packed=packed}
    state.unsaved_history[index or #state.unsaved_history+1]=row
    state.failed_history=nil
    return true
end
local function recover_for_attachment(key,tick,restored)
    local chosen,id=restored,nil
    for _,row in ipairs(state.unsaved_history)do if row.key==key and row.tick<=tick then
        local recovered=journal.restore(row.packed,key,tick)
        if recovered and (not chosen or row.tick>=chosen.saved_tick and recovered.serial>=chosen.serial and
                compatible_history(recovered.history,chosen.history))then chosen=recovered;id=row.id end
    end end
    return chosen,id
end
function save_history(force)
    if not state.history_dirty or not state.store_key or not state.store_tick then return true end
    local now=dfhack.getTickCount()
    if not force and now-(state.last_store_wall or -math.huge)<5000 then return true end
    state.last_store_wall=now
    local packed,err=journal.pack(state.model.history,state.store_key,state.store_tick,{unread=state.unread,compact=true})
    if not packed then history_error(err);return false end
    local store=reqscript('internal/dwarf-talk/store').store
    local ok
    ok,err=store.save(state.store_path,packed,function(data)
        return journal.restore(data,state.store_key,state.store_tick)
    end)
    if not ok then
        state.failed_history={key=state.store_key,path=state.store_path,tick=state.store_tick,
            revision=state.history_revision,packed=packed}
        history_error(err);return false
    end
    history_committed(state.store_key,state.store_tick,state.recovery_id)
    state.failed_history=nil
    state.history_dirty=false;state.journal_error=nil
    return true
end
-- Explicit retry may perform synchronous IO. Normal autosaving stays budgeted.
-- Never replace a newer/conflicting file or an unrelated active branch.
function retry_history()
    if _history_async and _history_async.flush then _history_async.flush()end
    if state.history_dirty and state.store_key then save_history(true)end
    local store=reqscript('internal/dwarf-talk/store').store
    local recovered,archived=0,0
    for i=#state.unsaved_history,1,-1 do local row=state.unsaved_history[i]
        local pending=journal.restore(row.packed,row.key,row.tick)
        local existing=store.load(row.path,function(data)
            return journal.restore(data,row.key,type(data)=='table' and data.saved_tick or row.tick)
        end)
        local archive=state.store_key==row.key or pending and existing and
            (existing.saved_tick>row.tick or existing.serial>pending.serial or not compatible_history(pending.history,existing.history))
        local target=row.path
        if archive then
            target=nil
            for suffix=1,1000 do
                local candidate=row.path..'.recovery-'..row.tick..'-'..row.id..'-'..suffix..'.json'
                local _,err=store.load(candidate,function(data)return journal.restore(data,row.key,row.tick)end)
                if err=='not_found' then target=candidate;break end
            end
        end
        local ok,err
        if pending and target then ok,err=store.save(target,row.packed,function(data)return journal.restore(data,row.key,row.tick)end)
        else err='Cannot allocate or validate a recovery file.'end
        if ok then
            table.remove(state.unsaved_history,i);recovered=recovered+1
            if state.recovery_id==row.id then state.recovery_id=nil end
            if archive then
                archived=archived+1;state.recovery_archives=state.recovery_archives or {}
                state.recovery_archives[#state.recovery_archives+1]=target
                while #state.recovery_archives>8 do table.remove(state.recovery_archives,1)end
            end
        else history_error(err)end
    end
    if state.recovery_blocked and not state.history_dirty then
        state.recovery_blocked=false
        if config.auto_start and ready()then enable()end
    end
    if recovery_count()==0 and not state.history_dirty then state.journal_error=nil end
    state.notice={text=(recovery_count()>0 or state.journal_error) and 'Some history is still unsaved.' or
        archived>0 and 'Recovered history saved separately; see status for paths.' or 'History saves recovered.',
        until_ms=dfhack.getTickCount()+10000}
    return {pending=recovery_count(),recovered=recovered,archived=archived,blocked=state.recovery_blocked==true,
        active_dirty=state.history_dirty,last_archives=core.copy(state.recovery_archives or {})}
end
local function attach_history(world,tick,reset,inherited)
    -- Native API availability also makes isolated collectors usable without IO.
    if not dfhack.getSavePath then return end
    local context=inherited and state.fortress_context or fortress_context()
    local key,path,previous_path,legacy_path=history_context(world,context)
    if state.store_key==key and not reset then state.store_tick=tick;return end
    state.store_key=key;state.store_path=path;state.store_tick=tick
    state.fortress_context=context
    state.journal_error=nil
    if inherited then
        state.history_restored=#state.model.history
        inbox.prune(state.model.history,state.unread)
        mark_history_dirty();return
    end
    state.unread={}
    local store=reqscript('internal/dwarf-talk/store').store
    local restored,err,info=store.load(path,function(data)return journal.restore(data,key,tick)end)
    for _,source_path in ipairs{previous_path,legacy_path}do
        if not restored and err=='not_found' then
            restored,err,info=store.load(source_path,function(data)return journal.restore(data,key,tick)end)
            if restored then state.history_imported_from=source_path end
        end
    end
    if restored then restored=journal.procedural_only(restored) end
    restored,state.recovery_id=recover_for_attachment(key,tick,restored)
    if restored and #state.model.history==0 then
        state.model.history=restored.history;state.model.serial=restored.serial;state.unread=restored.unread
        state.revision=state.revision+1
    end
    -- A missing journal is normal. A damaged file remains visible in status.
    if err and err~='not_found' then history_error(err) end
    state.history_restored=restored and #restored.history or 0
    state.history_backup=info and info.from_backup or false
    mark_history_dirty()
end
local function clear_session()
    state.speech_turn=nil
    cancel_fortress_ai()
    if not save_history(true) and not retain_failed_history()then
        state.recovery_blocked=true;state.enabled=false;return false
    end
    if state.model then core.clear_queue(state.model,'session_reset') end
    state.model=core.new{pacing=config.pacing};state.snapshot=nil;state.preview=nil;state.preview_snapshot=nil;state.notice=nil;state.revision=state.revision+1
    state.unread={};state.store_key=nil;state.store_path=nil;state.store_tick=nil;state.history_dirty=false
    state.delivery_clock=nil
    state.fortress_context=nil
    state.failed_history=nil;state.recovery_id=nil;state.recovery_blocked=false
    return true
end
local function adopt_save_slot(world,tick,unloading)
    local old=state.model and state.model.world
    if not old or old==world or type(world)~='string' or world=='' or world:match('[/\\]current$') or world:match('[/\\]save/?$')then return false end
    if not state.fortress_context or not unloading and not identity.same_context(state.fortress_context,fortress_context())then return false end
    if tick<(state.model.last_tick or 0)then return false end
    -- Drain the original transaction before rebasing any borrowed state.
    if not save_history(true)then return false end
    local migrated=identity.copy_slot(state.model,old,world,tick,core.discard_slot_entry)
    if not migrated then return false end
    if state.snapshot then state.snapshot.world=world end
    state.preview=nil;state.preview_snapshot=nil
    if state.subject_world==old then state.subject_world=world end
    if config.follow_world==old then config.follow_world=world;save_config()end
    attach_history(world,tick,false,true)
    state.slot_migrations=(state.slot_migrations or 0)+1;state.last_slot_migration=migrated
    state.revision=state.revision+1
    save_history(true)
    return true
end
local function check_world(world)
    if state.subject_world and state.subject_world~=world then
        state.subject_unit_id=nil;state.subject_world=nil;state.scope='all';state.sheet_left=nil
    end
    if config.follow_world~=world then config.followed={};config.follow_world=world;save_config() end
end
local function selected_id()
    if state.scope=='selected' and state.subject_unit_id~=nil then return state.subject_unit_id end
    local u=dfhack.gui.getSelectedUnit(true)
    return u and u.id or nil
end
function read_snapshot(plan)
    if not ready() then qerror('Load a fortress first.') end
    return social.capture{needs=config.generation_mode=='procedural' and procedural~=nil,
        shared_personality=_anvilweave and _anvilweave.personality,
        shared_preferences=_anvilweave and _anvilweave.preferences,
        shared_needs=_anvilweave and _anvilweave.needs,news=config.generation_mode=='procedural' and procedural~=nil,
        active_moods=true,contact_candidates=true,everyday=true,event_scan=plan}
end
function scan_once(force)
    if not state.enabled or not ready() then return end
    local started=dfhack.getTickCount()
    local started_cpu=os.clock()
    local tick=core.tick(df.global.cur_year,df.global.cur_year_tick)
    local paused=game_paused()
    local native_world=dfhack.getSavePath()
    if state.snapshot and state.snapshot.world~=native_world then
        local main=df and df.global and df.global.plotinfo and df.global.plotinfo.main
        if main and main.autosave_request then delivery_time(started,false);return end
        local related=identity.same_context(state.fortress_context,fortress_context()) and tick>=state.model.last_tick
        if related and not adopt_save_slot(native_world,tick)then
            -- A failed source write must not turn a save-slot transition into
            -- a world reset that silently loses the live ancestry. Retry later.
            delivery_time(started,false);return
        end
    end
    local same_world=state.snapshot and state.snapshot.world==dfhack.getSavePath()
    local advanced=not same_world or state.snapshot.tick~=tick
    local rewound=same_world and tick<state.snapshot.tick
    if not same_world or rewound then state.delivery_clock=nil end
    local active_time=delivery_time(started,advanced and not paused)
    if same_world and not rewound and (paused or (not force and not advanced)) then
        -- Pause freezes automatic collection and delivery, including a backlog.
        -- Wall time passing alone never makes a queued line eligible to appear.
        return
    end
    local plan=_anvilweave and _anvilweave.prepare and _anvilweave.prepare(native_world,tick,force)
    local snap=read_snapshot(plan)
    if plan then plan.commit() end
    local reset=state.model.world and (state.model.world~=snap.world or snap.tick<state.model.last_tick)
    if reset then
        state.speech_turn=nil
        cancel_fortress_ai()
        if not save_history(true) and not retain_failed_history()then state.recovery_blocked=true;state.enabled=false;return end
        state.failed_history=nil;state.recovery_id=nil;state.preview=nil
    end
    check_world(snap.world)
    core.set_dispatch(state.model,_anvilweave and _anvilweave.dispatch_policy and _anvilweave.dispatch_policy())
    core.step(state.model,snap,writer,active_time)
    attach_history(snap.world,snap.tick,reset)
    local emitted
    if not paused and advanced then
        update_fortress_ai(started)
        emitted=core.flush(state.model,active_time,snap.present,fortress_uses_api() and prepare_fortress_ai or nil)
    end
    if emitted then
        if config.speech_bubbles and emitted.kind~='mutter' then
            local now=dfhack.getTickCount()
            -- Journal delivery can be faster than the configured display time.
            -- Keep a bubble that is still on screen until it has had its time.
            if not state.speech_last_draw or now-state.speech_last_draw>500 or not speech_bubble() then
                state.speech_turn=emitted.turns and emitted.turns[1]
                state.speech_started=now
                state.speech_last_draw=nil
            end
        end
        inbox.add(emitted,state.unread);inbox.prune(state.model.history,state.unread)
        mark_history_dirty();state.revision=state.revision+1
    end
    state.snapshot=snap
    state.last_scan_ms=dfhack.getTickCount()-started
    state.max_scan_ms=math.max(state.max_scan_ms,state.last_scan_ms)
    state.last_scan_cpu_ms=(os.clock()-started_cpu)*1000
    state.max_scan_cpu_ms=math.max(state.max_scan_cpu_ms or 0,state.last_scan_cpu_ms)
    -- Publish only committed live deliveries, after updating the journal,
    -- unread counts and snapshot. Previews and restored history never enter here.
    if emitted and _anvilweave then _anvilweave.delivered(emitted) end
end
function speech_bubble()
    if not config.speech_bubbles or not state.speech_turn or not state.enabled or game_paused() then return end
    if state.speech_started and dfhack.getTickCount()-state.speech_started<config.speech_bubble_seconds*1000 then
        return state.speech_turn
    end
    state.speech_turn=nil
end
function mark_speech_visible(turn)
    if state.speech_turn~=turn then return end
    local now=dfhack.getTickCount()
    if not state.speech_last_draw then state.speech_started=now end
    state.speech_last_draw=now
end
local function stop_timer()
    state.generation=state.generation+1
    if state.timer then dfhack.timeout_active(state.timer,nil);state.timer=nil end
    if not state.enabled and _anvilweave and _anvilweave.sync then _anvilweave.sync() end
end
local function start_timer()
    stop_timer()
    if not state.enabled or not ready() then return end
    if _anvilweave and _anvilweave.sync then _anvilweave.sync() end
    local generation=state.generation
    local function step()
        state.timer=nil
        if not state.enabled or generation~=state.generation or not ready() then return end
        local ok,err=pcall(scan_once)
        if not ok then
            state.error_count=state.error_count+1;state.error=core.error_text(err);state.enabled=false;stop_timer()
            dfhack.printerr('DwarfTalk collector stopped: '..state.error);return
        end
        save_history(false)
        if not state.enabled then stop_timer();return end
        if state.enabled and generation==state.generation then state.timer=dfhack.timeout(30,'frames',step) end
    end
    step()
end
function isEnabled() return state.enabled end
function unread_count() return state.recovery_blocked and 0 or inbox.count(state.model.history,state.unread,config.show_mutters) end
function filter_messages()
    if state.recovery_blocked then return {}end
    local entries=state.preview or state.model.history
    local selected=selected_id()
    local result={}
    for _,m in ipairs(entries) do
        local include=state.scope=='all'
        for _,p in ipairs(m.participants) do
            if state.scope=='selected' and p.id==selected or state.scope=='followed' and config.followed[tostring(p.id)] then include=true end
        end
        if include and (config.show_mutters or m.kind~='mutter') then result[#result+1]=m end
    end
    return result
end
function set_mutters(visible)
    if type(visible)~='boolean' then qerror('Self-talk visibility must be true or false.') end
    config.show_mutters=visible
    state.revision=state.revision+1
    if view then
        local body=view.subviews.messages
        body.offset=0;body.selected_key=nil;body.last_total=nil
    end
    return save_config()
end
local function notice(text)
    state.notice={text=text,until_ms=dfhack.getTickCount()+6000}
end
function locate_speaker(id)
    local function unavailable(reason)notice(reason);return false,reason end
    if not ready() then return unavailable('Load a fortress to locate a speaker.') end
    if type(id)~='number' or id<0 or id%1~=0 or id==math.huge then return unavailable('Invalid speaker.') end
    local native=dfhack.gui.getDFViewscreen(true)
    if not native or not df.viewscreen_dwarfmodest:is_instance(native) then
        return unavailable('Return to the fortress map to locate a speaker.')
    end
    local unit=df.unit.find(id)
    if not unit or not (dfhack.units.isCitizen(unit,true) or dfhack.units.isResident(unit,true)) or
        not dfhack.units.isActive(unit) or dfhack.units.isDead(unit) or dfhack.units.isHidden(unit) then
        return unavailable('This resident is no longer available on the map.')
    end
    local x,y,z=dfhack.units.getPosition(unit)
    if not x or not y or not z or not dfhack.maps.isValidTilePos(x,y,z) or not dfhack.maps.isTileVisible(x,y,z) then
        return unavailable('This resident has no visible map location.')
    end
    dfhack.gui.revealInDwarfmodeMap(x,y,z,true,true)
    if view and place_journal then place_journal(id) end
    notice('Located resident #'..id..'. Esc closes the journal.')
    return true
end
local function change_scope()
    state.scope=state.scope=='all' and 'followed' or state.scope=='followed' and 'selected' or 'all'
    state.subject_unit_id=nil;state.subject_name=nil
    if view then view.subviews.messages.offset=0 end
end
function toggle_follow_id(id)
    local snap=state.snapshot
    if type(id)=='number' and snap and snap.present[id] then
        local key=tostring(id);config.followed[key]=not config.followed[key] or nil;save_config()
        state.revision=state.revision+1
        return true
    end
    notice('This resident is no longer present.');return false
end
local function toggle_follow() return toggle_follow_id(selected_id()) end
local function show_modal(build)
    local parent=view
    local window=parent and parent.subviews and parent.subviews.window
    local previous_visibility=window and window.visible
    local restored=false
    local function restore()
        if restored then return end
        restored=true
        -- A dismissed/unloaded journal or a replacement view must never be
        -- changed by a child screen belonging to an older journal instance.
        if window and view==parent and parent.subviews.window==window and
                (not parent.isDismissed or not parent:isDismissed()) then
            window.visible=previous_visibility
        end
    end
    -- DFCN's translated prose layer can otherwise paint background labels
    -- over a foreground child. Hide only our journal's window while the
    -- native modal owns input; its history, collector and filter stay intact.
    if window then window.visible=false end
    local ok,result=pcall(build,restore)
    if not ok then restore();error(result,0) end
    return result
end
function show_people()
    if not ready() then return end
    local residents={}
    for _,u in ipairs(df.global.world.units.active) do
        if (dfhack.units.isCitizen(u,true) or dfhack.units.isResident(u,true)) and
            dfhack.units.isActive(u) and not dfhack.units.isDead(u) and not dfhack.units.isHidden(u) then
            residents[#residents+1]={id=u.id,name=social.name(u)}
        end
    end
    return show_modal(function(restore)
        return reqscript('internal/dwarf-talk/people').people.show{
            residents=residents,followed=config.followed,on_toggle=toggle_follow_id,
            on_locate=locate_speaker,on_dismiss=restore}
    end)
end
SpeakerActions=defclass(SpeakerActions,gui.ZScreen)
SpeakerActions.ATTRS{focus_path='dwarf-talk/speaker',initial_pause=false,force_pause=false,
    pass_pause=false,pass_mouse_clicks=false,speaker_id=DEFAULT_NIL,speaker_name=DEFAULT_NIL,
    on_dismiss=DEFAULT_NIL}
function SpeakerActions:init()
    self:addviews{widgets.Window{frame={w=54,h=14},frame_title='DwarfTalk',subviews={
        ui_label{frame={l=1,r=0,t=0,h=1},text='Speaker',text_pen=COLOR_LIGHTCYAN},
        ui_label{view_id='speaker_name',frame={l=1,r=1,t=2,h=1},text=self.speaker_name},
        ui_label{frame={l=1,r=0,t=3,h=1},text='Resident #'..self.speaker_id,text_pen=COLOR_GREY},
        ui_hotkey{frame={l=1,t=5},key='CUSTOM_F',label=function()
            return config.followed[tostring(self.speaker_id)] and 'Unfollow this resident' or 'Follow this resident'
        end,on_activate=function()toggle_follow_id(self.speaker_id)end},
        ui_hotkey{frame={l=1,t=7},key='CUSTOM_L',label='Locate on map',on_activate=function()
            self:dismiss();locate_speaker(self.speaker_id)
        end},
        ui_hotkey{frame={l=1,b=0},key='LEAVESCREEN',label='Back to chat',on_activate=function()self:dismiss()end},
    }}}
end
function SpeakerActions:onDismiss()
    if self.on_dismiss then self.on_dismiss() end
end
function speaker_actions(id)
    if not ready() then return end
    local unit=df.unit.find(id)
    if not unit or not state.snapshot or not state.snapshot.present[id] or dfhack.units.isDead(unit) then
        notice('This resident is no longer present.');return
    end
    return show_modal(function(restore)
        return SpeakerActions{speaker_id=id,speaker_name=social.name(unit),on_dismiss=restore}:show()
    end)
end
function preview_records()
    if fortress_uses_api() then
        state.preview={};state.preview_snapshot=nil
    else
        local snap=read_snapshot()
        state.preview=core.preview(snap,writer);state.preview_snapshot=snap
    end
    state.scope='all';state.revision=state.revision+1
    if view then view.subviews.messages.offset=0 end
    return #state.preview
end
local function mode_label()
    if state.error then return 'Collector stopped. See DFHack console.' end
    if state.preview and fortress_uses_api() then return 'API mode has no offline preview.' end
    if state.preview then return 'PREVIEW  /  Authored samples; pace applies in Live' end
    if state.enabled and game_paused() then return 'LIVE  /  Paused with game' end
    if state.enabled and fortress_uses_api() then return 'LIVE  /  API fortress conversations' end
    return state.enabled and 'LIVE  /  Offline fortress conversations' or 'Collector disabled'
end
local function scope_label()
    return state.scope=='all' and 'All' or state.scope=='followed' and 'Following' or 'Resident'
end
local pens={category=COLOR_GREY,date=COLOR_GREY,first=COLOR_LIGHTCYAN,second=COLOR_YELLOW,
    emotion=COLOR_GREY,speech=COLOR_WHITE}
local rail_pens={first=COLOR_CYAN,second=COLOR_BROWN}
local header_styles={
    normal={category=COLOR_WHITE,date=COLOR_GREY},
    active={fill={ch=32,bg=COLOR_BLUE},category={fg=COLOR_WHITE,bg=COLOR_BLUE},date={fg=COLOR_WHITE,bg=COLOR_BLUE}},
}
local function journal_hotkey(args)
    args.key_color=COLOR_GREY
    args.key_sep='  '
    args.row_highlight=true
    return ui_hotkey(args)
end
local function paint_text(dc,x,y,text,pen)
    if y<0 or y>=dc.height or x>=dc.width then return end
    dc:seek(x,y):string(presentation.clip(text,dc.width-x),pen)
end
local function prose(parent,dc,slot,x,y,text,pen,height,id)
    if localization.surface(parent,widgets,slot,text,
            {l=x,t=y,w=math.max(1,dc.width-x+3),h=height or 1},pen,id) then return end
    paint_text(dc,x,y,text,pen)
end
local function rule(dc,y,x1,x2,pen)
    if y<0 or y>=dc.height then return end
    local line=dc.char and string.char(196) or '-'
    paint_text(dc,x1,y,string.rep(line,math.max(0,x2-x1+1)),pen or COLOR_DARKGREY)
end
local function mark(dc,x,y,native,fallback,pen)
    paint_text(dc,x,y,dc.char and string.char(native) or fallback,pen)
end
local function reset_feed()
    if view then
        local body=view.subviews.messages
        body.offset=0;body.selected_key=nil;body.last_total=nil
    end
end
local function clear_journal_history(key)
    if not ready() then return false end
    local world=dfhack.getSavePath()
    if history_context(world)~=key or state.store_key and state.store_key~=key then return false end
    local tick=core.tick(df.global.cur_year,df.global.cur_year_tick)
    if _history_async and _history_async.flush then _history_async.flush() end
    local packed,err=journal.pack({},key,tick,{unread={},compact=true})
    local _,path=history_context(world)
    local ok
    if packed then
        local store=reqscript('internal/dwarf-talk/store').store
        ok,err=store.clear(path,packed,function(data)return journal.restore(data,key,tick)end)
    end
    if not ok then history_error(err);return false end

    cancel_fortress_ai()
    state.model.history={};core.clear_queue(state.model,'journal_clear')
    for _,scene in pairs(state.model.scenes) do
        scene.buckets={}
        scene.lower=math.max(scene.lower,tick+1)
    end
    for i=#state.unsaved_history,1,-1 do
        if state.unsaved_history[i].key==key then table.remove(state.unsaved_history,i) end
    end
    state.unread={};state.preview=nil;state.preview_snapshot=nil
    state.speech_turn=nil;state.speech_started=nil;state.speech_last_draw=nil
    state.recovery_id=nil;state.failed_history=nil;state.recovery_blocked=false
    state.history_dirty=false;state.journal_error=nil
    state.history_restored=0;state.history_backup=false;state.history_imported_from=nil
    state.history_revision=state.history_revision+1;state.revision=state.revision+1
    reset_feed()
    notice('History cleared.')
    return true
end
local show_clear_history
local function selected_message()
    local entries=filter_messages()
    local key=view and view.subviews.messages.selected_key
    for _,m in ipairs(entries) do if presentation.key(m)==key then return m end end
    return entries[#entries]
end
local function set_details()
    if not state.show_source and dfhack.screen and dfhack.screen.getWindowSize then
        local _,height=dfhack.screen.getWindowSize()
        if height<34 then notice('Enlarge the game window to view details.');return end
    end
    state.show_source=not state.show_source
    if state.show_source then
        state.compact_before_details=not state.expanded;state.expanded=true
    elseif state.compact_before_details then state.expanded=false;state.compact_before_details=nil end
    if place_journal then place_journal(selected_id()) end
    if view then
        view.subviews.messages.frame.b=state.show_source and 16 or 7
        view:updateLayout()
    end
end
local function live_mode() state.preview=nil;state.preview_snapshot=nil;reset_feed() end
local function preview_mode() preview_records();reset_feed() end
local text_atlas,paint_text_atlas,clear_text_atlases
ChatBody=defclass(ChatBody,widgets.Panel)
ChatBody.ATTRS{frame={l=1,r=1,t=7,b=7}}
function ChatBody:init()
    self.offset=0;self.selected_key=nil;self.visible_rows={}
    self:addviews{widgets.Scrollbar{view_id='scrollbar',frame={r=0,t=0,b=0},on_scroll=function(spec)
        local page=math.max(1,self.frame_body and self.frame_body.height or 8)
        if type(spec)=='number' then self.offset=math.max(0,(self.total_rows or 0)-page-spec+1)
        elseif spec=='up_small' then self.offset=self.offset+3
        elseif spec=='down_small' then self.offset=math.max(0,self.offset-3)
        elseif spec=='up_large' then self.offset=self.offset+page
        elseif spec=='down_large' then self.offset=math.max(0,self.offset-page) end
        self.offset=math.min(self.offset,math.max(0,(self.total_rows or 0)-page))
    end}}
end
function ChatBody:onInput(keys)
    if ChatBody.super.onInput(self,keys) then return true end
    local x,y=self:getMousePos()
    if not x then return false end
    if keys._MOUSE_L or keys._MOUSE_R then
        local row=self.visible_rows[y]
        if row then
            self.selected_key=row.key
            local translated_names=widgets.WrappedLabel and localization.names_enabled()
            local id=presentation.hit_speaker(row,x,translated_names)
            if id then
                if keys._MOUSE_R then speaker_actions(id) else locate_speaker(id) end
            elseif keys._MOUSE_R then return false end
            return true
        end
    end
    return false
end
function ChatBody:onRenderBody(dc)
    local entries=filter_messages()
    localization.hide(self)
    -- DFCN's public extension interface reads actual native WrappedLabels.
    -- All canonical text remains English/CP437, so disabling translation or
    -- running without DFCN follows exactly the same rendering path.
    for _,label in ipairs(self.speech_labels or {}) do label.visible=false end
    self.visible_rows={}
    if #entries==0 then
        clear_text_atlases(self)
        self.total_rows=0;self.offset=0;self.last_total=0
        self.subviews.scrollbar:update(1,1,1)
        local filtered=state.scope~='all' or not config.show_mutters
        local title=state.scope=='selected' and 'No recent conversations for this resident' or filtered and 'No conversations in this view' or state.preview and 'No conversations to preview' or 'The fortress is quiet'
        local detail=not config.show_mutters and 'Self-talk is hidden. Press Ctrl+M to show it.' or filtered and 'Choose All to see the full journal.' or state.preview and 'There is no activity with enough evidence right now.' or 'New exchanges and observed self-talk will appear here.'
        prose(self,dc,'empty_title',4,2,title,COLOR_WHITE)
        prose(self,dc,'empty_detail',4,4,detail,COLOR_GREY,2)
        return
    end
    local content_width=dc.width-3
    local chinese=ai_chinese() and dfhack.screen.inGraphicsMode()
    local epoch=chinese and localization.display_epoch() or nil
    local cache_key=table.concat({dc.width,state.revision,state.scope,state.scope=='selected' and tostring(selected_id()) or '',#entries,
        tostring(epoch or chinese),
        presentation.key(entries[1]),presentation.key(entries[#entries])},':')
    if self.layout_key~=cache_key then
        self.layout_rows=presentation.rows(entries,content_width,dialogue.emotion_labels,chinese)
        self.layout_key=cache_key
    end
    local rows=self.layout_rows
    -- While reading older entries, keep the same rows in view when new speech arrives.
    if not state.preview and self.last_total and self.offset>0 and #rows>self.last_total and self.last_width==dc.width then
        self.offset=self.offset+#rows-self.last_total
    end
    self.last_total=#rows;self.last_width=dc.width;self.total_rows=#rows
    self.offset=math.max(0,math.min(self.offset,math.max(0,#rows-dc.height)))
    local selected=selected_message()
    self.selected_key=selected and presentation.key(selected)
    local first=presentation.feed_start(rows,dc.height,self.offset)
    self.top_row=first
    self.subviews.scrollbar:update(first,math.min(dc.height,#rows-first+1),#rows)
    local function row_pen(role,pen,key)
        if role=='header' then
            local style=key==self.selected_key and header_styles.active or header_styles.normal
            return style[pen]
        end
        return pens[pen] or COLOR_WHITE
    end
    local native_speech=widgets.WrappedLabel~=nil
    local atlas_count=0
    if native_speech then
        self.speech_labels=self.speech_labels or {}
        local specs=presentation.translation_widgets(rows,first,first+dc.height-1,0,content_width)
        for i,spec in ipairs(specs) do
            if spec.utf8 then
                atlas_count=atlas_count+1
                local frame=spec.frame
                local atlas=text_atlas(self,atlas_count,spec.utf8,{width=frame.w-3},epoch,not ai_force_simplified())
                if atlas and atlas.rows<=frame.h then
                    local top=math.max(0,frame.t)
                    paint_text_atlas(atlas,{x1=self.frame_body.x1+frame.l,y1=self.frame_body.y1+top,
                        height=math.max(0,math.min(frame.t+frame.h,dc.height)-top)},top-frame.t)
                    goto next_spec
                end
            end
            local label=self.speech_labels[i]
            if not label then
                label=widgets.WrappedLabel{view_id=spec.view_id,text_to_wrap=spec.text,
                    text_pen=COLOR_WHITE,frame=spec.frame,auto_height=false,active=false,scroll_keys={}}
                local wrap=label.getWrappedText
                if wrap then
                    label.getWrappedText=function(self,width)
                        -- DFCN sees the complete name in text_to_wrap. Keep
                        -- the original clipped byte sequence in the native row.
                        if self.dwarf_talk_native_name then
                            if width<=0 then return nil end
                            return {self.dwarf_talk_native_name}
                        end
                        return wrap(self,width)
                    end
                end
                self:addviews{label}
                self.speech_labels[i]=label
            end
            label.view_id=spec.view_id
            local row=rows[first+spec.frame.t]
            label.text_pen=row_pen(row and row.role,spec.pen,row and row.key)
            label.dwarf_talk_native_name=spec.native_name
            local key=table.concat({spec.view_id,spec.text,spec.frame.l,spec.frame.t,spec.frame.w,spec.frame.h,
                localization.display_epoch and localization.display_epoch() or 0},'|')
            if label.dwarf_talk_layout_key~=key then
                label.text_to_wrap=spec.text;label.frame=spec.frame
                label:updateLayout(self.frame_body)
                label.dwarf_talk_layout_key=key
            end
            -- The journal alone owns scroll/read position. Native Label's
            -- internal scrolling must not move a clipped paragraph on its own.
            label.active=false
            if label.scrollbar then label.scrollbar.visible=false end
            label.visible=true
            ::next_spec::
        end
    end
    for i=atlas_count+1,self.live_atlas_count or 0 do text_atlas(self,i) end
    self.live_atlas_count=atlas_count
    for n=first,math.min(#rows,first+dc.height-1) do
        local row=rows[n];local y=n-first
        self.visible_rows[y]=row
        local active=row.key==self.selected_key
        if row.role=='separator' then
            rule(dc,y,3,content_width-1)
        else
            if row.role=='header' then
                local message=entries[row.index]
                local style=active and header_styles.active or header_styles.normal
                if active and dc.fill then
                    dc:fill(1,y,content_width-1,y,style.fill)
                end
                if message and state.unread[message.serial] then
                    mark(dc,2,y,4,'*',active and style.category or COLOR_YELLOW)
                elseif active then mark(dc,2,y,16,'>',style.category) end
            elseif row.speaker_pen then
                if active then mark(dc,0,y,179,'|',COLOR_LIGHTCYAN) end
                if row.role=='speaker' then
                    mark(dc,2,y,254,'.',pens[row.speaker_pen])
                else
                    mark(dc,2,y,179,'|',rail_pens[row.speaker_pen])
                end
            end
            for _,seg in ipairs(row.segments) do
                if not native_speech or (row.role~='speech' and row.role~='header' and seg.pen~='emotion' and not seg.speaker_id) then
                    paint_text(dc,seg.x,y,seg.text,row_pen(row.role,seg.pen,row.key))
                end
            end
        end
    end
    -- Only the live records actually in view are read. Filters, older scroll
    -- positions and manual previews never clear unseen live conversations.
    if not state.preview and view and view.hasFocus and view:hasFocus() then
        local visible={}
        for _,row in pairs(self.visible_rows) do if row.role=='speech' then visible[row.key]=true end end
        if inbox.mark_visible(state.model.history,state.unread,visible) then mark_history_dirty() end
    end
end
DetailsPanel=defclass(DetailsPanel,widgets.Panel)
DetailsPanel.ATTRS{frame={l=2,r=3,b=7,h=8}}
-- Emitted and preview records are immutable. Keep only the selected record's
-- canonical layout; DFCN still translates its labels when they are drawn.
function DetailsPanel:source_rows(message,width)
    if not self.source_layout or self.source_message~=message or self.source_width~=width then
        self.source_layout=presentation.source_rows(message,dialogue.emotion_labels,width)
        self.source_message=message;self.source_width=width
    end
    return self.source_layout
end
function DetailsPanel:onRenderBody(dc)
    localization.hide(self)
    if not state.show_source then return end
    rule(dc,0,1,dc.width-2)
    prose(self,dc,'heading',2,0,' SOURCE & EMOTIONS ',COLOR_LIGHTCYAN)
    local message=selected_message()
    local y=2
    local rows=self:source_rows(message,dc.width-6)
    for i,row in ipairs(rows) do
        if y>=dc.height then return end
        if row.native then
            if not localization.surface(self,widgets,'source_'..i,row.label,
                    {l=3,t=y,w=#row.label+3,h=1},COLOR_GREY,'source') then
                paint_text(dc,3,y,row.label,COLOR_GREY)
            end
            for n,part in ipairs(row.lines) do paint_text(dc,3+row.native_x,y+n-1,part,COLOR_GREY) end
        elseif not localization.surface(self,widgets,'source_'..i,row.text,
                {l=3,t=y,w=dc.width-3,h=math.min(#row.lines,dc.height-y)},COLOR_GREY,'source') then
            for n,part in ipairs(row.lines) do paint_text(dc,3,y+n-1,part,COLOR_GREY) end
        end
        y=y+#row.lines
    end
end
JournalHeader=defclass(JournalHeader,widgets.Panel)
JournalHeader.ATTRS{frame={l=1,r=1,t=0,h=7}}
function JournalHeader:onRenderBody(dc)
    localization.hide(self)
    prose(self,dc,'heading',1,0,'FORTRESS CONVERSATIONS',COLOR_YELLOW)
    local count=#filter_messages()
    local counter=count..(count==1 and ' record' or ' records')
    prose(self,dc,'count',dc.width-#counter-4,0,counter,COLOR_GREY)
    if state.scope=='selected' then
        local id=selected_id()
        local unit=id and df.unit.find(id)
        if unit then
            local prefix='#'..id..' '
            paint_text(dc,1,1,prefix,COLOR_LIGHTCYAN)
            prose(self,dc,'resident_name',1+#prefix,1,social.name(unit),COLOR_LIGHTCYAN,1,'speaker_name')
        end
    end
    rule(dc,6,1,dc.width-2)
end
JournalFooter=defclass(JournalFooter,widgets.Panel)
JournalFooter.ATTRS{frame={l=1,r=1,b=4,h=2}}
function JournalFooter:onRenderBody(dc)
    rule(dc,0,1,dc.width-2)
    local mode=state.preview and 'PREVIEW' or state.enabled and (game_paused() and 'LIVE | Paused' or 'LIVE') or 'Disabled'
    if recovery_count()>0 or state.recovery_blocked then mode='Unsaved history'
    elseif state.journal_error then mode='Save failed'
    elseif history_save_degraded()then
        mode=state.preview and 'PREVIEW | Sync saves' or not state.enabled and 'Disabled | Sync saves'
            or game_paused() and 'Paused | Sync saves' or 'LIVE | Sync saves'
    end
    prose(self,dc,'mode',1,1,mode,(recovery_count()>0 or state.journal_error or history_save_degraded()) and COLOR_YELLOW or COLOR_GREY)
    local body=view and view.subviews.messages
    local position=body and body.offset>0 and 'Reading history' or 'Latest'
    local unread=unread_count()
    if unread>0 then position=position..' / '..unread..' unread' end
    prose(self,dc,'position',dc.width-#position-4,1,position,COLOR_LIGHTCYAN)
end
TalkScreen=defclass(TalkScreen,gui.ZScreen)
TalkScreen.ATTRS{focus_path='dwarf-talk',initial_pause=false,force_pause=false,pass_movement_keys=true,pass_mouse_clicks=true,defocusable=true}
local function window_context(id)
    local sw,sh=150,66
    if dfhack.screen and dfhack.screen.getWindowSize then sw,sh=dfhack.screen.getWindowSize() end
    local options={expanded=state.expanded}
    local globals=df and df.global
    local sheet=globals and globals.game and globals.game.main_interface and globals.game.main_interface.view_sheets
    if sheet and sheet.open then
        local anchor=presentation.unit_sheet_anchor(dfhack.screen)
        options.sheet_left=anchor and anchor.panel_left or state.sheet_left
    end
    local u=id and df and df.unit.find(id)
    local viewport=globals and globals.gps and globals.gps.main_viewport
    if u and viewport and viewport.dim_x>0 and viewport.dim_y>0 then
        local x,y,z=dfhack.units.getPosition(u)
        if z==globals.window_z then options.point={x=(x-viewport.screen_x+.5)*sw/viewport.dim_x,
            y=(y-viewport.screen_y+.5)*sh/viewport.dim_y} end
    end
    return sw,sh,options
end
function place_journal(id)
    local sw,sh,options=window_context(id)
    state.ui_frame=presentation.journal_frame(sw,sh,options)
    if view and view.subviews.window then
        view.subviews.window.frame=core.copy(state.ui_frame)
        if view.updateLayout then view:updateLayout() end
    end
end
local function toggle_window_size()
    state.expanded=not state.expanded
    if not state.expanded then state.show_source=false end
    place_journal(selected_id())
end
function TalkScreen:init()
    self.ui_version=UI_VERSION
    if not state.ui_frame then place_journal(selected_id()) end
    local sw,sh=window_context(selected_id())
    self.viewport_height=sh
    state.ui_frame=presentation.clamp_journal_frame(state.ui_frame,sw,sh)
    self:addviews{widgets.Window{view_id='window',frame=core.copy(state.ui_frame),frame_title='DwarfTalk',
        drag_anchors={title=true,frame=true},resizable=true,resize_min={w=50,h=22},subviews={
        JournalHeader{},
        journal_hotkey{view_id='pace',frame={l=2,t=4},key='CUSTOM_CTRL_R',label=function()
            return config.pacing:sub(1,1):upper()..config.pacing:sub(2)
        end,text_pen=COLOR_GREY,on_activate=cycle_pacing},
        journal_hotkey{frame={l=2,t=2},key='CUSTOM_CTRL_L',label='Live',
            selected=function()return not state.preview end,
            text_pen=function()return state.preview and COLOR_GREY or COLOR_LIGHTCYAN end,on_activate=live_mode},
        journal_hotkey{view_id='preview',frame={l=35,t=2},key='CUSTOM_CTRL_P',label='Preview',
            selected=function()return state.preview~=nil end,
            text_pen=function()return state.preview and COLOR_LIGHTCYAN or COLOR_GREY end,on_activate=preview_mode},
        journal_hotkey{view_id='scope',frame={l=35,t=4},key='CUSTOM_CTRL_F',label=scope_label,
            text_pen=COLOR_WHITE,on_activate=function()change_scope();reset_feed()end},
        journal_hotkey{frame={l=2,t=3},key='CUSTOM_CTRL_M',label=function()
            return config.show_mutters and 'Mutters: on' or 'Mutters: off'
        end,text_pen=COLOR_GREY,on_activate=function()set_mutters(not config.show_mutters)end},
        journal_hotkey{view_id='people',frame={l=35,t=3},key='CUSTOM_CTRL_U',label='Residents',on_activate=show_people},
        journal_hotkey{view_id='settings',frame={l=2,t=5},key='CUSTOM_CTRL_S',label='Settings',on_activate=show_settings},
        journal_hotkey{view_id='clear_history',frame={l=35,t=5},key='CUSTOM_CTRL_K',label='Clear',
            on_activate=function()show_clear_history()end},
        ChatBody{view_id='messages',frame={l=1,r=1,t=7,b=state.show_source and 16 or 7}},
        DetailsPanel{view_id='details',visible=function()return state.show_source end},
        JournalFooter{},
        journal_hotkey{frame={l=2,b=2},key='CUSTOM_CTRL_O',label=function()return state.show_source and 'Hide details' or 'Details' end,
            on_activate=set_details},
        journal_hotkey{view_id='follow',frame={l=35,b=2},key='CUSTOM_CTRL_W',label='Follow',on_activate=toggle_follow},
        journal_hotkey{frame={l=2,b=1},key='CUSTOM_CTRL_N',label='Latest',on_activate=reset_feed},
        journal_hotkey{view_id='size',frame={l=35,b=1},key='CUSTOM_CTRL_G',label=function()return state.expanded and 'Compact' or 'Expand' end,
            on_activate=toggle_window_size},
        ui_hotkey{view_id='retry_save',frame={l=2,b=0},key='CUSTOM_CTRL_E',label='Retry history saves',
            visible=function()return recovery_count()>0 or state.journal_error~=nil end,on_activate=retry_history},
        ui_label{frame={l=2,r=0,b=0,h=1},visible=function()return recovery_count()==0 and state.journal_error==nil and not history_save_degraded() end,text_to_wrap=function()
            if state.notice and dfhack.getTickCount()<state.notice.until_ms then return state.notice.text end
            return 'Name: locate | Right-click: actions'
        end,text_pen=COLOR_GREY},
        ui_label{view_id='saving_warning',frame={l=2,r=0,b=0,h=1},
            visible=function()return recovery_count()==0 and state.journal_error==nil and history_save_degraded() end,
            text_to_wrap=history_save_notice,text_pen=COLOR_YELLOW},
    }}}
end
function TalkScreen:onRenderFrame()
    if not ready() then self:dismiss();return end
    local epoch=localization.display_epoch and localization.display_epoch() or 0
    if self.display_epoch~=epoch then
        self.display_epoch=epoch
        self.subviews.messages.layout_key=nil
        self.subviews.details.source_layout=nil
        self:updateLayout()
    end
    local win=self.subviews.window
    local sw,sh=150,66
    if dfhack.screen and dfhack.screen.getWindowSize then sw,sh=dfhack.screen.getWindowSize() end
    local clamped=presentation.clamp_journal_frame(win.frame,sw,sh,self.viewport_height)
    self.viewport_height=sh
    if not (clamped.w==win.frame.w and clamped.h==win.frame.h and clamped.l==win.frame.l and clamped.r==win.frame.r and
        clamped.t==win.frame.t and clamped.b==win.frame.b) then win.frame=clamped;self:updateLayout() end
    local column=math.floor((win.frame.w-2)/2)+1
    for _,id in ipairs{'preview','scope','people','clear_history','follow','size'} do
        local control=self.subviews[id]
        if control and control.frame.l~=column then control.frame.l=column;control:updateLayout() end
    end
    local width=self.subviews.details.frame_body and self.subviews.details.frame_body.width or 80
    local detail_height=8
    if state.show_source then
        local message=selected_message()
        local rows=2
        for _,row in ipairs(self.subviews.details:source_rows(message,width-6)) do rows=rows+#row.lines end
        detail_height=math.max(8,rows)
    end
    local extra=detail_height-8
    local panel=self.subviews.details
    if panel.frame.h~=detail_height then
        panel.frame.h=detail_height
        self.subviews.messages.frame.b=state.show_source and 8+detail_height or 7
        local _,sh=150,66
        if dfhack.screen and dfhack.screen.getWindowSize then _,sh=dfhack.screen.getWindowSize() end
        win.resize_min.h=state.show_source and math.min(sh-6,34+extra) or 22
        if state.show_source then win.frame.h=math.min(sh-6,math.max(win.frame.h,win.resize_min.h)) end
        self:updateLayout()
    end
end
function TalkScreen:onDismiss()
    if self.subviews and self.subviews.messages then clear_text_atlases(self.subviews.messages) end
    if self.subviews and self.subviews.window then state.ui_frame=core.copy(self.subviews.window.frame) end
    -- Closing the journal is normal gameplay, not a world teardown. Let the
    -- cooperative worker finish without draining seconds of IO on this frame.
    save_history(false);view=nil
end
function show_window(keep_resident)
    if not ready() then qerror('Load a fortress first.') end
    if not keep_resident and state.subject_unit_id~=nil then
        state.subject_unit_id=nil;state.subject_name=nil;state.scope='all';state.revision=state.revision+1;reset_feed()
    end
    if view and not view:isDismissed() then view:raise();return end
    view=TalkScreen{}:show()
end

local ModalTextScreen=defclass(nil,gui.ZScreen)
local function localized_control(screen,factory,args,field,speech)
    local source=args[field]
    local control={source=type(source)=='function' and source or function() return source end,
        speech=speech,literal=args.literal_utf8}
    args.literal_utf8=nil
    args[field]=function()
        local text=control.source()
        if control.was_literal and control.native==text and not control.display then
            return 'Chinese reply requires graphical text rendering.'
        end
        return control.display and control.native==text and '' or text
    end
    local widget=factory(args)
    control.view=widget.dwarf_talk_prose or widget
    screen.localized_controls=screen.localized_controls or {}
    screen.localized_controls[#screen.localized_controls+1]=control
    return widget
end
function ModalTextScreen:localized_label(args)
    return localized_control(self,ui_label,args,'text_to_wrap',args.view_id=='generated_speech')
end
function ModalTextScreen:localized_hotkey(args)
    return localized_control(self,ui_hotkey,args,'label',args.prose_id=='generated_speech')
end
text_atlas=function(self,slot,text,box,language_epoch,convert_traditional)
    self.player_atlases=self.player_atlases or {}
    local atlas=self.player_atlases[slot]
    if not box or not text or not text:find('[\128-\255]') then
        if atlas and atlas.handles then dfhack.textures.deleteHandle(atlas.handles) end
        self.player_atlases[slot]=nil
        return
    end
    local gps=df.global.gps
    local tw,th=gps.tile_pixel_x,gps.tile_pixel_y
    local width=box.width
    if convert_traditional==nil then convert_traditional=language_epoch~=nil end
    if not atlas or atlas.text~=text or atlas.tw~=tw or atlas.th~=th or atlas.width~=width or
        atlas.epoch~=language_epoch or atlas.convert_traditional~=convert_traditional then
        if atlas and atlas.handles then dfhack.textures.deleteHandle(atlas.handles) end
        atlas={text=text,tw=tw,th=th,width=width,epoch=language_epoch,convert_traditional=convert_traditional}
        self.player_atlases[slot]=atlas
        local cols,rows,pixels,tiles=localization.player_text_atlas(text,tw,th,width,convert_traditional)
        if tiles then
            local ok,handles=pcall(dfhack.textures.createTileset,pixels,cols*tw,#pixels//(cols*tw),tw,th)
            if ok and type(handles)=='table' then
                atlas.handles,atlas.cols,atlas.rows,atlas.tiles=handles,cols,rows,tiles
            end
        end
    end
    return atlas.handles and atlas or nil
end
ModalTextScreen.player_text_atlas=text_atlas
local function player_atlas_fits(atlas,box)
    local gps=df.global.gps
    return atlas and box.x1>=0 and box.y1>=0 and box.x1+atlas.cols<=gps.dimx and box.y1+box.height<=gps.dimy
end
paint_text_atlas=function(atlas,box,first)
    if not player_atlas_fits(atlas,box) then return end
    local gps=df.global.gps
    local height=box.height
    first=first or 0
    local x,y=box.x1,box.y1
    local overlay=gps.screentexpos_top
    for row=first,math.min(atlas.rows,first+height)-1 do
        for col=0,atlas.cols-1 do
            local handle=atlas.handles[atlas.tiles[row*atlas.cols+col+1]]
            local tile=handle and dfhack.textures.getTexposByHandle(handle)
            if tile and tile>0 then overlay[(x+col)*gps.dimy+y+row-first]=tile end
        end
    end
    gps.top_in_use=true
end
function ModalTextScreen:paint_player_text(atlas,box,tail)
    paint_text_atlas(atlas,box,tail and atlas and math.max(0,atlas.rows-box.height) or 0)
end
function ModalTextScreen:prepare_translations()
    -- Some DFCN builds do not pick up this screen's WrappedLabels. Use the
    -- installed DFCN extension rules and the same UTF-8 renderer as the draft.
    local enabled=localization.names_enabled()
    if enabled and self.translation==nil then
        local ok,module=pcall(reqscript,'internal/dwarf-talk/bubble-translation')
        self.translation=ok and module.player_interface and module or false
    end
    local translation=enabled and self.translation
    if not enabled and not self.translating and not self.transcript then return end
    self.translating=enabled
    local epoch=localization.display_epoch()
    for _,control in ipairs(self.localized_controls or {}) do
        local text=control.source()
        local literal=control.literal and control.literal()
        if text~=control.native or translation~=control.translation or literal~=control.was_literal then
            local lookup=translation and (control.speech and translation.translate_bubble or translation.player_interface)
            control.native,control.translation=text,translation
            control.was_literal=literal
            control.text=literal and text or lookup and text~='' and lookup(text) or nil
        end
        local box=control.view.frame_body
        local atlas=self:player_text_atlas(control,control.text,box,epoch,not literal or not ai_force_simplified())
        control.display=player_atlas_fits(atlas,box) and atlas.rows<=box.height and atlas or nil
    end
end
function ModalTextScreen:onRender()
    if ready() then self:prepare_translations() end
    ModalTextScreen.super.onRender(self)
    if self:isDismissed() then return end
    for _,control in ipairs(self.localized_controls or {}) do
        self:paint_player_text(control.display,control.view.frame_body)
    end
end
clear_text_atlases=function(self)
    for _,atlas in pairs(self.player_atlases or {}) do
        if atlas.handles then dfhack.textures.deleteHandle(atlas.handles) end
    end
    self.player_atlases=nil
    self.live_atlas_count=0
end
ModalTextScreen.onDismiss=clear_text_atlases

local ClearHistoryScreen=defclass(nil,ModalTextScreen)
ClearHistoryScreen.ATTRS{focus_path='dwarf-talk/clear-history',initial_pause=false,force_pause=false,
    history_key=DEFAULT_NIL,on_restore=DEFAULT_NIL}
function ClearHistoryScreen:init()
    local function confirm()
        if clear_journal_history(self.history_key) then self:dismiss()
        else self.clear_failed=true end
    end
    self:addviews{widgets.Window{frame={w=50,h=12},frame_title='DwarfTalk',frame_inset=1,subviews={
        self:localized_label{frame={l=2,r=2,t=0,h=1},text_to_wrap='Clear history?',text_pen=COLOR_YELLOW},
        self:localized_label{frame={l=2,r=2,t=2,h=2},
            text_to_wrap='Delete all DwarfTalk messages for this save.'},
        self:localized_label{frame={l=2,r=2,t=4,h=2},text_pen=COLOR_LIGHTRED,
            text_to_wrap=function()return self.clear_failed and 'Could not clear history.' or '' end},
        self:localized_hotkey{frame={l=2,w=19,b=0},key='LEAVESCREEN',label='Cancel',
            row_highlight=true,on_activate=function()self:dismiss()end},
        self:localized_hotkey{frame={l=23,r=1,b=0},key='SELECT',label='Clear history',
            text_pen=COLOR_YELLOW,row_highlight=true,on_activate=confirm},
    }}}
end
function ClearHistoryScreen:onDismiss()
    ClearHistoryScreen.super.onDismiss(self)
    if clear_history_view==self then clear_history_view=nil end
    if self.on_restore then self.on_restore() end
end
show_clear_history=function()
    if not ready() then return false end
    local key=history_context(dfhack.getSavePath())
    return show_modal(function(restore)
        clear_history_view=ClearHistoryScreen{history_key=key,on_restore=restore}:show()
        return true
    end)
end

local SettingsScreen=defclass(nil,ModalTextScreen)
SettingsScreen.ATTRS{focus_path='dwarf-talk/settings',initial_pause=false,force_pause=false,pass_pause=true,
    on_restore=DEFAULT_NIL}
local show_ai_settings
local function adjust_bubble_duration(delta)
    local seconds=bubble_seconds(config.speech_bubble_seconds+delta)
    if seconds~=config.speech_bubble_seconds then set_speech_bubble_seconds(seconds) end
end
function SettingsScreen:init()
    local rows={}
    local function label(text,y,pen)
        rows[#rows+1]=self:localized_label{frame={l=2,r=20,t=y,h=1},text_to_wrap=text,text_pen=pen}
    end
    local function option(id,name,y,key,value,change)
        label(name,y,COLOR_WHITE)
        rows[#rows+1]=self:localized_hotkey{view_id=id,frame={r=2,t=y,w=17,h=1},key=key,label=value,
            row_highlight=true,selected=function()return self.selected_row==id end,
            key_color=COLOR_GREY,text_pen=COLOR_LIGHTCYAN,on_activate=function()self.selected_row=id;change()end}
    end
    local function toggle(value) return value and 'On' or 'Off' end
    local function adjust(delta)
        self.selected_row='duration'
        adjust_bubble_duration(delta)
    end
    label('Settings',0,COLOR_LIGHTCYAN)
    label('Speech bubbles',2,COLOR_YELLOW)
    option('bubbles','Show speech bubbles',4,'CUSTOM_B',function()return toggle(config.speech_bubbles)end,
        function()set_speech_bubbles(not config.speech_bubbles)end)
    label('Display duration',6,COLOR_WHITE)
    rows[#rows+1]=widgets.Label{view_id='shorter',frame={r=16,t=6,w=3,h=1},text='[-]',
        text_pen=COLOR_LIGHTCYAN,text_hpen={fg=COLOR_YELLOW,bg=COLOR_BLUE},on_click=function()adjust(-1)end}
    rows[#rows+1]=self:localized_label{frame={r=5,t=6,w=10,h=1},
        text_to_wrap=function()return config.speech_bubble_seconds..' s' end,text_pen=COLOR_WHITE}
    rows[#rows+1]=widgets.Label{view_id='longer',frame={r=2,t=6,w=3,h=1},text='[+]',
        text_pen=COLOR_LIGHTCYAN,text_hpen={fg=COLOR_YELLOW,bg=COLOR_BLUE},on_click=function()adjust(1)end}
    label('Journal',9,COLOR_YELLOW)
    option('pacing','Conversation pace',11,'CUSTOM_R',function()
        return config.pacing:sub(1,1):upper()..config.pacing:sub(2)
    end,cycle_pacing)
    option('mutters','Show self-talk in journal',13,'CUSTOM_M',function()return toggle(config.show_mutters)end,
        function()set_mutters(not config.show_mutters)end)
    option('auto_start','Start on fortress load',15,'CUSTOM_A',function()return toggle(config.auto_start)end,
        function()set_auto_start(not config.auto_start)end)
    rows[#rows+1]=self:localized_hotkey{frame={l=2,t=17,w=35,h=1},key='CUSTOM_CTRL_I',label='AI conversation',
        row_highlight=true,key_color=COLOR_GREY,on_activate=function()
            self:dismiss();show_ai_settings()
        end}
    rows[#rows+1]=self:localized_hotkey{frame={l=2,b=0,w=20,h=1},key='LEAVESCREEN',label='Close',
        row_highlight=true,key_color=COLOR_GREY,on_activate=function()self:dismiss()end}
    rows[#rows+1]=self:localized_label{frame={r=2,b=0,w=30,h=1},text_pen=COLOR_YELLOW,
        text_to_wrap=function() return state.settings_save_failed and 'Could not save settings.' or '' end}
    self:addviews{widgets.Window{view_id='window',frame={w=54,h=23},frame_title='DwarfTalk / Settings',
        frame_inset=1,draggable=true,drag_anchors={title=true},subviews=rows,
        on_render=function(dc)self:paint_settings_rows(dc)end}}
end
local settings_rows={bubbles=4,duration=6,pacing=11,mutters=13,auto_start=15}
function SettingsScreen:paint_settings_rows(dc)
    for id,y in pairs(settings_rows) do
        local control=self.subviews[id]
        local hovered=control and control:getMousePos()
        if id=='duration' then hovered=self.subviews.shorter:getMousePos() or self.subviews.longer:getMousePos() end
        if y<dc.height and (self.selected_row==id or hovered) then
            dc:fill(1,y,dc.width-2,y,{ch=32,bg=COLOR_BLUE})
            mark(dc,1,y,16,'>',{fg=COLOR_YELLOW,bg=COLOR_BLUE})
        end
    end
end
function SettingsScreen:onInput(keys)
    if keys.CURSOR_LEFT or keys.CURSOR_RIGHT then
        self.selected_row='duration'
        adjust_bubble_duration(keys.CURSOR_LEFT and -1 or 1)
        return true
    end
    return SettingsScreen.super.onInput(self,keys)
end
function SettingsScreen:onDismiss()
    SettingsScreen.super.onDismiss(self)
    if settings_view==self then settings_view=nil end
    if self.on_restore then self.on_restore() end
end
function show_settings()
    if not ready() then return false end
    if settings_view and not settings_view:isDismissed() then settings_view:raise();return true end
    return show_modal(function(restore)
        settings_view=SettingsScreen{on_restore=restore}:show()
        return true
    end)
end

local AISettings=defclass(nil,ModalTextScreen)
AISettings.ATTRS{focus_path='dwarf-talk/settings/ai',initial_pause=false,force_pause=false,
    pass_pause=true,on_restore=DEFAULT_NIL}
local language_labels={auto='Output language: Follow DFCN',zh='Output language: Simplified Chinese',en='Output language: English'}
local next_language={auto='zh',zh='en',en='auto'}
function AISettings:init()
    self.ai=ai_module()
    self.draft=self.ai.options(config.ai)
    self.key_url=self.draft.url
    local rows={}
    local function label(text,y,pen,height)
        rows[#rows+1]=self:localized_label{frame={l=2,r=2,t=y,h=height or 1},text_to_wrap=text,text_pen=pen}
    end
    local function action(text,key,y,left,width,activate)
        rows[#rows+1]=self:localized_hotkey{frame={l=left,t=y,w=width,h=1},key=key,label=text,
            row_highlight=true,key_color=COLOR_GREY,on_activate=activate}
    end
    local function field(id,y,text,limit)
        local input=widgets.EditField{view_id=id,frame={l=2,r=2,t=y,h=1},text=text,
            text_pen=COLOR_WHITE,ignore_keys={'SELECT'},
            on_char=function(c,value)return c:match('^[ -~]$') and #value<limit end}
        rows[#rows+1]=input
        return input
    end
    label('AI conversation',0,COLOR_YELLOW)
    action(function()return self.draft.enabled and 'Player AI: On' or 'Player AI: Off' end,
        'CUSTOM_CTRL_E',2,2,34,function()self.draft.enabled=not self.draft.enabled end)
    label('API base URL',4,COLOR_LIGHTCYAN)
    self.url_field=field('url',5,self.draft.url,240)
    label('Model ID',7,COLOR_LIGHTCYAN)
    self.model_field=field('model',8,self.draft.model,96)
    action('Paste API key','CUSTOM_CTRL_K',10,2,26,function()self:paste_key()end)
    action('Clear key','CUSTOM_CTRL_U',10,29,22,function()
        self.draft.key='';self.message=nil
    end)
    label(function()
        return self:options().key~='' and 'API key saved for this URL' or 'No API key'
    end,11,COLOR_GREY)
    action('Detect local API','CUSTOM_CTRL_D',13,2,33,function()self:detect()end)
    action(function()return self.draft.fortress=='api' and 'Fortress dialogue: API' or 'Fortress dialogue: Offline' end,
        'CUSTOM_CTRL_F',15,2,45,function()
            self.draft.fortress=self.draft.fortress=='api' and 'offline' or 'api'
        end)
    action(function()return language_labels[self.draft.language]end,
        'CUSTOM_CTRL_L',17,2,49,function()
            self.draft.language=next_language[self.draft.language]
        end)
    label('Online AI sends messages and selected resident facts to your provider.',19,COLOR_GREY,2)
    action('Test connection','CUSTOM_CTRL_T',22,2,28,function()self:test()end)
    action('Save','CUSTOM_CTRL_S',22,33,18,function()self:save()end)
    label(function()return self.message or '' end,24,COLOR_LIGHTCYAN,2)
    action('Close','LEAVESCREEN',27,2,20,function()self:dismiss()end)
    self:addviews{widgets.Window{view_id='window',frame={w=57,h=32},frame_title='DwarfTalk / AI Settings',
        frame_inset=1,draggable=true,drag_anchors={title=true},subviews=rows}}
    self.url_field:setFocus(true)
end
function AISettings:options()
    local options=self.ai.options{url=self.url_field.text,model=self.model_field.text,
        enabled=self.draft.enabled,key=self.draft.key,fortress=self.draft.fortress,language=self.draft.language}
    if options.url~=self.key_url then options.key='' end
    return options
end
function AISettings:paste_key()
    local options=self:options()
    if options.url=='' then self.message='Enter the API URL first.';return end
    local native=self.ai.native()
    local key=native and native.paste_key()
    if not key then self.message='Could not read an API key from the clipboard.';return end
    self.key_url=options.url
    self.draft.key=key
    self.message=nil
end
function AISettings:save()
    if self.scan then return end
    local options=self:options()
    if (options.enabled or options.fortress=='api') and not self.ai.valid(options) then
        self.message='Enter a valid API URL and model.';return
    end
    local previous=config.ai
    config.ai=options
    if save_config() then
        cancel_fortress_ai()
        for _,pending in ipairs(state.model.queue) do pending.api_lines=nil end
        state.preview=nil;state.preview_snapshot=nil;state.revision=state.revision+1
        self:dismiss();return
    end
    config.ai=previous
    self.message='Could not save settings.'
end
function AISettings:test()
    if self.request or self.scan then return end
    local options=self:options()
    if not self.ai.valid(options) then self.message='Enter a valid API URL and model.';return end
    self.request=self.ai.start(options,dfhack.getTickCount())
    self.message=self.request and 'Testing connection...' or 'Could not start the AI request.'
end
function AISettings:detect()
    if self.request or self.scan then return end
    self.scan=self.ai.discover(self:options(),dfhack.getTickCount())
    if not self.scan then self.message='Could not start local API detection.';return end
    self.scan_url,self.scan_model=self.url_field.text,self.model_field.text
    self.message='Looking for a local API...'
end
local detection_messages={
    auth='Local API requires a key. Enter its URL and key.',
    empty='Local API found. No chat model is listed.',
    missing='No local API found. Start Ollama or LM Studio.',
    timeout='Local API detection timed out.',
    unavailable='Could not start local API detection.',
}
function AISettings:poll_detection()
    local url,model=self.ai.poll_discovery(self.scan,dfhack.getTickCount())
    if url==nil then return end
    self.scan=nil
    if not url then self.message=detection_messages[model];return end
    if self.url_field.text~=self.scan_url or self.model_field.text~=self.scan_model then
        self.message='Fields changed during detection. Detect again to fill them.'
        return
    end
    self.url_field:setText(url)
    self.model_field:setText(model)
    self.message='Local API found. URL and model filled in.'
end
function AISettings:onRender()
    if self.scan then
        self:poll_detection()
    elseif self.request then
        local reply,_,status=self.ai.poll(self.request,dfhack.getTickCount())
        if reply~=nil then
            self.request=nil
            if reply=='OK' then self.message='Connection test passed.'
            elseif status==401 or status==403 then self.message='Provider rejected the API key.'
            else self.message='Connection or model test failed.' end
        end
    end
    AISettings.super.onRender(self)
end
function AISettings:onDismiss()
    if self.scan then self.ai.cancel(self.scan);self.scan=nil end
    if self.request then self.ai.cancel(self.request);self.request=nil end
    AISettings.super.onDismiss(self)
    if ai_settings_view==self then ai_settings_view=nil end
    if self.on_restore then self.on_restore() end
end
show_ai_settings=function()
    if not ready() then return false end
    if ai_settings_view and not ai_settings_view:isDismissed() then ai_settings_view:raise();return true end
    return show_modal(function(restore)
        ai_settings_view=AISettings{on_restore=restore}:show()
        return true
    end)
end

function open_unit_history(id,sheet_left)
    if not ready() or type(id)~='number' or id<0 or id%1~=0 then return false end
    local unit=df.unit.find(id)
    if not unit or not (dfhack.units.isCitizen(unit,true) or dfhack.units.isResident(unit,true)) or
        not dfhack.units.isActive(unit) or dfhack.units.isDead(unit) or dfhack.units.isHidden(unit) then return false end
    enable(true)
    state.preview=nil;state.preview_snapshot=nil;state.scope='selected';state.subject_unit_id=id;state.subject_name=social.name(unit);state.subject_world=dfhack.getSavePath()
    state.sheet_left=sheet_left;state.show_source=false;state.expanded=false;state.revision=state.revision+1
    place_journal(id);reset_feed();show_window(true)
    return true
end
local PlayerConversation=defclass(nil,ModalTextScreen)
PlayerConversation.ATTRS{focus_path='dwarf-talk/player',initial_pause=false,force_pause=false,
    pass_pause=true,pass_mouse_clicks=false,session=DEFAULT_NIL,dialogue=DEFAULT_NIL,
    profile=DEFAULT_NIL,world=DEFAULT_NIL,sheet_left=DEFAULT_NIL,on_dismiss=DEFAULT_NIL}
local player_choice_keys={'CUSTOM_ALT_A','CUSTOM_ALT_B','CUSTOM_ALT_C','CUSTOM_ALT_D'}
local player_composer_rows=5
local player_transcript_left,player_transcript_right=4,3
local function quoted_speech(text)
    return text and ('"'..text..'"') or ''
end
local function speech_rows(text,columns)
    return #quoted_speech(text):wrap(math.max(1,columns),{return_as_table=true})
end
function PlayerConversation:turn(row)
    if row>self.visible_pairs then return end
    local first=math.max(1,#self.session.turns-self.offset-self.visible_pairs+1)
    return self.session.turns[first+row-1]
end
function PlayerConversation:choose(slot)
    local option=self.options[slot]
    if not option or self.ai_pending then return end
    self:sample_resident(config.ai.enabled==true)
    self:send_dialogue(self.dialogue.prepare_choice(self.session,self.profile,option.key))
end
function PlayerConversation:sample_resident(with_ai)
    self.profile=ready() and dfhack.getSavePath()==self.world and social.player_profile(self.session.id,with_ai) or nil
    return self.profile
end
function PlayerConversation:after_message(turn)
    if turn then
        self.utf8_draft=nil
        self.editor:setText('')
    end
    self.options=self.dialogue.options(self.session,self.profile)
    self.changed=self.profile and not turn or false
    self.offset=0
    self.input_error=nil
    self:reflow(true)
end
function PlayerConversation:send_dialogue(turn)
    if turn and config.ai.enabled==true then
        self.ai=self.ai or ai_module()
        local request=self.ai.start(self.ai.options(config.ai),dfhack.getTickCount(),self.profile,self.session,turn,ai_chinese())
        if request then
            self.ai_pending=request
            self.ai_turn=turn
            self.input_error=nil
            return
        end
    end
    self:after_message(self.dialogue.finish_prepared(self.session,self.profile,turn))
    if turn and config.ai.enabled==true then self.input_error='Offline reply used.' end
end
function PlayerConversation:poll_ai()
    if not self.ai_pending then return end
    local reply,width=self.ai.poll(self.ai_pending,dfhack.getTickCount())
    if reply==nil then return end
    local use_reply=config.ai.enabled==true and reply
    self.ai_pending=nil
    local turn=self.ai_turn
    self.ai_turn=nil
    turn.ai_width=use_reply and width or nil
    local result=self.dialogue.finish_prepared(self.session,self:sample_resident(),turn,use_reply)
    self:after_message(result)
    if result and not use_reply then self.input_error='Offline reply used.' end
end
function PlayerConversation:send_message()
    if self.ai_pending then return end
    local text=self.utf8_draft or self.editor.text
    local cleaned=self.dialogue.clean_input(text)
    if not cleaned then
        self.input_error=text:find('%S') and 'Keep your message short.' or 'Type a message first.'
        return
    end
    local aliases
    if text:find('[\128-\255]') then
        local loaded,module=pcall(reqscript,'internal/dwarf-talk/bubble-translation')
        aliases=loaded and module.player_intents and module.player_intents(self.force_mode)
    end
    local request=self.force_mode and self.orders.force_request(cleaned,aliases)
    local kind=self.force_mode and 'force' or self.orders.parse(cleaned,aliases)
    if self.dialogue.is_full(self.session) and not self.force_mode and kind~='status' and kind~='help' then
        self.input_error='You can still ask about a job.'
        return
    end
    local profile=self:sample_resident(not kind and config.ai.enabled==true)
    if self.force_mode then
        self:after_message(self.dialogue.submit_order(self.session,profile,cleaned,'force',function(id)
            return self.orders.force(id,request)
        end))
    elseif kind then
        self:after_message(self.dialogue.submit_order(self.session,profile,cleaned,kind,self.orders.issue))
    else
        self:send_dialogue(self.dialogue.prepare(self.session,profile,cleaned,aliases))
    end
end
function PlayerConversation:reflow(changed)
    local sw,sh=dfhack.screen.getWindowSize()
    if not changed and self.screen_width==sw and self.screen_height==sh then return end
    self.screen_width,self.screen_height=sw,sh
    local width=presentation.player_conversation_frame(sw,sh,self.sheet_left,0,0).w
    local choice_rows={}
    local choice_height=0
    local choice_limit=sh<36 and math.max(1,sh-23) or math.huge
    for i,option in ipairs(self.options) do
        local key_width=#gui.getKeyDisplay(player_choice_keys[i])+5
        local rows=math.max(sh<36 and 1 or 2,speech_rows(option.ask,width-10-key_width))
        if choice_height+rows>choice_limit then break end
        choice_rows[i]=rows
        choice_height=choice_height+rows
    end
    self.visible_choice_count=#choice_rows
    local bottom=1
    for i=#choice_rows,1,-1 do
        local button,rows=self.choice_buttons[i],choice_rows[i]
        button.frame.b=bottom
        button.frame.h=rows
        if button.dwarf_talk_prose then button.dwarf_talk_prose.frame.h=rows end
        bottom=bottom+rows
    end
    local room=choice_height+player_composer_rows
    local frame,pairs,rows=presentation.player_conversation_frame(sw,sh,self.sheet_left,#self.session.turns,room)
    self.visible_pairs=pairs
    self.choice_height=choice_height
    self.offset=math.min(self.offset,math.max(0,#self.session.turns-pairs))
    self.player_prompt.frame.b=player_composer_rows+1+choice_height
    self.message_box.frame.b=3+choice_height
    self.send_button.frame.b=2+choice_height
    self.force_button.frame.b=self.send_button.frame.b
    self.suggestion_caption.frame.b=1+choice_height
    local transcript_columns=width-2-player_transcript_left-player_transcript_right-3
    local top=4
    for i,group in ipairs(self.transcript) do
        group.you.frame.t=top
        group.ask.frame.t=top+1
        local exchange=self:turn(i)
        local question_height=1
        if exchange then
            local _,unicode_width=self.dialogue.clean_input(exchange.ask)
            question_height=math.min(rows,exchange.typed and exchange.ask:find('[\128-\255]') and
                math.ceil((unicode_width or #exchange.ask)/math.max(1,transcript_columns)) or
                speech_rows(exchange.ask,transcript_columns))
        end
        group.typed.frame.t=top+1
        group.typed.frame.h=question_height
        local reply_height=exchange and math.min(3,exchange.ai_width and
            math.ceil((exchange.ai_width+5)/math.max(1,transcript_columns)) or
            speech_rows(exchange.reply,transcript_columns)) or 1
        group.ask.frame.h=question_height
        group.resident.frame.t=top+1+question_height
        group.reply.frame.t=top+2+question_height
        group.reply.frame.h=reply_height
        if exchange then top=top+3+question_height+reply_height end
    end
    frame.h=math.min(frame.h,9+room+math.max(0,top-5))
    local location=state.player_window_location
    if location then
        frame.l=math.max(0,math.min(location.x,sw-frame.w))
        frame.t=math.max(0,math.min(location.y,sh-frame.h))
    end
    self.subviews.player_window.frame=frame
    if self.frame_parent_rect then self:updateLayout() end
end
function PlayerConversation:init()
    self.orders=(orders_loaded and orders_module or reqscript('internal/dwarf-talk/player-orders')).player_orders
    self.force_mode=false
    self.options=self.dialogue.options(self.session,self.profile)
    self.offset=0
    self.visible_pairs=1
    self.visible_choice_count=0
    local children={}
    local function add(widget) children[#children+1]=widget end
    local function localized_label(args) return self:localized_label(args) end
    local function localized_hotkey(args) return self:localized_hotkey(args) end
    add(ui_label{view_id='speaker_name',frame={l=4,r=3,t=0,h=1},text=self.profile.name,text_pen=COLOR_LIGHTCYAN})
    add(localized_label{view_id='generated_speech',frame={l=4,r=3,t=1,h=2},text_to_wrap=function()
        return quoted_speech(self.orders.display_status(self.session.id) or
            (self.force_mode and 'Name a fortress job or activity.' or 'Try: Get to work or haul goods.'))
    end,text_pen=COLOR_GREY})
    self.transcript={}
    for row=1,2 do
        local you=localized_label{frame={l=player_transcript_left,r=player_transcript_right,t=0,h=1},text_to_wrap=function()
            return self:turn(row) and 'You' or ''
        end,text_pen=COLOR_GREY}
        local ask=localized_label{view_id='generated_speech',frame={l=player_transcript_left,r=player_transcript_right,t=0,h=3},text_to_wrap=function()
            local pair=self:turn(row);return quoted_speech(pair and not pair.typed and pair.ask)
        end,text_pen=COLOR_WHITE}
        local typed=ui_label{view_id='player_input',frame={l=player_transcript_left,r=player_transcript_right,t=0,h=3},text_to_wrap=function()
            local pair=self:turn(row)
            return pair and pair.typed and not pair.ask:find('[\128-\255]') and pair.ask or ''
        end,text_pen=COLOR_WHITE}
        local resident=localized_label{frame={l=player_transcript_left,r=player_transcript_right,t=0,h=1},text_to_wrap=function()
            local turn=self:turn(row)
            if not turn then return '' end
            if turn.ai then return 'AI reply' end
            if turn.key:match('^order:') then return 'Reply' end
            return 'Offline reply'
        end,text_pen=COLOR_LIGHTCYAN}
        local reply=localized_label{view_id='generated_speech',frame={l=player_transcript_left,r=player_transcript_right,t=0,h=3},text_to_wrap=function()
            local pair=self:turn(row);return quoted_speech(pair and pair.reply)
        end,literal_utf8=function()
            local pair=self:turn(row);return pair and pair.ai_width~=nil
        end,text_pen=COLOR_WHITE}
        self.transcript[row]={you=you,ask=ask,typed=typed,resident=resident,reply=reply}
        add(you);add(ask);add(typed);add(resident);add(reply)
    end
    local prompt=localized_label{frame={l=3,r=3,b=1,h=1},text_to_wrap=function()
        if not self.profile then return 'This resident is no longer available.' end
        if self.ai_pending then return 'Waiting for AI reply...' end
        if self.input_error then return self.input_error end
        if self.changed then return 'Things have changed. Choose another question.' end
        if self.dialogue.is_full(self.session) and not self.force_mode then return 'You can still ask about a job.' end
        local cost=self.orders.stress_cost(self.session.id)
        if cost and cost>0 then return ('Forced order stress +%d'):format(cost) end
        return ''
    end,text_pen=COLOR_YELLOW}
    self.player_prompt=prompt
    add(prompt)
    local function composing()
        return self.profile~=nil and not self.ai_pending
    end
    self.editor=widgets.EditField{frame={l=1,r=1,t=1,h=1},visible=composing,text_pen=COLOR_WHITE,
        on_char=function(c,text) return c:match('^[ -~]$') and #text<self.dialogue.MAX_INPUT end,
        on_change=function() self.input_error=nil end,on_submit=function()self:send_message()end}
    self.editor.text_area.visible=function()return not self.utf8_draft end
    self.message_box=widgets.Panel{view_id='message_box',frame={l=2,r=2,b=3,h=3},visible=composing,
        subviews={self.editor},on_render=function(dc)
            local right=dc.width-1
            local border=self.force_mode and COLOR_BROWN or self.editor.focus and COLOR_CYAN or COLOR_DARKGREY
            dc:fill(1,1,right-1,1,{ch=32,fg=COLOR_WHITE,bg=COLOR_BLACK})
            rule(dc,0,1,right-1,border)
            rule(dc,2,1,right-1,border)
            mark(dc,0,0,218,'+',border)
            mark(dc,right,0,191,'+',border)
            mark(dc,0,1,179,'|',border)
            mark(dc,right,1,179,'|',border)
            mark(dc,0,2,192,'+',border)
            mark(dc,right,2,217,'+',border)
        end}
    add(self.message_box)
    self.send_button=localized_hotkey{frame={r=2,w=15,b=2,h=1},key='SELECT',key_sep=' ',label='Send',
        row_highlight=true,key_color=COLOR_GREY,key_hover_pen=COLOR_LIGHTCYAN,
        text_hpen={fg=COLOR_LIGHTCYAN,bg=COLOR_BLACK},visible=composing,on_activate=function()self:send_message()end}
    add(self.send_button)
    self.force_button=localized_hotkey{frame={l=2,w=21,b=2,h=1},key='CUSTOM_ALT_F',key_sep=' ',row_highlight=true,
        key_color=COLOR_GREY,key_hover_pen=COLOR_YELLOW,text_hpen={fg=COLOR_YELLOW,bg=COLOR_BLACK},
        selected=function()return self.force_mode==true end,
        label=function()return self.force_mode and 'Force on' or 'Force off' end,visible=composing,
        on_activate=function()self:toggle_force()end}
    add(self.force_button)
    self.suggestion_caption=localized_label{frame={l=3,r=1,b=1,h=1},text_to_wrap=function()
        return self.visible_choice_count>0 and not self.ai_pending and 'Suggested replies' or ''
    end,text_pen=COLOR_GREY}
    add(self.suggestion_caption)
    self.choice_buttons={}
    for i,key in ipairs(player_choice_keys) do
        local button=localized_hotkey{key=key,key_color=COLOR_GREY,key_sep='   ',prose_id='generated_speech',
            row_highlight=true,key_hover_pen=COLOR_LIGHTCYAN,text_hpen={fg=COLOR_LIGHTCYAN,bg=COLOR_BLACK},
            frame={l=3,r=2,b=2,h=2},
            label=function()local option=self.options[i];return quoted_speech(option and option.ask)end,
            visible=function()return i<=self.visible_choice_count and not self.ai_pending end,
            on_activate=function()self:choose(i)end}
        self.choice_buttons[i]=button
        add(button)
    end
    add(localized_hotkey{frame={l=3,b=0,w=16},key='LEAVESCREEN',key_color=COLOR_GREY,label='Close',
        on_activate=function()self:dismiss()end})
    add(localized_label{frame={r=2,b=0,w=19,h=1},text_to_wrap=function()
        if df.global.pause_state then return 'Ctrl+P: Resume' end
        return #self.session.turns>self.visible_pairs and 'Up/Down: History' or ''
    end,text_pen=COLOR_GREY})
    self:addviews{widgets.Window{view_id='player_window',frame={},frame_title='DwarfTalk / Conversation',
        frame_inset=0,draggable=true,drag_anchors={title=true},subviews=children,
        on_drag_end=function(success,frame)
            if success then state.player_window_location={x=frame.l,y=frame.t} end
        end,
        on_render=function(dc)self:paint_panel(dc)end}}
    self:reflow()
end
function PlayerConversation:paint_panel(dc)
    rule(dc,3,2,dc.width-3)
    local divider=dc.height-3-self.choice_height-player_composer_rows
    local last=self.transcript[self.visible_pairs].reply.frame
    if #self.session.turns>0 and last.t+last.h<=divider then rule(dc,divider,2,dc.width-3) end
    mark(dc,2,0,219,'|',COLOR_CYAN)
    mark(dc,2,1,179,'|',COLOR_DARKGREY)
    for row=1,self.visible_pairs do
        local turn=self:turn(row)
        if turn then
            local group=self.transcript[row]
            for y=group.you.frame.t,group.resident.frame.t-1 do mark(dc,2,y,179,'|',COLOR_DARKGREY) end
            for y=group.resident.frame.t,group.reply.frame.t+group.reply.frame.h-1 do
                mark(dc,2,y,179,'|',COLOR_CYAN)
            end
        end
    end
    for i=1,self.visible_choice_count do
        local option=self.options[i]
        local hovered=self.choice_buttons[i]:getMousePos()
        local follow=option.key:sub(-7)=='/follow'
        if follow and not hovered then
            local frame=self.choice_buttons[i].frame
            local y=dc.height-frame.b-frame.h
            mark(dc,1,y,249,'.',COLOR_LIGHTCYAN)
        end
    end
end
function PlayerConversation:onRender()
    if ready() then self:poll_ai();self:reflow() end
    PlayerConversation.super.onRender(self)
    if self:isDismissed() then return end
    local draft=self:player_text_atlas('draft',self.editor.visible() and self.utf8_draft,self.editor.frame_body)
    self:paint_player_text(draft,self.editor.frame_body,true)
    for row,group in ipairs(self.transcript) do
        local turn=self:turn(row)
        local atlas=self:player_text_atlas(row,turn and turn.typed and turn.ask,group.typed.frame_body)
        self:paint_player_text(atlas,group.typed.frame_body)
    end
end
function PlayerConversation:onRenderFrame()
    if not ready() then self:dismiss();return end
    self:reflow()
end
function PlayerConversation:toggle_force()
    self.force_mode=not self.force_mode
    self.input_error=nil
end
function PlayerConversation:onInput(keys)
    if keys.LEAVESCREEN then self:dismiss();return true end
    if keys.CUSTOM_CTRL_P then self:sendInputToParent('D_PAUSE');return true end
    if keys.CUSTOM_ALT_F and self.editor.visible() then self:toggle_force();return true end
    for i,key in ipairs(player_choice_keys) do
        if keys[key] and i<=self.visible_choice_count then self:choose(i);return true end
    end
    if self.editor.visible() and self.editor.focus then
        if keys.CUSTOM_CTRL_V then
            local pasted=localization.player_clipboard()
            if pasted~=nil then
                local text=pasted and self.dialogue.clean_input(pasted)
                if not text then self.input_error='Keep your message short.';return true end
                self.utf8_draft=text:find('[\128-\255]') and text or nil
                self.editor:setText(self.utf8_draft and '' or text)
                self.input_error=nil
                return true
            end
        end
        if self.utf8_draft then
            if keys.SELECT then self:send_message();return true end
            if keys.CUSTOM_CTRL_U then self.utf8_draft=nil;return true end
            if keys._STRING then
                if keys._STRING==0 then
                    local from=utf8.offset(self.utf8_draft,-1)
                    self.utf8_draft=from>1 and self.utf8_draft:sub(1,from-1) or nil
                elseif keys._STRING>=32 and keys._STRING<127 then
                    self.utf8_draft=self.dialogue.clean_input(self.utf8_draft..string.char(keys._STRING)) or self.utf8_draft
                end
                return true
            end
        end
    end
    if keys.CURSOR_UP or keys.CURSOR_DOWN then
        local limit=math.max(0,#self.session.turns-self.visible_pairs)
        local offset=math.min(limit,math.max(0,self.offset+(keys.CURSOR_UP and 1 or -1)))
        if offset~=self.offset then self.offset=offset;self:reflow(true) end
        return true
    end
    return PlayerConversation.super.onInput(self,keys)
end
function PlayerConversation:onDismiss()
    if self.ai_pending then self.ai.cancel(self.ai_pending);self.ai_pending=nil end
    PlayerConversation.super.onDismiss(self)
    if player_view==self then player_view=nil end
    if self.on_dismiss then self.on_dismiss() end
end
function open_player_conversation(id,sheet_left)
    if not ready() or type(id)~='number' or id<0 or id>2147483647 or id%1~=0 then return false end
    local profile=social.player_profile(id)
    if not profile then return false end
    local player=reqscript('internal/dwarf-talk/player-talk').player_talk
    if player_view then player_view:dismiss() end
    player_view=show_modal(function(restore)
        return PlayerConversation{session=player.new(id),dialogue=player,profile=profile,world=dfhack.getSavePath(),
            sheet_left=sheet_left,on_dismiss=restore}:show()
    end)
    return true
end
function enable(for_session)
    if not for_session and not config.auto_start then set_auto_start(true) end
    if not state.enabled then
        state.enabled=true;state.error=nil
        if not clear_session()then stop_timer();return false end
    end
    start_timer()
end
function isEnabled() return state.enabled end
local function stop_collecting()
    save_history(true)
    -- stop_timer detaches the adapter as soon as the session is disabled.
    if state.model then core.clear_queue(state.model,'disabled') end
    state.enabled=false;stop_timer();state.preview=nil;state.preview_snapshot=nil;state.speech_turn=nil
    cancel_fortress_ai()
    if view then view:dismiss() end
end
function set_session_enabled(value)
    if type(value)~='boolean' then qerror('Session state must be true or false.') end
    if value==state.enabled then return end
    if value then enable(true) else stop_collecting() end
end
function disable()
    if config.auto_start then set_auto_start(false) end
    stop_collecting()
end
function status()
    local collector=core.diagnostic_snapshot(state.model)
    collector.samples=nil
    return {version=VERSION,mode='social_dialogue_and_observed_mutter',language='en',encoding='native_cp437',enabled=state.enabled,
        supported=true,compatibility=support,workshop=workshop_install(),auto_start=config.auto_start,
        anvilweave=cooperation_status(),
        generation_mode=config.generation_mode,procedural_available=procedural~=nil,
        procedural_only=true,procedural_generated=state.procedural_generated or 0,procedural_skipped=state.procedural_skipped or 0,
        procedural_failures=state.procedural_failures or 0,procedural_error=state.procedural_error,
        paused=game_paused(),
        pacing=config.pacing,mutter_interval_seconds=state.model.mutter_interval/1000,
        show_mutters=config.show_mutters,speech_bubbles=config.speech_bubbles,speech_bubble_seconds=config.speech_bubble_seconds,
        player_ai_enabled=config.ai.enabled==true,ai_language=config.ai.language or 'auto',
        fortress_dialogue=fortress_uses_api() and 'api' or 'offline',
        fortress_ai_skipped=state.fortress_ai_skipped or 0,
        residents=state.snapshot and state.snapshot.resident_count or 0,world=state.model.world,
        stats=state.model.stats,history=#state.model.history,queue=#state.model.queue,
        preview=state.preview and #state.preview or 0,diagnostics=state.snapshot and state.snapshot.diagnostics,
        collector_diagnostics=collector,
        unread=unread_count(),history_path=state.store_path,history_restored=state.history_restored,
        history_backup=state.history_backup,history_imported_from=state.history_imported_from,journal_error=state.journal_error,
        history_recovery={pending=recovery_count(),limit=RECOVERY_LIMIT,blocked=state.recovery_blocked==true,
            archives=core.copy(state.recovery_archives or {})},
        slot_migrations=state.slot_migrations or 0,last_slot_migration=state.last_slot_migration,
        history_save=_history_async and {mode='cooperative',stats=core.copy(_history_async.stats)} or nil,
        history_async_error=state.history_async_error,
        history_save_mode=history_save_degraded() and 'synchronous' or 'cooperative',
        history_save_warning=history_save_notice(),
        last_scan_ms=state.last_scan_ms,max_scan_ms=state.max_scan_ms,
        last_scan_cpu_ms=state.last_scan_cpu_ms,max_scan_cpu_ms=state.max_scan_cpu_ms,
        error_count=state.error_count,error=state.error}
end
function diagnostic_report()
    return {version=VERSION,world=state.model.world,paused=game_paused(),
        anvilweave=cooperation_status(),
        year=state.snapshot and state.snapshot.year,year_tick=state.snapshot and state.snapshot.year_tick,
        capture=core.copy(state.snapshot and state.snapshot.diagnostics or {}),
        collector=core.diagnostic_snapshot(state.model),
        performance={last_scan_ms=state.last_scan_ms,max_scan_ms=state.max_scan_ms,
            last_scan_cpu_ms=state.last_scan_cpu_ms,max_scan_cpu_ms=state.max_scan_cpu_ms},
        error=state.error,journal_error=state.journal_error,
        history_save={mode=history_save_degraded() and 'synchronous' or 'cooperative',
            warning=history_save_notice(),error=state.history_async_error}}
end
function export_audit(path)
    local function utf8_copy(value)
        if type(value)=='string' then return utf8.len(value) and value or dfhack.df2utf(value) end
        if type(value)~='table' then return value end
        local out={};for k,v in pairs(value) do out[k]=utf8_copy(v) end;return out
    end
    local data={status=status(),snapshot=state.preview and state.preview_snapshot or state.snapshot,
        preview=state.preview,history=state.model.history,collector_diagnostics=core.diagnostic_snapshot(state.model)}
    json.encode_file(utf8_copy(data),path)
end
dfhack.onStateChange.dwarf_talk=function(code)
    if SC_PAUSED and (code==SC_PAUSED or code==SC_UNPAUSED) then
        state.speech_turn=nil
        delivery_time(dfhack.getTickCount(),false)
    elseif code==SC_MAP_UNLOADED or code==SC_WORLD_UNLOADED then
        state.autostart_checked=nil
        if _anvilweave then _anvilweave.unload() end
        if state.fortress_context and dfhack.getSavePath then
            local ok,path=pcall(dfhack.getSavePath)
            if ok then adopt_save_slot(path,core.tick(df.global.cur_year,df.global.cur_year_tick),true)end
        end
        if player_view then player_view:dismiss() end
        if settings_view then settings_view:dismiss() end
        if ai_settings_view then ai_settings_view:dismiss() end
        if clear_history_view then clear_history_view:dismiss() end
        stop_timer();clear_session();if view then view:dismiss() end
    elseif code==SC_MAP_LOADED then
        state.autostart_checked=true
        if not clear_session()then stop_timer();return end
        if workshop_install() then state.enabled=config.auto_start end
        if _anvilweave then _anvilweave.connect(ready()) end
        start_timer()
    end
end
if not state.model then clear_session() end
core.apply_profile(state.model,config.pacing,state.delivery_clock and state.delivery_clock.time or dfhack.getTickCount())
core.init_diagnostics(state.model)
-- Optional native coroutine budget preserves the existing history transaction.
-- Older standalone installs without the companion keep their original writer.
do
    local found,helper=pcall(reqscript,'internal/dwarf-talk/async-history')
    if found and helper.async_history then
        local installed,why=pcall(helper.async_history.install,_ENV,{core=core,journal=journal})
        state.history_async_error=not installed and core.error_text(why) or nil
    else state.history_async_error=core.error_text(found and 'History companion module is incomplete.' or helper) end
end
if state.snapshot and ready() and state.snapshot.world==dfhack.getSavePath() then
    attach_history(state.snapshot.world,state.snapshot.tick)
end
-- Older standalone installs can lack the bridge as well as the library.
-- Never schedule a second collector, even on reload or manual reconnect.
if dfhack_flags.module or not _anvilweave then
    if _anvilweave then _anvilweave.unload();_anvilweave=nil end
    local found, bridge=pcall(reqscript,'internal/dwarf-talk/anvilweave')
    if found and type(bridge)=='table' and type(bridge.new)=='function' then
        _anvilweave=bridge.new(_ENV,VERSION,compatibility.aw_rule(support))
        _anvilweave.connect(ready())
    end
end
-- Overlay/script discovery imports installed Workshop modules. An existing
-- world needs no raws changes; late discovery also starts a silent baseline.
-- A command also runs this file. Checking auto-start on every invocation
-- would restart a collector stopped for this session by the player.
if workshop_install() and ready() and not state.autostart_checked then
    state.autostart_checked=true
    if config.auto_start and not state.enabled then enable() end
end
if dfhack_flags.module then return end
local args={...};local cmd=args[1] or 'show'
if dfhack_flags.enable then cmd=dfhack_flags.enable_state and 'enable' or 'disable' end
if cmd=='enable' then enable()
elseif cmd=='disable' then disable()
elseif cmd=='show' then enable(true);show_window()
elseif cmd=='settings' then if not show_settings() then qerror('Load a fortress first.') end
elseif cmd=='hide' then if view then view:dismiss() end
elseif cmd=='preview' then enable(true);preview_records();show_window()
elseif cmd=='live' then enable(true);live_mode();show_window()
elseif cmd=='status' then print(json.encode(status()))
elseif cmd=='anvilweave' then
    if _anvilweave then _anvilweave.connect(ready()) end
    print(json.encode(cooperation_status()))
elseif cmd=='recover' then print(json.encode(retry_history()))
elseif cmd=='diagnose' then
    local report=diagnostic_report()
    if args[2] then json.encode_file(report,args[2]) else print(json.encode(report)) end
elseif cmd=='pace' then set_pacing(args[2] or 'balanced')
elseif cmd=='generation' then set_generation(args[2])
elseif cmd=='mutters' then
    if args[2]~='show' and args[2]~='hide' then qerror('Usage: dwarf-talk mutters show|hide') end
    set_mutters(args[2]=='show')
elseif cmd=='audit' then export_audit(args[2] or dfhack.getConfigPath()..'/dwarf-talk-audit.json')
else qerror('Usage: dwarf-talk [show|settings|hide|enable|disable|preview|live|status|anvilweave|recover|diagnose [path]|pace quiet|balanced|lively|generation procedural|mutters show|hide|audit [path]]') end
