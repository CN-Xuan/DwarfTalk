--@ module = true
-- Resolve read-only package assets from DFHack's selected script copy.
local P=package_paths or {}
package_paths=P

local SCRIPT='internal/dwarf-talk/package'
local ATLAS='dwarf-talk-launcher-v2.png'
local function absolute(path)
    if type(path)~='string' or path=='' or path:find('[%z\r\n]') then return nil end
    path=path:gsub('\\','/'):gsub('/+$','')
    if not path:match('^%a:/') and path:sub(1,1)~='/' then return nil end
    return path
end
local function same_path(a,b)
    if a:match('^%a:/') or a:sub(1,2)=='//' then return a:lower()==b:lower() end
    return a==b
end

-- Pure: no current-directory, installation-directory or Steam-library guesses.
function P.asset_candidates(helper_path,hack_path)
    local helper=absolute(helper_path)
    local root=helper and helper:match('^(.*)/internal/dwarf%-talk/package%.lua$')
    if not root then return nil,'Cannot locate the DwarfTalk package module.' end
    local candidates={root..'/internal/dwarf-talk/assets/'..ATLAS}
    local hack=absolute(hack_path)
    -- Compatibility for the existing standalone installer. A Workshop package
    -- must never borrow another installation's graphics when its own is absent.
    if hack and same_path(helper,hack..'/scripts/'..SCRIPT..'.lua') then
        candidates[#candidates+1]=hack..'/data/art/'..ATLAS
    end
    return candidates
end

function P.resolve_asset(helper_path,hack_path,is_file)
    local candidates,reason=P.asset_candidates(helper_path,hack_path)
    if not candidates then return nil,reason end
    if type(is_file)~='function' then return nil,'Cannot check the DwarfTalk package assets.' end
    for _,path in ipairs(candidates) do
        if is_file(path) then return path end
    end
    return nil,'Missing DwarfTalk launcher atlas: '..candidates[1]
end

function P.launcher_asset(api)
    api=api or dfhack
    if not api or type(api.findScript)~='function' or not api.filesystem or
        type(api.filesystem.isfile)~='function' then
        return nil,'DFHack cannot locate the DwarfTalk package assets.'
    end
    -- Documented findScript() returns the absolute path of the selected script.
    -- It follows mod versions and custom script-path precedence just like reqscript.
    local helper=api.findScript(SCRIPT)
    local hack=type(api.getHackPath)=='function' and api.getHackPath() or nil
    return P.resolve_asset(helper,hack,api.filesystem.isfile)
end

-- Windows Lua loadlib can reject a UTF-8 absolute path even when DFHack's
-- file APIs accept it. Standard mod/script suffixes are ASCII: resolve the
-- same package relative to a verified game working directory in that case.
function P.load_native(path,symbol,api,loader)
    loader=loader or package.loadlib
    local loaded,reason=loader(path,symbol)
    if type(loaded)=='function' then return loaded end
    api=api or dfhack
    if not api or not api.filesystem or type(api.filesystem.getcwd)~='function' or type(api.getDFPath)~='function'then return nil,reason end
    local native,base,cwd=absolute(path),absolute(api.getDFPath()),absolute(api.filesystem.getcwd())
    if not native or not base or not cwd or not same_path(base,cwd) or
        native:sub(1,#base+1):lower()~=(base..'/'):lower()then return nil,reason end
    local suffix=native:sub(#base+2)
    if suffix:find('[^ -~]') or suffix:find('..',1,true)then return nil,reason end
    return loader('./'..suffix,symbol)
end

return P
