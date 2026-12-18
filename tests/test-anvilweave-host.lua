-- Run standalone or set ANVILWEAVE_SCRIPTS to current AW scripts_modinstalled
-- to exercise the actual host comparison, registration and upgrade reports.
local source=debug.getinfo(1,'S').source:sub(2):gsub('\\','/')
local root=(source:match('^(.*)/tests/[^/]+$') or (source:match('^tests/') and '.' or '..'))..'/scripts/'
local aw_root=os.getenv('ANVILWEAVE_SCRIPTS')
local modules,dfver,hack,osname={},'53.17','53.17-r2','windows'
local function outside() return false end
local function unexpected() error('DwarfTalk must not initialize the GUI or game on an unsupported host') end
local api={getOSType=function() return osname end,getDFVersion=function() return dfver end,
    getDFHackVersion=function() return hack end,findScript=function(name) return name end,
    isMapLoaded=outside,isSiteLoaded=outside,world={isFortressMode=outside},
    onStateChange={},timeout=unexpected,printerr=unexpected}
assert(loadfile(root..'../tests/HostFixture.lua'))(api)
local env={dfhack=api,df=setmetatable({},{__index=unexpected}),dfhack_flags={module=true},
    require=unexpected,SC_MAP_LOADED=1,SC_MAP_UNLOADED=2,SC_WORLD_UNLOADED=3,SC_PAUSED=4,SC_UNPAUSED=5}
setmetatable(env,{__index=_G})
local simulate_upgrade=false
local function load_script(key)
    local base=root
    if key=='anvilweave' or key:match('^internal/anvilweave/') then base=assert(aw_root)..'/' end
    local script=setmetatable({},{__index=env})
    assert(loadfile(base..key..'.lua','t',script))()
    if simulate_upgrade and key=='internal/anvilweave/host-policies' then
        local list=script.list
        script.list=function()
            local rows=list()
            table.insert(rows['fortress-lua'],{platform='windows',df='54.09',releases={'54.09-r9'}})
            return rows
        end
    end
    return script
end
function env.reqscript(key)
    modules[key]=modules[key] or load_script(key)
    return modules[key]
end
local C=env.reqscript('internal/dwarf-talk/compatibility').compatibility
local adapter=env.reqscript('internal/dwarf-talk/anvilweave')
local r1,r2='53.17-r1','53.17-r2'
local function host(df,h)
    dfver,hack=df,h
    local status,ready=C.resolve(api)
    assert(not ready())
    return status
end
local aw=aw_root and env.reqscript('anvilweave') or {
    API=1,COMPAT_API=1,HOST_API=1,COOP_API=1,VERSION='1.30.0',isFortressLoaded=outside}
if not aw_root then
    modules.anvilweave=aw
    function aw.probe(rule)
        assert(rule.profile=='fortress-lua' and not rule.df and not rule.dfhack)
        local df=dfver:match('^v0%.(%d+%.%d+) win64 STEAM$') or dfver
        return {ok=osname=='windows' and (df=='53.17' and (hack==r1 or hack==r2)
                or df=='53.18' and hack=='53.18-r1' or simulate_upgrade and df=='54.09' and hack=='54.09-r9'),
            host={platform=osname,df=df,dfhack=hack}}
    end
    function aw.register(id,spec)
        assert(id=='dwarf_talk' and spec.optional.anvilweave=='^1.1.0')
        assert(spec.compatibility.profile=='fortress-lua' and not spec.compatibility.df)
        aw.registration=spec
    end
    function aw.unregister() aw.registration=nil end
end

for _,pair in ipairs{{'53.17',r1},{'v0.53.17 win64 STEAM',r2},{'v0.53.18 win64 STEAM','53.18-r1'}} do
    local status=host(table.unpack(pair))
    assert(status.supported and status.mode=='anvilweave' and status.tested_versions.dfhack_version==hack)
    local rule=C.aw_rule(status)
    assert(rule.profile=='fortress-lua' and not rule.dfhack and not rule.df)
end
assert(not host('53.18',r2).supported)
assert(not host('53.18','53.18-r1-dev').supported)
osname='linux'
assert(not host('53.18','53.18-r1').supported)
osname='windows'

