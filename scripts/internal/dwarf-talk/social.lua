--@ module = true
-- Read-only DF 53.16 adapter. Borrow native objects only inside capture().
local S={}
social=S
-- These modules own pure rules/functions, never a borrowed unit or HF. Reuse
-- successful discovery until script reload; sample all native facts afresh.
local adapters={}
local function rules(name)
    local value=adapters[name]
    if not value then
        value=reqscript('internal/dwarf-talk/'..name)[name]
        if type(value)=='table' then adapters[name]=value end
    end
    return value
end
S.direct_choices={Greet='greeting',GreetReply='greeting',Goodbye='farewell',GoodbyeReply='farewell'}
-- Verified against the loaded 53.16 talk_choice_type vocabulary. Diplomacy,
-- rumours, artifact cases and relationship commands are not generic arguments.
S.direct_choices.AskAboutProblems='comfort'
for _,choice in ipairs{'ArgueValue','FlatterArgument','DismissArgument','RespondPassivelyArgument',
    'AcquiesceToValueArgument','PressValueArgument','DropArgument'}do S.direct_choices[choice]='argument'end
local YEAR_TICKS=403200
local function detached(v)
    if type(v)~='table' then return v end
    local out={};for k,item in pairs(v)do out[k]=detached(item)end;return out
end
local mood_types={Talked=true,IntellectualDiscussion=true,DiscussTopic=true,DiscussProblems=true,
    DiscussOthersProblems=true,Complained=true,ReceivedComplaint=true,Argument=true,TeachSkill=true,LearnSkill=true,
    SharePersonalInsight=true,ShareOthersPersonalInsight=true}
local function eligible(u)
    return u and (dfhack.units.isCitizen(u,true) or dfhack.units.isResident(u,true)) and
        dfhack.units.isActive(u) and not dfhack.units.isDead(u)
end
function S.name(u)
    local name=dfhack.translation.translateName(dfhack.units.getVisibleName(u))
    if name=='' then name=dfhack.units.getReadableName(u,true) end
    -- DFHack's native name APIs return DF-encoded text. Preserve every byte;
    -- a CP437 byte sequence can coincidentally also be valid UTF-8.
    return name
end
local function remembered(e)
    local flags=e.flags
    return flags.remembered_shortterm or flags.remembered_longterm or flags.remembered_reflected_on
end
local personality_tokens={'GREGARIOUSNESS','CURIOUS','POLITENESS','ANGER_PROPENSITY','ASSERTIVENESS','THOUGHTLESSNESS','CHEER_PROPENSITY'}
local function shared_voice(u,lookup)
    local ok,s=pcall(lookup,u.id,personality_tokens)
    if not ok or type(s)~='table' or s.unit_id~=u.id or s.histfig_id~=u.hist_figure_id or
        type(s.base)~='table' or type(s.modifiers)~='table' or type(s.traits)~='table' then return end
    local out={source='unit_personality.traits',traits={},base={},modifiers={}}
    for _,token in ipairs(personality_tokens) do
        local v,base,change=s.traits[token],s.base[token],s.modifiers[token]
        if type(base)~='number' or type(change)~='number' then return end
        local value=base+change
        if value>=0 and value<=100 and value%1==0 then
            if v~=value then return end
            out.traits[token],out.base[token],out.modifiers[token]=v,base,change
        elseif v~=nil then return end
    end
    if next(out.traits) then return out end
end
function S.personality(u,lookup)
    if u and type(lookup)=='function' then
        local shared=shared_voice(u,lookup)
        if shared then return shared end
    end
    local status=u and u.status;local soul=status and status.current_soul
    local p=soul and soul.personality
    local traits=p and p.traits
    if not traits then return nil end
    local result={source='unit_personality.traits',traits={},base={},modifiers={}}
    local temporary=p.temporary_trait_changes
    local modifiers=temporary and temporary.traits
    local facets=df.personality_facet_type
    for _,token in ipairs(personality_tokens) do
        local facet=facets[token]
        if facet and facet>=0 then
            local base=traits[facet]
            local modifier=modifiers and modifiers[facet] or 0
            if type(base)=='number' and type(modifier)=='number' then
                local value=base+modifier
                -- Unknown or out-of-range effective facets keep neutral wording.
                if value>=0 and value<=100 and value%1==0 then
                    result.traits[token]=value;result.base[token]=base;result.modifiers[token]=modifier
                end
            end
        end
    end
    if not next(result.traits) then return nil end
    return result
