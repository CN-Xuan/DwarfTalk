-- Run standalone or set ANVILWEAVE_SCRIPTS to AW 1.28+ scripts_modinstalled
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
            table.insert(rows['fortress-lua'][1].releases,'53.17-r999')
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
local function check_host(df,h,ok,atlas)
    dfver,hack=df,h
    local status=C.check(api)
    assert(status.supported==ok and C.use_speech_atlas(status)==atlas,h)
    return C.aw_rule(status)
end
local old=check_host('53.16','53.16-r3',true,true)
assert(old.df=='53.16' and old.dfhack=='53.16-r3')
check_host('53.16',r2,false,false)
check_host('53.17','53.16-r3',false,false)
check_host('53.17',r1,true,false)
local latest=check_host('v0.53.17 win64 STEAM',r2,true,false)
assert(latest.df=='53.17' and latest.dfhack=='>=53.17-r1 <=53.17-r2')
for _,other in ipairs{'53.17-r0','53.17-r02','53.17-r2-dev','53.17-r3','53.17-r2rc1'} do
    check_host('53.17',other,false,false)
end
osname='linux'
check_host('53.17',r2,false,false)
osname='windows'
local aw=aw_root and env.reqscript('anvilweave') or {API=1,COMPAT_API=1,COOP_API=1,VERSION='1.29.0'}
if not aw_root then
    modules.anvilweave=aw
    function aw.probe(rule)
        assert(rule.df==latest.df and rule.dfhack==latest.dfhack)
        return {ok=hack==r1 or hack==r2}
    end
    function aw.register(id,spec)
        assert(id=='dwarf_talk' and spec.optional.anvilweave=='^1.1.0')
        assert(spec.compatibility.dfhack==latest.dfhack)
        aw.registration=spec
    end
    function aw.unregister() aw.registration=nil end
end
-- Incompatible registration takes place before the main module returns.
hack='53.17-r3'
local talk=load_script('dwarf-talk')
assert(not talk.is_supported() and not talk.isEnabled() and not api.onStateChange.dwarf_talk)
assert(not next(load_script('dwarf-talk-launcher').OVERLAY_WIDGETS))
if aw_root then
    local report=aw.compatibility('dwarf_talk',r2)
    assert(report.blocked==1 and #report.changes==1 and not report.changes[1].after)
    assert(aw.diagnostics('dwarf_talk').issues[1].code=='host_version')
else assert(aw.registration) end
-- Simulate a supported subsequent scan. The declaration must replace the old
-- one at the same script origin, even though the first scan had no client.
hack=r2
local bridge=adapter.new({},'0.79.0-alpha.1',latest)
bridge.connect(false)
assert(bridge.status().state=='waiting_for_fortress')
if aw_root then
    local report=aw.compatibility('dwarf_talk',r1)
    assert(report.ready==1 and #report.changes==0 and aw.check('dwarf_talk'))
    assert(aw.probe(latest).ok and not aw.probe(old).ok)
end
bridge.retire()
if aw_root then assert(#aw.compatibility('dwarf_talk').mods==0)
else assert(not aw.registration) end
if aw_root and aw.HOST_API==1 then
    local status,ready=C.resolve(api)
    assert(status.supported and status.profile=='fortress-lua' and not ready())
    assert(not C.use_speech_atlas(status) and C.aw_rule(status).dfhack==nil)
    hack='53.17-r999'
    assert(not C.resolve(api).supported)
    -- Reload just AW in this sandbox with a simulated, later release list.
    simulate_upgrade=true
    modules={}
    local upgraded=env.reqscript('anvilweave')
    local future=C.resolve(api)
    assert(future.supported and not C.use_speech_atlas(future) and not C.check(api).supported)
    local next_bridge=adapter.new({},'0.79.0-alpha.1',C.aw_rule(future))
    next_bridge.connect(false)
    assert(upgraded.check('dwarf_talk') and next_bridge.status().state=='waiting_for_fortress')
    next_bridge.retire()
    osname='linux'
    assert(not C.resolve(api).supported)
    osname='windows'
    dfver='53.17 debug'
    assert(not C.resolve(api).supported)
    dfver='53.17'
    upgraded.probe=function() error('test failed probe') end
    assert(not C.resolve(api).supported)
    hack=r2
end
-- No installed library and a pre-compatibility library both stay optional.
modules.anvilweave={API=1,COOP_API=1,VERSION='1.12.0',register=function(_,spec)
    assert(not spec.compatibility)
end}
local legacy=adapter.new({},'0.79.0-alpha.1',latest)
legacy.connect(false)
assert(legacy.status().state=='waiting_for_fortress')
api.findScript=function() end
legacy.connect(false)
assert(legacy.status().state=='missing')
print('PASS DwarfTalk exact host pairs, text speech, blocked discovery, optional AW and re-registration',aw.VERSION)
