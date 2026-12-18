--@ module = true
-- Pure release compatibility policy. No DF objects, timers, files, or GUI.
local C={}
compatibility=C

local PLATFORM='windows'
local REQUIREMENT='Use matching stable Windows releases of Dwarf Fortress and DFHack.'
-- A profile-aware library owns the release list. A legacy one has no such
-- contract, so it gets no version constraints manufactured by DwarfTalk.
function C.aw_rule(support)
    if support.profile then return {profile=support.profile} end
end

local windows={windows=true,win32=true,win64=true,windows_nt=true,['windows-nt']=true}
local function trimmed(value)
    if type(value)~='string' or #value>128 then return nil end
    value=value:match('^%s*(.-)%s*$')
    if value=='' or value:find('[^ -~]') then return nil end
    return value
end
local function version(value)
    value=trimmed(value)
    return value and value:match('^[%w._+%-]+$') and value or nil
end
local function df_version(value)
    value=trimmed(value)
    if not value then return nil end
    -- getDFVersion() is a display string in the verified Steam runtime.
    -- Match the complete native format; do not strip arbitrary build suffixes.
    local native=value:match('^v0%.(%d+%.%d+) win64 STEAM$')
    return native or version(value)
end
local function platform(value)
    value=trimmed(value)
    if not value then return nil end
    value=value:lower()
    return windows[value] and PLATFORM or value
end
local function failure(result,reason,detail)
    result.supported=false
    result.reason=reason
    result.message='DwarfTalk Beta is disabled: '..detail..' '..REQUIREMENT
    return result
end

-- Only validate the identity and stable pair here. Capability checks and
-- the optional AW veto are shared by both entry points in resolve().
function C.evaluate(info)
    local result={supported=false,tested_versions={},detected_versions={}}
    if type(info)~='table' then
        return failure(result,'invalid_input','version information is unavailable.')
    end
    local raw_platform,raw_df,raw_dfhack=rawget(info,'platform'),rawget(info,'df_version'),rawget(info,'dfhack_version')
    local detected=result.detected_versions
    detected.platform=platform(raw_platform)
    detected.df_version=df_version(raw_df)
    detected.dfhack_version=version(raw_dfhack)
    if raw_platform==nil then
        return failure(result,'missing_platform','the operating system could not be identified.')
    elseif not detected.platform then
        return failure(result,'invalid_platform','the operating system could not be identified.')
    elseif detected.platform~=PLATFORM then
        return failure(result,'unsupported_platform','this operating system is not supported by this release.')
    elseif raw_df==nil then
        return failure(result,'missing_df_version','the Dwarf Fortress version could not be read.')
    elseif not detected.df_version then
        return failure(result,'invalid_df_version','the Dwarf Fortress version could not be read.')
    elseif not detected.df_version:match('^[1-9]%d*%.%d%d$') then
        return failure(result,'unsupported_df_version','this Dwarf Fortress version is not supported.')
    elseif raw_dfhack==nil then
        return failure(result,'missing_dfhack_version','the DFHack version could not be read.')
    elseif not detected.dfhack_version then
        return failure(result,'invalid_dfhack_version','the DFHack version could not be read.')
    elseif detected.dfhack_version:match('^(%d+%.%d+)%-r[1-9]%d*$')~=detected.df_version then
        return failure(result,'unsupported_dfhack_version','this DFHack version is not supported.')
    end
    result.supported=true;result.reason='supported'
    result.message='DwarfTalk Beta: matching stable Windows versions detected.'
    return result
end

-- Runtime adapter for the real DFHack API or an isolated test double. Missing
-- APIs and exceptions become an unsupported result, never an implicit bypass.
function C.check(api)
    local function read(name)
        if type(api)~='table' and type(api)~='userdata' then return nil end
        local ok,fn=pcall(function()return api[name]end)
        if not ok or type(fn)~='function' then return nil end
        local called,value=pcall(fn)
        return called and value or nil
    end
    return C.evaluate{df_version=read('getDFVersion'),dfhack_version=read('getDFHackVersion'),
        platform=read('getOSType')}
end
-- Inspect function references only, including at the title screen. Do not
-- call the collector, load a GUI or borrow native objects during discovery.
local required={'getDFPath','getSavePath','getTickCount','timeout','timeout_active',
    'isMapLoaded','world.isFortressMode','translation.translateName','gui.getSelectedUnit',
    'units.getCitizens','units.isCitizen','units.isResident','units.isActive','units.isDead',
    'units.isHidden','units.getVisibleName','units.getReadableName','units.getStressCategory'}
local function missing(api)
    if type(api)~='table' then return 'onStateChange' end
    local events=rawget(api,'onStateChange')
    -- DFHack exposes its event dispatcher as userdata. Probe reading a key
    -- without installing or replacing a callback during script discovery.
    if type(events)~='table' and type(events)~='userdata' then return 'onStateChange' end
    if not pcall(function() return events.dwarf_talk end) then return 'onStateChange' end
    for _,path in ipairs(required) do
        local value=api
        for key in path:gmatch('[^.]+') do
            value=type(value)=='table' and rawget(value,key)
        end
        if type(value)~='function' then return path end
    end
end

local function unavailable() return false end
local function resolve_library(api)
    if type(api)~='table' or not rawget(api,'findScript') then return nil end
    local found,path=pcall(api.findScript,'anvilweave')
    if not found then return false end
    if not path then return nil end
    local loaded,aw=pcall(reqscript,'anvilweave')
    if not loaded or type(aw)~='table' then return false end
    if aw.API==1 and aw.HOST_API==nil then return nil end
    return aw
end

function C.resolve(api)
    local aw=resolve_library(api)
    local support,ready
    if aw==nil then
        support=C.check(api)
        if not support.supported then return support,unavailable end
        support.mode='standalone'
        support.message='DwarfTalk Beta: local DFHack capabilities available.'
        ready=function() return api.isMapLoaded() and api.world.isFortressMode() end
    else
        -- AW alone identifies and validates the host. Do not parse or even
        -- request version strings on this path. They are diagnostic data.
        support={mode='anvilweave',profile='fortress-lua',tested_versions={},detected_versions={}}
        local function blocked()
            return failure(support,'aw_host_blocked',
                'AnvilWeave could not confirm fortress-lua. Check the AnvilWeave host report.'),unavailable
        end
        if not aw or aw.API~=1 or aw.HOST_API~=1 or aw.COMPAT_API~=1 or
                type(aw.isFortressLoaded)~='function' then return blocked() end
        local ok,check=pcall(aw.probe,C.aw_rule(support))
        local host=ok and type(check)=='table' and check.host
        if type(host)~='table' then return blocked() end
        support.detected_versions={platform=host.platform,df_version=host.df,dfhack_version=host.dfhack}
        if check.ok~=true then return blocked() end
        support.tested_versions={platform=host.platform,df_version=host.df,dfhack_version=host.dfhack}
        support.supported=true
        support.reason='supported'
        support.message='DwarfTalk Beta: AnvilWeave confirmed the fortress-lua profile.'
        ready=aw.isFortressLoaded
    end
    local absent=missing(api)
    if absent then
        return failure(support,'missing_capability','missing dfhack.'..absent..'.'),unavailable
    end
    return support,ready
end
return C
