-- Pure release policy checks. No game, runtime state, network, or file writes.
local source=debug.getinfo(1,'S').source:sub(2):gsub('\\','/')
local ROOT=source:match('^(.*)/tests/[^/]+$') or (source:match('^tests/') and '.' or '..')
local forbidden=setmetatable({},{__index=function()error('native globals must not be read')end})
local env=setmetatable({df=forbidden,dfhack=forbidden},{__index=_G})
local C=assert(loadfile(ROOT..'/scripts/internal/dwarf-talk/compatibility.lua','t',env))()
local checks,cases,failures=0,0,{}
local function check(value,why) checks=checks+1;assert(value,why) end
local function case(name,fn)
    cases=cases+1
    local ok,err=pcall(fn)
    if not ok then failures[#failures+1]=name..': '..tostring(err) end
end
local function copy(t)
    local result={};for k,v in pairs(t) do result[k]=type(v)=='table' and copy(v) or v end;return result
end
local function valid()
    return {df_version='53.16',dfhack_version='53.16-r3',platform='windows'}
end
local function api()
    return {getDFVersion=function()return '53.16'end,getDFHackVersion=function()return '53.16-r3'end,
        getOSType=function()return 'windows'end}
end
local function report(result,supported,reason)
    check(type(result)=='table' and result.supported==supported,'explicit compatibility result')
    check(result.reason==reason,'stable reason: '..reason)
    check(type(result.message)=='string' and not result.message:find('[^ -~]'),'friendly native ASCII status')
    local tested=result.tested_versions
    check(type(tested)=='table' and not next(tested),'local metadata alone does not certify a release')
    check(type(result.detected_versions)=='table','all reports keep a separate detected-version record')
    if not supported then
        check(result.message:find('disabled',1,true) and result.message:find('matching stable Windows releases',1,true),
            'unsupported builds receive a readable supported-version instruction')
    end
end

case('module and exact tested release are explicit without native dependencies',function()
    check(env.compatibility==C and type(C.evaluate)=='function' and type(C.check)=='function','module exports its isolated public API')
    report(C.evaluate(valid()),true,'supported')
    report(C.check(api()),true,'supported')
    local r=C.evaluate(valid())
    check(r.detected_versions.df_version=='53.16' and r.detected_versions.dfhack_version=='53.16-r3' and
        r.detected_versions.platform=='windows','exact runtime versions stay available for status and diagnostics')
end)
case('cosmetic whitespace and explicit Windows aliases normalize conservatively',function()
    local native=valid();native.df_version='v0.53.16 win64 STEAM'
    report(C.evaluate(native),true,'supported')
    check(C.evaluate(native).detected_versions.df_version=='53.16','native Steam display version normalizes to the verified version')
    local changed=valid();changed.df_version='v0.53.17 win64 STEAM'
    report(C.evaluate(changed),false,'unsupported_dfhack_version')
    changed.dfhack_version='53.17-r1'
    local newer=C.evaluate(changed)
    check(newer.supported and newer.detected_versions.df_version=='53.17' and
        newer.detected_versions.dfhack_version=='53.17-r1','verified 53.17 Steam pair is admitted')
    changed.dfhack_version='53.17-r1-dev'
    report(C.evaluate(changed),false,'unsupported_dfhack_version')
    local suffix=valid();suffix.df_version='v0.53.16 win64 STEAM-dev'
    report(C.evaluate(suffix),false,'invalid_df_version')
    for _,os in ipairs{'windows','WINDOWS','Windows','win32','WIN32','win64','Windows_NT','windows-nt',' windows '} do
        local v=valid();v.platform=os;v.df_version=' 53.16\t';v.dfhack_version='\n53.16-r3 '
        local r=C.evaluate(v)
        report(r,true,'supported')
        check(r.detected_versions.platform=='windows','only explicit OS aliases normalize to the tested platform')
    end
end)
case('other platforms are unsupported even with matching game versions',function()
    for _,os in ipairs{'linux','darwin','osx','macOS','steamdeck','wine','windows-preview','windows11-test','windows/linux'} do
        local v=valid();v.platform=os
        report(C.evaluate(v),false,'unsupported_platform')
    end
    local missing=valid();missing.platform=nil
    report(C.evaluate(missing),false,'missing_platform')
    for _,os in ipairs{'','   ',false,0,{},function()end,'windows\000','windows\nlinux',string.rep('x',129)} do
        local v=valid();v.platform=os
        report(C.evaluate(v),false,'invalid_platform')
    end
end)
case('stable version pairs are checked without a release allowlist',function()
    for _,version in ipairs{'50.15','53.15','53.18','54.01'} do
        local v=valid();v.df_version=version
        report(C.evaluate(v),false,'unsupported_dfhack_version')
        v.dfhack_version=version..'-r3'
        report(C.evaluate(v),true,'supported')
    end
    for _,version in ipairs{'53.160','053.16','53.16.1',
        '53.16-dev','53.16-rc1','v53.16','DF53.16','53.16+local'} do
        local v=valid();v.df_version=version
        report(C.evaluate(v),false,'unsupported_df_version')
    end
    local missing=valid();missing.df_version=nil
    report(C.evaluate(missing),false,'missing_df_version')
    for _,version in ipairs{'',' ',53.16,false,{},function()end,'53.16\000','DF 53.16','53.16\ninvalid',string.rep('5',129)} do
        local v=valid();v.df_version=version
        report(C.evaluate(v),false,'invalid_df_version')
    end
end)
case('only matching stable revisions pass syntax validation',function()
    for _,version in ipairs{'53.16-r1','53.16-r2','53.16-r4','53.16-r30'} do
        local v=valid();v.dfhack_version=version
        report(C.evaluate(v),true,'supported')
    end
    for _,version in ipairs{'53.16-r0','53.16-r01','53.17-r1','53.17-r3','53.16',
        '53.16-R3','53.16-r3-dev','53.16-r3-rc1','53.16-r3-1-gabc123','53.16-r3-dirty',
        '53.16-r3+local','53.16-r3_debug','v53.16-r3'} do
        local v=valid();v.dfhack_version=version
        report(C.evaluate(v),false,'unsupported_dfhack_version')
    end
    local missing=valid();missing.dfhack_version=nil
    report(C.evaluate(missing),false,'missing_dfhack_version')
    for _,version in ipairs{'',' ',false,0,{},function()end,'53.16-r3 (prerelease)',
        '53.16-r3\000','53.16-r3\nother',string.rep('3',129)} do
        local v=valid();v.dfhack_version=version
        report(C.evaluate(v),false,'invalid_dfhack_version')
    end
end)
case('missing API functions and runtime errors never bypass compatibility',function()
    for _,entry in ipairs{{'getOSType','missing_platform'},{'getDFVersion','missing_df_version'},
        {'getDFHackVersion','missing_dfhack_version'}} do
        local name,reason=entry[1],entry[2]
        local missing=api();missing[name]=nil
        report(C.check(missing),false,reason)
        local bad=api();bad[name]=17
        report(C.check(bad),false,reason)
        local throwing=api();throwing[name]=function()error('underlying native API failure')end
        local result=C.check(throwing)
        report(result,false,reason)
        check(not result.message:find('underlying',1,true),'friendly failure does not expose internal exceptions')
        local wrong_return=api();wrong_return[name]=function()return {}end
        report(C.check(wrong_return),false,reason:gsub('missing','invalid'))
    end
    report(C.check(nil),false,'missing_platform')
    report(C.check({}),false,'missing_platform')
    report(C.check(setmetatable({},{__index=function()error('API table unavailable')end})),false,'missing_platform')
    local reads={}
    local base=api()
    local guarded=setmetatable({},{__index=function(_,key)
        reads[#reads+1]=key
        check(key=='getDFVersion' or key=='getDFHackVersion' or key=='getOSType','runtime check reads only version/platform APIs')
        return base[key]
    end})
    report(C.check(guarded),true,'supported')
    check(#reads==3,'the three informational API functions are each read once')
end)
case('reports are detached and malformed input cannot supply metatable defaults',function()
    local info=valid();local before=copy(info)
    local first=C.evaluate(info)
    check(info.df_version==before.df_version and info.dfhack_version==before.dfhack_version and
        info.platform==before.platform,'evaluation does not mutate caller information')
    first.tested_versions.df_version='future';first.detected_versions.platform='linux'
    local next_report=C.evaluate(info)
    report(next_report,true,'supported')
    check(next_report.detected_versions.platform=='windows','report mutation cannot change the next policy evaluation')
    report(C.evaluate(setmetatable({},{__index=valid()})),false,'missing_platform')
    for _,bad in ipairs{false,17,'53.16',function()end} do report(C.evaluate(bad),false,'invalid_input') end
    report(C.evaluate(nil),false,'invalid_input')
end)
if #failures>0 then error(table.concat(failures,'\n')) end
print(('compatibility tests passed: %d cases, %d checks (pure; no game or writes)'):format(cases,checks))
return {passed=true,cases=cases,checks=checks}
