--@ module = true
-- Pure unread bookkeeping. History and visible-key sets are always read-only;
-- only explicit live emissions add unread entries. Existing history starts read.
local I={}
inbox=I
local MAX_INTEGER=9007199254740991
local function serial(message)
    if type(message)~='table' or message.preview then return nil end
    local value=message.serial
    if type(value)=='number' and value==value and value>=1 and
        value<=MAX_INTEGER and value%1==0 then return value end
end
local function records(history)
    return type(history)=='table' and history or {}
end
local function visible(message,id,keys)
    -- Match the same canonical key used by presentation.key(). Alternate scene
    -- aliases must not acknowledge a filtered-out row with a different key.
    local key=message.scene_key or message.key
    if key~=nil then
        return (type(key)=='string' or type(key)=='number') and keys[key]==true
    end
    return keys[tostring(id)]==true or keys[id]==true
end

-- Remove stale, preview-only, malformed, and non-true markers after trimming or
-- restoring history. Returns whether the unread map changed.
function I.prune(history,unread)
    if type(unread)~='table' then return false end
    local retained={}
    for _,message in ipairs(records(history)) do
        local id=serial(message)
        if id then retained[id]=true end
    end
    local changed=false
    for id,value in pairs(unread) do
        if value~=true or not retained[id] then unread[id]=nil;changed=true end
    end
    return changed
end

-- Count only distinct live serials explicitly marked true. Hiding mutters never
-- acknowledges them, so they can reappear unread when that filter is lifted.
function I.count(history,unread,show_mutters)
    if type(unread)~='table' then return 0 end
    local count,seen=0,{}
    for _,message in ipairs(records(history)) do
        local id=serial(message)
        if id and not seen[id] and unread[id]==true and
            (show_mutters~=false or message.kind~='mutter') then
            count=count+1;seen[id]=true
        end
    end
    return count
end

-- Acknowledge only live rows that are actually visible. A viewport or filter
-- can leave gaps; no serial watermark or "mark all earlier" inference is used.
function I.mark_visible(history,unread,visible_keys)
    if type(unread)~='table' or type(visible_keys)~='table' then return false end
    local changed=false
    for _,message in ipairs(records(history)) do
        local id=serial(message)
        if id and unread[id]==true and visible(message,id,visible_keys) then
            unread[id]=nil;changed=true
        end
    end
    return changed
end

function I.add(message,unread)
    if type(unread)~='table' then return false end
    local id=serial(message)
    if not id or unread[id]==true then return false end
    unread[id]=true
    return true
end

return I
