--@ module = true
-- Optional cooperation with AnvilWeave. The journal, collector and settings
-- continue to belong to DwarfTalk even when the other mod is installed.
local ID = 'dwarf_talk'
local events = {'unit.talk.start','unit.talk.stop','unit.social.start','unit.social.change',
    'unit.social.stop','unit.emotion.new','unit.stress.category'}
local listener = 'collector'
local practice={'COOK','POETRY','DANCE'}
local progress='unit.skill.levelup'
local refresh_ticks = 120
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

-- Record one directed event for both participants at the original encounter
-- time. Publish only the kind and a fixed tag, never speech or AI output.
local function record(m,message)
    if message.verified~=true or not message.procedural or not message.serial or
        not message.turns[1] or message.turns[1].ai_text then return end
    local kind,tag=message.kind
    local a,b=message.participants[1],message.participants[2]
    if not a or not b or a.id==b.id then return end
    if kind=='chat' then
        local plan=message.procedural.everyday
        tag=plan and plan.mode=='reunion' and 'reunion' or 'conversation'
        if message.turns[1].speaker_id==b.id then a,b=b,a end
    elseif kind=='comfort' and message.procedural.support then
        kind=message.procedural.support.mode
        if kind=='support' then
            -- Participant 1 shared the problem. Participant 2 listened.
            a,b=b,a
            tag='listener'
        elseif kind=='complaint' then tag='complaint'
        else return end
    else return end
    for _,p in ipairs{a,b} do
        local u=m:unit(p.id)
        if not u or not p.histfig_id or u.hist_figure_id~=p.histfig_id then return end
    end
    local row,created=m:remember(a.id,kind,{other=b.id,tag=tag,year=message.year,year_tick=message.year_tick})
    return row and created==true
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

-- Register from the same source on either side of the compatibility gate.
-- This lets AW replace an old record on reload instead of seeing duplicate IDs.
local function declare(aw,version,rule,report_only)
    local spec={version=version:match('^(%d+%.%d+%.%d+)'),optional={anvilweave='^1.1.0'}}
    local allowed=true
    if rule and aw.COMPAT_API==1 and type(aw.probe)=='function' then
        allowed=aw.probe(rule).ok==true
        spec.compatibility=rule
    end
    -- Older libraries cannot represent this failure. Nor can a version-only
    -- rule represent a local platform veto on otherwise matching releases.
    if report_only and allowed then return false end
    aw.register(ID,spec)
    return allowed
end

function report_blocked(version,rule)
    local aw=reqscript('anvilweave')
    if aw.API==1 then declare(aw,version,rule,true) end
end

