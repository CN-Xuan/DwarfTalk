--@ module = true
-- The bubble and player window use complete matches from installed DFCN
-- extensions. The journal continues to use the native WrappedLabel hook.
local json=require('json')
local pools,force_job_names
local function rule_directories()
    local game=dfhack.getDFPath():gsub('[/\\]+$','')
    local base=dfhack.filesystem.getBaseDir():gsub('[/\\]+$','')
    local roots={game..'/../../workshop/content/975370',game..'/mods',game..'/data/installed_mods'}
    if base:gsub('\\','/'):lower()~=game:gsub('\\','/'):lower() then
        roots[#roots+1]=base..'/mods'
        roots[#roots+1]=base..'/data/installed_mods'
    end
    local selected,versions={},{}
    for _,dir in ipairs(roots) do
        for _,candidate in ipairs(dfhack.filesystem.listdir_recursive(dir,0) or {}) do
            if candidate.isdir then
                local input=io.open(candidate.path..'/dfcn-extension.toml','rb')
                if input then
                    local header=input:read(4096) or ''
                    input:close()
                    local id=header:match('id%s*=%s*"([^"]+)"')
                    local v=tonumber(header:match('version%s*=%s*(%d+)'))
                    if (id=='dwarf-talk-dialogue-zh-hans' or id=='dwarf-talk-zh-hans') and v and
                        (not versions[id] or v>=versions[id]) then
                        local path=candidate.path..'/dfcn/rulesets/zh-Hans/'
                        if dfhack.filesystem.isdir(path) then selected[id],versions[id]=path,v end
                    end
                end
            end
        end
    end
    return selected
end
local function load_directory(directory,result)
    local files=dfhack.filesystem.listdir(directory)
    if not files then return end
    table.sort(files)
    for _,file in ipairs(files) do
        if file:match('^dwarf_talk[%w_]*%.toml$') then
            local input=io.open(directory..file,'rb')
            if input then
                local base,pool
                for line in input:lines() do
                    line=line:gsub('\r$','')
                    local group=line:match('^base%s*=%s*"([%w_:]+)"')
                    local name=line:match('^name%s*=%s*"([%w_]+)"')
                    if group then base=group end
                    if name and base then
                        local key='::'..base..'::'..name
                        pool=result[key] or {exact={},templates={}}
                        result[key]=pool
                    end
                    local from,to=line:match('^(".*")%s*=%s*(".*")%s*$')
                    if pool and from then
                        local a,source=pcall(json.decode,from)
                        local b,target=pcall(json.decode,to)
                        if a and b and type(source)=='string' and type(target)=='string' then
                            if not source:find('{',1,true) then pool.exact[source:lower()]=target
                            else
                                local index=source:sub(1,1):lower()
                                if index=='{' then index='' end
                                local bucket=pool.templates[index] or {}
                                bucket[#bucket+1]={source=source:lower(),target=target}
                                pool.templates[index]=bucket
                            end
                        end
                    end
                end
                input:close()
            end
        end
    end
end
local function load_rules()
    local directories=rule_directories()
    local result={}
    for _,id in ipairs{'dwarf-talk-zh-hans','dwarf-talk-dialogue-zh-hans'} do
        if directories[id] then load_directory(directories[id],result) end
    end
    return result
end

function prepare_bubble_translations()
    pools=pools or load_rules() or {}
end
function player_interface(native)
    prepare_bubble_translations()
    local interface=pools['::dwarf_talk::interface']
    local player=pools['::dwarf_talk_player::text']
    local key=native:lower()
    local exact=(interface and interface.exact[key]) or (player and player.exact[key])
    if exact then return exact end
    local cost=key:match('^forced order stress %+(%d+)$')
    if cost and interface then
        for _,rule in ipairs(interface.templates.f or {}) do
            if rule.source=='forced order stress +{#digits}' then return (rule.target:gsub('{#digits}',cost)) end
        end
    end
    local seconds=key:match('^(%d+) s$')
    if seconds and interface then
        for _,rule in ipairs(interface.templates[''] or {}) do
            if rule.source=='{#digits} s' then return (rule.target:gsub('{#digits}',seconds)) end
        end
    end
end
local function native_job_names()
    if force_job_names then return force_job_names end
    force_job_names={}
    local game=dfhack.getDFPath()
    local runtime='dfcn/data/runtime/dfhack-output-core.tsv'
    local input=io.open(game..'/'..runtime,'rb') or
        io.open(game..'/../../workshop/content/975370/3811193379/DFCN/'..runtime,'rb')
    if not input then return force_job_names end
    for line in input:lines() do
        local caption,name=line:match('^DFHack GUI Notification job: ([^\t]+)\t([^\t\r]+)')
        if caption then
            local previous=force_job_names[name]
            if previous==nil then force_job_names[name]=caption
            elseif previous~=caption then force_job_names[name]=false end
        end
    end
    input:close()
    return force_job_names
end

function player_intents(force)
    prepare_bubble_translations()
    local result={}
    for name,pool in pairs(pools) do
        local intent=name:match('^::dwarf_talk_player::intent_([%a_]+)$')
        if intent then result[intent]=pool.exact end
    end
    if force then result.force_job_names=native_job_names() end
    return result
end

function translate_bubble(native)
    prepare_bubble_translations()
    if type(native)~='string' or #native>512 then return end
    local memo={}
    local budget=2400
    local resolve
    local function expand(rule,body,original,depth)
        local source=rule.source
        local bound={}
        local function match(offset,at)
            budget=budget-1
            if budget<0 then return false end
            local first,last,ref=source:find('{([^{}]+)}',offset)
            if not first then return source:sub(offset)==body:sub(at) end
            local literal=source:sub(offset,first-1)
            if body:sub(at,at+#literal-1)~=literal then return false end
            at=at+#literal
            local after=source:find('{',last+1,true)
            local delimiter=source:sub(last+1,after and after-1 or #source)
            if after and delimiter=='' then return false end
            local stop=at+1
            for _=1,12 do
                local boundary=delimiter~='' and body:find(delimiter,stop,true) or
                    (delimiter=='' and #body+1 or nil)
                if not boundary then return false end
                if not after and boundary+#delimiter~=#body+1 then
                    stop=boundary+1
                else
                    local raw=original:sub(at,boundary-1)
                    local value
                    if ref=='#digits' then value=raw:match('^%d+$')
                    elseif ref:sub(1,2)=='::' then value=resolve(ref,raw,depth+1)
                    elseif ref:sub(1,1)=='@' then
                        local scope=ref:match('^@bt_[^|]+(|.*)$')
                        value=(scope and resolve(scope:sub(2),raw,depth+1)) or dfhack.df2utf(raw)
                    end
                    if value and (bound[ref]==nil or bound[ref]==value) then
                        local previous=bound[ref]
                        bound[ref]=value
                        if match(last+1,boundary) then return true end
                        bound[ref]=previous
                    end
                    if delimiter=='' then return false end
                    stop=boundary+1
                end
            end
            return false
        end
        if not match(1,1) then return end
        local missing
        local result=rule.target:gsub('{([^{}]+)}',function(ref)
            local value=bound[ref:lower()]
            if not value then missing=true end
            return value or ''
        end)
        if not missing then return result end
    end
    resolve=function(namespace,original,depth)
        local pool=pools[namespace]
        if not pool or depth>12 or budget<0 then return end
        local body=original:lower()
        if pool.exact[body] then return pool.exact[body] end
        local key=namespace..'\0'..original
        if memo[key]~=nil then return memo[key] or nil end
        memo[key]=false
        for _,index in ipairs{body:sub(1,1),''} do
            for _,rule in ipairs(pool.templates[index] or {}) do
                local translation=expand(rule,body,original,depth)
                if translation then memo[key]=translation;return translation end
                if budget<0 then return end
            end
        end
    end
    local result=resolve('::dwarf_talk_dialogue::speech',native,1)
    if result and not result:find('{',1,true) and result:find('[\228-\233][\128-\191][\128-\191]') then return result end
end
