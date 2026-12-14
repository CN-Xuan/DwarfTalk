--@ module = true
-- Pure social-event state machine. No access to DF or mutable game objects.
local C=core or {YEAR_TICKS=403200}
core=C
-- System exceptions may contain local Windows bytes, not UTF-8 or DF text.
-- Keep diagnostics printable and bounded without guessing an encoding. Names,
-- history and filesystem paths are never passed through this error formatter.
function C.error_text(value)
    if value==nil then return nil end
    local text=tostring(value)
    local tail=#text>1024 and ' [truncated]' or ''
    return (text:sub(1,1024):gsub('[^ -~]',function(c)return string.format('\\x%02X',c:byte())end))..tail
end
-- Persistent plain-Lua snapshot. Inspect every value so in-place edits are
-- observed, but share unchanged owned subtrees between save generations.
-- Neither the live input nor any prior snapshot is ever modified.
local function snapshot_table(prior)
    local out={};if prior then for k,v in pairs(prior)do out[k]=v end end;return out
end
local snapshot_counts=setmetatable({},{__mode='k'})
function C.snapshot(value,previous,depth)
    if type(value)~='table'then return value end
    depth=(depth or 0)+1;assert(depth<=64,'History snapshot exceeds plain-data depth')
    local prior=type(previous)=='table' and previous or nil
    local out,count=nil,0
    for k,v in pairs(value)do
        count=count+1
        local old=prior and prior[k]
        local next_value=type(v)=='table' and C.snapshot(v,old,depth) or v
        if not prior or next_value~=old then out=out or snapshot_table(prior);out[k]=next_value end
    end
    if prior and (out or snapshot_counts[prior]~=count)then
        for k in pairs(prior)do if value[k]==nil then out=out or snapshot_table(prior);out[k]=nil end end
    end
    local result=out or prior or {};snapshot_counts[result]=count;return result
end
function C.snapshot_history(history,previous)
    local out,index={},{}
    -- Match by source record identity, not array position: full histories
    -- remove the oldest entry whenever a new one arrives.
    for i,message in ipairs(history)do
        local frozen=C.snapshot(message,previous and previous[message])
        out[i]=frozen;if type(message)=='table'then index[message]=frozen end
    end
    return out,index
end
local Q=(reqscript and reqscript('internal/dwarf-talk/diagnostics').diagnostics) or diagnostics
function C.init_diagnostics(model)
    if Q and (not model.diagnostics or model.diagnostics._diagnostics~=true) then model.diagnostics=Q.new() end
    return model.diagnostics
end
local function diagnostic(model,reason,detail)
    if Q then Q.record(C.init_diagnostics(model),reason,detail) end
end
-- Keep the optional live adapter out of journal records and copied models.
local policies=setmetatable({},{__mode='k'})
function C.set_dispatch(model,policy) policies[model]=policy end
local function queue_topic(p)
    local m=p.message or {}
    local plan=m.procedural and m.procedural.everyday
    local kind=m.template_id or ''
    if kind=='procedural-everyday-practice' then return 'practice.'..(plan and plan.route or 'other'),3 end
    if kind=='procedural-everyday-interest' then return 'interest.'..(plan and plan.route or 'other'),2 end
    if kind=='procedural-everyday-condition' then return 'condition.'..(plan and plan.route or 'other'),2 end
    if Q and Q.is_report and Q.is_report(m) then return 'report',1 end
    return p.scene.kind,1
