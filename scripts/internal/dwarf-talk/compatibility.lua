--@ module = true
-- Pure release compatibility policy. No DF objects, timers, files, or GUI.
local C={}
compatibility=C

local DF_VERSION,DFHACK_VERSION,PLATFORM='53.16','53.16-r3','windows'
local supported_pairs={['53.16']='53.16-r3',['53.17']='53.17-r1'}
local REQUIREMENT='Use DF 53.17 with DFHack 53.17-r1 or DF 53.16 with DFHack 53.16-r3 on Windows.'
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
    result.reason=reason
    result.message='DwarfTalk Beta is disabled: '..detail..' '..REQUIREMENT
    return result
end

-- Only explicitly tested version pairs are admitted. Development,
-- prerelease, revision, or future-version suffixes are not assumed compatible.
-- Cosmetic surrounding whitespace and explicit Windows OS aliases are safe.
function C.evaluate(info)
    local result={supported=false,tested_versions={df_version=DF_VERSION,
        dfhack_version=DFHACK_VERSION,platform=PLATFORM},detected_versions={}}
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
    elseif not supported_pairs[detected.df_version] then
        return failure(result,'unsupported_df_version','this Dwarf Fortress version is not supported.')
    elseif raw_dfhack==nil then
        return failure(result,'missing_dfhack_version','the DFHack version could not be read.')
    elseif not detected.dfhack_version then
        return failure(result,'invalid_dfhack_version','the DFHack version could not be read.')
    elseif detected.dfhack_version~=supported_pairs[detected.df_version] then
        return failure(result,'unsupported_dfhack_version','this DFHack version is not supported.')
    end
    result.tested_versions.df_version=detected.df_version
    result.tested_versions.dfhack_version=detected.dfhack_version
    result.supported=true;result.reason='supported'
    result.message='DwarfTalk Beta: supported Windows versions detected.'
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
return C