-- The command and overlay must both refuse discovery on an AW veto.
assert(host('53.17','53.17-r999').reason=='aw_host_blocked')
local talk=load_script('dwarf-talk')
assert(not talk.is_supported() and not talk.isEnabled() and not api.onStateChange.dwarf_talk)
assert(not next(load_script('dwarf-talk-launcher').OVERLAY_WIDGETS))
if aw_root then
    local report=aw.compatibility('dwarf_talk',r2)
    assert(report.blocked==1 and #report.changes==1 and not report.changes[1].after)
    assert(report.changes[1].kind=='profile')
else assert(aw.registration) end
local latest=host('53.17',r2)
local bridge=adapter.new({},'0.79.2-alpha.1',C.aw_rule(latest))
bridge.connect(false)
assert(bridge.status().state=='waiting_for_fortress')
if aw_root then
    local report=aw.compatibility('dwarf_talk',r1)
    assert(report.ready==1 and #report.changes==0 and aw.check('dwarf_talk'))
end
bridge.retire()
if aw_root then assert(#aw.compatibility('dwarf_talk').mods==0)
else assert(not aw.registration) end

-- A new game and DFHack release only require updating AW's profile.
assert(host('54.09','54.09-r9').reason=='aw_host_blocked')
simulate_upgrade=true
if aw_root then modules={} end
local upgraded=env.reqscript('anvilweave')
local future=host('54.09','54.09-r9')
assert(future.supported and future.profile=='fortress-lua')
local next_bridge=adapter.new({},'0.79.2-alpha.1',C.aw_rule(future))
next_bridge.connect(false)
assert(next_bridge.status().state=='waiting_for_fortress')
if aw_root then assert(upgraded.check('dwarf_talk')) end
next_bridge.retire()
assert(not host('54.09','54.09-r10').supported)
-- When AW approves the game, no client-side version getters or format
-- assumptions may interfere, even with native event userdata.
local getdf,gethack,getos=api.getDFVersion,api.getDFHackVersion,api.getOSType
api.getDFVersion,api.getDFHackVersion,api.getOSType=unexpected,unexpected,unexpected
upgraded.probe=function() return {ok=true,host={platform='windows',df='54.100',dfhack='next'}} end
local dispatcher=api.onStateChange
api.onStateChange=io.stdin
local approved=host('54.100','next')
assert(approved.supported and approved.detected_versions.df_version=='54.100')
api.onStateChange=17
assert(host('54.100','next').reason=='missing_capability')
api.onStateChange=dispatcher
api.getDFVersion,api.getDFHackVersion,api.getOSType=getdf,gethack,getos
upgraded.probe=function() return {ok=true} end
assert(not host('54.09','54.09-r9').supported)
upgraded.probe=function() error('test failed probe') end
assert(not host('53.17',r1).supported)
upgraded.HOST_API=2
assert(not host('53.17',r1).supported)

-- No installed library and a pre-profile library both stay optional.
modules.anvilweave={API=1,COOP_API=1,COMPAT_API=1,VERSION='1.29.0',register=function(_,spec)
    assert(not spec.compatibility)
end}
local status=host('53.16','53.16-r3')
assert(status.supported and status.mode=='standalone' and not C.aw_rule(status))
local legacy=adapter.new({},'0.79.2-alpha.1',C.aw_rule(status))
legacy.connect(false)
assert(legacy.status().state=='waiting_for_fortress')
api.findScript=function() end
legacy.connect(false)
assert(legacy.status().state=='missing')
for _,pair in ipairs{{'53.16','53.16-r3'},{'53.17',r2},{'53.18','53.18-r1'},{'54.09','54.09-r9'}} do
    local local_status=host(table.unpack(pair))
    assert(local_status.supported and local_status.mode=='standalone' and not local_status.profile)
    assert(not next(local_status.tested_versions))
end
assert(not host('53.18','53.17-r2').supported)
for _,entry in ipairs{{api,'timeout'},{api,'onStateChange'},{api.units,'getCitizens'},
        {api.world,'isFortressMode'},{api.translation,'translateName'}} do
    local group,key=table.unpack(entry)
    local old=group[key]
    group[key]=nil
    local absent=host('53.18','53.18-r1')
    assert(not absent.supported and absent.reason=='missing_capability' and absent.message:find(key,1,true))
    assert(not load_script('dwarf-talk').is_supported())
    assert(not next(load_script('dwarf-talk-launcher').OVERLAY_WIDGETS))
    group[key]=old
end
print('PASS DwarfTalk profile handoff, standalone capabilities, blocked discovery and re-registration',aw.VERSION)
