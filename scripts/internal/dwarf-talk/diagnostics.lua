--@ module = true
-- Bounded, pure collector diagnostics. Never stores DF objects or changes evidence.
local Q={}
diagnostics=Q
local REASONS={
    'scene_invalid','scene_ambiguous','emotion_no_scene','emotion_multiple_scene',
    'emotion_missing_partner','emotion_conflicting_partner','unsupported_template',
    'duplicate','repeat_suppressed','pending_participant','full_queue','expired',
    'participant_left','cooldown_global','cooldown_unit','cooldown_pair',
    'cooldown_mutter','mutter_budget','queued','emitted','backlog_delivery','interaction_busy',
}
local known={}
Q.reasons={}
for i,reason in ipairs(REASONS) do known[reason]=true;Q.reasons[i]=reason end
local MAX_INTEGER=9007199254740991
local function finite(value)
    return type(value)=='number' and value==value and value~=math.huge and value~=-math.huge
end
local function increment(value)
    return math.min((value or 0)+1,MAX_INTEGER)
end
local function limit(value,default)
    if not finite(value) then return default end
    return math.max(0,math.min(200,math.floor(value)))
end
local function clean(value,depth,path,budget)
    local kind=type(value)
    if kind=='string' then return value:sub(1,512) end
    if kind=='boolean' or (kind=='number' and finite(value)) then return value end
    if kind~='table' or depth>=3 or path[value] then return nil end
    path[value]=true
    local result,inspected={},0
    -- Sixteen entries across the whole detail, not sixteen per nested table.
    -- Use next so a source table cannot provide an unbounded __pairs iterator.
    for key,child in next,value do
        inspected=inspected+1
        if inspected>32 or budget.left<=0 then break end
        local valid_key=(type(key)=='string' and #key<=512) or finite(key)
        if valid_key then
            budget.left=budget.left-1
            local copied=clean(child,depth+1,path,budget)
            if copied~=nil then result[key]=copied end
        end
    end
    path[value]=nil
    return result
end
local function detail_copy(value)
    return clean(value,0,{},{left=16})
end
local function valid(log,reason)
    if type(log)~='table' or log._diagnostics~=true then return false,'invalid_log' end
    if not known[reason] then return false,'unknown_reason' end
    return true
end
function Q.new(options)
    options=options or {}
    local log={_diagnostics=true,limit=limit(options.limit,80),once_limit=limit(options.once_limit,80),
        total=0,counts={},samples={},suppressed_repeats=0,once={},once_order={}}
    for _,reason in ipairs(REASONS) do log.counts[reason]=0 end
    return log
end
function Q.record(log,reason,detail)
    local ok,err=valid(log,reason)
    if not ok then return false,err end
    log.total=increment(log.total)
    log.counts[reason]=increment(log.counts[reason])
    if log.limit>0 then
        log.samples[#log.samples+1]={ordinal=log.total,reason=reason,detail=detail_copy(detail)}
        while #log.samples>log.limit do table.remove(log.samples,1) end
    end
    return true
end
function Q.record_once(log,token,reason,detail)
    local ok,err=valid(log,reason)
    if not ok then return false,err end
    local token_type=type(token)
    if not ((token_type=='string' and #token>0 and #token<=512) or finite(token)) then
        return false,'invalid_token'
    end
    local key=reason..'|'..token_type..'|'..tostring(token)
    if log.once[key] then
        log.suppressed_repeats=increment(log.suppressed_repeats)
        return false,'repeat'
    end
    if log.once_limit>0 then
        log.once[key]=true;log.once_order[#log.once_order+1]=key
        while #log.once_order>log.once_limit do
            log.once[table.remove(log.once_order,1)]=nil
        end
    end
    return Q.record(log,reason,detail)
end
local report_keys={'opportunities','selection_attempts','available_candidates','eligible_encounters','eligible_candidates',
    'selected','generated','queued','displayed','preblocked_pending_participant','unusable','mood_filtered','recent_filtered',
    'other_topic','continuation_priority','generation_failed','rejected_full_queue','dropped_expired','dropped_participant_left',
    'dropped_full_queue','blocked_cooldown_global','blocked_cooldown_unit','blocked_cooldown_pair','fair_turns',
    'blocked_interaction_busy'}
local report_events={queued=true,displayed=true,rejected_full_queue=true,dropped_expired=true,dropped_participant_left=true,
    dropped_full_queue=true,blocked_cooldown_global=true,blocked_cooldown_unit=true,blocked_cooldown_pair=true,
    blocked_interaction_busy=true,fair_turns=true}
local function report_flow(log)
    if type(log)~='table' or log._diagnostics~=true then return end
    if not log.report_flow then local c={};for _,k in ipairs(report_keys)do c[k]=0 end;log.report_flow={counts=c}end
    return log.report_flow
end
local function report_add(f,key,n)f.counts[key]=math.min(MAX_INTEGER,(f.counts[key] or 0)+(n or 1))end
local function report_message(m)
    local p=type(m)=='table' and m.procedural;local c=type(p)=='table' and p.casual
    return type(m)=='table' and not m.preview and m.kind=='chat' and type(c)=='table' and c.schema==1 and c.purpose=='share_report'
end
Q.is_report=report_message
-- Counts are session-only. One opportunity is an admitted, previously unseen
-- encounter with an already collected report, not another frame of scanning.
function Q.report_opportunity(log,scene)
    if type(scene)~='table' or scene.preview or scene.kind~='chat' or scene.verified~=true then return false end
    for _,p in ipairs(scene.participants or {})do
        local n=type(p)=='table' and p.news
        if type(n)=='table' and type(n.entries)=='table' and #n.entries>0 then
            local f=report_flow(log);if f then report_add(f,'opportunities');return true end
        end
    end
    return false
end
function Q.report_preblocked(log,opportunity)
    if opportunity then local f=report_flow(log);if f then report_add(f,'preblocked_pending_participant')end end
end
function Q.report_selection(log,trace,message)
    local f=report_flow(log);if not f then return end
    report_add(f,'selection_attempts')
    local function count(v)return finite(v) and v%1==0 and v>=0 and v<=4 end
    if type(trace)~='table' or not count(trace.available) or not count(trace.eligible) or
        not count(trace.mood_filtered) or not count(trace.recent_filtered)then report_add(f,'unusable');return end
    report_add(f,'available_candidates',trace.available);report_add(f,'eligible_candidates',trace.eligible)
    if trace.eligible>0 then report_add(f,'eligible_encounters')end
    if trace.selected==true then
        report_add(f,'selected')
        report_add(f,report_message(message) and 'generated' or 'generation_failed')
    elseif trace.available==0 then report_add(f,'unusable')
    elseif trace.eligible==0 then report_add(f,trace.mood_filtered>0 and 'mood_filtered' or 'recent_filtered')
    else report_add(f,trace.continuation==true and 'continuation_priority' or 'other_topic')end
end
function Q.report_event(log,message,event)
    if not report_events[event] or not report_message(message)then return end
    local f=report_flow(log);if f then report_add(f,event)end
end
local continuation_keys={'eligible','eligible_eased','eligible_after_other_topic','no_previous_pair','closed_subject','expired','too_soon','same_scene','fact_unavailable','changed_plan_basis','invalid_history','outside_scope','invalid_time','dependency_unavailable'}
local continuation_known={};for _,key in ipairs(continuation_keys)do continuation_known[key]=true end
function Q.continuation_event(log,scene,reason)
    if type(log)~='table' or not log._diagnostics or type(scene)~='table' or scene.kind~='chat' or scene.preview or not continuation_known[reason]then return end
    log.continuation_flow=log.continuation_flow or {counts={}}
    local c=log.continuation_flow.counts;c[reason]=increment(c[reason])
end
function Q.snapshot(log)
    if type(log)~='table' or log._diagnostics~=true then return nil,'invalid_log' end
    local result={total=log.total,limit=log.limit,once_limit=log.once_limit,
        counts={},samples={},suppressed_repeats=log.suppressed_repeats}
    for _,reason in ipairs(REASONS) do result.counts[reason]=log.counts[reason] end
    for i,sample in ipairs(log.samples) do
        result.samples[i]={ordinal=sample.ordinal,reason=sample.reason,detail=detail_copy(sample.detail)}
    end
    if log.observation then
        local o=log.observation
        result.observation={counts={},by_kind={},recent_pair_count=#o.order,recent_pair_limit=64,
            simulated_ticks=o.simulated_ticks,first_tick=o.first_tick,last_tick=o.last_tick}
        for k,v in pairs(o.counts)do result.observation.counts[k]=v end
        for k,v in pairs(o.by_kind)do result.observation.by_kind[k]=v end
        result.observation.continuation_outcomes={}
        for k,v in pairs(o.continuation_outcomes or {})do result.observation.continuation_outcomes[k]=v end
    end
    if log.report_flow then
        result.report_flow={counts={}}
        for _,key in ipairs(report_keys)do result.report_flow.counts[key]=log.report_flow.counts[key] or 0 end
    end
    if log.continuation_flow then
        result.continuation_flow={counts={}}
        for _,key in ipairs(continuation_keys)do result.continuation_flow.counts[key]=log.continuation_flow.counts[key] or 0 end
    end
    return result
end
local function observation(log)
    if type(log)~='table' or not log._diagnostics then return nil end
    if not log.observation then log.observation={counts={scans=0,generated=0,contexts_offered=0,
        continuations_generated=0,contexts_not_applied=0,displayed=0,flow_displayed=0,continuations_displayed=0,
        completed=0,refused=0,same_pair_same_template=0,same_pair_same_fingerprint=0,
        consecutive_same_fingerprint=0,max_queue_wait_ms=0,semantic_proposals=0,same_pair_same_proposal=0,
        same_pair_reworded_proposal=0,same_pair_new_response=0,same_pair_new_issue=0,
        casual_displayed=0,casual_preferences=0,casual_wishes=0,casual_reports=0,casual_experiences=0,casual_trades=0,desire_displayed=0,desire_eased=0,desire_paused=0,desire_generated=0,desire_follow_generated=0,desire_follow_displayed=0,
        lived_generated=0,lived_displayed=0,lived_focused=0,lived_listener_need=0,lived_shared=0,
        recall_generated=0,recall_displayed=0,recall_steady=0,recall_shifted=0,recall_pressured=0,recall_lighter=0,recall_eased=0,recall_quiet=0,
        situated_generated=0,situated_displayed=0,situated_owned_need=0,situated_occupation=0,situated_known_relation=0},by_kind={},pairs={},order={},simulated_ticks=0}end
    return log.observation
end
local function add(o,key)o.counts[key]=increment(o.counts[key])end
function Q.observe_scan(log,tick)
    if not finite(tick) or tick<0 or tick%1~=0 then return end
    local o=observation(log);if not o then return end
    if o.last_tick and tick<=o.last_tick then return end
    if o.last_tick then o.simulated_ticks=math.min(MAX_INTEGER,o.simulated_ticks+tick-o.last_tick)end
    o.first_tick=o.first_tick or tick;o.last_tick=tick;add(o,'scans')
end
function Q.observe_generated(log,options,message)
    local o=observation(log);if not o then return end
    if message then add(o,'generated')end
    local ordinary=type(message)=='table' and not message.preview and message.kind=='chat' and type(message.procedural)=='table' and message.procedural.casual
    if type(ordinary)=='table' and ordinary.revision==5 then add(o,'situated_generated')end
    if type(message)=='table' and not message.preview and message.kind=='chat' and type(message.procedural)=='table' and
        type(message.procedural.lived)=='table' and (message.procedural.lived.schema==1 or message.procedural.lived.schema==2) then
        add(o,'lived_generated');if type(message.procedural.lived.recall)=='table'then add(o,'recall_generated')end
    end
    if type(message)=='table' and not message.preview and message.kind=='chat' and type(message.procedural)=='table' and
        type(message.procedural.desire)=='table' and message.procedural.desire.schema==1 then
        add(o,'desire_generated');if message.procedural.previous_serial then add(o,'desire_follow_generated')end
    end
    if type(options)=='table' and (options.flow_context or options.branch_context or options.continuity or options.procedural_context) then
        add(o,'contexts_offered')
        local f=message and (message.flow or message.branch or message.continuity or message.procedural)
        local outcome
        if type(f)=='table' and f.previous_serial then add(o,'continuations_generated')
            outcome='applied'
        else
            add(o,'contexts_not_applied')
            outcome=not message and 'unsupported' or message.relationship_wording and 'relationship_priority' or
                message.preference_wording and 'preference_priority' or options.procedural_context and 'no_compatible_procedural' or options.flow_context and 'no_compatible_flow' or 'legacy_context_unused'
        end
        o.continuation_outcomes=o.continuation_outcomes or {}
        o.continuation_outcomes[outcome]=increment(o.continuation_outcomes[outcome])
    end
end
local observed_kinds={lecture=true,chat=true,comfort=true,discussion=true,argument=true,teaching=true,greeting=true,farewell=true,mutter=true}
local proposal_domains={wood=true,stone=true,metal=true,cloth=true,pottery=true,company=true,rest=true}
local function proposal(message,p)
    local meta=type(message.procedural)=='table' and message.procedural
    local e=meta and meta.exchange
    local c=type(e)=='table' and e.context
    if message.kind~='chat' or type(e)~='table' or e.schema~=1 or not proposal_domains[e.domain] or
        (e.revision~=nil and e.revision~=2 and e.revision~=3 and e.revision~=4 and e.revision~=5) or
        (e.issue~=1 and e.issue~=2) or type(c)~='table' or (c.owner~=p[1].id and c.owner~=p[2].id)then return end
    local subject=e.domain..':'..c.owner
    local response=(e.revision==3 or e.revision==4 or e.revision==5) and e.intent or e.reaction
    if e.revision==2 and response=='question'then response='follow'end
    if type(response)~='string' or #response>32 then return end
    return subject,subject..':'..e.issue,response
end
function Q.observe_emitted(log,message,wait)
    if type(message)~='table' or message.preview or not observed_kinds[message.kind] or
        type(message.turns)~='table' or #message.turns<1 or #message.turns>8 then return end
    local o=observation(log);if not o then return end
    local hash=5381
    for _,turn in ipairs(message.turns)do
        if type(turn.text)~='string' or #turn.text>2048 then return end
        for i=1,#turn.text do hash=(hash*33+turn.text:byte(i))%2147483647 end
        hash=(hash*33)%2147483647
    end
    local fingerprint=message.kind..':'..hash
    add(o,'displayed');o.by_kind[message.kind]=increment(o.by_kind[message.kind])
    Q.report_event(log,message,'displayed')
    local casual=type(message.procedural)=='table' and message.procedural.casual
    if message.kind=='chat' and type(casual)=='table' and casual.schema==1 and
        (casual.purpose=='share_liking' or casual.purpose=='share_wish' or casual.purpose=='share_report' or casual.purpose=='share_experience' or casual.purpose=='share_trade')then
        add(o,'casual_displayed');add(o,({share_liking='casual_preferences',share_wish='casual_wishes',share_report='casual_reports',
            share_experience='casual_experiences',share_trade='casual_trades'})[casual.purpose])
        if casual.revision==5 then
            add(o,'situated_displayed');if casual.focus then add(o,'situated_owned_need')end
            if type(casual.viewpoint)=='table' and casual.viewpoint.occupation then add(o,'situated_occupation')end
            if casual.relation~='unspecified' then add(o,'situated_known_relation')end
        end
    end
    local desire=type(message.procedural)=='table' and message.procedural.desire
    if message.kind=='chat' and type(desire)=='table' and desire.schema==1 then
        add(o,'desire_displayed');if desire.mode=='eased'then add(o,'desire_eased')elseif desire.mode=='pause'then add(o,'desire_paused')end
        if message.procedural.previous_serial then add(o,'desire_follow_displayed')end
    end
    local lived=type(message.procedural)=='table' and message.procedural.lived
    if message.kind=='chat' and type(lived)=='table' and (lived.schema==1 or lived.schema==2) then
        add(o,'lived_displayed');if lived.focus then add(o,'lived_focused')end
        if type(lived.recall)=='table'then
            add(o,'recall_displayed');local progress=lived.recall.progress
            if ({steady=true,shifted=true,pressured=true,lighter=true,eased=true,quiet=true})[progress]then add(o,'recall_'..progress)end
        end
        if lived.mode=='reply'then add(o,'lived_listener_need')elseif lived.mode=='compare'then add(o,'lived_shared')end
    end
    if finite(wait)then o.counts.max_queue_wait_ms=math.max(o.counts.max_queue_wait_ms,math.min(60000,math.max(0,wait)))end
    if o.last_fingerprint==fingerprint then add(o,'consecutive_same_fingerprint')end
    o.last_fingerprint=fingerprint
    local f=message.flow or message.branch or message.continuity or message.procedural
    if type(f)=='table'then
        add(o,'flow_displayed');if f.previous_serial then add(o,'continuations_displayed')end
        if f.closed then add(o,'completed')end
        if f.reply_act=='defer'then add(o,'refused')end
    end
    local p=message.participants
    if type(p)=='table' and #p==2 and type(p[1])=='table' and type(p[2])=='table' and
        finite(p[1].id) and finite(p[2].id)then
        local key=math.min(p[1].id,p[2].id)..':'..math.max(p[1].id,p[2].id)..':'..message.kind
        local previous=o.pairs[key]
        local template=type(message.template_id)=='string' and message.template_id:sub(1,128) or ''
        local subject,idea,response=proposal(message,p)
        if idea then add(o,'semantic_proposals')end
        if previous then
            if previous.template==template then add(o,'same_pair_same_template')end
            if previous.fingerprint==fingerprint then add(o,'same_pair_same_fingerprint')end
            if idea and previous.idea==idea then
                add(o,'same_pair_same_proposal')
                if (previous.idea_fingerprint or previous.fingerprint)~=fingerprint then add(o,'same_pair_reworded_proposal')end
                if previous.response~=response then add(o,'same_pair_new_response')end
            elseif subject and previous.subject==subject and previous.idea then add(o,'same_pair_new_issue')end
            for i,id in ipairs(o.order)do if id==key then table.remove(o.order,i);break end end
        end
        o.pairs[key]={template=template,fingerprint=fingerprint,
            subject=subject or previous and previous.subject,idea=idea or previous and previous.idea,
            response=response or previous and previous.response,
            idea_fingerprint=idea and fingerprint or previous and previous.idea_fingerprint};o.order[#o.order+1]=key
        if #o.order>64 then o.pairs[table.remove(o.order,1)]=nil end
    end
end
return Q
