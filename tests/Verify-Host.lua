-- Read-only checks on a fresh disposable copy, after normal mod discovery.
local guard,phase,mode=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
if phase=='title' then
    assert(not dfhack.isMapLoaded())
else
    assert(phase=='fortress' and dfhack.isSiteLoaded() and df.global.pause_state)
    assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
end
assert(mode=='anvilweave' or mode=='standalone')
local talk=reqscript('dwarf-talk')
local s=talk.status()
assert(s.version=='0.79.2-alpha.1' and s.supported,s.compatibility.message)
assert(s.workshop and s.compatibility.mode==mode and s.compatibility.detected_versions.platform=='windows')
local widgets=reqscript('dwarf-talk-launcher').OVERLAY_WIDGETS
assert(widgets.button and widgets.unit_history and widgets.speech_bubble)
assert(not widgets.speech_bubble.speech_atlas,'Dynamic map speech must stay disabled')
if mode=='anvilweave' then
    local aw=reqscript('anvilweave')
    assert(s.compatibility.profile=='fortress-lua' and aw.check('dwarf_talk'))
    local row=assert(aw.compatibility('dwarf_talk').mods[1])
    assert(row.checks[1].profile=='fortress-lua' and #row.checks==1)
    assert(s.anvilweave.connected==(phase=='fortress'))
else
    assert(not dfhack.findScript('anvilweave') and not s.anvilweave.connected)
end
if phase=='fortress' then
    assert(s.enabled and talk.state.timer and s.residents>0 and s.error_count==0,s.error)
    assert(not s.player_ai_enabled and s.fortress_dialogue=='offline' and not s.journal_error)
else assert(not talk.state.timer) end
print(('PASS DwarfTalk %s, %s, %s, %s, %d residents, %d polls'):format(
    s.version,dfhack.getDFHackVersion(),mode,phase,s.residents,s.stats.polls))
