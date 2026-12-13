-- In a disposable portable copy, run 'test-copy start' paused, unpause for
-- 60 collector polls, then pause and run 'test-copy check'. Never save.
local guard,phase=...
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1,'Use a portable QA save')
local t,aw=reqscript('dwarf-talk'),reqscript('anvilweave')
local s=t.status()
assert(aw.SOCIAL_API==1 and s.workshop and not s.player_ai_enabled and s.fortress_dialogue=='offline')
local function compare(a,b,path)
    assert(type(a)==type(b),path)
    if type(a)~='table' then assert(a==b,path);return end
    for k,v in pairs(a) do compare(v,b[k],path..'.'..k) end
    for k in pairs(b) do assert(a[k]~=nil,path..'.'..k) end
end
if phase=='start' then
    assert(s.enabled and t.state.timer and s.error_count==0 and s.anvilweave.social=='active')
    assert(not t._aw_social_probe and not t._aw_test_probe)
    local p={original=t.read_snapshot,n=0,full=0,actions=0,experiences=0}
    t._aw_social_probe=p
    -- Read twice at the very same simulation tick. Only the first snapshot
    -- reaches core.step, the journal, and the real delivery queue.
    t.read_snapshot=function(plan)
        local first=p.original(plan)
        if not plan then return first end
        p.n=p.n+1
        if plan.full then p.full=p.full+1 end
        p.actions,p.experiences=p.actions+plan.action_skips,p.experiences+plan.experience_skips
        local ok,why=pcall(function() compare(first,p.original(),'snapshot') end)
        if not ok then p.error=why end
        if p.n>=60 or p.error then t.read_snapshot=p.original end
        return first
    end
    print('PASS comparison started')
    return
end
assert(phase=='check')
local p=assert(t._aw_social_probe)
t.read_snapshot=p.original
t._aw_social_probe=nil
print(('Compared %d snapshots, %d full, %d action lists and %d second passes skipped'):format(
    p.n,p.full,p.actions,p.experiences))
assert(not p.error,p.error)
assert(p.n==60 and p.full>0 and p.actions>0 and p.experiences>0 and s.error_count==0)
local m=aw.mod('dwarf_talk')
local timer=t.state.timer
assert(m:off('unit.emotion.new','collector'))
assert(not t._anvilweave.prepare(dfhack.getSavePath(),df.global.cur_year*403200+df.global.cur_year_tick))
assert(t.status().anvilweave.social=='unavailable' and not m:isListening('unit.talk.start','collector'))
assert(aw.mod('aw_talk_probe'):call('dwarf_talk','status'))
dfhack.run_script('dwarf-talk','anvilweave')
assert(t.status().anvilweave.social=='active' and timer and timer==t.state.timer)
print('PASS live snapshot parity, listener loss and reconnect')
