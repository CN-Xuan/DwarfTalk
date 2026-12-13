--@ module = true
-- Optional cooperation with AnvilWeave. The journal, collector and settings
-- continue to belong to DwarfTalk even when the other mod is installed.
local ID = 'dwarf_talk'
local options = {
    {'auto_start', 'Start on fortress load', 'set_auto_start'},
    {'speech_bubbles', 'Show speech bubbles', 'set_speech_bubbles'},
    {'show_mutters', 'Show self-talk in journal', 'set_mutters'},
}

local function summary(host, version)
    -- Do not forward status(), config, AI credentials or journal records.
    local c = host.config
    return {version=version, enabled=host.isEnabled(), auto_start=c.auto_start,
        speech_bubbles=c.speech_bubbles, speech_bubble_seconds=c.speech_bubble_seconds,
        show_mutters=c.show_mutters, pacing=c.pacing, unread=host.unread_count(),
        history=#host.state.model.history}
end

local function notify(m, message)
    local ids = {}
    for _, person in ipairs(message.participants or {}) do
        if type(person.id)=='number' then ids[#ids+1]=person.id end
    end
    local turns = message.turns or {}
    local first = turns[1] and turns[1].speaker_id
    m:emit('dialogue.delivered', {serial=message.serial, kind=message.kind,
        year=message.year, year_tick=message.year_tick, participant_ids=ids,
        speaker_id=type(first)=='number' and first or nil, turn_count=#turns})
end

local function option(m, host, key, label, setter)
    -- Use the same setters and global JSON file as the native settings screen.
    m:feature(key, label, function() return host.config[key] end, function(_, value)
        local previous = host.config[key]
        local bubble = host.state.speech_turn
        if not host[setter](value) then
            host.config[key] = previous
            if key=='speech_bubbles' then host.state.speech_turn=bubble end
            error('Could not save DwarfTalk settings. Previous value restored.')
        end
    end)
end

function new(host, version)
    local bridge, client, library = {}, nil, nil
    local reason = 'not_connected'
    local function detach()
        local m = client
        client = nil
        if not m then return end
        -- The library may have already invalidated this map's clients.
        pcall(m.withdraw, m, 'status')
        pcall(m.removeFeature, m, 'enabled')
        for _, spec in ipairs(options) do pcall(m.removeFeature, m, spec[1]) end
    end
    local function install(in_fortress)
        if dfhack.findScript and not dfhack.findScript('anvilweave') then return 'missing' end
        local aw = reqscript('anvilweave')
        if aw.API~=1 or aw.COOP_API~=1 or type(aw.VERSION)~='string'
            or not aw.VERSION:match('^1%.%d+%.%d+$') then return 'incompatible' end
        -- The registry takes only numeric triples. Keep the full release
        -- version (including the alpha suffix) in our public status service.
        if library~=aw then
            aw.register(ID, {version=version:match('^(%d+%.%d+%.%d+)'),
                optional={anvilweave='^1.1.0'}})
            library = aw
        end
        if not in_fortress then return 'waiting_for_fortress' end
        local m = aw.tryMod(ID, 1)
        if not m or m.id~=ID then return 'blocked' end
        client = m
        m:feature('enabled', 'Collect conversations this session',
            function() return host.isEnabled() end,
            function(_, value) host.set_session_enabled(value) end)
        for _, spec in ipairs(options) do option(m, host, table.unpack(spec)) end
        m:provide('status', function() return summary(host, version) end)
        return 'connected'
    end
    function bridge.connect(in_fortress)
        detach()
        local ok, result = pcall(install, in_fortress)
        if not ok then detach() end
        reason = ok and result or 'unavailable'
    end
    function bridge.unload()
        detach()
        reason = 'waiting_for_fortress'
    end
    function bridge.retire()
        detach()
        if library then pcall(library.unregister, ID) end
        library = nil
    end
    local function connected()
        -- A user can explicitly clear our runtime from the mod center.
        if client and not pcall(client.enabled, client, 'auto_start') then
            detach()
            reason = 'disconnected'
        end
        return client~=nil
    end
    function bridge.status()
        return {connected=connected(), state=reason}
    end
    function bridge.delivered(message)
        if not message.preview and connected() and not pcall(notify, client, message) then
            detach()
            reason = 'unavailable'
        end
    end
    return bridge
end
