--@ module = true
-- Pure supplemental evidence for spontaneous relation chats. No game access.
local R={YEAR_TICKS=403200}
contacts=R
local function contact_kind(a,b)
    if a=='Talked' and b=='Talked' then return 'chat' end
    if (a=='DiscussProblems' and b=='DiscussOthersProblems') or (b=='DiscussProblems' and a=='DiscussOthersProblems') or
        (a=='Complained' and b=='ReceivedComplaint') or (b=='Complained' and a=='ReceivedComplaint') then return 'comfort' end
    if (a=='IntellectualDiscussion' and b==a) or (a=='DiscussTopic' and b==a) or
        (a=='SharePersonalInsight' and b=='ShareOthersPersonalInsight') or
        (b=='SharePersonalInsight' and a=='ShareOthersPersonalInsight') then return 'discussion' end
    if a=='Argument' and b=='Argument' then return 'argument' end
end
R.contact_kind=contact_kind
local supported_thoughts={Talked=true,DiscussProblems=true,DiscussOthersProblems=true,Complained=true,ReceivedComplaint=true,
    IntellectualDiscussion=true,DiscussTopic=true,SharePersonalInsight=true,ShareOthersPersonalInsight=true,Argument=true}
local function integer(v)
    return type(v)=='number' and v==v and v>=0 and v<=2147483647 and v%1==0
end
local function date(year,tick)
    return integer(year) and integer(tick) and tick<R.YEAR_TICKS
end
local function stamp(year,tick) return year*R.YEAR_TICKS+tick end
local function pair(a,b) return math.min(a,b)..':'..math.max(a,b) end
local function own_mood(person,year,tick)
    local found,count=nil,0
    for _,e in ipairs(person.emotions or {}) do
        if type(e)=='table' and supported_thoughts[e.thought] and e.memory==false and
            e.year==year and e.year_tick==tick and type(e.emotion)=='string' and e.emotion~='' then
            found=e;count=count+1
        end
    end
    return found,count
