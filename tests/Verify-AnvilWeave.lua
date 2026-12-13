-- Run only in a disposable portable QA install. This test changes preferences
-- and collects a real journal. Start paused, unpause for chatter, pause, check.
local guard, phase = ...
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
local root = dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1,'Use a portable QA save')
local t = reqscript('dwarf-talk')
local s = t.status()
assert(s.supported and s.workshop and s.enabled and t.state.timer and s.residents>0)
assert(s.error_count==0 and not s.journal_error and not s.player_ai_enabled and s.fortress_dialogue=='offline')
local id, probe = 'dwarf_talk', 'aw_talk_probe'
local function check_listeners(aw,m,enabled)
    local expected=aw.SOCIAL_API==1 and (enabled and 'active' or 'idle') or 'standalone'
    assert(t.status().anvilweave.social==expected,expected)
    if aw.SOCIAL_API~=1 then return end
    for _,event in ipairs{'unit.talk.start','unit.talk.stop','unit.social.start','unit.social.change',
            'unit.social.stop','unit.emotion.new','unit.stress.category'} do
        assert(m:isListening(event,'collector')==enabled,event)
    end
end
if phase=='check' then
    local p = assert(t._aw_test_probe)
    local n = s.stats.emitted-p.emitted
    assert(n>0 and s.stats.polls>p.polls,'Unpause and wait for natural dialogue')
    assert(s.anvilweave.state==p.mode)
    if p.mode=='connected' then
        assert(n==p.count,'Missing or duplicate dialogue notification')
        local aw = reqscript('anvilweave')
        check_listeners(aw,aw.mod(id),true)
        if aw.SOCIAL_API==1 then
            assert(s.anvilweave.scans>0 and s.anvilweave.action_skips>0 and s.anvilweave.experience_skips>0)
        end
        local client = aw.mod(probe)
        local ok, summary = client:call(id,'status')
        assert(ok and s.unread==summary.unread and s.history==summary.history)
        assert(client:unlisten(id,'dialogue.delivered','observe'))
    end
    t.set_pacing(p.pacing)
    t._aw_test_probe=nil
    print(('PASS %s: %d real deliveries, %d remote events, %d polls, %d residents'):format(
        p.mode,n,p.count,s.stats.polls-p.polls,s.residents))
    return
end
assert(not t._aw_test_probe and s.anvilweave.state==phase,'Check the phase and reload a fresh QA copy')
local p = {count=0, mode=phase, pacing=s.pacing}
if phase=='connected' then
    local aw = reqscript('anvilweave')
    assert(aw.check(id,'^0.71.0') and s.anvilweave.connected)
    local m, client = aw.mod(id), aw.mod(probe)
    check_listeners(aw,m,true)
    local view = aw.show('features',id)
    local item = view.subviews.manager.item.feature
    assert(item.owner==id)
    local original = m:enabled(item.key)
    view:onInput{SELECT=true}
    assert(m:enabled(item.key)~=original)
    view:onInput{SELECT=true}
    assert(m:enabled(item.key)==original)
    view:onInput{LEAVESCREEN=true}
    for _, key in ipairs{'show_mutters','auto_start','speech_bubbles'} do
        local previous = t.config[key]
        m:setEnabled(key,not previous)
        assert(t.config[key]~=previous)
        assert(require('json').decode_file(root..'/dfhack-config/dwarf-talk.json')[key]~=previous)
        m:setEnabled(key,previous)
    end
    m:setEnabled('enabled',false)
    check_listeners(aw,m,false)
    assert(not t.isEnabled() and not t.state.timer and t.config.auto_start==s.auto_start)
    dfhack.run_script('dwarf-talk','anvilweave')
    assert(not t.isEnabled() and not t.state.timer and t.config.auto_start==s.auto_start)
    m:setEnabled('enabled',true)
    check_listeners(aw,m,true)
    assert(t.isEnabled() and t.state.timer and t.config.auto_start==s.auto_start)
    local timer = t.state.timer
    m:clear()
    assert(not client:call(id,'status') and not t.status().anvilweave.connected)
    assert(t.status().anvilweave.social=='standalone')
    for i=1,2 do dfhack.run_script('dwarf-talk','anvilweave') end
    assert(timer==t.state.timer and t.status().anvilweave.connected)
    check_listeners(aw,aw.mod(id),true)
    local fields = {serial=true,kind=true,year=true,year_tick=true,speaker_id=true,turn_count=true,participant_ids=true}
    client:listen(id,'dialogue.delivered','observe',function(data, sender)
        assert(sender==id and data.serial and data.kind and data.turn_count>0)
        for k in pairs(data) do assert(fields[k],k) end
        for _,uid in ipairs(data.participant_ids) do assert(type(uid)=='number') end
        local records = t.state.model.history
        local newest = records[#records]
        assert(newest.serial==data.serial and newest.kind==data.kind and not newest.preview)
        assert(data.speaker_id==newest.turns[1].speaker_id and data.turn_count==#newest.turns)
        assert(data.year==newest.year and data.year_tick==newest.year_tick)
        assert(p.last~=data.serial)
        p.last,p.count=data.serial,p.count+1
    end)
elseif phase=='missing' then
    assert(not dfhack.findScript('anvilweave') and not s.anvilweave.connected)
    assert(s.anvilweave.social=='standalone')
elseif phase=='incompatible' then
    assert(reqscript('anvilweave').VERSION=='1.0.0' and not s.anvilweave.connected)
else error('Expected connected, missing, incompatible or check') end
t.preview_records()
assert(p.count==0,'Preview leaked into live messages')
t.state.preview=nil
t.state.preview_snapshot=nil
t.set_pacing('lively')
local baseline = t.status()
p.emitted,p.polls=baseline.stats.emitted,baseline.stats.polls
t._aw_test_probe=p
print('PASS '..phase..' startup and preview. Unpause until dialogue, pause and check.')