end
local function enum_value(enums,key) return enums[key] end
local function known_profession(enums,id)
        if type(id)~='number' or id<0 or id>2147483647 or id%1~=0 then return nil end
        -- The loaded game's bidirectional enum supplies the vocabulary. A
        -- custom profession title, skill, or current job is not a profession.
        local ok,token=pcall(enum_value,enums,id)
        if not ok or type(token)~='string' or not token:match('^[A-Z][A-Z0-9_]*$') then return nil end
        local reverse_ok,reverse=pcall(enum_value,enums,token)
        if not reverse_ok or reverse~=id then return nil end
        return token
end
function S.occupation(u)
    local enums=df and df.profession
    if not u or (type(u)~='table' and type(u)~='userdata') or
        (type(enums)~='table' and type(enums)~='userdata') then return nil end
    local first,second=u.profession,u.profession2
    local profession,profession2=known_profession(enums,first),known_profession(enums,second)
    if not profession and not profession2 then return nil end
    return {source='unit.profession',profession=profession,profession2=profession2,
        profession_id=profession and first or nil,profession2_id=profession2 and second or nil}
end
local function participant(u,role,lookup)
    return {id=u.id,name=S.name(u),role=role,histfig_id=u.hist_figure_id,
        personality=S.personality(u,lookup),occupation=S.occupation(u)}
end
function S.preferences(u,context,lookup)
    local status=u and u.status;local soul=status and status.current_soul
    if not soul or soul.preferences==nil then return nil end
    local adapter=context and context.preference_adapter
    if not adapter then
        adapter=rules('preferences')
        if context then context.preference_adapter=adapter end
    end
    return adapter.collect(u,nil,context,lookup)
end
local function current_activity(u,job_tokens)
    local job=u.job and u.job.current_job
    local token=job and df.job_type[job.job_type]
    return job_tokens[token] and token or nil