end
function R.derive(input)
    input=input or {}
    local out={}
    local d={people=0,links=0,recent_links=0,candidates=0,accepted=0,unknown_partner=0,
        ambiguous_contact=0,missing_mood=0,ambiguous_mood=0,existing_activity=0,nonreciprocal=0,
        invalid_contact=0,stale_contact=0,future_contact=0,missing_info=0,ambiguous_identity=0}
    if not date(input.year,input.year_tick) then return out,d end
    local now=stamp(input.year,input.year_tick)
    local window=integer(input.max_age) and math.min(input.max_age,1200) or 1200
    local people,by_hf,info={},{},{}
    for id,p in pairs(input.people or {}) do
        if type(p)=='table' and integer(id) and p.id==id and integer(p.histfig_id) then
            people[id]=p;d.people=d.people+1
            if by_hf[p.histfig_id]~=nil then by_hf[p.histfig_id]=false;d.ambiguous_identity=d.ambiguous_identity+1
            else by_hf[p.histfig_id]=id end
        end
    end
    for id,p in pairs(people) do
        local r={recent={},by_target={},at_tick={}}
        info[id]=r
        -- The adapter may discard only verified stale dates before copying
        -- native records. Preserve complete scan/rejection gauges nonetheless.
        local skipped=integer(p.skipped_stale_contacts) and p.skipped_stale_contacts or 0
        d.links=d.links+skipped;d.stale_contact=d.stale_contact+skipped
        if p.contacts_omitted==true and type(p.emotions)=='table' and #p.emotions==0 then
            r.omitted=true
            d.scope='nonempty_active_social_moods'
            d.omitted_no_mood_people=(d.omitted_no_mood_people or 0)+1
        elseif type(p.contacts)~='table' then d.missing_info=d.missing_info+1 end
        for _,l in ipairs(type(p.contacts)=='table' and p.contacts or {}) do
            d.links=d.links+1
            if type(l)~='table' or not date(l.year,l.year_tick) then d.invalid_contact=d.invalid_contact+1
            else
                local t=stamp(l.year,l.year_tick);local age=now-t
                if age<0 then d.future_contact=d.future_contact+1
                elseif age>window then d.stale_contact=d.stale_contact+1
                else
                    d.recent_links=d.recent_links+1
                    -- Count every record, including absent/nonresident partners.
                    -- A group must not turn into a dyad after filtering residents.
                    r.at_tick[t]=(r.at_tick[t] or 0)+1
                    if not integer(l.histfig_id) or l.histfig_id==p.histfig_id then
                        d.invalid_contact=d.invalid_contact+1
                    else
                        r.recent[#r.recent+1]=l
                        r.by_target[l.histfig_id]=r.by_target[l.histfig_id] or {}
                        table.insert(r.by_target[l.histfig_id],l)
                        if not by_hf[l.histfig_id] then d.unknown_partner=d.unknown_partner+1 end
                    end
                end
            end
        end
    end
    local visited={}
    for id,p in pairs(people) do for _,l in ipairs(info[id].recent) do
        local other=by_hf[l.histfig_id]
        if other and other~=id and by_hf[p.histfig_id]==id then
            local lo,hi=math.min(id,other),math.max(id,other)
            local key=('contact:%d:%d:%d:%d'):format(lo,hi,l.year,l.year_tick)
            if not visited[key] then
                visited[key]=true;d.candidates=d.candidates+1
                local first,second=people[lo],people[hi]
                local forward=info[lo].by_target[second.histfig_id] or {}
                local reverse=info[hi].by_target[first.histfig_id] or {}
                local t=stamp(l.year,l.year_tick)
                if info[lo].omitted or info[hi].omitted then
                    d.omitted_no_mood_pairs=(d.omitted_no_mood_pairs or 0)+1
                elseif #forward~=1 or #reverse~=1 then
                    if #forward>1 or #reverse>1 then d.ambiguous_contact=d.ambiguous_contact+1
                    else d.nonreciprocal=d.nonreciprocal+1 end
                elseif forward[1].year~=reverse[1].year or forward[1].year_tick~=reverse[1].year_tick then
                    d.nonreciprocal=d.nonreciprocal+1
                elseif info[lo].at_tick[t]~=1 or info[hi].at_tick[t]~=1 then
                    d.ambiguous_contact=d.ambiguous_contact+1
                else
                    local ma,ca=own_mood(first,l.year,l.year_tick)
                    local mb,cb=own_mood(second,l.year,l.year_tick)
                    local kind=ma and mb and contact_kind(ma.thought,mb.thought)
                    if ca>1 or cb>1 then d.ambiguous_mood=d.ambiguous_mood+1
                    elseif ca~=1 or cb~=1 or not kind then d.missing_mood=d.missing_mood+1
                    elseif kind=='chat' and (input.existing_pairs or {})[pair(lo,hi)] then d.existing_activity=d.existing_activity+1
                    elseif ((input.existing_social_pairs or {})[pair(lo,hi)] or {})[kind] then d.existing_activity=d.existing_activity+1
                    else
                        local source={method='reciprocal_relation_contact',reciprocal=true,unique_contact=true,
                            participants_explicit=true,contact_year=l.year,contact_year_tick=l.year_tick,
                            first_hf_id=first.histfig_id,second_hf_id=second.histfig_id,
                            identity_source='historical_figure.info.relationships.hf_visual',
                            emotion_link='same_tick_reciprocal_contact_inference',emotion_link_inferred=true,
                            authored=true,verbatim=false}
                        if integer(forward[1].meet_count) then source.first_meet_count=forward[1].meet_count end
                        if integer(reverse[1].meet_count) then source.second_meet_count=reverse[1].meet_count end
                        if kind~='chat' then
                            source.method='reciprocal_social_contact';source.first_thought=ma.thought;source.second_thought=mb.thought
                        end
                        local first_id,second_id=lo,hi
                        if kind=='comfort' and (ma.thought=='DiscussOthersProblems' or ma.thought=='ReceivedComplaint') or
                            kind=='discussion' and ma.thought=='ShareOthersPersonalInsight' then
                            first_id,second_id=hi,lo
                            source.first_hf_id,source.second_hf_id=source.second_hf_id,source.first_hf_id
                            source.first_thought,source.second_thought=source.second_thought,source.first_thought
                            source.first_meet_count,source.second_meet_count=source.second_meet_count,source.first_meet_count
                        end
                        out[#out+1]={key=key,kind=kind,verified=true,contact_year=l.year,contact_year_tick=l.year_tick,
                            year=l.year,year_tick=l.year_tick,
                            participants={{id=first_id,histfig_id=people[first_id].histfig_id},{id=second_id,histfig_id=people[second_id].histfig_id}},source=source}
                        d.accepted=d.accepted+1
                    end
                end
            end
        end
    end end
    table.sort(out,function(a,b) return a.key<b.key end)
    return out,d
end
return R