function new(host, version, rule)
    local bridge, client, library = {}, nil, nil
    local reason = 'not_connected'
    local stream,mode=nil,'standalone'
    local function stop_events(next_mode)
        local old=stream
        stream,mode=nil,next_mode
        if not old then return end
        if old.sessions then
            pcall(old.client.off,old.client,'interaction.end','dialogues')
            for id in pairs(old.sessions) do pcall(old.client.cancelInteraction,old.client,id) end
        end
        for _,event in ipairs(events) do pcall(old.client.off, old.client, event, listener) end
        if old.skills then pcall(old.client.off,old.client,progress,listener) end
    end
    local function start_events(m)
        local s={client=m,dirty={},events=0,scans=0,resyncs=0,action_skips=0,experience_skips=0,
            relations=library.RELATIONSHIP_API==1 and type(m.relationship)=='function',
            spatial=library.SPATIAL_API==1 and type(m.sharedRoom)=='function',
            needs=library.NEEDS_API==1 and type(m.needs)=='function',
            personality=library.PERSONALITY_API==1 and type(m.personality)=='function'
                and type(m.preferences)=='function' and type(m.interests)=='function',
            trait_reads=0,preference_reads=0,interest_reads=0,personality_errors=0,interest_dialogues=0,
            skills=library.SKILLS_API==1 and type(m.skill)=='function',gains={},
            skill_queries=0,skill_errors=0,skill_dialogues=0,levelups=0,
            need_queries=0,need_errors=0,need_dialogues=0,
            room_queries=0,room_errors=0,place_dialogues=0,
            memory=library.MEMORY_API==1 and type(m.memories)=='function' and type(m.remember)=='function'
                and type(m.unit)=='function',reads=0,writes=0,memory_errors=0,reunions=0,
            dispatch_queries=0,dispatch_reports=0,dispatch_errors=0,
            interaction_starts=0,interaction_skips=0,interaction_errors=0,
            queries=0,errors=0,delivered_bonds=0}
        stream=s
        if library.DISPATCH_API==1 and type(m.pickEvent)=='function' and type(m.recordEvent)=='function' then
            s.policy={}
            function s.policy.pick(rows,turn,window)
                if stream~=s then return end
                s.dispatch_queries=s.dispatch_queries+1
                local ok,i,why=pcall(m.pickEvent,m,rows,turn,window)
                if ok and type(i)=='number' and rows[i] then return i,why end
                s.dispatch_errors=s.dispatch_errors+1
            end
            function s.policy.record(topic,outcome,info)
                if stream~=s then return end
                local ok=pcall(m.recordEvent,m,topic,outcome,info)
                if ok then s.dispatch_reports=s.dispatch_reports+1
                else s.dispatch_errors=s.dispatch_errors+1 end
            end
            if library.INTERACTION_API==1 and type(m.interact)=='function'
                    and type(m.isInteracting)=='function' and type(m.cancelInteraction)=='function' then
                local ok=pcall(m.on,m,'interaction.end','dialogues',function(e)
                    if stream==s and e.owner==ID then s.sessions[e.id]=nil end
                end)
                if ok then
                    s.sessions={}
                    function s.policy.busy(people)
                        if stream~=s then return false end
                        for _,person in ipairs(people) do
                            local valid,busy=pcall(m.isInteracting,m,person.id)
                            if valid and busy then return true end
                            if not valid then s.interaction_errors=s.interaction_errors+1;return false end
                        end
                        return false
                    end
                end
            end
        end
        local function changed(e)
            if stream~=s then return end
            -- Only IDs survive the callback. No scene or line can be created
            -- from an event alone, even when the speaker has a known target.
            s.events=s.events+1
            s.dirty[e.unit_id]=true
            if e.target_id then s.dirty[e.target_id]=true end
        end
        for _,event in ipairs(events) do m:on(event,listener,changed) end
        if s.skills then
            local ok=pcall(m.on,m,progress,listener,function(e)
                if stream~=s then return end
                s.levelups=s.levelups+1
                if e.skill~='COOK' and e.skill~='POETRY' and e.skill~='DANCE' then return end
                -- Keep only recent scalar observations. They cannot start a conversation.
                local keep={}
                for _,old in ipairs(s.gains) do
                    if old.tick<=e.tick and e.tick-old.tick<=1200 then keep[#keep+1]=old end
                end
                if #keep>=128 then table.remove(keep,1) end
                keep[#keep+1]={id=e.unit_id,hf=e.histfig_id,skill=e.skill,level=e.level,
                    before=e.previous_level,tick=e.tick}
                s.gains=keep
            end)
            if not ok then s.skills=false;s.skill_errors=s.skill_errors+1 end
        end
        mode='active'
    end
    function bridge.dispatch_policy()
        if stream and stream.client==client then return stream.policy end
    end
    function bridge.sync()
        if not client or library.SOCIAL_API~=1 then stop_events('standalone');return end
        if not host.isEnabled() then stop_events('idle');return end
        if stream then return end
        if not pcall(start_events,client) then stop_events('unavailable') end
    end
    local function detach()
        stop_events('standalone')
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
            if not declare(aw,version,rule) then return 'blocked' end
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
        bridge.sync()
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
    local function prepare(world,tick,force)
        local s=stream
        if s.world and (world~=s.world or s.last and tick<s.last) then s.gains={} end
        for _,event in ipairs(events) do
            if not client:isListening(event,listener) then error('collector listener removed') end
        end
        local full=force or not s.last or s.world~=world or tick<s.last or tick-s.baseline>=refresh_ticks
        local covered=s.covered
        if full then
            covered={}
            for _,row in ipairs(client:unitsWithState()) do covered[row.id]=true end
        end
        local plan={full=full,covered=covered,dirty=s.dirty,action_skips=0,experience_skips=0}
        s.dirty={}
        function plan.commit()
            if stream~=s then return end
            s.covered,s.last,s.world=covered,tick,world
            s.scans=s.scans+1
            if full then s.baseline=tick;s.resyncs=s.resyncs+1 end
            s.action_skips=s.action_skips+plan.action_skips
            s.experience_skips=s.experience_skips+plan.experience_skips
        end
        return plan
    end
    function bridge.prepare(world,tick,force)
        if not stream or not connected() then return end
        local ok,plan=pcall(prepare,world,tick,force)
        if ok then return plan end
        -- Losing the optional feed must never stop the journal or its timer.
        stop_events('unavailable')
    end
    -- Called only by the offline writer after a verified encounter. A failed
    -- optional lookup must not tear down subscriptions or suppress native chat.
    function bridge.relationship(first,second)
        local s=stream
        if not s or not s.relations or s.client~=client then return end
        s.queries=s.queries+1
        local ok,row=pcall(client.relationship,client,first,second)
        if not ok then s.errors=s.errors+1;return end
        if stream==s then return row end
    end
    local function profile_read(method,counter,id,keys)
        local s=stream
        if not s or not s.personality or s.client~=client then return end
        s[counter]=s[counter]+1
        local ok,result=pcall(client[method],client,id,keys)
        if not ok then s.personality_errors=s.personality_errors+1;return end
        if stream~=s or type(result)~='table' or getmetatable(result) then return end
        local tick=df.global.world.frame_counter
        if method=='personality' then
            if result.unit_id~=id or result.tick~=tick then return end
        else
            if #result>128 then return end
            for _,r in ipairs(result) do
                if type(r)~='table' or getmetatable(r) or r.unit_id~=id or r.tick~=tick or r.visible~=true then return end
            end
        end
        return result
    end
    function bridge.personality(id,keys)
        return profile_read('personality','trait_reads',id,keys)
    end
    function bridge.preferences(id)
        return profile_read('preferences','preference_reads',id)
    end
    function bridge.pair_interests(first,second)
        return {[1]=profile_read('interests','interest_reads',first),
            [2]=profile_read('interests','interest_reads',second)}
    end
    function bridge.pair_skills(first,second)
        local s=stream
        if not s or not s.skills or s.client~=client then return end
        s.skill_queries=s.skill_queries+1
        local tick=df.global.world.frame_counter
        local options={}
        for _,skill in ipairs(practice) do
            local pair={skill=skill}
            local valid=true
            for i,id in ipairs{first,second} do
                local ok,r=pcall(client.skill,client,id,skill)
                if not ok then s.skill_errors=s.skill_errors+1;return end
                if stream~=s then return end
                if type(r)~='table' or getmetatable(r) or r.unit_id~=id or r.tick~=tick
                    or r.skill~=skill or type(r.trained)~='boolean' then valid=false;break end
                local side=i==1 and 'first_' or 'second_'
                pair[side..'id'],pair[side..'hf']=id,r.histfig_id
                pair[side..'level'],pair[side..'effective']=r.level,r.effective
                pair[side..'xp']=r.experience
                if not r.trained or (r.level==0 and r.experience==0) then valid=false;break end
                for j=#s.gains,1,-1 do
                    local g=s.gains[j]
                    if g.id==id and g.hf==r.histfig_id and g.skill==skill and g.tick<=tick then
                        if g.level==r.level and tick-g.tick<=1200 and (not pair.age or tick-g.tick<pair.age) then
                            pair.gain,pair.age,pair.before=i,tick-g.tick,g.before
                        end
                        break
                    end
                end
            end
            if valid then options[#options+1]=pair end
        end
        return options
    end
    function bridge.needs(id)
        local s=stream
        if not s or not s.needs or s.client~=client then return end
        s.need_queries=s.need_queries+1
        local ok,snapshot=pcall(client.needs,client,id)
        if not ok then s.need_errors=s.need_errors+1;return end
        if stream==s and type(snapshot)=='table' and snapshot.unit_id==id and
            snapshot.tick==df.global.world.frame_counter then return snapshot end
    end
    function bridge.pair_needs(first,second)
        return {[1]=bridge.needs(first),[2]=bridge.needs(second)}
    end
    function bridge.shared_room(first,second)
        local s=stream
        if not s or not s.spatial or s.client~=client then return end
        s.room_queries=s.room_queries+1
        local ok,room=pcall(client.sharedRoom,client,first,second,5)
        if not ok then s.room_errors=s.room_errors+1;return end
        if stream==s then return room end
    end
    function bridge.prior(first,second)
        local s=stream
        if not s or not s.memory or s.client~=client then return end
        s.reads=s.reads+1
        local ok,rows=pcall(client.memories,client,first,{source=ID,other=second,limit=1})
        if not ok or type(rows)~='table' then s.memory_errors=s.memory_errors+1;return end
        if stream==s then return rows[1] end
    end
    function bridge.status()
        local live=connected()
        local s=stream
        return {connected=live,state=reason,social=mode,events=s and s.events or 0,
            relationships=s and s.relations or false,relationship_queries=s and s.queries or 0,
            relationship_errors=s and s.errors or 0,bond_dialogues=s and s.delivered_bonds or 0,
            memory=s and s.memory or false,memory_reads=s and s.reads or 0,memory_writes=s and s.writes or 0,
            memory_errors=s and s.memory_errors or 0,reunions=s and s.reunions or 0,
            spatial=s and s.spatial or false,room_queries=s and s.room_queries or 0,
            room_errors=s and s.room_errors or 0,place_dialogues=s and s.place_dialogues or 0,
            needs=s and s.needs or false,need_queries=s and s.need_queries or 0,
            need_errors=s and s.need_errors or 0,need_dialogues=s and s.need_dialogues or 0,
            personality=s and s.personality or false,trait_reads=s and s.trait_reads or 0,
            preference_reads=s and s.preference_reads or 0,interest_reads=s and s.interest_reads or 0,
            personality_errors=s and s.personality_errors or 0,interest_dialogues=s and s.interest_dialogues or 0,
            skills=s and s.skills or false,skill_queries=s and s.skill_queries or 0,levelups=s and s.levelups or 0,
            dispatch=s and s.policy~=nil or false,dispatch_queries=s and s.dispatch_queries or 0,
            dispatch_reports=s and s.dispatch_reports or 0,dispatch_errors=s and s.dispatch_errors or 0,
            interactions=s and s.sessions~=nil or false,interaction_starts=s and s.interaction_starts or 0,
            interaction_skips=s and s.interaction_skips or 0,interaction_errors=s and s.interaction_errors or 0,
            skill_errors=s and s.skill_errors or 0,skill_dialogues=s and s.skill_dialogues or 0,
            scans=s and s.scans or 0,resyncs=s and s.resyncs or 0,
            action_skips=s and s.action_skips or 0,experience_skips=s and s.experience_skips or 0}
    end
    -- Reserve only the live presentation of a verified exchange. Journal
    -- entries can outlive the original scene. Never send their text or infer
    -- a new conversation from an interaction notification.
    local function present(s,m,message)
        local people=message.participants
        if not s.sessions or message.verified~=true or message.kind=='mutter'
                or not people or #people<2 or #people>16 then return end
        local ids={}
        for i,p in ipairs(people) do
            if not p.id or not p.histfig_id or p.histfig_id<0 then return end
            ids[i]={id=p.id,histfig_id=p.histfig_id}
        end
        local ok,id=pcall(m.interact,m,'dialogue',ids,{duration=30,radius=4})
        if not ok then s.interaction_errors=s.interaction_errors+1
        elseif not id then s.interaction_skips=s.interaction_skips+1
        elseif stream==s then
            s.sessions[id]=true
            s.interaction_starts=s.interaction_starts+1
        else pcall(m.cancelInteraction,m,id) end
    end
    function bridge.delivered(message)
        if message.preview or not connected() then return end
        local s=stream
        if s then present(s,client,message) end
        if s and message.template_id=='procedural-everyday-bond' then s.delivered_bonds=s.delivered_bonds+1 end
        if s and message.template_id=='procedural-everyday-reunion' then s.reunions=s.reunions+1 end
        if s and message.template_id=='procedural-everyday-place' then s.place_dialogues=s.place_dialogues+1 end
        if s and message.template_id=='procedural-everyday-condition' then s.need_dialogues=s.need_dialogues+1 end
        if s and message.template_id=='procedural-everyday-interest' then s.interest_dialogues=s.interest_dialogues+1 end
        if s and message.template_id=='procedural-everyday-practice' then s.skill_dialogues=s.skill_dialogues+1 end
        if s and s.memory and not (host.config.ai and host.config.ai.fortress=='api') then
            local ok,created=pcall(record,client,message)
            if not ok then s.memory_errors=s.memory_errors+1
            elseif created then s.writes=s.writes+1 end
        end
        if not pcall(notify, client, message) then
            detach()
            reason = 'unavailable'
        end
    end
    return bridge
end