end
local function player_mood(unit,now)
    local stress=dfhack.units.getStressCategory(unit)
    local soul=unit.status and unit.status.current_soul
    local emotions=soul and soul.personality and soul.personality.emotions
    local recent={}
    if emotions and #emotions<=rules('news').MAX_NATIVE then
        for _,entry in ipairs(emotions) do
            local age=now-entry.year*YEAR_TICKS-entry.year_tick
            local emotion=df.emotion_type[entry.type]
            local thought=df.unit_thought_type[entry.thought]
            if age>=0 and age<=8400 and type(emotion)=='string' and type(thought)=='string' and
                entry.flags and not remembered(entry) then
                recent[#recent+1]={emotion=emotion,thought=thought,age=age}
            end
        end
        table.sort(recent,function(a,b)
            if a.age~=b.age then return a.age<b.age end
            return a.thought..a.emotion<b.thought..b.emotion
        end)
        for i=#recent,5,-1 do recent[i]=nil end
    end
    return {stress_category=stress,recent=recent}
end
function S.player_profile(id,with_ai)
    local u=df.unit.find(id)
    if not eligible(u) or dfhack.units.isHidden(u) then return end
    local p=participant(u)
    local now=df.global.cur_year*YEAR_TICKS+df.global.cur_year_tick
    p.current_activity=current_activity(u,rules('semantics').everyday_jobs)
    p.preferences=S.preferences(u,{})
    p.needs=rules('needs').collect(u,df.need_type,now)
    p.experiences=rules('news').collect_experiences(u,df.unit_thought_type,df.emotion_type,now)
    p.sampled_tick=now
    if with_ai then
        p.ai_mood=player_mood(u,now)
        local job=u.job and u.job.current_job
        local token=job and df.job_type[job.job_type]
        if type(token)=='string' and df.job_type[token]==job.job_type then p.ai_activity=token end
    end
    return p
end
local function valid_id(id)
    return type(id)=='number' and id>=0 and id<=2147483647 and id%1==0
end
local function historical_figure(id,cache)
    if not valid_id(id) then return nil end
    local found=cache.figures[id]
    if found==nil then
        found=df.historical_figure.find(id) or false
        cache.figures[id]=found
    end
    return found or nil
end
local function relationship_profile(id,cache)
    local found=cache.profiles[id]
    if found~=nil then return found or nil end
    local hf=historical_figure(id,cache)
    if not hf then cache.profiles[id]=false;return nil end
    -- Native pointers stay in this capture only. Copy just the documented,
    -- directional facts needed for the participants of an observed scene.
    local p={spouses={},former_spouses={},friends={}}
    local targets=cache.targets and cache.targets[id]
    if df.histfig_hf_link_spousest and hf.histfig_links then
        for _,link in ipairs(hf.histfig_links) do
            local target=link.target_hf
            if valid_id(target) and (not targets or targets[target]) then
                if link._type==df.histfig_hf_link_spousest then
                    p.spouses[target]=(p.spouses[target] or 0)+1
                elseif (df.histfig_hf_link_former_spousest and link._type==df.histfig_hf_link_former_spousest) or
                    (df.histfig_hf_link_deceased_spousest and link._type==df.histfig_hf_link_deceased_spousest) then
                    p.former_spouses[target]=true
                end
            end
        end
    end
    local info=hf.info;local r=info and info.relationships
    if r and r.hf_visual then for _,link in ipairs(r.hf_visual) do
        local target=link.histfig_id
        if valid_id(target) and (not targets or targets[target]) then
            local previous=p.friends[target]
            -- Duplicate entries are ambiguous even when their scores agree.
            if previous then previous.duplicate=true
            else
                local love=link.core and link.core.love
                p.friends[target]={love=type(love)=='number' and love%1==0 and love>=-100 and love<=100 and love or nil}
            end
        end
    end end
    cache.profiles[id]=p
    return p
end
-- Relationship evidence is independent of who talked and how either person
-- felt. It cannot create a scene, infer a stranger, or replace an own emotion.
-- DFHack 53.16-r3: histfig_hf_link_spousest denotes a current spouse;
-- hf_visual.core.love >= 50 denotes Friend, Close Friend, or Kindred Spirit.
function S.relationship(first,second,cache)
    if not first or not second or not valid_id(first.id) or not valid_id(second.id) or first.id==second.id or
        not valid_id(first.hist_figure_id) or not valid_id(second.hist_figure_id) or
        first.hist_figure_id==second.hist_figure_id then return nil end
    cache=cache or {figures={},profiles={}}
    local a,b=first.hist_figure_id,second.hist_figure_id
    local pa,pb=relationship_profile(a,cache),relationship_profile(b,cache)
    if not pa or not pb then return nil end
    local result={first_unit_id=first.id,second_unit_id=second.id,
        first_histfig_id=a,second_histfig_id=b,reciprocal=true}
    if pa.spouses[b] or pb.spouses[a] then
        if pa.spouses[b]~=1 or pb.spouses[a]~=1 or pa.former_spouses[b] or pb.former_spouses[a] then return nil end
        -- Loaded units normally carry the matching current spouse Unit ID.
        -- If supplied, a contradictory value prevents a stale HF link from
        -- being presented as a current marriage.
        local ua=first.relationship_ids and first.relationship_ids.Spouse
        local ub=second.relationship_ids and second.relationship_ids.Spouse
        if (ua~=nil and ua~=second.id) or (ub~=nil and ub~=first.id) then return nil end
        result.kind='spouses';result.source='reciprocal_histfig_spouse_links'
        result.evidence={first={source_histfig_id=a,target_histfig_id=b,link_type='spouse',unit_spouse_id=ua},
            second={source_histfig_id=b,target_histfig_id=a,link_type='spouse',unit_spouse_id=ub}}
        return result
    end
    local fa,fb=pa.friends[b],pb.friends[a]
    if not fa or not fb or fa.duplicate or fb.duplicate or not fa.love or not fb.love or fa.love<50 or fb.love<50 then return nil end
    result.kind='friends';result.source='reciprocal_hf_visual_friendship'
    result.evidence={first={source_histfig_id=a,target_histfig_id=b,love=fa.love},
        second={source_histfig_id=b,target_histfig_id=a,love=fb.love}}
    return result
end
local function mood(e,year,tick,active,known_memory)
    local memory=known_memory
    if not active then year=e.year;tick=e.year_tick;memory=remembered(e)end
    return {thought=df.unit_thought_type[e.thought],emotion=df.emotion_type[e.type],subthought=e.subthought,
        year=year,year_tick=tick,memory=memory,strength=e.strength,
        relative_strength=e.relative_strength,severity=e.severity}
end
local function members(e,units,hfs)
    local result={};local seen={}
    for _,id in ipairs(e.participants.units) do
        if not units[id] then return nil end
        if not seen[id] then result[#result+1]=id end
        seen[id]=true
    end
    for _,id in ipairs(e.participants.free_units) do
        if not units[id] then return nil end
        if not seen[id] then result[#result+1]=id end
        seen[id]=true
    end
    for _,list in ipairs{e.participants.histfigs,e.participants.free_histfigs} do for _,id in ipairs(list) do
        local unit=hfs[id]
        if not unit then return nil end
        if not seen[unit.id] then result[#result+1]=unit.id;seen[unit.id]=true end
    end end
    return result
end
function S.capture(options)
    local year,tick=df.global.cur_year,df.global.cur_year_tick
    local scan=options and options.active_moods and options.event_scan
    local speakers={}
    local snap={world=dfhack.getSavePath(),year=year,year_tick=tick,tick=year*YEAR_TICKS+tick,
        present={},emotions={},scenes={},resident_count=0,
        diagnostics={conversation_events=0,monologues=0,group_teaching=0,unsupported_talk=0,targeted_talk=0}}
    local units,hfs={},{}
    local relationship_cache={figures={},profiles={}}
    local participant_cache={}
    local function captured_participant(u,role)
        local base=participant_cache[u.id]
        if not base then base=participant(u,nil,options and options.shared_personality);participant_cache[u.id]=base end
        local out=detached(base);out.role=role
        return out
    end
    local instruction_adapter
    local function instruction_rules()
        if not instruction_adapter then instruction_adapter=rules('instruction') end
        return instruction_adapter
    end
    -- Several active demonstrations can ask for the same instructor/skill.
    -- Borrow the winning native emotion only inside this capture; every scene
    -- still receives its own detached evidence, and the next capture re-reads.
    local teaching_moods={}
    local function teaching_mood(u,skill)
        local by_skill=teaching_moods[u.id]
        if by_skill and by_skill[skill]then
            local row=by_skill[skill];return row.latest,row.ambiguous
        end
        local latest,ambiguous
        local teaching_thought=df.unit_thought_type.TeachSkill
        local soul=u.status.current_soul
        for _,em in ipairs(soul and soul.personality and soul.personality.emotions or {})do
            if em.thought==teaching_thought and em.subthought==skill then
                local when=em.year*YEAR_TICKS+em.year_tick
                if when<=snap.tick and snap.tick-when<=1200 and not remembered(em) then
                    if not latest or when>latest.year*YEAR_TICKS+latest.year_tick then latest=em;ambiguous=false
                    elseif when==latest.year*YEAR_TICKS+latest.year_tick and em.type~=latest.type then ambiguous=true end
                end
            end
        end
        by_skill=by_skill or {};teaching_moods[u.id]=by_skill
        by_skill[skill]={latest=latest,ambiguous=ambiguous}
        return latest,ambiguous
    end
    for _,u in ipairs(dfhack.units.getCitizens()) do if eligible(u) then
        units[u.id]=u;hfs[u.hist_figure_id]=u;snap.present[u.id]=true;snap.resident_count=snap.resident_count+1
    end end
    local by_event,mutter_by_key={},{}
    -- Borrowed emotions never leave this capture. Memoize requested tuples
    -- only; avoid rescanning repeated utterances or indexing unused moods.
    local utterance_moods={}
    local function tuple_integer(v)
        return type(v)=='number' and v==v and v%1==0 and v>= -2147483648 and v<=2147483647
    end
    local function tuple(a,b,c,d)
        if not tuple_integer(a) or not tuple_integer(b) or not tuple_integer(c) or not tuple_integer(d)then return nil end
        return string.pack('<i4i4i4i4',a,b,c,d)
    end
    local function own_matches(u,emotion,thought,subthought,severity)
        local soul=u.status.current_soul;local own=soul and soul.personality
        if not own then return 0 end
        local key=tuple(emotion,thought,subthought,severity)
        local index=utterance_moods[u.id]
        if key and index and index[key]then
            local row=index[key]
            return row.count,row.count==1 and mood(row.emotion) or nil
        end
        -- Preserve the equality rules for unusual/injected non-integer data.
        local count,found=0
        for _,m in ipairs(own.emotions)do
            if m.type==emotion and m.thought==thought and m.subthought==subthought and m.severity==severity then count=count+1;found=m end
        end
        -- Cache only tuples actually requested. Indexing every stored emotion
        -- inflated allocation on real saves with many one-off utterances.
        if key then
            index=index or {};utterance_moods[u.id]=index
            index[key]={count=count,emotion=count==1 and found or nil}
        end
        return count,count==1 and mood(found) or nil
    end
    local function add_mutter(u,a,e,choice,emotion_id,thought_id,subthought,severity,source)
        if not u or (choice~='EmotionalOutburstMinor' and choice~='EmotionalOutburstMajor') then return end
        local emotion,thought=df.emotion_type[emotion_id],df.unit_thought_type[thought_id]
        if not emotion or emotion_id<0 or not thought or thought_id<0 then return end
        local key=table.concat({'mutter',a.id,e.event_id,u.id,emotion_id,thought_id,subthought,severity},':')
        local p=captured_participant(u,'self');p.emotion=emotion
        p.emotion_source={method='explicit_utterance_tuple',thought=thought,emotion=emotion,subthought=subthought,severity=severity}
        local match_count,matched=own_matches(u,emotion_id,thought_id,subthought,severity)
        source.method='explicit_utterance_tuple';source.activity_id=a.id;source.event_id=e.event_id
        source.choice=choice;source.thought=thought;source.emotion=emotion;source.subthought=subthought;source.severity=severity
        source.own_mood_matches=match_count;source.participants_explicit=true
        if match_count==1 then p.emotion_source.matched_mood=matched end
        local scene={key=key,kind='mutter',verified=true,participants={p},activity_id=a.id,event_id=e.event_id,
            utterance_type=choice,source_thought=thought,source=source,
            year=match_count==1 and matched.year or nil,year_tick=match_count==1 and matched.year_tick or nil}
        -- A live action and its recorded turn can refer to the same utterance.
        -- Prefer the live action, but keep a single activity/actor/mood tuple.
        if not mutter_by_key[key] or source.active_action then mutter_by_key[key]=scene end
    end
    for _,a in ipairs(df.global.world.activities.all) do
        by_event[a.id]={}
        for _,e in ipairs(a.events) do
            if not e.flags.dismissed then
                by_event[a.id][e.event_id]={activity=a,event=e}
                local kind=e:getType()
                if kind==df.activity_event_type.SkillDemonstration then
                    local ids=members(e,units,hfs)
                    if ids and #ids==2 and (ids[1]==e.unit_id or ids[2]==e.unit_id) and e.skill>=0 then
                        local student=ids[1]==e.unit_id and ids[2] or ids[1]
                        snap.scenes[#snap.scenes+1]={key=('teaching:%d:%d:%d:%d:%d'):format(a.id,e.event_id,e.unit_id,student,e.skill),
                            kind='teaching',verified=true,activity_id=a.id,event_id=e.event_id,teacher_id=e.unit_id,skill_id=e.skill,
                            skill_token=df.job_skill[e.skill],participants={captured_participant(units[e.unit_id],'teacher'),captured_participant(units[student],'student')},
                            source={method='explicit_instructor_and_single_student',participants_explicit=true,activity_id=a.id,event_id=e.event_id,
                                teacher_id=e.unit_id,student_id=student,skill_id=e.skill,skill_token=df.job_skill[e.skill]}}
                    else
                        snap.diagnostics.group_teaching=snap.diagnostics.group_teaching+1
                        local adapter=instruction_rules()
                        local audience=ids and units[e.unit_id] and adapter.audience(ids,e.unit_id)
                        if audience and adapter.supported(df.job_skill[e.skill])then
                            local p=captured_participant(units[e.unit_id],'teacher')
                            local latest,ambiguous=teaching_mood(units[e.unit_id],e.skill)
                            do
                                if latest and not ambiguous and df.emotion_type[latest.type]then
                                    p.emotion=df.emotion_type[latest.type];p.emotion_source=mood(latest)
                                else p.emotion='UNOBSERVED' end
                                local key=table.concat({'lecture',a.id,e.event_id,e.unit_id,e.skill},':')
                                snap.scenes[#snap.scenes+1]={key=key,class_key=key,kind='lecture',verified=true,teacher_id=e.unit_id,
                                    skill_id=e.skill,skill_token=df.job_skill[e.skill],year=year,year_tick=tick,participants={p},
                                    source={method='explicit_group_instructor',pool_complete=true,teacher_id=e.unit_id,activity_id=a.id,event_id=e.event_id,
                                        skill_id=e.skill,skill_token=df.job_skill[e.skill],audience_ids=audience,audience_count=#audience,
                                        emotion_link=p.emotion_source and 'recent_teaching_emotion_active_class_inference' or 'active_class_without_recorded_mood'}}
                            end
                        end
                    end
                elseif kind==df.activity_event_type.Socialize then
                    local ids=members(e,units,hfs)
                    if ids and #ids==2 then
                        table.sort(ids)
                        snap.scenes[#snap.scenes+1]={key=('social:%d:%d:%d:%d'):format(a.id,e.event_id,ids[1],ids[2]),
                            kind='chat',verified=true,activity_id=a.id,event_id=e.event_id,
                            participants={captured_participant(units[ids[1]]),captured_participant(units[ids[2]])},
                            source={method='exact_two_person_socialize',pool_complete=true,participants_explicit=true,
                                activity_id=a.id,event_id=e.event_id}}
                    end
                elseif kind==df.activity_event_type.Conversation then
                    -- A short new conversation can precede the next shared
                    -- poll. Always verify its own speakers against live data.
                    if scan then
                        for _,person in ipairs(e.participants) do speakers[person.unit_id]=true end
                    end
                    snap.diagnostics.conversation_events=snap.diagnostics.conversation_events+1
                    if e.spec_flag.monologue and #e.participants==1 then
                        snap.diagnostics.monologues=snap.diagnostics.monologues+1
                        local only=e.participants[0].unit_id
                        for index,t in ipairs(e.turns) do
                            if t.speaker==only and units[only] then
                                add_mutter(units[only],a,e,df.talk_choice_type[t.type],t.emotion,t.circumstance,t.circumstance_id,t.circumstance_value,
                                    {turn_index=index,turn_year=t.year,raw_precise_phase=t.ticks,recorded_turn=true,active_action=false})
                            end
                        end
                    end
                end
            end
        end
    end
    local direct,direct_conflicts={},{}
    local talk_type=df.unit_action_type.Talk
    local function inspect_action(u,action)
        if action.type==talk_type then
            local t=action.data.talk
            local entry=by_event[t.activity_id] and by_event[t.activity_id][t.activity_event_idx]
            local choice=df.talk_choice_type[t.choice]
            if entry and entry.event:getType()==df.activity_event_type.Conversation then
                local e,a=entry.event,entry.activity
                if t.target_unit<0 and t.target_hf<0 and e.spec_flag.monologue and #e.participants==1 and e.participants[0].unit_id==u.id then
                    add_mutter(u,a,e,choice,t.var1,t.var2,t.var3,t.var4,{action_id=action.id,active_action=true,recorded_turn=false})
                elseif not e.spec_flag.monologue and #e.participants==2 and choice then
                    local other
                    if t.target_unit>=0 then other=units[t.target_unit]
                    elseif t.target_hf>=0 then other=hfs[t.target_hf] end
                    if other and other.id~=u.id and (t.target_hf<0 or other.hist_figure_id==t.target_hf) then
                        local ids={[e.participants[0].unit_id]=true,[e.participants[1].unit_id]=true}
                        if ids[u.id] and ids[other.id] then
                            snap.diagnostics.targeted_talk=snap.diagnostics.targeted_talk+1
                            -- Only positively identified generic social choices are
                            -- enabled below; unknown diplomacy/crime/death topics skip.
                            local social_kind=S.direct_choices and S.direct_choices[choice]
                            if social_kind then
                                local lo,hi=math.min(u.id,other.id),math.max(u.id,other.id)
                                local key=('talk:%d:%d:%d:%d:%s'):format(a.id,e.event_id,lo,hi,social_kind)
                                local reply=choice=='GreetReply' or choice=='GoodbyeReply' or choice=='AskAboutProblems'
                                local first,second=reply and other or u,reply and u or other
                                if direct[key] and direct[key].initiator_id~=first.id then direct_conflicts[key]=true end
                                direct[key]={key=key,kind=social_kind,verified=true,activity_id=a.id,event_id=e.event_id,initiator_id=first.id,
                                    participants={captured_participant(first),captured_participant(second)},
                                    source={method='direct_talk_target',participants_explicit=true,activity_id=a.id,event_id=e.event_id,
                                        actor_id=u.id,target_id=other.id,choice=choice,action_id=action.id}}
                            else snap.diagnostics.unsupported_talk=snap.diagnostics.unsupported_talk+1 end
                        end
                    end
                end
            end
        end
    end
    for id,u in pairs(units) do
        if not scan or scan.full or not scan.covered[id] or scan.dirty[id] or speakers[id] then
            for _,action in ipairs(u.actions) do inspect_action(u,action) end
        else
            scan.action_skips=scan.action_skips+1
        end
    end
    for key,s in pairs(direct) do if not direct_conflicts[key] then snap.scenes[#snap.scenes+1]=s end end
    for _,s in pairs(mutter_by_key) do snap.scenes[#snap.scenes+1]=s end
    -- Only social emotions are baselined and tracked. The ordinary mood list
    -- cannot trigger dialogue or muttering by itself.
    -- The game can replace a mood in place between notifications. Always
    -- check the whole vector. Reuse only indices from this very capture for
    -- the later daily experience lookup, never an earlier negative result.
    local news_adapter=scan and not scan.full and options.news and rules('news') or nil
    local index_daily=news_adapter and news_adapter.is_daily_thought
    local social_thought_cache,daily_thoughts,experience_indices={},{},{}
    local function collect_moods(emotions,out,indices)
        for index,e in ipairs(emotions) do
            local thought=e.thought
            local relevant=thought~=nil and social_thought_cache[thought]
            if relevant==nil then
                local token=df.unit_thought_type[thought]
                relevant=mood_types[token] or false
                if thought~=nil and thought==thought then
                    social_thought_cache[thought]=relevant
                    if index_daily and index_daily(token) then daily_thoughts[thought]=true end
                end
            end
            if indices and daily_thoughts[thought] then indices[#indices+1]=index end
            if relevant then
                if options and options.active_moods then
                    local ey,et=e.year,e.year_tick
                    local expired=type(ey)=='number' and ey>=0 and ey<=2147483647 and ey%1==0 and
                        type(et)=='number' and et>=0 and et<YEAR_TICKS and et%1==0 and snap.tick-(ey*YEAR_TICKS+et)>1200
                    if not expired and e.type>=0 then
                        local memory=remembered(e)
                        if not memory then out[#out+1]=mood(e,ey,et,true,memory)end
                    end
                elseif e.type>=0 then out[#out+1]=mood(e)end
            end
        end
    end
    for id,u in pairs(units) do
        local out={};local soul=u.status.current_soul;local p=soul and soul.personality
        if p then
            local emotions=p.emotions
            local indices
            if index_daily and scan.covered[id] and #emotions>0 and #emotions<=news_adapter.MAX_NATIVE then
                indices={}
                experience_indices[id]=indices
            end
            collect_moods(emotions,out,indices)
        end
        snap.emotions[id]=out
    end
    -- Ordinary relationship chats need not create a Conversation activity.
    -- Explicit reciprocal historical-figure contacts supply the counterpart;
    -- each speaker must independently have one compatible fresh social mood.
    local people,existing_pairs,existing_social_pairs={},{},{}
    for _,scene in ipairs(snap.scenes) do
        if #scene.participants==2 then
            local a,b=scene.participants[1].id,scene.participants[2].id
            local key=math.min(a,b)..':'..math.max(a,b)
            existing_social_pairs[key]=existing_social_pairs[key] or {};existing_social_pairs[key][scene.kind]=true
        end
        if scene.kind=='chat' and #scene.participants==2 then
            local a,b=scene.participants[1].id,scene.participants[2].id
            existing_pairs[math.min(a,b)..':'..math.max(a,b)]=true
        end
    end
    for id,u in pairs(units) do
        local p={id=id,histfig_id=u.hist_figure_id,emotions=snap.emotions[id]}
        if options and options.active_moods==true and options.contact_candidates==true and #p.emotions==0 then
            -- No contact can supply this person's independently required mood.
            -- Keep the identity in the graph, and keep every link of people
            -- with moods (including links to absent or moodless partners).
            p.contacts_omitted=true
        else
        local hf=historical_figure(u.hist_figure_id,relationship_cache)
        local info=hf and hf.info;local relations=info and info.relationships
        if relations and relations.hf_visual then
            p.contacts={};p.skipped_stale_contacts=0
            for _,l in ipairs(relations.hf_visual) do
                local contact_year,contact_tick=l.last_meet_year,l.last_meet_season_tick
                -- Native fields are signed integers. Keep invalid and future
                -- dates for explicit diagnostics; discard only proven old ones.
                -- Do not resolve/filter the HF first: unknown recent partners
                -- still disqualify a same-tick group from becoming a dyad.
                if type(contact_year)=='number' and contact_year>=0 and contact_year<=2147483647 and contact_year%1==0 and
                    type(contact_tick)=='number' and contact_tick>=0 and contact_tick<YEAR_TICKS and contact_tick%1==0 and
                    snap.tick-(contact_year*YEAR_TICKS+contact_tick)>1200 then
                    p.skipped_stale_contacts=p.skipped_stale_contacts+1
                else
                    p.contacts[#p.contacts+1]={histfig_id=l.histfig_id,year=contact_year,
                        year_tick=contact_tick,meet_count=l.meet_count}
                end
            end
        end
        end
        people[id]=p
    end
    local contact_scenes,contact_diagnostics=rules('contacts').derive{
        year=year,year_tick=tick,people=people,existing_pairs=existing_pairs,existing_social_pairs=existing_social_pairs,max_age=1200}
    snap.diagnostics.contacts=contact_diagnostics
    local specialized_pairs={}
    for _,scene in ipairs(contact_scenes) do
        if scene.kind~='chat' then
            local a,b=scene.participants[1].id,scene.participants[2].id
            specialized_pairs[math.min(a,b)..':'..math.max(a,b)]=true
        end
    end
    if next(specialized_pairs)then
        local kept={}
        for _,scene in ipairs(snap.scenes)do
            local p=scene.participants
            if not (scene.kind=='chat' and #p==2 and specialized_pairs[math.min(p[1].id,p[2].id)..':'..math.max(p[1].id,p[2].id)])then kept[#kept+1]=scene end
        end
        snap.scenes=kept
    end
    for _,scene in ipairs(contact_scenes) do
        for i,p in ipairs(scene.participants) do scene.participants[i]=captured_participant(units[p.id]) end
        snap.scenes[#snap.scenes+1]=scene
    end
    -- Keep complete contact/date evidence above. Relationship wording only
    -- needs the target pairs already present in this capture's final scenes.
    relationship_cache.targets={}
    for _,scene in ipairs(snap.scenes)do if #scene.participants==2 then
        local a,b=scene.participants[1].histfig_id,scene.participants[2].histfig_id
        if valid_id(a) and valid_id(b) then
            relationship_cache.targets[a]=relationship_cache.targets[a] or {};relationship_cache.targets[a][b]=true
            relationship_cache.targets[b]=relationship_cache.targets[b] or {};relationship_cache.targets[b][a]=true
        end
    end end
    local preference_cache={}
    local news_cache,experience_cache={},{}
    local news_stats=options and options.news and {reads=0,entries=0,cache_hits=0,errors=0,resolutions=0} or nil
    local resolved_news_names={}
    local function news_name(kind,id)
        local key=kind..':'..id
        if resolved_news_names[key]==nil then
            news_stats.resolutions=news_stats.resolutions+1
            local object=kind=='artifact' and df.artifact_record.find(id) or kind=='site' and df.world_site.find(id) or
                kind=='figure' and historical_figure(id,relationship_cache)
            local name=object and object.name and dfhack.translation.translateName(object.name,true)
            resolved_news_names[key]=type(name)=='string' and name~='' and (kind=='artifact' and 'the artifact "'..name..'"' or name) or false
        end
        return resolved_news_names[key] or nil
    end
    local need_cache,need_adapter={},nil
    local need_stats=options and options.needs and {reads=0,entries=0,cache_hits=0} or nil
    local preference_context={} -- lazily initialized only when a soul has preferences
    local jobs, job_tokens
    if options and options.everyday then
        jobs = {}
        job_tokens = rules('semantics').everyday_jobs
    end
    local function capture_needs(p)
        if not need_stats then return end
        need_adapter=need_adapter or rules('needs')
        if need_cache[p.id]==nil then
            need_cache[p.id]=need_adapter.collect(units[p.id],df.need_type,year*YEAR_TICKS+tick,need_stats,options.shared_needs) or false
        else need_stats.cache_hits=need_stats.cache_hits+1 end
        if need_cache[p.id] then p.needs=detached(need_cache[p.id]) end
    end
    local function capture_experiences(p)
        if not news_stats then return end
        news_adapter=news_adapter or rules('news')
        if news_adapter.collect_experiences and experience_cache[p.id]==nil then
            local indices=experience_indices[p.id]
            local ok,value=pcall(news_adapter.collect_experiences,units[p.id],df.unit_thought_type,df.emotion_type,year*YEAR_TICKS+tick,news_stats,indices)
            if indices and ok and value then scan.experience_skips=scan.experience_skips+1 end
            if not ok then news_stats.errors=news_stats.errors+1 end
            experience_cache[p.id]=ok and value or false
        end
        if experience_cache[p.id]then p.experiences=detached(experience_cache[p.id])end
    end
    for _,scene in ipairs(snap.scenes) do
        -- Preferences do not identify an encounter or supply an emotion.
        -- Read them only for actual chat participants, at most once per unit
        -- in this capture. Keep borrowed native objects inside the adapter.
        if scene.kind=='chat' then
            if jobs then scene.source.everyday_sample_tick=year*YEAR_TICKS+tick end
            for _,p in ipairs(scene.participants) do
                if jobs then
                    if jobs[p.id]==nil then
                        jobs[p.id]=current_activity(units[p.id],job_tokens) or false
                    end
                    p.current_activity=jobs[p.id] or nil
                end
                if preference_cache[p.id]==nil then
                    preference_cache[p.id]=S.preferences(units[p.id],preference_context,options and options.shared_preferences) or false
                end
                local collected=preference_cache[p.id]
                if collected then
                    p.preferences=detached(collected)
                end
                capture_needs(p)
                if news_stats then
                    news_adapter=news_adapter or rules('news')
                    if news_cache[p.id]==nil then
                        local ok,value=pcall(news_adapter.collect,units[p.id],historical_figure(p.histfig_id,relationship_cache),
                            df.entity_event_type,year*YEAR_TICKS+tick,news_name,news_stats)
                        if not ok then news_stats.errors=news_stats.errors+1 end
                        news_cache[p.id]=ok and value or false
                    else news_stats.cache_hits=news_stats.cache_hits+1 end
                    if news_cache[p.id]then p.news=news_cache[p.id]end
                    capture_experiences(p)
                end
            end
        elseif scene.kind=='comfort' then
            capture_experiences(scene.participants[1])
            capture_needs(scene.participants[1])
        end
        if #scene.participants==2 then
            scene.relationship=S.relationship(units[scene.participants[1].id],units[scene.participants[2].id],relationship_cache)
            if scene.relationship then
                scene.relationship.sampled_year=year;scene.relationship.sampled_year_tick=tick
            end
        end
    end
    if need_stats then
        -- Reuse this capture's cache. For a group class, sample its instructor
        -- only; learners are source membership, never invented speakers.
        for _,scene in ipairs(snap.scenes)do if scene.kind=='teaching' or scene.kind=='lecture'then
            local lesson_adapter=instruction_rules()
            if lesson_adapter.supported(scene.skill_token)then for _,p in ipairs(scene.participants)do
                capture_needs(p)
            end end
        end end
        snap.diagnostics.needs=need_stats
    end
    if news_stats then snap.diagnostics.news=news_stats end
    return snap
end
return S