end
local function report(model,p,wall,outcome,reason)
    local policy=policies[model]
    if not policy or not policy.record then return end
    local topic,priority=queue_topic(p)
    local people=p.scene.participants or {}
    local key='q'..(p.dispatch_id or 0)
    for i=1,math.min(2,#people) do key=key..'.'..tostring(people[i].id) end
    local age=math.floor(math.max(0,(wall or model.diagnostic_wall or 0)-(p.wall or 0)))
    local depth=0
    for _,v in ipairs(model.queue) do
        if (v~=p or outcome=='queued') and queue_topic(v)==topic then depth=depth+1 end
    end
    -- No text, save path, names or game objects leave the owner.
    pcall(policy.record,topic,outcome,{age_ms=age,key=key,priority=priority,pending=depth,
        reason=reason,blocked=p.last_blocked})
end
function C.clear_queue(model,why)
    local queue=model.queue
    model.queue={}
    for _,p in ipairs(queue) do report(model,p,nil,'cancelled',why) end
end
function C.discard_slot_entry(model,p)
    report(model,p,nil,'dropped','save_slot')
end
C.profiles={
    quiet={mutter_interval=90000,mutter_cooldown=300000,repeat_window=600000,context_window=900000,max_mutters=2},
    balanced={mutter_interval=45000,mutter_cooldown=180000,repeat_window=300000,context_window=600000,max_mutters=4},
    lively={mutter_interval=20000,mutter_cooldown=120000,repeat_window=180000,context_window=300000,max_mutters=6},
}
local function mutter_keys(message)
    local turn=message.turns[1]
    local text=turn.text:lower():gsub('%s+',' '):gsub('^%s+',''):gsub('%s+$','')
    local context=message.context_key or (message.source_thought or 'Unknown')..':'..(turn.emotion_tone or turn.emotion or '')
    return text,tostring(turn.speaker_id)..'|'..context
end
function C.apply_profile(model,name,wall)
    local profile=C.profiles[name]
    if not profile then return false end
    model.pacing=name
    for k,v in pairs(profile) do model[k]=v end
    model.last_mutter=model.last_mutter or -math.huge
    model.recent_mutter_text=model.recent_mutter_text or {}
    model.recent_mutter_context=model.recent_mutter_context or {}
    model.stats.repeat_suppressed=model.stats.repeat_suppressed or 0
    model.stats.mutter_budget_suppressed=model.stats.mutter_budget_suppressed or 0
    if not model.pacing_initialized then
        -- Seed a hot upgrade from visible history without replaying or rewriting it.
        for _,message in ipairs(model.history) do if message.kind=='mutter' then
            local text,context=mutter_keys(message)
            local stamp=message.emitted_wall or wall or 0
            model.recent_mutter_text[text]=stamp;model.recent_mutter_context[context]=stamp
            model.last_mutter=math.max(model.last_mutter,stamp)
        end end
        model.pacing_initialized=true
    end
    local kept=0
    for i=#model.queue,1,-1 do if model.queue[i].scene.kind=='mutter' then
        kept=kept+1
        if kept>profile.max_mutters then
            report(model,model.queue[i],wall,'dropped','profile_limit')
            table.remove(model.queue,i);model.stats.suppressed=model.stats.suppressed+1
            model.stats.mutter_budget_suppressed=model.stats.mutter_budget_suppressed+1
            diagnostic(model,'mutter_budget',{phase='profile_change'})
        end
    end end
    return true
end
local function duplicate_mutter(model,message,wall)
    local text,context=mutter_keys(message)
    return wall-(model.recent_mutter_text[text] or -math.huge)<model.repeat_window or
        wall-(model.recent_mutter_context[context] or -math.huge)<model.context_window
end
local function suppress(model,reason,detail)
    model.stats.suppressed=model.stats.suppressed+1
    model.stats[reason]=model.stats[reason]+1
    diagnostic(model,reason=='mutter_budget_suppressed' and 'mutter_budget' or reason,detail)
end
function C.tick(year,tick) return (year or 0)*C.YEAR_TICKS+(tick or -1) end
function C.copy(t)
    if type(t)~='table' then return t end
    local r={};for k,v in pairs(t) do r[k]=C.copy(v) end;return r
end
local function canonical_participants(participants)
    local result=C.copy(participants)
    -- The full sampled preference lists are selection inputs, not journal
    -- evidence for every turn. Retain only an actually used entry in the
    -- message's preference_wording; large legal lists must not exhaust the
    -- bounded history encoder and silently remove an otherwise valid record.
    for _,person in ipairs(result) do person.preferences=nil;person.needs=nil;person.news=nil end
    return result
end
local kinds={chat={Talked=true},greeting={Talked=true},farewell={Talked=true},discussion={IntellectualDiscussion=true,DiscussTopic=true,SharePersonalInsight=true,ShareOthersPersonalInsight=true},
    comfort={DiscussProblems=true,DiscussOthersProblems=true,Complained=true,ReceivedComplaint=true},argument={Argument=true}}
local function contact_kind(a,b)
    if a=='Talked' and b=='Talked' then return 'chat' end
    if (a=='DiscussProblems' and b=='DiscussOthersProblems') or (b=='DiscussProblems' and a=='DiscussOthersProblems') or
        (a=='Complained' and b=='ReceivedComplaint') or (b=='Complained' and a=='ReceivedComplaint') then return 'comfort' end
    if (a=='IntellectualDiscussion' and b==a) or (a=='DiscussTopic' and b==a) or
        (a=='SharePersonalInsight' and b=='ShareOthersPersonalInsight') or
        (b=='SharePersonalInsight' and a=='ShareOthersPersonalInsight') then return 'discussion' end
    if a=='Argument' and b=='Argument' then return 'argument' end
end
local social_thoughts={TeachSkill=true,LearnSkill=true}
for _,thoughts in pairs(kinds) do for thought in pairs(thoughts) do social_thoughts[thought]=true end end
local function signature(e)
    return table.concat({e.thought or '',e.emotion or '',e.subthought or -1,e.year or -1,e.year_tick or -1},'|')
end
function C.lecture_key(scene)
    if type(scene)~='table' or type(scene.class_key)~='string' or type(scene.source)~='table' then return end
    local roster=scene.source.audience_ids
    if type(roster)~='table' or getmetatable(roster)~=nil or #roster<2 or #roster>64 or scene.source.audience_count~=#roster then return end
    local count=0
    for k in pairs(roster)do if type(k)~='number' or k%1~=0 or k<1 or k>#roster then return end;count=count+1 end
    if count~=#roster then return end
    local last=-1
    for _,id in ipairs(roster)do
        if type(id)~='number' or id~=id or id%1~=0 or id<0 or id>2147483647 or id<=last or id==scene.teacher_id then return end
        last=id
    end
    return scene.class_key..'|'..table.concat(roster,',')
end
function C.valid_scene(scene)
    if type(scene)~='table' or scene.verified~=true or (type(scene.key)~='string' and type(scene.key)~='number') or
        tostring(scene.key)=='' or (type(scene.key)=='number' and (scene.key~=scene.key or math.abs(scene.key)==math.huge)) or
        type(scene.participants)~='table' or type(scene.source)~='table' then return false end
    local n=(scene.kind=='mutter' or scene.kind=='lecture') and 1 or 2
    if #scene.participants~=n then return false end
    local ids={}
    for _,p in ipairs(scene.participants) do
        if type(p)~='table' or type(p.id)~='number' or p.id~=p.id or p.id==math.huge or p.id%1~=0 or p.id<0 or ids[p.id] then return false end
        ids[p.id]=true
    end
    if scene.kind=='mutter' then
        return (scene.utterance_type=='EmotionalOutburstMinor' or scene.utterance_type=='EmotionalOutburstMajor') and
            scene.source and scene.source.method=='explicit_utterance_tuple' and scene.participants[1].emotion~=nil
    end
    if scene.kind=='teaching' then return ids[scene.teacher_id] and type(scene.skill_id)=='number' and scene.source and
        scene.source.method=='explicit_instructor_and_single_student' end
    if scene.kind=='lecture'then return ids[scene.teacher_id] and type(scene.class_key)=='string' and type(scene.skill_id)=='number' and
        scene.source.method=='explicit_group_instructor' and scene.source.pool_complete==true and scene.participants[1].emotion~=nil and C.lecture_key(scene)~=nil end
    if scene.source and (scene.source.method=='reciprocal_relation_contact' or scene.source.method=='reciprocal_social_contact') then
        local source=scene.source
        local function integer(value) return type(value)=='number' and value>=0 and value<math.huge and value%1==0 end
        local kind=source.method=='reciprocal_relation_contact' and 'chat' or contact_kind(source.first_thought,source.second_thought)
        return kind~=nil and scene.kind==kind and source.reciprocal==true and source.unique_contact==true and source.participants_explicit==true and
            integer(source.first_hf_id) and integer(source.second_hf_id) and source.first_hf_id~=source.second_hf_id and
            scene.participants[1].histfig_id==source.first_hf_id and scene.participants[2].histfig_id==source.second_hf_id and
            integer(scene.contact_year) and integer(scene.contact_year_tick) and scene.contact_year_tick<C.YEAR_TICKS and
            source.contact_year==scene.contact_year and source.contact_year_tick==scene.contact_year_tick
    end
    return kinds[scene.kind]~=nil and scene.source and (scene.source.method=='direct_talk_target' or
        (scene.kind=='chat' and scene.source.method=='exact_two_person_socialize' and scene.source.pool_complete==true))
end
local function suitable(scene,id,e,lower,now)
    local stamp=C.tick(e.year,e.year_tick)
    if e.memory or (e.year_tick or -1)<0 or stamp<lower or stamp>now then return false end
    local contains=false
    for _,p in ipairs(scene.participants) do if p.id==id then contains=true end end
    if not contains then return false end
    if scene.kind=='teaching' then
        return e.subthought==scene.skill_id and e.thought==(id==scene.teacher_id and 'TeachSkill' or 'LearnSkill')
    end
    if scene.source.method=='reciprocal_relation_contact' then
        return e.thought=='Talked' and e.year==scene.contact_year and e.year_tick==scene.contact_year_tick
    end
    if scene.source.method=='reciprocal_social_contact' then
        local thought=id==scene.participants[1].id and scene.source.first_thought or scene.source.second_thought
        return e.thought==thought and e.year==scene.contact_year and e.year_tick==scene.contact_year_tick
    end
    if scene.source.method=='direct_talk_target' and scene.source.choice=='AskAboutProblems' then
        return e.thought==(id==scene.initiator_id and 'DiscussProblems' or 'DiscussOthersProblems')
    end
    return kinds[scene.kind] and kinds[scene.kind][e.thought] or false
end
local function new_emotions(model,id,events)
    local old=model.units[id]
    local first=not old
    if first then old={seen={},order={}};model.units[id]=old end
    local counts,result={},{}
    for _,e in ipairs(events) do
        if not e.memory then
            local key=signature(e);counts[key]=(counts[key] or 0)+1
            if not first and counts[key]>(old.seen[key] or 0) then result[#result+1]=e end
        end
    end
    for key,count in pairs(counts) do
        if not old.seen[key] then old.order[#old.order+1]=key end
        old.seen[key]=math.max(count,old.seen[key] or 0)
    end
    while #old.order>1024 do old.seen[table.remove(old.order,1)]=nil end
    return result
end
function C.new(options)
    options=options or {}
    local model={initialized=false,world=nil,last_tick=nil,units={},scenes={},seen={},seen_order={},queue={},history={},cooldown={},pair_cooldown={},
        last_emit=-math.huge,max_history=options.max_history or 150,max_queue=options.max_queue or 24,
        global_cooldown=options.global_cooldown or 8000,unit_cooldown=options.unit_cooldown or 45000,mutter_cooldown=options.mutter_cooldown or 120000,
        serial=0,stats={polls=0,scenes=0,pairs=0,mutters=0,ambiguous=0,unsupported=0,queued=0,emitted=0,suppressed=0}}
    C.apply_profile(model,options.pacing or 'balanced')
    if options.mutter_cooldown then model.mutter_cooldown=options.mutter_cooldown end
    C.init_diagnostics(model)
    return model
end
local function remember(model,key)
    if model.seen[key] then return false end
    model.seen[key]=true;model.seen_order[#model.seen_order+1]=key
    while #model.seen_order>8192 do
        local expired=table.remove(model.seen_order,1);model.seen[expired]=nil
        if model.diagnostic_duplicates then model.diagnostic_duplicates[expired]=nil end
    end
    return true
end
local function pair_key(scene)
    local ids={};for _,p in ipairs(scene.participants) do ids[#ids+1]=p.id end
    table.sort(ids);return table.concat(ids,':')
end
local function scene_signature(scene)
    return table.concat({scene.kind,pair_key(scene),scene.teacher_id or '',scene.skill_id or '',scene.initiator_id or '',
        scene.source and scene.source.method or '',scene.contact_year or '',scene.contact_year_tick or ''},'|')
end
local function teaching_key(scene)
    local source=scene.source or {}
    return table.concat({source.activity_id or '',source.event_id or '',scene.teacher_id or '',scene.skill_id or '',pair_key(scene)},':')
end
local function last_activity(message)
    local plan=message.procedural and message.procedural.everyday
    if plan and plan.revision==3 and plan.mode=='activity' then
        return {job=message.procedural.facts[1].activity,route=plan.route}
    end
end
local function pair_variety(model,scene)
    -- Derive memory from already bounded journal/queue storage. This also makes
    -- a hot upgrade work without rewriting past messages or serializing clocks.
    local key=pair_key(scene)
    local options={world=model.world,now=model.last_tick,recent_templates={},avoid_templates={},recent_exchanges={},recent_learning={},recent_attempts={},recent_support={}}
    for i=#model.history,1,-1 do
        local message=model.history[i]
        local stamp=C.tick(message.year,message.year_tick)
        if scene.kind=='comfort' and message.kind=='comfort' and not message.preview and
            message.authored==true and message.language=='en' and stamp>=0 and stamp<=model.last_tick and
            model.last_tick-stamp<=8400 and pair_key(message)==key and #options.recent_support<12 and
            message.procedural and message.procedural.support then
            options.recent_support[#options.recent_support+1]=C.copy(message.procedural.support)
        end
        if scene.kind=='chat' and message.kind=='chat' and not message.preview and message.authored==true and
            message.language=='en' and type(message.serial)=='number' and message.serial>0 and stamp>=0 and stamp<=model.last_tick and
            message.procedural and message.procedural.attempt and #options.recent_attempts<6 then
            options.recent_attempts[#options.recent_attempts+1]={token=message.procedural.attempt.token,method=message.procedural.attempt.method}
        end
        -- Sparse learning methods should not be forgotten just because busy
        -- ordinary traffic filled the short variety window. Reuse at most six
        -- displayed methods from this bounded journal, not per-unit memory.
        if scene.kind=='chat' and message.kind=='chat' and not message.preview and message.authored==true and
            message.language=='en' and type(message.serial)=='number' and message.serial>0 and stamp>=0 and stamp<=model.last_tick and
            message.procedural and message.procedural.learning and #options.recent_learning<6 then
            options.recent_learning[#options.recent_learning+1]={method=message.procedural.learning.method}
        end
        -- A queued event may be old when the player first reads its words.
        -- Display novelty uses the same pause-aware clock as delivery. Saved
        -- records have no monotonic stamp and retain the simulation fallback.
        local emitted=message.emitted_wall
        local fresh_display=type(emitted)=='number' and emitted==emitted and
            type(model.diagnostic_wall)=='number' and emitted<=model.diagnostic_wall and
            model.diagnostic_wall-emitted<=120000
        if scene.kind~='mutter' and message.kind==scene.kind and not message.preview and message.authored==true and
            message.language=='en' and type(message.serial)=='number' and message.serial>0 and
            stamp>=0 and stamp<=model.last_tick and (fresh_display or model.last_tick-stamp<=2400) and #options.recent_exchanges<24 and
            type(message.turns)=='table' and #message.turns>=2 then
            options.recent_exchanges[#options.recent_exchanges+1]={template_id=message.template_id,
                first_text=message.turns[1].text,last_text=message.turns[#message.turns].text,
                activity=last_activity(message),same_pair=message.procedural and message.procedural.pair==key,
                procedural_facts=message.procedural and C.copy(message.procedural.facts),
                procedural_conversation=message.procedural and message.procedural.casual and
                    (message.procedural.casual.revision==4 or message.procedural.casual.revision==5) and {revision=message.procedural.casual.revision,mode=message.procedural.casual.mode},
                procedural_learning=message.procedural and message.procedural.learning and
                    {method=message.procedural.learning.method},
                procedural_exchange=message.procedural and message.procedural.exchange and
                    {domain=message.procedural.exchange.domain,issue=message.procedural.exchange.issue,opening=message.procedural.exchange.opening,closing=message.procedural.exchange.closing}}
        end
        if message.kind==scene.kind and not message.preview and message.template_id and
            type(message.participants)=='table' and #message.participants==2 and pair_key(message)==key then
            options.recent_templates[#options.recent_templates+1]=message.template_id
        end
    end
    for _,pending in ipairs(model.queue) do
        if scene.kind=='chat' and pending.scene.kind=='chat' and pending.message.procedural and
            pending.message.procedural.attempt and #options.recent_attempts<8 then
            options.recent_attempts[#options.recent_attempts+1]={token=pending.message.procedural.attempt.token,method=pending.message.procedural.attempt.method}
        end
        if scene.kind=='chat' and pending.scene.kind=='chat' and pending.message.procedural and
            pending.message.procedural.learning and #options.recent_learning<8 then
            options.recent_learning[#options.recent_learning+1]={method=pending.message.procedural.learning.method}
        end
        if scene.kind~='mutter' and pending.scene.kind==scene.kind and #options.recent_exchanges<32 and
            type(pending.message.turns)=='table' and #pending.message.turns>=2 then
            options.recent_exchanges[#options.recent_exchanges+1]={template_id=pending.message.template_id,
                first_text=pending.message.turns[1].text,last_text=pending.message.turns[#pending.message.turns].text,
                activity=last_activity(pending.message),same_pair=pending.pair==key,
                procedural_facts=pending.message.procedural and C.copy(pending.message.procedural.facts),
                procedural_conversation=pending.message.procedural and pending.message.procedural.casual and
                    (pending.message.procedural.casual.revision==4 or pending.message.procedural.casual.revision==5) and {revision=pending.message.procedural.casual.revision,mode=pending.message.procedural.casual.mode},
                procedural_learning=pending.message.procedural and pending.message.procedural.learning and
                    {method=pending.message.procedural.learning.method},
                procedural_exchange=pending.message.procedural and pending.message.procedural.exchange and
                    {domain=pending.message.procedural.exchange.domain,issue=pending.message.procedural.exchange.issue,opening=pending.message.procedural.exchange.opening,closing=pending.message.procedural.exchange.closing}}
        end
        if pending.scene.kind==scene.kind and pending.pair==key and pending.message.template_id then
            options.avoid_templates[pending.message.template_id]=true
        end
    end
    return options
end
local function generate(scene,dialogue,options)
    if scene.kind=='mutter' then return dialogue.generate_mutter(scene) end
    return dialogue.generate(scene,options)
end
local function prune_pair_cooldowns(model,wall)
    for key,stamp in pairs(model.pair_cooldown) do if wall-stamp>=60000 then model.pair_cooldown[key]=nil end end
end
local function prune_queue(model,wall,present,check_repeats)
    for i=#model.queue,1,-1 do
        local pending=model.queue[i]
        local reason=wall-pending.wall>60000 and 'expired' or nil
        if pending.scene.kind=='lecture' and model.lecture_active and not model.lecture_active[C.lecture_key(pending.scene)]then reason='expired'end
        if pending.scene.kind=='teaching' and model.teaching_active and not model.teaching_active[teaching_key(pending.scene)]then reason='expired'end
        if present then for _,p in ipairs(pending.scene.participants) do
            if not present[p.id] then reason='participant_left';break end
        end end
        if reason then
            if reason=='participant_left' then report(model,pending,wall,'dropped',reason)
            elseif wall-pending.wall>60000 then report(model,pending,wall,'expired','deadline')
            else report(model,pending,wall,'dropped','lesson_ended') end
            table.remove(model.queue,i);model.stats.suppressed=model.stats.suppressed+1
            if Q and Q.report_event then Q.report_event(model.diagnostics,pending.message,'dropped_'..reason)end
            diagnostic(model,reason,{scene_key=pending.scene.key,kind=pending.scene.kind,age_ms=wall-pending.wall})
        elseif check_repeats and pending.scene.kind=='mutter' and duplicate_mutter(model,pending.message,wall) then
            report(model,pending,wall,'dropped','repeat_suppressed')
            table.remove(model.queue,i);suppress(model,'repeat_suppressed')
        end
    end
end
local function continued(pending)
    local m=pending.message
    local f=m and m.procedural
    return type(f)=='table' and type(f.previous_serial)=='number' and f.previous_serial>0
end
local function pair_delay(model,pending)
    if pending.scene.kind=='lecture'then return model.pacing=='quiet' and 45000 or 20000 end
    -- An actual continuation may resume after the normal personal interval.
    -- New subjects keep their minute; no participant cooldown is bypassed.
    return continued(pending) and math.min(60000,math.max(45000,model.unit_cooldown)) or 60000
end
local function unit_delay(model,pending)
    if pending.scene.kind=='lecture'then return model.pacing=='quiet' and 45000 or 20000 end
    return pending.scene.kind=='mutter' and model.mutter_cooldown or model.unit_cooldown
end
local function interaction_busy(model,pending)
    local policy=policies[model]
    if not policy or not policy.busy then return false end
    local ok,busy=pcall(policy.busy,pending.scene.participants)
    return ok and busy==true
end
local function personally_ready(model,pending,wall)
    if wall-(model.pair_cooldown[pending.pair] or -math.huge)<pair_delay(model,pending) then return false end
    local delay=unit_delay(model,pending)
    for _,p in ipairs(pending.scene.participants)do
        if wall-(model.cooldown[p.id] or -math.huge)<delay then return false end
    end
    return (pending.scene.kind~='mutter' or wall-model.last_mutter>=model.mutter_interval)
        and not interaction_busy(model,pending)
end
function C.delivery_interval(model,wall)
    local base=model.global_cooldown
    if model.pacing=='quiet' or base<=0 then return base end
    local ready,age=0,0
    for _,p in ipairs(model.queue)do if personally_ready(model,p,wall) then
        ready=ready+1;age=math.max(age,wall-p.wall)
    end end
    -- Only a sustained, eligible backlog can speed up delivery. One message
    -- per flush, with no accumulated burst credit, and normal solo limits.
    if ready>=4 and age>=2*base then
        return math.max(1,math.floor(base*(model.pacing=='lively' and .5 or .75)))
    end
    return base
end
local function pending_reasons(model,pending,wall,interval)
    local delay=unit_delay(model,pending)
    local reasons={}
    if wall-model.last_emit<(interval or model.global_cooldown) then reasons[#reasons+1]='cooldown_global' end
    if wall-(model.pair_cooldown[pending.pair] or -math.huge)<pair_delay(model,pending) then reasons[#reasons+1]='cooldown_pair' end
    for _,p in ipairs(pending.scene.participants) do
        if wall-(model.cooldown[p.id] or -math.huge)<delay then reasons[#reasons+1]='cooldown_unit';break end
    end
    if pending.scene.kind=='mutter' and wall-model.last_mutter<model.mutter_interval then reasons[#reasons+1]='cooldown_mutter' end
    if (#reasons==0 or #reasons==1 and reasons[1]=='cooldown_global') and interaction_busy(model,pending) then
        reasons[#reasons+1]='interaction_busy'
    end
    return reasons
end
local function waited_mutter(model,pending,wall)
    return pending.scene.kind=='mutter' and wall-pending.wall>=model.global_cooldown
end
local function reservable_mutter(model,pending,wall)
    if pending.scene.kind~='mutter' or wall-pending.wall>60000 or
        duplicate_mutter(model,pending.message,wall) then return false end
    for _,reason in ipairs(pending_reasons(model,pending,wall)) do
        if reason~='cooldown_global' then return false end
    end
    return true
end
local function reserved_mutter(model,wall)
    -- Give one due candidate time to age, even when pair traffic fills every
    -- slot. Global pacing may delay delivery; personal/solo pacing still apply.
    for i,pending in ipairs(model.queue) do
        if reservable_mutter(model,pending,wall) then return i end
    end
end
local function shares_participant(a,b)
    for _,p in ipairs(a.participants)do for _,q in ipairs(b.participants)do if p.id==q.id then return true end end end
    return false
end
-- Saved and queued text stays canonical English. Compare what the player would
-- read without depending on speaker names, formatting, or template IDs.
local conversation_text=setmetatable({},{__mode='k'})
local function dialogue_text(message)
    local lines=conversation_text[message]
    if lines then return lines end
    lines={}
    for i,turn in ipairs(message.turns) do
        lines[i]=turn.text:lower():gsub('[%p%c]',' '):gsub('%s+',' '):match('^%s*(.-)%s*$')
    end
    conversation_text[message]=lines
    return lines
end
local function repeats_dialogue(message,other)
    if not other.procedural or other.preview or not other.turns or #other.turns<2 then return false end
    if message.kind=='greeting' or other.kind=='greeting' then
        if message.kind~=other.kind or message.procedural.pair~=other.procedural.pair then return false end
    end
    local previous=dialogue_text(other)
    local current=dialogue_text(message)
    local matched=0
    for i,line in ipairs(current) do
        if line==previous[i] then matched=matched+1 end
    end
    if #current==#previous and matched==#current then return true end
    -- A different closing or opening alone does not make a new exchange.
    -- For lessons and later encounters, a new answer can be the whole point.
    if message.kind=='teaching' or other.kind=='teaching' or
        message.procedural.stage==2 or other.procedural.stage==2 or
        message.procedural.casual and message.procedural.casual.purpose=='share_report' or
        other.procedural.casual and other.procedural.casual.purpose=='share_report' then return false end
    if math.min(#current,#previous)==2 then
        return current[1]==previous[1] and current[2]==previous[2]
    end
    local opening_matches=0
    for i=1,3 do if current[i]==previous[i] then opening_matches=opening_matches+1 end end
    return opening_matches>=2
end
local function duplicate_dialogue(model,message,key,wall)
    if not message or not message.procedural or not message.turns or #message.turns<2 then return false end
    for _,pending in ipairs(model.queue) do
        if repeats_dialogue(message,pending.message) then return true end
    end
    for i=#model.history,1,-1 do
        local old=model.history[i]
        local age=model.last_tick-C.tick(old.year,old.year_tick)
        local emitted=old.emitted_wall
        local just_seen=type(emitted)=='number' and wall>=emitted and wall-emitted<=300000
        local recent_fortress=i>#model.history-48 and (just_seen or age>=0 and age<=8400)
        local recent_pair=age>=0 and age<=16800 and old.procedural and old.procedural.pair==key
        if (recent_fortress or recent_pair) and repeats_dialogue(message,old) then return true end
    end
    return false
end
-- One contested admission per priority class. Do not displace old chat,
-- continuations, reports, teaching, comfort or a reserved solo opportunity.
local function admission(model,scene,message,wall,evict)
    local policy=policies[model]
    if not policy or not policy.pick or model.pacing=='quiet' or #model.queue<2 then return evict end
    local incoming={scene=scene,message=message,pair=pair_key(scene)}
    local _,rank=queue_topic(incoming)
    if evict then
        local _,victim=queue_topic(model.queue[evict])
        if victim<2 then return evict end
    elseif rank<2 or scene.kind~='chat' or not personally_ready(model,incoming,wall) then return end
    local candidate
    for i=#model.queue,1,-1 do
        local p=model.queue[i]
        local topic,other=queue_topic(p)
        if not evict and rank==other then return end
        if not candidate and topic=='chat' and not continued(p) and
            wall-p.wall<2*model.global_cooldown then candidate=i end
    end
    if evict then return candidate or evict end
    if not candidate then return end
    local bids={{priority=1,age=math.floor(wall-model.queue[candidate].wall),ttl=60000},
        {priority=rank,age=0,ttl=60000}}
    local turn=(model.admission_turn or 0)+1
    local ok,i=pcall(policy.pick,bids,turn,0)
    if ok and (i==1 or i==2) then
        model.admission_turn=turn
        if i==2 then return candidate,'priority_admission' end
    end
end
local function queue(model,scene,dialogue,wall)
    if scene.kind=='teaching' and model.teaching_active and not model.teaching_active[teaching_key(scene)]then
        model.stats.suppressed=model.stats.suppressed+1
        diagnostic(model,'expired',{scene_key=scene.key,kind=scene.kind,phase='admission'});return
    end
    if not remember(model,scene.key) then
        if Q then
            model.diagnostic_duplicates=model.diagnostic_duplicates or {}
            if not model.diagnostic_duplicates[scene.key] then
                model.diagnostic_duplicates[scene.key]=true
                diagnostic(model,'duplicate',{scene_key=scene.key,kind=scene.kind})
            end
        end
        return
    end
    -- A pending participant cannot accept another pair. Check before walking
    -- history, resolving continuation candidates and generating unused prose.
    -- Solo replacements are only committed after successful generation.
    local report_opportunity=Q and Q.report_opportunity and Q.report_opportunity(model.diagnostics,scene)
    local replace={}
    if scene.kind~='mutter' then for i,pending in ipairs(model.queue) do
        if shares_participant(scene,pending.scene) then
            if scene.kind~='greeting' and (pending.scene.kind=='mutter' or pending.scene.kind=='greeting') then
                replace[#replace+1]=i
            else
                model.stats.suppressed=model.stats.suppressed+1
                if Q and Q.report_preblocked then Q.report_preblocked(model.diagnostics,report_opportunity)end
                diagnostic(model,'pending_participant',{scene_key=scene.key,kind=scene.kind,pending_key=pending.scene.key})
                return
            end
        end
    end end
    local options=scene.kind~='mutter' and pair_variety(model,scene) or nil
    if options and type(dialogue.context)=='function' then
        local context,reason,memory=dialogue.context(model.history,scene,model.world,model.last_tick)
        options.procedural_context=context
        options.procedural_memory=memory
        if Q and Q.continuation_event then Q.continuation_event(model.diagnostics,scene,reason)end
    end
    local message,reason=generate(scene,dialogue,options)
    local duplicate=false
    local pair=options and pair_key(scene)
    if pair and duplicate_dialogue(model,message,pair,wall) then
        duplicate=true
        local original_report=options.report_selection
        if (scene.kind=='chat' or scene.kind=='comfort') and message.procedural.stage~=2 then
            for attempt=1,2 do
                options.variation_attempt=attempt
                local alternative=generate(scene,dialogue,options)
                if alternative and not duplicate_dialogue(model,alternative,pair,wall) then
                    message=alternative
                    duplicate=false
                    break
                end
            end
        end
        if duplicate then options.report_selection=original_report end
    end
    if report_opportunity and Q and Q.report_selection then Q.report_selection(model.diagnostics,options and options.report_selection,message)end
    if Q and Q.observe_generated then Q.observe_generated(model.diagnostics,options,message)end
    if duplicate then
        report(model,{scene=scene,message=message,wall=wall},wall,'duplicate','repeat_suppressed')
        suppress(model,'repeat_suppressed',{scene_key=scene.key,kind=scene.kind})
        return
    end
    if not message then
        if scene.kind=='lecture' and reason=='lecture_complete'then
            model.lecture_done=model.lecture_done or {};model.lecture_done_order=model.lecture_done_order or {}
            local key=C.lecture_key(scene)
            if not model.lecture_done[key]then model.lecture_done_order[#model.lecture_done_order+1]=key end
            model.lecture_done[key]=true
            while #model.lecture_done_order>64 do model.lecture_done[table.remove(model.lecture_done_order,1)]=nil end
        end
        model.stats.unsupported=model.stats.unsupported+1
        diagnostic(model,'unsupported_template',{scene_key=scene.key,kind=scene.kind,template_reason=reason})
        return
    end
    if scene.kind=='mutter' then
        if duplicate_mutter(model,message,wall) then suppress(model,'repeat_suppressed');return end
        local text,context=mutter_keys(message)
        local count=0
        for _,pending in ipairs(model.queue) do if pending.scene.kind=='mutter' then
            count=count+1
            local pending_text,pending_context=mutter_keys(pending.message)
            if text==pending_text or context==pending_context then suppress(model,'repeat_suppressed');return end
        end end
        if count>=model.max_mutters then suppress(model,'mutter_budget_suppressed');return end
        -- Preserve the more specific repeated-utterance reason above. A solo
        -- with a different circumstance still cannot occupy a busy speaker.
        for _,pending in ipairs(model.queue)do if shares_participant(scene,pending.scene)then
            model.stats.suppressed=model.stats.suppressed+1
            diagnostic(model,'pending_participant',{scene_key=scene.key,kind=scene.kind,pending_key=pending.scene.key});return
        end end
    end
    for i=#replace,1,-1 do
        local removed=table.remove(model.queue,replace[i]);model.stats.suppressed=model.stats.suppressed+1
        report(model,removed,wall,'dropped','participant_replaced')
        diagnostic(model,'pending_participant',{scene_key=removed.scene.key,kind=removed.scene.kind,replaced_by=scene.key})
    end
    if #model.queue>=model.max_queue then
        local reserved=reserved_mutter(model,wall)
        local evict
        if scene.kind~='mutter' and scene.kind~='greeting' then
            for i=#model.queue,1,-1 do
                if model.queue[i].scene.kind=='greeting' then evict=i;break end
            end
            for i=#model.queue,1,-1 do
                if not evict and model.queue[i].scene.kind=='mutter' and i~=reserved then evict=i;break end
            end
            -- Admit the new pair without endlessly displacing the one due solo.
            -- Only the newest waiting pair is sacrificed; older pairs keep order.
            if not evict and reserved then
                for i=#model.queue,1,-1 do
                    if model.queue[i].scene.kind~='mutter' then evict=i;break end
                end
                -- A one-entry queue cannot retain both. Pair priority still wins.
                evict=evict or reserved
            end
            -- Keep one opportunity for an actual follow-up even if a burst of
            -- fresh pairs filled every slot first. Never evict another queued
            -- continuation or the due solo reservation to do this.
            if not evict and continued{message=message} then
                local has_continuation=false
                for _,p in ipairs(model.queue)do if continued(p)then has_continuation=true;break end end
                if not has_continuation then for i=#model.queue,1,-1 do
                    local p=model.queue[i]
                    if p.scene.kind~='mutter' and not continued(p)then evict=i;break end
                end end
            end
        elseif scene.kind=='mutter' and #model.queue>1 and not reserved and reservable_mutter(model,
            {scene=scene,message=message,wall=wall,pair=pair_key(scene)},wall) then
            -- A queue already full of pairs must still admit one due candidate.
            -- It waits normally and cannot reserve a second solo slot.
            for i=#model.queue,1,-1 do
                if model.queue[i].scene.kind~='mutter' then evict=i;break end
            end
        end
        local reason
        evict,reason=admission(model,scene,message,wall,evict)
        if evict then
            local removed=table.remove(model.queue,evict);model.stats.suppressed=model.stats.suppressed+1
            report(model,removed,wall,'dropped',reason or 'evicted_full')
            if Q and Q.report_event then Q.report_event(model.diagnostics,removed.message,'dropped_full_queue')end
            diagnostic(model,'full_queue',{scene_key=removed.scene.key,kind=removed.scene.kind,replaced_by=scene.key})
        end
    end
    if #model.queue>=model.max_queue then
        model.stats.suppressed=model.stats.suppressed+1
        report(model,{scene=scene,message=message,wall=wall},wall,'rejected','queue_full')
        if Q and Q.report_event then Q.report_event(model.diagnostics,message,'rejected_full_queue')end
        diagnostic(model,'full_queue',{scene_key=scene.key,kind=scene.kind});return
    end
    -- Keep the authored text and its exact supporting evidence together.
    message.kind=scene.kind;message.source=C.copy(scene.source);message.year=scene.year;message.year_tick=scene.year_tick
    message.scene_key=scene.key;message.participants=canonical_participants(scene.participants)
    local index=#model.queue+1
    if scene.kind~='greeting' then
        for i,pending in ipairs(model.queue) do
            if pending.scene.kind=='greeting' or scene.kind~='mutter' and pending.scene.kind=='mutter' then
                index=i;break
            end
        end
    end
    model.dispatch_id=(model.dispatch_id or 0)+1
    local entry={scene=C.copy(scene),message=message,wall=wall,pair=pair_key(scene),dispatch_id=model.dispatch_id}
    table.insert(model.queue,index,entry)
    report(model,entry,wall,'queued','admitted')
    model.stats.queued=model.stats.queued+1
    if Q and Q.report_event then Q.report_event(model.diagnostics,message,'queued')end
    diagnostic(model,'queued',{scene_key=scene.key,kind=scene.kind})
end
local function fill_scene(scene,a,b,stamp)
    local result=C.copy(scene)
    result.key=scene.key..'@'..stamp
    result.year=a.year;result.year_tick=a.year_tick
    result.source=result.source or {}
    result.source.emotion_link=scene.kind=='teaching' and 'same_skill_same_tick_inference' or
        (scene.source.method=='reciprocal_relation_contact' or scene.source.method=='reciprocal_social_contact') and 'same_tick_reciprocal_relation_contact_inference' or
        'same_tick_observed_social_scene_inference'
    if scene.source.method=='reciprocal_relation_contact' or scene.source.method=='reciprocal_social_contact' then result.source.identity_explicit=true end
    result.source.emotion_link_inferred=true
    for i,p in ipairs(result.participants) do
        local e=i==1 and a or b
        p.emotion=e.emotion;p.emotion_source=C.copy(e)
    end
    return result
end
local function unique_event(bucket)
    local found,key
    for _,e in ipairs(bucket or {}) do
        local k=signature(e)
        if key and key~=k then return nil end
        found=e;key=k
    end
    return found
end
local function discard_bucket(model,tracked,stamp,by_id,phase)
    local first,second=tracked.scene.participants[1],tracked.scene.participants[2]
    local a,b=unique_event(by_id[first.id]),unique_event(by_id[second.id])
    local conflict=(by_id[first.id] and not a) or (by_id[second.id] and not b)
    diagnostic(model,conflict and 'emotion_conflicting_partner' or 'emotion_missing_partner',
        {scene_key=tracked.scene.key,kind=tracked.scene.kind,stamp=stamp,first_id=first.id,second_id=second.id,
            first_seen=by_id[first.id]~=nil,second_seen=by_id[second.id]~=nil,phase=phase})
end
local function discard_buckets(model,tracked,phase)
    for stamp,by_id in pairs(tracked.buckets) do discard_bucket(model,tracked,stamp,by_id,phase) end
end
function C.diagnostic_snapshot(model)
    -- Reading a report never initializes or changes a hot-upgraded model.
    local result=Q and model.diagnostics and Q.snapshot(model.diagnostics) or
        {total=0,counts={},samples={},suppressed_repeats=0}
    local gauges={active_scenes=0,ended_scenes=0,waiting_scenes=0,waiting_buckets=0,
        missing_partner_buckets=0,conflicting_partner_buckets=0,queue=#model.queue,blocked_queue=0,
        queue_kinds={},blocked_reasons={},report_queue=0,report_blocked_queue=0}
    for _,tracked in pairs(model.scenes) do
        if tracked.ended then gauges.ended_scenes=gauges.ended_scenes+1
        else
            gauges.active_scenes=gauges.active_scenes+1
            if not next(tracked.buckets) then gauges.waiting_scenes=gauges.waiting_scenes+1 end
        end
        local first,second=tracked.scene.participants[1],tracked.scene.participants[2]
        for _,by_id in pairs(tracked.buckets) do
            gauges.waiting_buckets=gauges.waiting_buckets+1
            local a,b=unique_event(by_id[first.id]),unique_event(by_id[second.id])
            local key=((by_id[first.id] and not a) or (by_id[second.id] and not b)) and
                'conflicting_partner_buckets' or 'missing_partner_buckets'
            gauges[key]=gauges[key]+1
        end
    end
    local delivery_interval=model.diagnostic_wall and C.delivery_interval(model,model.diagnostic_wall)
    for _,pending in ipairs(model.queue) do
        local kind=pending.scene.kind;gauges.queue_kinds[kind]=(gauges.queue_kinds[kind] or 0)+1
        local report=Q and Q.is_report and Q.is_report(pending.message)
        if report then gauges.report_queue=gauges.report_queue+1 end
        local reasons=model.diagnostic_wall and pending_reasons(model,pending,model.diagnostic_wall,delivery_interval) or pending.block_reasons or {}
        if #reasons>0 then gauges.blocked_queue=gauges.blocked_queue+1;if report then gauges.report_blocked_queue=gauges.report_blocked_queue+1 end end
        for _,reason in ipairs(reasons) do
            gauges.blocked_reasons[reason]=(gauges.blocked_reasons[reason] or 0)+1
        end
    end
    result.gauges=gauges
    return result
end
local function invalid_scene_token(scene,index)
    if type(scene)~='table' then return 'entry|'..index..'|'..type(scene) end
    local source=type(scene.source)=='table' and scene.source or {}
    local ids={}
    for _,p in ipairs(type(scene.participants)=='table' and scene.participants or {}) do
        ids[#ids+1]=type(p)=='table' and tostring(p.id) or type(p)
    end
    return table.concat({tostring(scene.key),tostring(scene.kind),tostring(source.method),table.concat(ids,':')},'|')
end
function C.step(model,snapshot,dialogue,wall)
    wall=wall or 0
    local advanced=model.world~=snapshot.world or model.last_tick~=snapshot.tick
    if model.world and (model.world~=snapshot.world or snapshot.tick<model.last_tick) then
        C.clear_queue(model,'timeline_reset')
        local fresh=C.new(model)
        for k in pairs(model) do model[k]=nil end
        for k,v in pairs(fresh) do model[k]=v end
    end
    C.init_diagnostics(model)
    model.lecture_active={};model.teaching_active={};local lecture_teachers={}
    for _,s in ipairs(snapshot.scenes or {})do if s.kind=='teaching' and C.valid_scene(s)then model.teaching_active[teaching_key(s)]=true end end
    for _,s in ipairs(snapshot.scenes or {})do if s.kind=='lecture' and C.valid_scene(s)then
        lecture_teachers[s.teacher_id]=(lecture_teachers[s.teacher_id] or 0)+1
    end end
    for _,s in ipairs(snapshot.scenes or {})do if s.kind=='lecture' and C.valid_scene(s) and lecture_teachers[s.teacher_id]==1 then model.lecture_active[C.lecture_key(s)]=true end end
    model.lecture_clocks=model.lecture_clocks or {};model.lecture_done=model.lecture_done or {};model.lecture_started=model.lecture_started or {}
    for key in pairs(model.lecture_clocks)do if not model.lecture_active[key]then model.lecture_clocks[key]=nil;model.lecture_started[key]=nil end end
    model.diagnostic_wall=wall
    if advanced then
        -- Admission must not lose a fresh scene to an entry that the same poll
        -- would discard during delivery. The caller keeps paused polls silent.
        prune_queue(model,wall,snapshot.present,false)
        prune_pair_cooldowns(model,wall)
    end
    local first=not model.initialized
    local previous=model.last_tick or snapshot.tick
    if Q and Q.observe_scan then Q.observe_scan(model.diagnostics,snapshot.tick)end
    model.world=snapshot.world;model.last_tick=snapshot.tick;model.stats.polls=model.stats.polls+1
    local active={};local pair_count,mutters,lectures=0,0,0
    local unique,conflicts={},{}
    local diagnostic_scenes={}
    local old_diagnostic_scenes=model.diagnostic_scenes or {}
    for i,scene in ipairs(snapshot.scenes or {}) do
        if C.valid_scene(scene) then
            if unique[scene.key] and scene_signature(unique[scene.key])~=scene_signature(scene) then conflicts[scene.key]=true end
            unique[scene.key]=scene
        elseif Q then
            local token=invalid_scene_token(scene,i);diagnostic_scenes[token]=true
            if not old_diagnostic_scenes[token] then
                diagnostic(model,'scene_invalid',{scene_key=type(scene)=='table' and scene.key or nil,
                    kind=type(scene)=='table' and scene.kind or nil})
            end
        end
    end
    for _,scene in pairs(unique) do
        if not conflicts[scene.key] then
            active[scene.key]=true
            if scene.kind=='lecture'then
                lectures=lectures+1
                local key=C.lecture_key(scene);local last=model.lecture_clocks[key]
                if model.lecture_active[key]then
                    if not last then model.lecture_clocks[key]=snapshot.tick end
                    if not first and advanced and (not model.lecture_started[key] or last and snapshot.tick-last>=60) and not model.lecture_done[key]then
                        local prepared=C.copy(scene);prepared.key=scene.class_key..'@'..snapshot.tick
                        prepared.year=snapshot.year;prepared.year_tick=snapshot.year_tick
                        queue(model,prepared,dialogue,wall);model.lecture_clocks[key]=snapshot.tick;model.lecture_started[key]=true
                    end
                end
            elseif scene.kind=='mutter' then
                mutters=mutters+1
                if first then remember(model,scene.key) else queue(model,scene,dialogue,wall) end
            else
                pair_count=pair_count+1
                local tracked=model.scenes[scene.key]
                if not tracked or tracked.ended or tracked.signature~=scene_signature(scene) then
                    if tracked then discard_buckets(model,tracked,'scene_replaced') end
                    tracked={scene=C.copy(scene),lower=previous,buckets={},signature=scene_signature(scene)};model.scenes[scene.key]=tracked
                end
                tracked.scene=C.copy(scene);tracked.last_seen=snapshot.tick;tracked.ended=nil
            end
        end
    end
    for key in pairs(conflicts) do
        local token='conflict|'..tostring(key);diagnostic_scenes[token]=true
        if not old_diagnostic_scenes[token] then diagnostic(model,'scene_ambiguous',{scene_key=key}) end
        if model.scenes[key] then discard_buckets(model,model.scenes[key],'scene_ambiguous') end
        model.scenes[key]=nil
    end
    if Q then model.diagnostic_scenes=diagnostic_scenes end
    for key,tracked in pairs(model.scenes) do
        local departed=false
        if snapshot.present then for _,p in ipairs(tracked.scene.participants) do
            if not snapshot.present[p.id] then departed=true;break end
        end end
        if not active[key] and not tracked.ended then tracked.ended=snapshot.tick end
        if departed or snapshot.tick-(tracked.ended or tracked.last_seen)>1200 then
            discard_buckets(model,tracked,departed and 'participant_left' or 'scene_expired');model.scenes[key]=nil
        end
    end
    local fresh={}
    for id,events in pairs(snapshot.emotions or {}) do fresh[id]=new_emotions(model,id,events) end
    if not first then
        for id,events in pairs(fresh) do for _,e in ipairs(events) do
            local candidates={}
            for _,tracked in pairs(model.scenes) do
                local limit=tracked.ended or snapshot.tick
                if snapshot.tick-C.tick(e.year,e.year_tick)<=1200 and suitable(tracked.scene,id,e,tracked.lower,limit) then candidates[#candidates+1]=tracked end
            end
            if #candidates==1 then
                local tracked=candidates[1];local stamp=C.tick(e.year,e.year_tick)
                local by_id=tracked.buckets[stamp] or {};tracked.buckets[stamp]=by_id
                by_id[id]=by_id[id] or {};by_id[id][#by_id[id]+1]=C.copy(e)
            elseif #candidates>1 then
                model.stats.ambiguous=model.stats.ambiguous+1
                diagnostic(model,'emotion_multiple_scene',{unit_id=id,stamp=C.tick(e.year,e.year_tick),thought=e.thought,candidates=#candidates})
            elseif social_thoughts[e.thought] then
                diagnostic(model,'emotion_no_scene',{unit_id=id,stamp=C.tick(e.year,e.year_tick),thought=e.thought})
            end
        end end
        for _,tracked in pairs(model.scenes) do
            for stamp,by_id in pairs(tracked.buckets) do
                local pa,pb=tracked.scene.participants[1],tracked.scene.participants[2]
                local a,b=unique_event(by_id[pa.id]),unique_event(by_id[pb.id])
                if snapshot.tick-stamp>1200 then
                    discard_bucket(model,tracked,stamp,by_id,'emotion_expired');tracked.buckets[stamp]=nil
                elseif a and b then queue(model,fill_scene(tracked.scene,a,b,stamp),dialogue,wall);tracked.buckets[stamp]=nil end
            end
        end
    end
    for id in pairs(model.units) do if snapshot.present and not snapshot.present[id] then model.units[id]=nil;model.cooldown[id]=nil end end
    model.initialized=true;model.stats.scenes=pair_count+mutters+lectures;model.stats.pairs=pair_count;model.stats.mutters=mutters;model.stats.lectures=lectures
end
local function personal_topic(m)
    return m and (m.template_id=='procedural-everyday-interest' or m.template_id=='procedural-everyday-condition'
        or m.template_id=='procedural-everyday-practice')
end
local function recently_personal(history)
    for i=#history,math.max(1,#history-2),-1 do
        if personal_topic(history[i]) then return true end
    end
    return false
end
local function recently_practiced(history)
    for i=#history,math.max(1,#history-2),-1 do
        if history[i].template_id=='procedural-everyday-practice' then return true end
    end
    return false
end
-- The shared arbiter only sees numeric bids for *one* ordinary slot. Retain
-- the local result if the library is absent, stale or rejects a request.
local function arbitrate(model,wall,interval,base,fallback)
    local policy=policies[model]
    if not policy or not policy.pick or model.pacing=='quiet' or not base then return fallback end
    local front=model.queue[base]
    if front.scene.kind~='chat' or continued(front) or Q and Q.is_report and Q.is_report(front.message) then
        return fallback
    end
    local rows,indices={},{}
    local function add(i,priority)
        local age=math.floor(wall-model.queue[i].wall)
        rows[#rows+1]={age=age,ttl=60000,priority=priority}
        indices[#indices+1]=i
    end
    local _,priority=queue_topic(front)
    add(base,priority)
    local ahead=1
    for i=base+1,#model.queue do
        local p=model.queue[i]
        if #p.block_reasons==0 then
            local age=wall-p.wall
            if personal_topic(p.message) and age>=2*model.global_cooldown then
                local _,rank=queue_topic(p)
                -- Two intervening reserved turns can otherwise push rare skill
                -- conversations past their minute. Keep promotions per family
                -- bounded even if many different pairs qualify at once.
                local risk=age+(ahead+(rank==3 and 2 or 0))*interval>60000
                if risk and ((rank==3 and not recently_practiced(model.history)) or
                    (rank==2 and not recently_personal(model.history))) then add(i,rank) end
            end
            ahead=ahead+1
        end
    end
    if #rows<2 then return fallback end
    local turn=(model.dispatch_turn or 0)+1
    local ok,i,why=pcall(policy.pick,rows,turn,interval)
    if ok and indices[i] then return indices[i],why,turn end
    return fallback
end
function C.flush(model,wall,present,prepare_message)
    wall=wall or 0
    C.init_diagnostics(model)
    model.diagnostic_wall=wall
    -- Keep repeat memory bounded to the longest selectable profile window.
    for _,map in ipairs{model.recent_mutter_text,model.recent_mutter_context} do
        for key,stamp in pairs(map) do if wall-stamp>=900000 then map[key]=nil end end
    end
    prune_queue(model,wall,present,true)
    prune_pair_cooldowns(model,wall)
    -- Block reasons belong to each bounded pending item, rather than a log of
    -- frames. Each reason is counted once even when delivery is checked often.
    local interval=C.delivery_interval(model,wall)
    local ahead,at_risk=0,nil
    local first_ready,waiting_mutter,continuation,classroom_first,ordinary_ready,waiting_report,ordinary_nonreport
    for i,pending in ipairs(model.queue) do
        local reasons=pending_reasons(model,pending,wall,interval)
        if #reasons>0 then pending.last_blocked=reasons[#reasons] end
        pending.block_reason=reasons[1];pending.block_reasons=reasons
        pending.blocked_once=pending.blocked_once or {}
        for _,reason in ipairs(reasons) do if not pending.blocked_once[reason] then
            pending.blocked_once[reason]=true
            if Q and Q.report_event then Q.report_event(model.diagnostics,pending.message,'blocked_'..reason)end
            diagnostic(model,reason,{scene_key=pending.scene.key,kind=pending.scene.kind})
        end end
        if #reasons==0 then
            -- Only change the FIFO tie-breaker. Estimate expiry using slots
            -- already ready ahead of this one. Never create a new slot.
            if not at_risk and model.pacing~='quiet' and ahead>0 and personal_topic(pending.message)
                and not personal_topic(model.queue[first_ready].message)
                and wall-pending.wall>=2*model.global_cooldown and wall-pending.wall+ahead*interval>60000
                and not recently_personal(model.history) then at_risk=i end
            ahead=ahead+1
            first_ready=first_ready or i
            if not continuation and continued(pending) then continuation=i end
            if not waiting_mutter and waited_mutter(model,pending,wall) then waiting_mutter=i end
            if pending.scene.kind=='lecture' and pending.message.procedural.lecture.phase==1 then
                classroom_first=classroom_first or i
            elseif pending.scene.kind~='lecture' then
                ordinary_ready=ordinary_ready or i
                if Q and Q.is_report and Q.is_report(pending.message)then
                    if wall-pending.wall>=2*model.global_cooldown then waiting_report=waiting_report or i end
                else ordinary_nonreport=ordinary_nonreport or i end
            end
        end
    end
    -- Dialogue normally leads. A due solo that has waited a whole delivery
    -- interval receives one slot, with every existing eligibility check intact.
    -- A continuation can precede a young new subject. An older one gets one
    -- turn even under a sustained aged backlog, followed by an aged FIFO pair.
    -- Thus incoming continuations cannot starve ordinary pairs or due solos.
    local aged=first_ready and wall-model.queue[first_ready].wall>=4*model.global_cooldown
    local urgent=continuation and wall-model.queue[continuation].wall>=2*model.global_cooldown
    local last=model.history[#model.history]
    local previous_continuation=last and continued{message=last}
    -- A live class can end before an ordinary FIFO backlog clears. Its first
    -- useful paragraph gets one eligible slot, never bypassing pacing or a due
    -- solo. Between classroom entries, yield a slot to ready ordinary traffic.
    -- A rare, dated report should receive one turn before a full FIFO backlog
    -- expires it. Only already-ready reports qualify after two base intervals.
    -- Due solos keep priority; classrooms retain their first/ordinary rotation.
    -- After a report, yield to another ready ordinary exchange if one exists.
    local after_report=last and Q and Q.is_report and Q.is_report(last) and ordinary_nonreport
    local after_classroom=last and last.kind=='lecture' and ordinary_ready
    local index,choice,turn
    local ordinary
    if waiting_mutter then index=waiting_mutter
    elseif after_report then ordinary=after_report
    elseif after_classroom then index,ordinary=waiting_report,ordinary_ready
    else
        index=classroom_first or waiting_report or ((not aged or urgent and not previous_continuation) and continuation)
        ordinary=first_ready
    end
    if not index then
        index,choice,turn=arbitrate(model,wall,interval,ordinary,at_risk or ordinary)
    end
    if not index then return end
    if prepare_message then
        local ready=prepare_message(model.queue[index])
        if ready==nil then return end
        if not ready then report(model,table.remove(model.queue,index),wall,'failed','preparation');return end
    end
    local pending=table.remove(model.queue,index)
    if turn then model.dispatch_turn=turn end
    if index==waiting_report and index~=first_ready and Q and Q.report_event then Q.report_event(model.diagnostics,pending.message,'fair_turns')end
    model.serial=model.serial+1;local msg=pending.message;msg.serial=model.serial;msg.emitted_wall=wall
    if pending.scene.kind=='mutter' then
        local text,context=mutter_keys(msg)
        model.recent_mutter_text[text]=wall;model.recent_mutter_context[context]=wall
        model.last_mutter=wall
    end
    model.history[#model.history+1]=msg
    if #model.history>model.max_history then table.remove(model.history,1) end
    for _,p in ipairs(pending.scene.participants) do model.cooldown[p.id]=wall end
    model.pair_cooldown[pending.pair]=wall;model.last_emit=wall;model.stats.emitted=model.stats.emitted+1
    report(model,pending,wall,'delivered',choice or (index==at_risk and 'local_priority' or 'local_order'))
    diagnostic(model,'emitted',{scene_key=pending.scene.key,kind=pending.scene.kind,serial=msg.serial})
    if interval<model.global_cooldown then diagnostic(model,'backlog_delivery',{interval_ms=interval,age_ms=wall-pending.wall})end
    if Q and Q.observe_emitted then Q.observe_emitted(model.diagnostics,msg,wall-pending.wall)end
    return msg
end
function C.preview(snapshot,dialogue)
    local result={}
    local counts={}
    for _,scene in ipairs(snapshot.scenes or {}) do
        if C.valid_scene(scene) and scene.kind~='mutter' then
            for _,p in ipairs(scene.participants) do
                local key=p.id..':'..scene.kind..':'..(scene.skill_id or '')
                counts[key]=(counts[key] or 0)+1
            end
        end
    end
    for _,scene in ipairs(snapshot.scenes or {}) do
        if C.valid_scene(scene) then
            local prepared
            if scene.kind=='mutter' or scene.kind=='lecture' then prepared=C.copy(scene)
            else
                local p,q=scene.participants[1],scene.participants[2]
                local unique=counts[p.id..':'..scene.kind..':'..(scene.skill_id or '')]==1 and counts[q.id..':'..scene.kind..':'..(scene.skill_id or '')]==1
                if unique then
                    local stamps={}
                    for _,person in ipairs(scene.participants) do
                        for _,e in ipairs((snapshot.emotions or {})[person.id] or {}) do
                            if suitable(scene,person.id,e,snapshot.tick-1200,snapshot.tick) then
                                local t=C.tick(e.year,e.year_tick);stamps[t]=stamps[t] or {}
                                stamps[t][person.id]=stamps[t][person.id] or {};table.insert(stamps[t][person.id],e)
                            end
                        end
                    end
                    local newest=-math.huge
                    for t,by_id in pairs(stamps) do
                        local a,b=unique_event(by_id[p.id]),unique_event(by_id[q.id])
                        if a and b and t>newest then prepared=fill_scene(scene,a,b,t);newest=t end
                    end
                end
            end
            if prepared then
                local message=generate(prepared,dialogue)
                if message then
                    message.kind=prepared.kind;message.source=C.copy(prepared.source);message.participants=canonical_participants(prepared.participants)
                    message.year=prepared.year;message.year_tick=prepared.year_tick;message.preview=true;message.scene_key=prepared.key
                    result[#result+1]=message
                end
            end
        end
    end
    table.sort(result,function(a,b)
        -- Two-person dialogue leads the preview; actual solo utterances follow.
        if (a.kind=='mutter')~=(b.kind=='mutter') then return a.kind=='mutter' end
        return C.tick(a.year,a.year_tick)<C.tick(b.year,b.year_tick)
    end)
    return result
end
function C.wrap(text,limit)
    -- Native DF text uses one CP437 byte per cell. Prefer word boundaries.
    limit=math.max(4,math.floor(limit));local lines={}
    for paragraph in (text..'\n'):gmatch('(.-)\n') do
        while #paragraph>limit do
            local cut
            for i=1,limit+1 do if paragraph:sub(i,i)==' ' then cut=i end end
            if cut and cut>1 then
                lines[#lines+1]=paragraph:sub(1,cut-1)
                paragraph=paragraph:sub(cut+1)
            else
                lines[#lines+1]=paragraph:sub(1,limit)
                paragraph=paragraph:sub(limit+1)
            end
        end
        lines[#lines+1]=paragraph
    end
    return lines
end
return C
