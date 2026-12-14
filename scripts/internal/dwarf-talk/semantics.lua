--@ module = true
-- Shared emotion, trait and relationship facts. No dialogue banks or generators.
local S={};semantics=S
local tones={
    FONDNESS='warm',AFFECTION='warm',CARING='warm',EMPATHY='warm',SYMPATHY='warm',GRATITUDE='warm',RELIEF='warm',
    HAPPINESS='bright',JOY='bright',CHEERFULNESS='bright',DELIGHT='bright',AMUSEMENT='bright',
    ENJOYMENT='bright',PLEASURE='bright',SATISFACTION='bright',CONTENTMENT='bright',
    INTEREST='curious',CURIOSITY='curious',ENTHUSIASM='curious',WONDER='curious',
    ACCEPTANCE='neutral',PRIDE='confident',
    BOREDOM='guarded',DISPLEASURE='guarded',ANNOYANCE='guarded',IRRITATION='guarded',
    FRUSTRATION='guarded',UNHAPPINESS='guarded',DISGUST='guarded',REVULSION='guarded',
    SADNESS='low',SORROW='low',DEJECTION='low',DISTRESS='low',SELF_PITY='low',LONELINESS='low',
    WORRY='uneasy',ANXIETY='uneasy',UNEASINESS='uneasy',NERVOUSNESS='uneasy',ANGST='uneasy',
    ANGER='angry',AGGRAVATION='angry',EXASPERATION='angry',RESENTMENT='angry',BITTERNESS='angry',
}
S.emotion_tones=tones
-- Exact emotion names belong in source/evidence UI. They are deliberately
-- separate from the broad writing tones and never interpolated into turn text.
S.language='en'
S.emotion_labels={DISGUST='Disgust',REVULSION='Revulsion'}
for token in pairs(tones) do
    local label=token:lower():gsub('_',' ')
    S.emotion_labels[token]=label:sub(1,1):upper()..label:sub(2)
end
S.emotion_labels.SELF_PITY='Self-pity'
S.emotion_labels.UNOBSERVED='Not recorded'


local function facet(p,token)
    local personality=p.personality
    if type(personality)~='table' or personality.source~='unit_personality.traits' or
        type(personality.traits)~='table' then return nil end
    local value=personality.traits[token]
    if type(value)~='number' or value~=value or value<0 or value>100 or value%1~=0 then return nil end
    return value
end

local function voice_style(p,tone)
    local value=facet(p,'POLITENESS')
    if (tone=='guarded' or tone=='angry') and value and value<=24 then
        return {style='direct',label='Direct',trait='POLITENESS',value=value,
            source='unit_personality.traits',authored=true}
    end
    value=facet(p,'CURIOUS')
    if tone=='curious' and value and value>=76 then
        return {style='inquisitive',label='Inquisitive',trait='CURIOUS',value=value,
            source='unit_personality.traits',authored=true}
    end
    value=facet(p,'GREGARIOUSNESS')
    if value and value<=24 then
        return {style='reserved',label='Reserved',trait='GREGARIOUSNESS',value=value,
            source='unit_personality.traits',authored=true}
    end
    value=facet(p,'ASSERTIVENESS')
    if value and value>=76 then
        return {style='assertive',label='Assertive',trait='ASSERTIVENESS',value=value,
            source='unit_personality.traits',authored=true}
    end
    value=facet(p,'POLITENESS')
    if value and value>=76 then
        return {style='considerate',label='Considerate',trait='POLITENESS',value=value,
            source='unit_personality.traits',authored=true}
    end
    value=facet(p,'GREGARIOUSNESS')
    if value and value>=76 then
        return {style='expressive',label='Expressive',trait='GREGARIOUSNESS',value=value,
            source='unit_personality.traits',authored=true}
    end
end

S.voice_style=voice_style

local function everyday_voice(person,tone,humor_allowed)
    local cheer=facet(person,'CHEER_PROPENSITY')
    if humor_allowed and cheer and cheer>=68 and
        (tone=='bright' or tone=='warm' or tone=='neutral' or tone=='confident') then
        return {style='wry',label='Wry',trait='CHEER_PROPENSITY',value=cheer,source='unit_personality.traits',authored=true}
    end
    local care=facet(person,'THOUGHTLESSNESS')
    if care and care<=32 then
        return {style='measured',label='Measured',trait='THOUGHTLESSNESS',value=care,source='unit_personality.traits',authored=true}
    end
end

function S.relationship_context(scene)
    local function plain(v) return type(v)=='table' and getmetatable(v)==nil end
    local function id(v) return type(v)=='number' and v>=0 and v<=2147483647 and v%1==0 end
    if not plain(scene) or scene.verified~=true or scene.kind~='chat' or scene.topic~=nil or
        not plain(scene.participants) or #scene.participants~=2 or not plain(scene.source) then return nil end
    local a,b=scene.participants[1],scene.participants[2]
    if not plain(a) or not plain(b) or not id(a.id) or not id(b.id) or a.id==b.id or
        not id(a.histfig_id) or not id(b.histfig_id) or a.histfig_id==b.histfig_id then return nil end
    local s=scene.source
    if s.method=='exact_two_person_socialize' then
        if s.pool_complete~=true or s.participants_explicit~=true then return nil end
    elseif s.method=='reciprocal_relation_contact' then
        if s.reciprocal~=true or s.unique_contact~=true or s.participants_explicit~=true or
            s.first_hf_id~=a.histfig_id or s.second_hf_id~=b.histfig_id then return nil end
    else return nil end
    local r=scene.relationship
    if not plain(r) or r.reciprocal~=true or r.first_unit_id~=a.id or r.second_unit_id~=b.id or
        r.first_histfig_id~=a.histfig_id or r.second_histfig_id~=b.histfig_id or
        not plain(r.evidence) or not plain(r.evidence.first) or not plain(r.evidence.second) then return nil end
    local first,second=r.evidence.first,r.evidence.second
    if first.source_histfig_id~=a.histfig_id or first.target_histfig_id~=b.histfig_id or
        second.source_histfig_id~=b.histfig_id or second.target_histfig_id~=a.histfig_id then return nil end
    local out={kind=r.kind,source=r.source,reciprocal=true,first_unit_id=a.id,second_unit_id=b.id,
        first_histfig_id=a.histfig_id,second_histfig_id=b.histfig_id,
        evidence={first={source_histfig_id=a.histfig_id,target_histfig_id=b.histfig_id},
            second={source_histfig_id=b.histfig_id,target_histfig_id=a.histfig_id}}}
    if r.kind=='friends' then
        if r.source~='reciprocal_hf_visual_friendship' or not id(first.love) or not id(second.love) or
            first.love<50 or first.love>100 or second.love<50 or second.love>100 or
            first.link_type~=nil or second.link_type~=nil then return nil end
        out.evidence.first.love=first.love;out.evidence.second.love=second.love
    elseif r.kind=='spouses' then
        if r.source~='reciprocal_histfig_spouse_links' or first.link_type~='spouse' or second.link_type~='spouse' or
            first.love~=nil or second.love~=nil or
            (first.unit_spouse_id~=nil and first.unit_spouse_id~=b.id) or
            (second.unit_spouse_id~=nil and second.unit_spouse_id~=a.id) then return nil end
        out.evidence.first.link_type='spouse';out.evidence.second.link_type='spouse'
        out.evidence.first.unit_spouse_id=first.unit_spouse_id;out.evidence.second.unit_spouse_id=second.unit_spouse_id
    else return nil end
    if r.sampled_year~=nil or r.sampled_year_tick~=nil then
        if not id(r.sampled_year) or not id(r.sampled_year_tick) or r.sampled_year_tick>=403200 then return nil end
        out.sampled_year=r.sampled_year;out.sampled_year_tick=r.sampled_year_tick
    end
    return out
end


-- Conversation purposes compose independent acts around owned facts. No native
-- reads, new timer or complete multi-turn dialogue strings live here.
local small_modes={brief=true,share=true,explore=true,compare=true,care=true}
S.smalltalk_acts={smalltalk_open=true,smalltalk_state=true,smalltalk_ask=true,smalltalk_answer=true,
 smalltalk_ack=true,smalltalk_care=true,smalltalk_boundary=true}
function S.smalltalk_plan(scene,fs,stage,seed)
 local f=fs[1];local ps=scene.participants;local owner=f.owner==ps[1].id and 1 or 2;local listener=3-owner
 local tone=S.emotion_tones[ps[listener].emotion];local own_tone=S.emotion_tones[ps[owner].emotion]
 local a,b=S.voice_style(ps[owner],own_tone),S.voice_style(ps[listener],tone)
 local relationship=S.relationship_context{verified=true,kind='chat',source=scene.source,participants=ps,relationship=scene.relationship}
 local relation=relationship and relationship.kind or 'unspecified'
 local mode
 if tone=='low' or tone=='angry' or tone=='guarded' or a and a.style=='reserved' and b and b.style=='reserved'then mode='brief'
 elseif (relation=='friends' or relation=='spouses') and (own_tone=='low' or own_tone=='uneasy')then mode='care'
 elseif fs[2] and (f.kind=='liking' or f.kind=='experience') and not (b and b.style=='inquisitive')then mode='compare'
 elseif b and (b.style=='inquisitive' or b.style=='assertive')then mode='explore'
 elseif relation~='unspecified'then mode='share'
 else mode=seed%2==0 and 'explore' or 'share'end
 return {schema=1,revision=3,purpose='share_'..f.kind,owner=f.owner,mode=mode,relation=relation,revisit=stage==2,
  response=mode~='compare' and 'listen' or f.kind=='liking' and fs[2].target==f.target and 'shared' or 'parallel'}
end
function S.smalltalk_steps(owner,c)
 local listener=3-owner
 if c.mode=='brief'then
  return owner==1 and {{1,'smalltalk_state',1},{2,'smalltalk_ack',1}} or {{1,'smalltalk_open',1},{2,'smalltalk_state',1}}
 elseif c.mode=='compare'then
  if owner==1 then return {{1,'smalltalk_state',1},{2,'smalltalk_state',2},{1,'smalltalk_ask',2},{2,'smalltalk_answer',2}}end
  return {{1,'smalltalk_state',2},{2,'smalltalk_state',1},{1,'smalltalk_ask',1},{2,'smalltalk_answer',1}}
 end
 local response=c.mode=='care' and 'smalltalk_care' or c.mode=='share' and 'smalltalk_ack' or 'smalltalk_ask'
 local answer=c.mode=='care' and 'smalltalk_boundary' or 'smalltalk_answer'
 if owner==1 then return {{owner,'smalltalk_state',1},{listener,response,1},{owner,answer,1},{listener,'smalltalk_ack',1}}end
 return {{listener,'smalltalk_open',1},{owner,'smalltalk_state',1},{listener,response,1},{owner,answer,1}}
end
function S.smalltalk_valid(m)
 local c=m.procedural.casual;local fs=m.procedural.facts
 if type(c)~='table' or not small_modes[c.mode] or (fs[1].kind~='liking' and fs[1].kind~='trade' and fs[1].kind~='experience')then return false end
 local expected=S.smalltalk_plan(m,fs,m.procedural.stage,m.procedural.seed)
 for k,v in pairs(expected)do if c[k]~=v then return false end end
 for k in pairs(c)do if expected[k]==nil then return false end end
 if c.mode=='compare' and (#fs~=2 or fs[2].kind~=fs[1].kind or fs[2].owner==fs[1].owner or fs[2].category~=fs[1].category)then return false end
 if c.mode~='compare' and #fs~=1 then return false end
 if fs[1].kind=='experience' and m.procedural.stage~=1 then return false end
 local owner=c.owner==m.participants[1].id and 1 or 2
 local steps=S.smalltalk_steps(owner,c)
 if #m.turns~=#steps or m.procedural.closed~=(c.mode=='brief' or c.revisit or fs[1].kind=='experience')then return false end
 for i,s in ipairs(steps)do local t=m.turns[i]
  if t.speaker_id~=m.participants[s[1]].id or not t.meaning or t.meaning.act~=s[2] or t.meaning.fact~=s[3]then return false end
  if t.meaning.realization_key~=s[2]..'.'..fs[s[3]].kind..'.'..c.mode then return false end
  if (s[2]=='smalltalk_state' or s[2]=='smalltalk_answer' or s[2]=='smalltalk_boundary') and fs[s[3]].owner~=t.speaker_id then return false end
 end
 return true
end
function S.smalltalk_keys()
 local keys={};for act in pairs(S.smalltalk_acts)do for _,kind in ipairs{'liking','trade','experience'}do for mode in pairs(small_modes)do
  keys[act..'.'..kind..'.'..mode]=true
 end end end;return keys
end
function S.smalltalk_render(step,fs,c,trades,W)
 local f=fs[step.fact];local act=step.act;local key=act..'.'..f.kind..'.'..c.mode
 local v=f.kind=='experience' and W.experience_vocabulary(f) or f.kind=='trade' and trades[f.token] or nil
 local subject=f.label
 local callback=c.revisit and step.reply_to==nil and ('We spoke about '..subject..' last time. ') or ''
 if act=='smalltalk_open'then
  if f.kind=='experience'then return 'Has anything stood out to you lately?',key end
  return callback..(c.revisit and 'Would you like to say more about it?' or f.kind=='trade' and 'What catches your attention in '..subject..'?' or 'What sort of '..(f.category=='drink' and 'drink' or 'material')..' appeals to you?'),key
 elseif act=='smalltalk_state'then
  if f.kind=='experience'then
   if v.account then return v.account,key end
   if v.positive then return (step.reply_act=='smalltalk_state' and 'For my part, I enjoyed ' or 'I enjoyed ')..v.event..' recently.',key end
   return 'Recently, I had '..v.event..'. I found it '..v.judgement..'; I would rather not repeat it.',key
  end
  return callback..(f.kind=='liking' and 'I like '..f.label..'.' or 'When I think about '..f.label..', '..v.focus..' draws my attention.'),key
 elseif act=='smalltalk_ask'then
  if f.kind=='experience'then return v.question..'?',key end
  if c.revisit then
   return f.kind=='trade' and 'If someone unfamiliar with '..f.label..' asked about it, would you start with '..v.focus..'?' or
    f.category=='drink' and 'Would you choose it only for yourself, or suggest that others try it?' or
    'If someone preferred a different material, would you still want to share your interest?',key
  end
  if f.kind=='trade'then return 'Is it '..v.focus..' itself that interests you, or how it affects '..v.other..'?',key end
  return f.category=='drink' and 'Is that what you would choose for your own cup?' or 'Would you rather see it in a useful object, or keep a piece just to look at?',key
 elseif act=='smalltalk_answer'then
  if f.kind=='experience'then
   if c.mode=='share'then return v.positive and 'I would make time for another, if I could.' or 'I would rather leave that experience behind and have a better time of it next time.',key end
   return v.answer..'.',key
  end
  if c.revisit then
   return f.kind=='trade' and 'I would start with '..v.focus..', then explain how '..v.other..' affects '..v.other_effect..'.' or
    f.category=='drink' and 'I could suggest '..f.label..', and leave them to decide whether they liked it.' or
    'I could enjoy talking about '..f.label..' without needing them to prefer it too.',key
  end
  if f.kind=='trade'then return 'The two go together: '..v.focus..' affects '..v.effect..', while '..v.other..' affects '..v.other_effect..'.',key end
  if f.category=='drink'then return 'For my own cup, yes. I would leave everyone else to choose theirs.',key end
  return 'A useful thing made of '..f.label..' could be lovely. I would also be happy just to look at a piece.',key
 elseif act=='smalltalk_care'then
  return c.relation=='spouses' and 'You can tell me as much or as little as you like.' or 'I am listening. What has been on your mind?',key
 elseif act=='smalltalk_boundary'then
  return 'Just '..subject..' for now. I would rather keep it to that.',key
 elseif act=='smalltalk_ack'then
  if c.mode=='brief'then return 'I hear you.',key end
  if step.reply_act=='smalltalk_state'then
   if c.relation~='unspecified'then return 'I am glad you told me. What would you like to say about it?',key end
   return f.kind=='experience' and (v.positive and 'Would you make time for more of that, or was once enough?' or 'Would you rather talk about it, or leave that experience behind?') or 'Would you like to say more about '..subject..'?',key
  end
  return f.kind=='experience' and v.close..'.' or f.kind=='trade' and 'That gives me another way to think about '..f.label..'.' or
   c.relation~='unspecified' and 'I am glad we had a little time to talk.' or 'Then we can each enjoy what we like.',key
 end
end
-- Revision 4 migrates all ordinary taste/occupation traffic. Revision 3 above
-- remains a frozen contract for saved records and the separate daily scenes.
local talk_acts={talk_open=true,talk_state=true,talk_offer=true,talk_ask=true,talk_answer=true,
 talk_limit=true,talk_qualify=true,talk_check=true,talk_explain=true,talk_boundary=true,talk_close=true}
S.conversation_acts=talk_acts
local function conversation_options(scene,fs,stage)
 local f=fs[1];local ps=scene.participants;local owner=f.owner==ps[1].id and 1 or 2
 local tone,own=S.emotion_tones[ps[3-owner].emotion],S.emotion_tones[ps[owner].emotion]
 local a,b=S.voice_style(ps[owner],own),S.voice_style(ps[3-owner],tone)
 local r=S.relationship_context{verified=true,kind='chat',source=scene.source,participants=ps,relationship=scene.relationship}
 local relation=r and r.kind or 'unspecified'
 if tone=='low' or a and b and a.style=='reserved' and b.style=='reserved'then return {'brief'},relation end
 if tone=='angry' or tone=='guarded'then
  return b and (b.style=='direct' or b.style=='assertive') and {'challenge'} or {'brief'},relation
 end
 if (relation~='unspecified' or b and b.style=='considerate') and (own=='low' or own=='uneasy')then return {'care'},relation end
 if own=='low'then return {'brief'},relation end
 if b and b.style=='assertive'then return {'challenge'},relation end
 if b and b.style=='inquisitive'then return {'explore'},relation end
 if stage==2 then return f.kind=='trade' and {'explore','weigh'} or {'explore'},relation end
 local out={'share','explore'}
 if f.kind=='trade'then out[#out+1]='weigh'
 elseif fs[2] and fs[2].kind=='liking' and fs[2].owner~=f.owner and fs[2].category==f.category then out[#out+1]='compare'end
 return out,relation
end
function S.conversation_plan(scene,fs,stage,seed,recent,chosen)
 local f=fs[1];local options,relation=conversation_options(scene,fs,stage)
 if chosen then local found=false;for _,mode in ipairs(options)do if mode==chosen then found=true end end;if not found then return end
 else
  local counts={};for i=1,math.min(#(recent or {}),32)do local h=recent[i];local c=h.procedural_conversation;local prior=(h.procedural_facts or {})[1]
   if type(c)=='table' and c.revision==4 and type(prior)=='table' and prior.owner==f.owner and prior.kind==f.kind and
    (prior.target or prior.token)==(f.target or f.token)then counts[c.mode]=(counts[c.mode] or 0)+1 end
  end
  local least,tied=nil,{};for _,mode in ipairs(options)do local n=counts[mode] or 0
   if least==nil or n<least then least=n;tied={}end;if n==least then tied[#tied+1]=mode end
  end
  chosen=tied[1+seed%#tied]
 end
 return {schema=1,revision=4,purpose='share_'..f.kind,owner=f.owner,mode=chosen,relation=relation,revisit=stage==2,
  response=chosen~='compare' and 'listen' or fs[2].target==f.target and 'shared' or 'parallel'}
end
function S.conversation_closed(c)
 return c.revisit or c.mode~='explore' and c.mode~='weigh'
end
function S.conversation_steps(owner,c)
 local listener=3-owner;local steps={};local function add(who,act,fact)steps[#steps+1]={who,act,fact or 1}end
 if c.mode=='brief'then
  if owner==1 then add(owner,'talk_state');add(listener,'talk_close')else add(listener,'talk_offer');add(owner,'talk_state')end
 elseif c.mode=='care'then
  if owner==2 then add(listener,'talk_offer')end;add(owner,'talk_state');add(listener,'talk_offer');add(owner,'talk_boundary')
 elseif c.mode=='share'then
  if owner==1 then add(owner,'talk_state');add(listener,'talk_offer');add(owner,'talk_answer')
  else add(listener,'talk_open');add(owner,'talk_state');add(listener,'talk_offer')end
 elseif c.mode=='compare'then
  add(1,'talk_state',owner==1 and 1 or 2);add(2,'talk_state',owner==1 and 2 or 1)
  add(1,'talk_ask',owner==1 and 2 or 1);add(2,'talk_answer',owner==1 and 2 or 1);add(1,'talk_close',owner==1 and 2 or 1)
 elseif c.mode=='challenge'then
  if owner==2 then add(listener,'talk_open')end;add(owner,'talk_state');add(listener,'talk_limit');add(owner,'talk_qualify')
 else -- exploration and weighing a practical limitation have different acts
  if owner==2 then add(listener,'talk_open')end;add(owner,'talk_state')
  if c.revisit then add(listener,'talk_check');add(owner,'talk_explain')
  else add(listener,c.mode=='weigh' and 'talk_limit' or 'talk_ask');add(owner,c.mode=='weigh' and 'talk_qualify' or 'talk_answer')
   if owner==1 then add(listener,'talk_check');add(owner,'talk_explain')end
  end
 end
 return steps
end
function S.conversation_valid(m)
 local c=m.procedural.casual;local fs=m.procedural.facts;local f=fs[1]
 if type(c)~='table' or (f.kind~='liking' and f.kind~='trade')then return false end
 local expected=S.conversation_plan(m,fs,m.procedural.stage,m.procedural.seed,nil,c.mode)
 if not expected then return false end
 for k,v in pairs(expected)do if c[k]~=v then return false end end;for k in pairs(c)do if expected[k]==nil then return false end end
 if c.mode=='compare'then
  if #fs~=2 or fs[2].kind~='liking' or f.kind~='liking' or fs[2].owner==f.owner or fs[2].category~=f.category then return false end
 elseif #fs~=1 then return false end
 if m.procedural.closed~=S.conversation_closed(c)then return false end
 local owner=f.owner==m.participants[1].id and 1 or 2;local steps=S.conversation_steps(owner,c)
 if #m.turns~=#steps then return false end
 for i,s in ipairs(steps)do local t=m.turns[i];local a=t.meaning
  if not a or t.speaker_id~=m.participants[s[1]].id or a.act~=s[2] or a.fact~=s[3] or
   a.realization_key~=s[2]..'.'..fs[s[3]].kind..'.'..c.mode then return false end
  if (s[2]=='talk_state' or s[2]=='talk_answer' or s[2]=='talk_qualify' or s[2]=='talk_explain' or s[2]=='talk_boundary') and fs[s[3]].owner~=t.speaker_id then return false end
 end
 return true
end
function S.conversation_keys()
 local out={};for act in pairs(talk_acts)do for _,kind in ipairs{'liking','trade'}do for _,mode in ipairs{'brief','care','share','compare','challenge','explore','weigh'}do
  out[act..'.'..kind..'.'..mode]=true
 end end end;return out
end
local work_openings={
    MINER="When you start a dig, what do you check first?",
    CARPENTER="What do you look at before making the first cut?",
    MASON="When you're working stone, what do you check first?",
    BLACKSMITH="What's the first thing you check when you're fitting a metal part?",
    PLANTER="What do you look at before you put the first seed in?",
    BREWER="What's the first thing you get in order before brewing?",
    COOK="What do you get ready first when you're about to cook?",
    WEAVER="When you start a strip of cloth, what do you keep an eye on?",
    ANIMAL_TRAINER="What's the first thing you watch when you go up to an animal?",
    DOCTOR="Before you start tending someone, what do you make sure of?",
    AXEMAN="When you start a drill, what do you get right first?",
    WOODCRAFTER="Before you start on a piece, what do you want settled?",
    MECHANIC="When two parts have to move together, what do you look at first?",
    FISHERMAN="What do you look for before you settle down to fish?",
}
function S.conversation_render(step,fs,c,trades)
 local f,first=fs[step.fact],fs[1];local act=step.act;local trade=f.kind=='trade' and trades[f.token]
 local drink=f.category=='drink';local key=act..'.'..f.kind..'.'..c.mode
 local callback=c.revisit and not step.reply_to and 'We spoke about '..first.label..' last time. ' or ''
 local line
 if act=='talk_open' or act=='talk_offer' and not step.reply_to and (c.mode=='brief' or c.mode=='care') then
  line=c.revisit and 'There was something else I wanted to ask about it.' or trade and work_openings[f.token] or
   drink and "If the choice was yours, what'd you put in your cup?" or "Making something for yourself, what would you reach for?"
 elseif act=='talk_state'then
  line=trade and 'In '..f.label..', '..trade.focus..' is worth watching.' or
   c.response=='shared' and step.reply_act=='talk_state' and 'I like '..f.label..' too.' or
   (step.reply_act=='talk_state' and 'For my part, I like ' or 'I like ')..f.label..'.'
 elseif act=='talk_offer'then
  if c.mode=='brief'then line='I can listen for a moment.'
  elseif c.mode=='care'then line=step.reply_act==nil and 'We can keep this short if you like.' or c.relation=='spouses' and 'Tell me as much or as little as you like.' or 'Would you like to talk it through, or leave the details for another time?'
  elseif trade then line=step.reply_to==2 and 'That might be a good place for someone new to '..f.label..' to begin.' or 'If you were introducing someone to '..f.label..', would you begin with '..trade.focus..'?'
  elseif drink then line='If we shared a table, we could each choose our own drink.'
  else line='We could enjoy different materials without having to settle on one.'end
 elseif act=='talk_ask'then
  if trade then line='What would watching '..trade.focus..' help someone notice?'
  elseif c.mode=='compare'then line=drink and 'Would you suggest that I try '..f.label..', or leave me to choose?' or 'Would you show me a piece of '..f.label..', or something made from it?'
  else line=drink and 'Would you choose it just for your own cup, or suggest that others try it?' or 'Would you rather see it in a useful object, or keep a piece just to look at?'end
 elseif act=='talk_answer'then
  if trade then line=c.mode=='share' and 'I would start there, then explain how '..trade.other..' affects '..trade.other_effect..'.' or 'It can affect '..trade.effect..'; that gives someone a reason to pay attention.'
  elseif c.mode=='compare'then line=drink and 'I could suggest '..f.label..', and leave you to decide whether you liked it.' or 'A piece of '..f.label..' would be enough to start with. I would be curious what caught your eye.'
  elseif c.mode=='share'then line=drink and 'That would suit me. I could have '..f.label..' and leave your cup to you.' or 'I would be happy to talk about '..f.label..', even if you preferred something else.'
  else line=drink and 'I could suggest '..f.label..', but I would let each person choose.' or 'Either could appeal to me. A useful thing made of '..f.label..' could be lovely to look at too.'end
 elseif act=='talk_limit'then
  line=trade and 'Would '..trade.focus..' alone tell you '..trade.other_effect..'?' or
   drink and 'Would you expect everyone at a table to want '..f.label..'?' or 'Would liking '..f.label..' tell you whether a particular object worked well?'
 elseif act=='talk_qualify'then
  line=trade and 'No. I would also consider '..trade.other..'; it affects '..trade.other_effect..'.' or
   drink and 'No. It is my preference; I would ask the others what they wanted.' or 'No. I would still have to look at what the object was meant to do.'
 elseif act=='talk_check'then
  if trade then
   line=c.revisit and 'If someone understood '..trade.focus..' but overlooked '..trade.other..', what would you point out?' or
    c.mode=='weigh' and 'How would you explain that difference to someone new to '..f.label..'?' or 'Would '..trade.focus..' also tell you '..trade.other_effect..'?'
  else line=c.revisit and (drink and 'If someone tried it and preferred another drink, would you still suggest it again?' or 'If someone noticed something different in it, would you want to hear their view?') or
   drink and 'What if they tried it and preferred something else?' or 'Would the intended use change what you looked for in it?'
  end
 elseif act=='talk_explain'then
  if trade then line=c.revisit and 'I would draw attention to '..trade.other..', and explain how it changes '..trade.other_effect..'.' or
   c.mode=='weigh' and 'I would separate the two: '..trade.focus..' affects '..trade.effect..', while '..trade.other..' affects '..trade.other_effect..'.' or
   'Not on its own. I would look at '..trade.other..' as well before drawing that conclusion.'
  elseif c.revisit then line=drink and 'I would leave that choice to them. There could be another drink we both wanted to try.' or 'I would. I might notice something in '..f.label..' that I had passed over.'
  else line=drink and 'Then they could choose that instead. I could still enjoy '..f.label..'.' or 'It would. My liking for '..f.label..' would not settle how well it suited every use.'end
 elseif act=='talk_boundary'then line='Just '..f.label..' for now. I would rather keep it to that.'
 elseif act=='talk_close'then line=c.mode=='brief' and (drink and "Tell me what you'd pour another time." or "Show me what you like about it sometime.") or
  drink and "Next time, let me try a sip of yours. You can have a taste of mine." or "Bring me a piece to look at sometime. I want to see what caught your eye."end
 return callback..assert(line,'Unknown conversation act'),key
end
-- Revision 5 adds owned viewpoints without changing revision 4's saved contract.
local situated_views={
 cup={angle='For my own cup, I would choose what I enjoyed without choosing for everyone else.',ask='Would you suggest it to someone who preferred another drink?',answer='I could offer a suggestion and leave them to choose their own cup.',check='What if they tried it and still preferred something else?',explain='Then they could have that instead; I could still enjoy my own choice.'},
 personal={angle='I would be happy simply noticing what catches my eye.',ask='Would you need a use for it before you could enjoy it?',answer='No. Enjoying it would be enough; I would not need to turn it into a task.',check='Would someone noticing something different spoil it for you?',explain='No. Their attention could go elsewhere without taking anything away from mine.'},
 fit={angle='I tend to think about how parts would meet before judging the finish.',ask='Would a fine finish make up for parts that did not fit?',answer='Not for me. I would want the parts to meet properly before judging the finish.',check='What if a later adjustment disturbed the fit?',explain='I would check the meeting surfaces again before judging the finish.'},
 outline={angle='I tend to notice the overall outline before the finer marks.',ask='Would fine detail make up for an outline you did not like?',answer='Not for me. I would still want to look at the whole outline.',check='What if a detail drew attention away from that outline?',explain='I would look at the whole piece again before deciding which details belonged.'},
 access={angle='I picture whether something would leave a clear way through, rather than only how it would look.',ask='Would you admire it just as much if it made a passage difficult?',answer='I could like the material and still want a clear way through.',check='Would one clear entrance settle the question of access?',explain='No. I would think about the route beyond it as well.'},
 table={angle='When I picture drinks at a table, I wonder what each person would choose.',ask='Would you choose the same drink for the whole table?',answer='I would ask what they wanted rather than make my taste everyone else\'s.',check='What if someone preferred something quite different?',explain='They could choose that. A shared table would not need identical cups.'},
 rest={angle='I would rather enjoy it without giving myself another task.',ask='Would you leave any plans for another day?',answer='Yes. I would rather leave a little time with nothing to finish.',check='What if someone suggested making a small task of it?',explain='I could leave that suggestion for later and still enjoy the moment.'},
 company={angle='Hearing what someone else noticed could be part of the pleasure.',ask='Would you need them to like the same thing?',answer='No. I would rather hear what caught their attention than make them agree with me.',check='What if they did not feel like discussing it?',explain='I could leave the invitation open rather than press for a conversation.'},
 study={angle='I would start with one thing I could look at carefully.',ask='Would you try to take in every detail at once?',answer='I would choose one feature first and leave the rest until I had made sense of it.',check='What if that first feature raised another question?',explain='I would keep the question in view rather than rush on to a different subject.'},
 purpose={angle='I tend to ask what something would need to do before judging it.',ask='Would liking the material settle whether it suited every use?',answer='No. I could like it and still want to consider the intended use.',check='What if the intended use changed?',explain='I would reconsider the choice instead of treating my liking as an answer to everything.'},
 private={angle='I would enjoy it without needing to make a whole discussion of it.',ask='Would you rather leave the details there?',answer='For now, yes. I would be content to leave it at that.',check='Would you want to choose when to return to it?',explain='Yes. I would rather come back to it when I felt like talking.'},
 detail={angle='I would want to look more closely before settling on a view.',ask='Would your first impression be enough for you?',answer='It would give me a place to begin, though I might notice something else on a closer look.',check='What if another look changed your first impression?',explain='I would rather revise my view than ignore what I had noticed.'},
}
function S.situated_catalog()local out={};for k,v in pairs(situated_views)do out[k]={};for a,b in pairs(v)do out[k][a]=b end end;return out end
local function viewpoint(p,f,focus)
 if focus and focus.token=='TakeItEasy'then return {lens='rest'}end
 if focus and (focus.token=='Socialize' or focus.token=='BeWithFriends' or focus.token=='BeWithFamily')then return {lens='company'}end
 if f.kind=='trade'then return {lens='trade'}end
 local o=p.occupation
 if type(o)=='table' and o.source=='unit.profession'then for _,field in ipairs{'profession','profession2'}do
  local token,id=o[field],o[field..'_id'];local lens
  if f.category=='metal' and ({BLACKSMITH=true,METALCRAFTER=true,WEAPONSMITH=true,ARMORER=true})[token]then lens='fit'
  elseif f.category=='stone' and ({MASON=true,STONECRAFTER=true,ENGRAVER=true})[token]then lens='outline'
  elseif (f.category=='metal' or f.category=='stone') and token=='MINER'then lens='access'
  elseif f.category=='drink' and (token=='BREWER' or token=='COOK')then lens='table'end
  if lens and type(id)=='number' and id>=0 and id%1==0 and id<=2147483647 then return {lens=lens,occupation=token,profession_id=id}end
 end end
 if focus and (focus.token=='PracticeSkill' or focus.token=='LearnSomething' or focus.token=='BeCreative')then return {lens='study'}end
 if focus and focus.token=='CraftObject'then return {lens='purpose'}end
 local quiet,careful,curious=facet(p,'GREGARIOUSNESS'),facet(p,'THOUGHTLESSNESS'),facet(p,'CURIOUS')
 if f.category=='drink'then return {lens=quiet and quiet<=24 and 'private' or curious and curious>=76 and 'detail' or 'cup'}end
 return {lens=quiet and quiet<=24 and 'private' or careful and careful<=24 and 'purpose' or curious and curious>=76 and 'detail' or 'personal'}
end
function S.situated_relevant(f,need,p)
 if f.kind~='liking' or f.category~='drink'then return true end
 if need.token=='CraftObject' or need.token=='BeCreative'then return false end
 if need.token=='PracticeSkill'then return viewpoint(p,f).lens=='table'end
 return true
end
function S.situated_plan(scene,fs,stage,seed,recent,chosen)
 local f=fs[1];local owner=f.owner==scene.participants[1].id and 1 or 2
 local focus=fs[2] and fs[2].kind=='need' and fs[2].owner==f.owner and 2 or nil
 if focus and not S.situated_relevant(f,fs[focus],scene.participants[owner])then return end
 local view=viewpoint(scene.participants[owner],f,focus and fs[focus])
 local options,relation=conversation_options(scene,fs,stage)
 local owner_voice=S.voice_style(scene.participants[owner],S.emotion_tones[scene.participants[owner].emotion])
 local peer_voice=S.voice_style(scene.participants[3-owner],S.emotion_tones[scene.participants[3-owner].emotion])
 local forced=#options==1 and (options[1]=='brief' or options[1]=='care' or options[1]=='challenge')
 if not forced and (view.lens=='rest' or view.lens=='private' or owner_voice and owner_voice.style=='reserved')then options={'brief','share'}
 elseif not forced and stage==1 and relation~='unspecified' and not (peer_voice and peer_voice.style=='inquisitive')then options={'share'}
  if fs[2] and fs[2].kind=='liking'then options[#options+1]='compare'end
 end
 if chosen then local found=false;for _,mode in ipairs(options)do if mode==chosen then found=true end end;if not found then return end
 else
  local count={};for i=1,math.min(#(recent or {}),32)do local h=recent[i];local c=h.procedural_conversation;local prior=(h.procedural_facts or {})[1]
   if type(c)=='table' and (c.revision==4 or c.revision==5) and type(prior)=='table' and prior.owner==f.owner and prior.kind==f.kind and (prior.target or prior.token)==(f.target or f.token)then count[c.mode]=(count[c.mode]or 0)+1 end
  end
  local least,tied;for _,mode in ipairs(options)do local n=count[mode]or 0
   if least==nil or n<least then least=n;tied={}end;if n==least then tied[#tied+1]=mode end
  end;chosen=tied[1+seed%#tied]
 end
 local other=chosen=='compare' and fs[2] and viewpoint(scene.participants[3-owner],fs[2])or nil
 local curious_owner,curious_peer=facet(scene.participants[owner],'CURIOUS'),facet(scene.participants[3-owner],'CURIOUS')
 local extended=stage==1 and (chosen=='explore' or chosen=='weigh') and (curious_owner and curious_owner>=76 or curious_peer and curious_peer>=76)
 return {schema=1,revision=5,purpose='share_'..f.kind,owner=f.owner,mode=chosen,relation=relation,revisit=stage==2,focus=focus,depth=extended and 'extended' or 'ordinary',
  viewpoint=view,other_viewpoint=other,response=chosen~='compare' and 'listen' or fs[2].target==f.target and 'shared' or 'parallel'}
end
function S.situated_steps(owner,c)
 if c.mode~='share' and c.mode~='explore' and c.mode~='weigh'then return S.conversation_steps(owner,c)end
 local peer=3-owner;local out={};local function add(who,act)out[#out+1]={who,act,1}end
 if owner==2 then add(peer,'talk_open')end;add(owner,'talk_state')
 if c.mode=='share'then add(peer,'talk_offer')
 elseif c.revisit or c.depth=='extended' and owner==2 then add(peer,'talk_check');add(owner,'talk_explain')
 else add(peer,c.mode=='weigh' and 'talk_limit' or 'talk_ask');add(owner,c.mode=='weigh' and 'talk_qualify' or 'talk_answer')
  if owner==1 and (c.depth=='extended' or c.viewpoint.lens=='trade' and c.mode=='weigh')then add(peer,'talk_check');add(owner,'talk_explain')end
 end;return out
end
function S.situated_keys()
 local out={};for k in pairs(S.conversation_keys())do out[k..'.situated']=true end;return out
end
function S.situated_valid(m,N)
 local c=m.procedural.casual;local fs=m.procedural.facts
 if type(c)~='table' or c.revision~=5 or (fs[1].kind~='liking' and fs[1].kind~='trade')then return false end
 if fs[2] and not (fs[2].kind=='need' and fs[2].owner==fs[1].owner or fs[1].kind=='liking' and fs[2].kind=='liking' and fs[2].owner~=fs[1].owner and fs[2].category==fs[1].category)then return false end
 local expected=S.situated_plan(m,fs,m.procedural.stage,m.procedural.seed,nil,c.mode)
 if not expected then return false end
 local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end
  for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
 if not same(c,expected) or m.procedural.closed~=S.conversation_closed(c) or (fs[2] and fs[2].kind=='liking' and c.mode~='compare')then return false end
 local owner=fs[1].owner==m.participants[1].id and 1 or 2;local steps=S.situated_steps(owner,c)
 if #steps~=#m.turns then return false end
 for i,s in ipairs(steps)do local t=m.turns[i];local a=t.meaning
  if not a or t.speaker_id~=m.participants[s[1]].id or a.act~=s[2] or a.fact~=s[3] or a.realization_key~=s[2]..'.'..fs[s[3]].kind..'.'..c.mode..'.situated'then return false end
  if (s[2]=='talk_state' or s[2]=='talk_answer' or s[2]=='talk_qualify' or s[2]=='talk_explain' or s[2]=='talk_boundary')and fs[s[3]].owner~=t.speaker_id then return false end
 end
 return true
end
local concrete_trades={
    MINER={
        "I'd think about where the first passage would break through before deciding the next cut.",
        "Would you open it straight through?",
        "I'd leave room to bring the loose stone out. A narrow opening fills up fast.",
        "What if the easiest way out crosses the next digging face?",
        "I'd change the order of cuts. No use opening a route only to work across it straight away.",
        "A clear way back would matter to me as well. Loose stone soon takes up the room you thought you had.",
    },
    CARPENTER={
        "I'd look for where the grain turns before cutting a narrow part.",
        "Would you cut the shape out first?",
        "I'd leave some wood around a thin edge until the rough cuts were done.",
        "And if the grain runs right out through that edge?",
        "I'd turn the piece if I could. A pretty shape won't hold a split together.",
        "A thin edge is worth leaving till later. There's less wood to hold on to once it's cut.",
    },
    MASON={
        "I'd want the stone to sit without rocking before bothering with its face.",
        "Would you flatten the whole underside?",
        "I'd check where it actually touches first. A high spot can make a sound piece wobble.",
        "What if dressing the face changes where it sits?",
        "I'd set it down again and check. I'd rather find the wobble before fitting the next stone.",
        "A wobble would spoil it for me too, however fine the face looked.",
    },
    BLACKSMITH={
        "I'd check the join while I could still get at both sides of it.",
        "Before putting the finish on it?",
        "Aye. A smooth face can hide where the edges aren't meeting.",
        "And if it catches only when the parts move?",
        "I'd move it through the whole stroke before polishing it. Best to find the catch while there's room to work.",
        "You'd still have room to find the bad edge then. Harder once it's all closed up.",
    },
    PLANTER={
        "I'd keep seed kinds apart while laying out the next planting.",
        "Would you put them in the order you mean to sow them?",
        "Aye, with enough room between them to see when I've picked from a different pile.",
        "What if you have to leave halfway through?",
        "I'd mark where I stopped. I'd rather leave a marker than trust myself to remember which row came next.",
        "Leaving room between piles would help me too. Easier than sorting out a handful afterward.",
    },
    BREWER={
        "I'd leave room round a brewing vessel to reach it with a full container.",
        "Room to stand, or room to turn as well?",
        "Turn as well. You don't want to discover there's no way round while holding the weight.",
        "Would you keep the empty containers in that space?",
        "I'd keep them just outside it. Empty things have a way of blocking the spot you need for the full ones.",
        "Room to turn matters once you're carrying the weight. I'd want to see the floor as well.",
    },
    COOK={
        "I'd set out what needs cutting before starting anything I have to watch.",
        "Everything within reach of the same hand?",
        "Within reach, but with a clear place to put the knife down.",
        "What if two things need your attention at once?",
        "I'd change the starting order next time. I'd rather stagger them than keep darting between both.",
        "A clear place for the knife would save reaching across it when your attention's elsewhere.",
    },
    WEAVER={
        "I'd watch the edge of the cloth. Uneven tension often shows there before it catches the eye in the middle.",
        "Would you pull the loose side tighter straight away?",
        "I'd stop and check the last row first. Pulling harder can hide where it started.",
        "What if the next row looks straight?",
        "I'd look at both edges before carrying on. One good-looking row can still be leaning on a bad one.",
        "The edge would give you something steady to compare with while the cloth grows.",
    },
    ANIMAL_TRAINER={
        "I'd let the animal notice me before reaching toward it.",
        "Wouldn't standing still take longer?",
        "Less time than chasing after an animal you've startled.",
        "And if it still backs away?",
        "I'd give it room. I'd want it to learn it can stand near me without getting cornered.",
        "Letting it see you coming sounds easier on both of you than a sudden hand near its head.",
    },
    DOCTOR={
        "I'd want a clear place for clean supplies before starting care.",
        "Right beside the patient?",
        "Close enough to reach, with room to put something used down separately.",
        "Would keeping everything close get in the way of somebody helping?",
        "I'd leave one side clear. A second pair of hands needs somewhere to work as well.",
        "You'd want that space ready before you needed both hands for the patient.",
    },
    AXEMAN={
        "I'd practice getting back into position after a swing, not just making the swing.",
        "Even if the swing itself feels right?",
        "Especially then. It's easy to admire the blow and forget where your feet ended up.",
        "Would you do it slowly first?",
        "Slow enough to stop and see whether I could take another step without crossing my feet.",
        "The next step would tell you a lot. A fine swing's less use if it leaves you off balance.",
    },
    WOODCRAFTER={
        "I'd leave the awkward corners easy to reach until I'd finished carving them.",
        "Before smoothing the outside?",
        "Aye. It's a nuisance trying to hold a finished surface without marking it.",
        "And if the last cut takes a splinter out?",
        "I'd leave a little extra there till the delicate cuts were done.",
        "I'd leave something plain to grip until the last cuts were done.",
    },
    MECHANIC={
        "I'd turn a mechanism all the way round before closing it up.",
        "Wouldn't feeling it move be enough?",
        "It might clear at one point and catch at another. I'd want to feel the whole turn.",
        "And once it's fitted where it belongs?",
        "I'd try it again. A fitting can squeeze away the clearance you thought you had.",
        "You'd feel the tight spot before losing sight of it. Much easier to mark it then.",
    },
    FISHERMAN={
        "I'd choose somewhere I could wait without shifting my feet every few breaths.",
        "Would you put up with a cramped stance for a better bit of water?",
        "For a short look, perhaps. Waiting there is another matter.",
        "What would you check before settling in?",
        "Room behind my heels as well as under them. I'd like to step back without having to look down first.",
        "A steady place to stand would make the wait easier even before anything took the bait.",
    },
}
local concrete_tastes={
    metal={
        "For a door handle, I'd care how it felt in the hand before adding any engraving.",
        "A round grip, or something your fingers could settle against?",
        "A broad curve underneath. I'd want to find the grip without looking at it.",
        "What if a deep pattern left narrow ridges under your fingers?",
        "I'd keep the pattern on the outward face. The underside could stay plain.",
        "I'd want to turn it over in my hands before settling on a design.",
    },
    stone={
        "I'd enjoy a carving with a shape you could recognize before leaning in to see the detail.",
        "Something you could recognize while passing through a doorway?",
        "Aye. A strong outline first. Little marks can wait till you're standing beside it.",
        "Would you leave the background plain?",
        "Enough plain space to let the shape stand out. Too many little cuts would swallow the outline.",
        "A clear outline would give you something to notice even from a distance.",
    },
    drink={
        "I'd like a cup I could sit over for a while, with someone who wasn't counting the minutes.",
        "Would you keep talking till the cup was empty?",
        "There'd be pauses. I'd like to put the cup down without somebody taking that as their cue to leave.",
        "And if they chose a different drink?",
        "Then we'd have something else to talk about. I'd ask what made them pick it.",
        "Someone staying to talk would make the cup last longer without anyone noticing.",
    },
}
local alternate_details={
    PLANTER={
        "I'd mark the end of a sown row before turning back for the next handful.",
        "Even when the row looks clear enough from where you're standing?",
        "From there, yes. From the other end, loose soil all looks much the same.",
        "What if someone else takes over the row?",
        "I'd leave the marker where they start, and tell them which side is already sown.",
        "That'd save someone guessing which patch you've already sown.",
    },
    access={
        "I'd leave room beside it for a dwarf carrying a full basket.",
        "Room to go straight past, or enough to turn as well?",
        "Enough to turn. A basket swung sideways takes up more space than the dwarf holding it.",
        "Would you check it from both directions?",
        "Aye. I'd take an empty basket first and see where the corners caught.",
        "A basket would tell you more about the passage than walking it empty-handed.",
    },
    metal={
        "I'd use it for a latch you could find with your thumb in the dark.",
        "Would you leave a notch for the thumb?",
        "A shallow one. It should guide your hand without catching when you let go.",
        "What if a smooth surface felt the same all the way along?",
        "I'd put a small ridge at the end so I'd know where my thumb had landed.",
        "A latch you could find in the dark would earn its keep.",
    },
    stone={
        "I'd try it for a bench with an edge you could rest your legs against.",
        "Would you round the edge all the way along?",
        "Where people sit, yes. I'd leave the ends square so the bench still had a clear shape.",
        "And if rain or spilled drink collected in the seat?",
        "I'd make the seat shed water toward the edge. Nobody wants to sit in the last person's drink.",
        "A bench would give you somewhere to notice the stone without having to stand and stare.",
    },
    drink={
        "I'd pour a little and taste it again after a mouthful of food.",
        "Would you try it with whatever was on the table?",
        "Aye. I'd like to see whether the two changed each other's taste.",
        "And if the food drowned out everything you liked about the drink?",
        "I'd save the rest of the cup for after the meal. No need to finish both together.",
        "A small pour would leave you room to try it both ways.",
    },
}
function S.situated_render(step,fs,c,trades,N,seed)
 local f=fs[step.fact];local view=step.fact==1 and c.viewpoint or c.other_viewpoint
 local v=view and situated_views[view.lens];local trade=f.kind=='trade' and trades[f.token]
 local detail=trade and concrete_trades[f.token]
 local alternate=seed and math.floor(seed/11)%2==1 and not c.revisit
 if detail and alternate then detail=alternate_details[f.token] or detail end
 if detail and (not view or view.lens~='rest') and not c.revisit and c.mode~='brief' and c.mode~='care' and c.mode~='challenge' then
  local index=({talk_state=1,talk_ask=2,talk_answer=3,talk_limit=2,talk_qualify=3,talk_check=4,talk_explain=5})[step.act]
  if index then
   local text=detail[index]
   return text,step.act..'.'..f.kind..'.'..c.mode..'.situated'
  end
 end
 local taste=f.kind=='liking' and view and
  ({personal=true,detail=true,purpose=true,cup=true,table=true,study=true})[view.lens] and concrete_tastes[f.category]
 if alternate and f.kind=='liking' then
  if view.lens=='access' then taste=alternate_details.access
  elseif taste then taste=alternate_details[f.category] or taste end
 end
 if taste and c.mode~='brief' and c.mode~='care' then
  v={angle=taste[1],ask=taste[2],answer=taste[3],check=taste[4],explain=taste[5]}
 end
 local act=step.act;local line
 if act=='talk_offer' and c.mode=='share' then
  local reply=detail and detail[6] or taste and taste[6] or
    f.kind=='liking' and concrete_tastes[f.category] and concrete_tastes[f.category][6]
  if reply then return reply,act..'.'..f.kind..'.'..c.mode..'.situated' end
 end
 if act=='talk_state'then
  local shared=step.fact~=1 and c.response=='shared' and step.reply_act=='talk_state'
  local base=trade and 'In '..f.label..', '..trade.focus..' catches my attention.' or shared and 'I like it too.' or 'I like '..f.label..'.'
  local focus=step.fact==1 and c.focus and fs[c.focus]
  if view.lens=='rest'then
   line=trade and 'I would rather leave '..f.label..' for another time and take a little time with no task attached.' or base..' '..v.angle
  else
   line=base..(focus and ' I would like to '..N.vocabulary(focus.token).goal..'.'or '')..(v and not shared and ' '..v.angle or '')
  end
  if c.revisit then
   local update=view.lens=='rest' and (trade and 'I would rather leave it for another time and take a little time with no task attached.'or v.angle)or
    (focus and 'I would like to '..N.vocabulary(focus.token).goal..'. 'or '')..
    (v and v.angle or 'I would look at '..trade.other..' as well as '..trade.focus..'.')
   line=(step.reply_to==nil and 'About '..f.label..', 'or '')..update
  end
 elseif v and act=='talk_ask'then line=v.ask
 elseif v and act=='talk_answer'then line=v.answer
 elseif v and act=='talk_limit'then line=v.ask
 elseif v and act=='talk_qualify'then line=v.answer
 elseif v and act=='talk_check'then line=v.check
 elseif v and act=='talk_explain'then line=v.explain
 elseif act=='talk_offer' and c.mode=='share'then
  line=c.relation~='unspecified' and 'If you feel like comparing notes, I would like to hear what you notice.' or
   'I would be interested to hear what caught your attention, if you feel like talking about it.'
 end
 if not line then line=S.conversation_render(step,fs,c,trades)end
 return line,act..'.'..f.kind..'.'..c.mode..'.situated'
end
-- A lived account can carry a current motive and one independently owned reply.
-- The caller supplies detached, already collected facts; this planner has no IO.
local quiet_events={SleepNoise=true,Rain=true}
local company_events={GoodMeal=true,GoodDrink=true,SameFood=true,LackTables=true,CrowdedTables=true,WatchPerform=true}
function S.lived_need_group(token)
 if token=='TakeItEasy'then return 'rest'end
 if token=='PracticeSkill' or token=='LearnSomething' or token=='CraftObject' or token=='BeCreative'then return 'practice'end
 if token=='Socialize' or token=='BeWithFriends' or token=='BeWithFamily'then return 'company'end
end
function S.lived_relevant(event,need)
 local group=S.lived_need_group(need)
 return group=='rest' or group=='practice' and quiet_events[event] or group=='company' and company_events[event] or false
end
S.lived_acts={lived_open=true,lived_state=true,lived_ask=true,lived_answer=true,lived_listener_need=true,
 lived_link=true,lived_compare=true,lived_care=true,lived_boundary=true,lived_brief=true,
 lived_recall_open=true,lived_recall_state=true,lived_recall_ask=true,lived_recall_answer=true,lived_recall_close=true}
local need_rank={unfocused=1,distracted=2,badly_distracted=3}
function S.lived_progress(focus,prior)
 if focus and focus.kind=='need_resolution'then return 'eased'end
 if not focus then return 'quiet'end
 if not prior or focus.token~=prior.token then return 'shifted'end
 local a,b=need_rank[focus.state],need_rank[prior.state]
 if not a or not b then return nil end
 return a>b and 'pressured' or a<b and 'lighter' or 'steady'
end
function S.lived_plan(scene,fs)
 local f=fs[1];local owner=f.owner==scene.participants[1].id and 1 or 2;local peer=3-owner
 local a,b=scene.participants[owner],scene.participants[peer]
 local tone,own=S.emotion_tones[b.emotion],S.emotion_tones[a.emotion]
 local va,vb=S.voice_style(a,own),S.voice_style(b,tone)
 local rel=S.relationship_context{verified=true,kind='chat',source=scene.source,participants=scene.participants,relationship=scene.relationship}
 local relation=rel and rel.kind or 'unspecified';local focus,reply
 for i=2,#fs do if fs[i].owner==a.id then focus=i else reply=i end end
 local mode=(tone=='low' or tone=='angry' or tone=='guarded' or vb and vb.style=='reserved') and 'brief' or
  (own=='low' or own=='uneasy') and (relation=='friends' or relation=='spouses' or vb and vb.style=='considerate') and 'care' or
  vb and vb.style=='inquisitive' and 'question' or reply and (fs[reply].kind=='experience' and 'compare' or 'reply') or 'question'
 if mode=='brief'then focus=nil;reply=nil elseif mode=='care' or mode=='question'then reply=nil end
 return {schema=1,owner=a.id,mode=mode,relation=relation,focus=focus,listener_fact=reply}
end
function S.lived_steps(owner,c)
 local peer=3-owner;local out={};local function add(who,act,fact)out[#out+1]={who,act,fact or 1}end
 if c.recall then
  if c.schema==1 and owner==2 then add(peer,'lived_recall_open')end;add(owner,'lived_recall_state')
  if c.mode=='brief'then if c.schema==2 or owner==1 then add(peer,'lived_brief')end
  elseif c.recall.progress=='quiet' or c.recall.progress=='eased'then add(peer,'lived_recall_close')
  elseif c.mode=='care'then add(peer,'lived_care');add(owner,'lived_boundary')
  elseif c.mode=='compare'then add(peer,'lived_compare',c.listener_fact);add(owner,'lived_ask',c.listener_fact);add(peer,'lived_answer',c.listener_fact)
  elseif c.mode=='reply'then add(peer,'lived_listener_need',c.listener_fact);add(owner,'lived_link',c.listener_fact)
  else add(peer,'lived_recall_ask');add(owner,'lived_recall_answer')end
  return out
 end
 if c.schema==1 and owner==2 then add(peer,'lived_open')end;add(owner,'lived_state')
 if c.mode=='brief'then if c.schema==2 or owner==1 then add(peer,'lived_brief')end
 elseif c.mode=='care'then add(peer,'lived_care');add(owner,'lived_boundary')
 elseif c.mode=='compare'then add(peer,'lived_compare',c.listener_fact);add(owner,'lived_ask',c.listener_fact);add(peer,'lived_answer',c.listener_fact)
 elseif c.mode=='reply'then add(peer,'lived_listener_need',c.listener_fact);add(owner,'lived_link',c.listener_fact)
 else add(peer,'lived_ask');add(owner,'lived_answer')end
 return out
end
function S.lived_keys()local out={};for act in pairs(S.lived_acts)do out['lived.'..act:sub(7)]=true end;return out end
local lived_details={
    GoodMeal={"I enjoyed that meal. It made me want to stay at the table after I'd finished.","To eat more, or just stay there with everyone?","Just stay. It's a shame to have the last bite be the end of the whole meal."},
    GoodDrink={"I enjoyed that drink. I'd happily let a cup last a while instead of hurrying through it.","Even with someone trying to get you into the next round?","They can start. I can join in the talk with what's still in my cup."},
    WatchPerform={"I enjoyed watching that performance. I'd like to go with someone I could talk about it with afterward.","Someone who liked the same bits you did?","They might notice something I missed. That's half the reason I'd ask them along."},
}
local lived_personal={
    GoodMeal={
        wry="I liked that meal. I ran out of supper before I ran out of reasons to stay at the table.",
        measured="I enjoyed the meal. I'd leave a bit of time to sit with everyone after eating.",
    },
    GoodDrink={
        wry="I liked that drink. If somebody wants to race to the bottom of their cup, they can win without me.",
        measured="I enjoyed that drink. I'd make one cup last and pay attention to the taste.",
    },
    WatchPerform={
        wry="I liked the performance. I could use someone beside me next time in case I laugh at the wrong bit.",
        measured="I liked the performance. I'd go with someone who could tell me what they noticed afterward.",
    },
}
local lived_brief_replies={
    SleepNoise="I hope you get a quieter rest next time.",
    Rain="I hope you're somewhere dry for a while, then.",
    GoodMeal="A good meal makes a difference.",
    GoodDrink="Aye, a good cup's worth taking your time over.",
    SameFood="I hope they put something different out next time.",
    AteRotten="That would put me off the next mouthful too.",
    LackTables="It makes a difference, having somewhere to put your bowl.",
    CrowdedTables="A little elbow room would help.",
    WatchPerform="Glad you got to sit and hear it.",
}
local company_people={Socialize='someone',BeWithFriends='a friend',BeWithFamily='someone from my family'}
local lived_company={
    GoodMeal={"I liked that meal. Next time, I'd ask %s to sit with me.",
        "Would you stay at the table once you'd finished?", "Aye. The whole room sounds different when you're in no hurry to leave."},
    GoodDrink={"I liked that drink. I'd ask %s to split a round next time.",
        "Would you pour the same thing for both of you?", "If they fancied it. I'd like to hear what they make of it."},
    WatchPerform={"I liked the performance. Next time, I'd save %s a seat.",
        "Would you stay and talk about it afterward?", "Aye. I'd like to hear which parts they noticed."},
}
function S.lived_opening(person,plan,fact)
    if plan.schema~=2 or plan.recall or plan.focus or plan.mode=='brief' or plan.mode=='care' then return end
    local variants=lived_personal[fact.token]
    if not variants then return end
    local voice=everyday_voice(person,tones[person.emotion],true)
    if voice then return variants[voice.style],voice end
end
function S.lived_render(step,fs,c,W,N)
 if c.mode~='brief' and c.mode~='care' and not c.recall and not c.focus and step.fact==1 then
  local lines=S.support_design({{},{emotion='EMPATHY'}},'support',fs[1],0,8)
  local index=({lived_state=1,lived_ask=2,lived_answer=3})[step.act]
  if lines and index then return lines[index][2],'lived.'..step.act:sub(7) end
  local detail=lived_details[fs[1].token]
  if detail and index then return detail[index],'lived.'..step.act:sub(7) end
 end
 local f=fs[step.fact];local v=f.kind=='experience' and W.experience_vocabulary(f)
 local focus=c.focus and fs[c.focus];local fv=focus and N.vocabulary(focus.token);local group=focus and S.lived_need_group(focus.token)
 local act=step.act;local text
 local company=step.fact==1 and focus and company_people[focus.token]
 local moment=company and lived_company[f.token]
 if moment then
  if act=='lived_state'then return moment[1]:format(company),'lived.state' end
  if act=='lived_ask'then return moment[2],'lived.ask' end
  if act=='lived_answer'then return moment[3],'lived.answer' end
 end
 if act=='lived_recall_open'then text=c.mode=='brief' and 'I can only listen for a moment.' or 'Did you want to add anything about '..fs[1].label..'?'
 elseif act=='lived_recall_state'then
  local r=c.recall;local lead='About '..fs[1].label..', '
  text=lead..(r.progress=='quiet' and 'I have no more to add just now.' or
   r.progress=='eased' and 'wanting to '..fv.goal..' is not distracting me as much now.' or
   r.progress=='pressured' and 'I am finding it harder to put aside wanting to '..fv.goal..'.' or
   r.progress=='lighter' and 'wanting to '..fv.goal..' is less distracting now, though I still want it.' or
   r.progress=='steady' and 'I still want to '..fv.goal..'.' or 'what I would like at the moment is to '..fv.goal..'.')
 elseif act=='lived_recall_ask'then
  text=group=='rest' and 'What if another task appeared during that break?' or group=='company' and
   'If they were busy, would you leave the invitation open?' or 'What would you do if that first attempt went badly?'
 elseif act=='lived_recall_answer'then
  text=group=='rest' and 'I would leave it until after the break, unless it could not wait.' or group=='company' and
   'Yes. I could ask another time without deciding their day for them.' or
   'I would stop at the part that went wrong, rather than repeat the whole attempt unchanged.'
 elseif act=='lived_recall_close'then text='Then we can leave that there for now.'
 elseif act=='lived_open'then text=c.mode=='brief' and 'I can only listen for a moment.' or 'Has anything been on your mind lately?'
 elseif act=='lived_state'then
  text=v.account or (v.positive and 'I enjoyed '..v.event..' recently.' or 'Recently, I had '..v.event..'. I found it '..v.judgement..'.')
  if fv then text=text..' '..(group=='practice' and 'If I found a quiet moment, I would like to ' or
   (focus.state=='distracted' or focus.state=='badly_distracted') and 'I keep wanting to ' or 'I would like to ')..fv.goal..'.'end
 elseif act=='lived_ask'then
  local g=step.fact==1 and group
  text=g=='rest' and 'Would time with no plans matter more than choosing what to do next?' or
   g=='practice' and 'Would you keep it to one careful attempt, rather than finding more things to try?' or
   g=='company' and 'What would make time with someone worthwhile to you?' or v.question..'?'
 elseif act=='lived_answer'then
  text=step.fact==1 and fv and 'I would want '..fv.aim..', without '..fv.pitfall..'.' or v.answer..'.'
 elseif act=='lived_listener_need'then
  local n=N.vocabulary(f.token);local g=S.lived_need_group(f.token)
  local question=g=='rest' and 'Could we leave a little time without another task?' or g=='company' and
   'Would you prefer company later, or some time to yourself?' or group=='rest' and
   'Would you want quiet time first, before talking about what to try next?' or
   'Could we think about one small thing to try, without adding more interruptions?'
  text=(focus and focus.token==f.token and 'I would like that too.' or 'For me, I would like to '..n.goal..'.')..' '..question
 elseif act=='lived_link'then
  local g=S.lived_need_group(f.token)
  text=group=='rest' and g~='rest' and 'I would want a little quiet time first. We could leave that idea for another time.' or
   g=='rest' and 'We could leave it there for now, without making another plan.' or
   g=='company' and focus and focus.token==f.token and 'We could each leave a little time for that, without deciding the other person\'s plans.' or
   g=='company' and 'You could choose when to make time for that. It need not become another arrangement right now.' or
   'We could keep any attempt small, and stop if it became another distraction.'
 elseif act=='lived_compare'then text=v.positive and 'I enjoyed '..v.event..' recently too.' or 'I had a similar experience recently.'
 elseif act=='lived_care'then text=c.relation=='spouses' and 'You can tell me as much or as little as you like. Would you rather leave plans for another time?' or
  'Would you like me to listen for a while, or leave the details for another time?'
 elseif act=='lived_boundary'then text='For now, I only wanted to tell you about '..fs[1].label..'.'
 elseif act=='lived_brief'then text=lived_brief_replies[fs[1].token]end
 return assert(text),'lived.'..act:sub(7)
end
function S.lived_valid(m,N)
 local p=m.procedural;local c=p.lived;local fs=p.facts
 if type(c)~='table' or getmetatable(c) or (c.schema~=1 and c.schema~=2) or p.stage~=1 or not p.closed or p.previous_serial or
  p.casual or p.exchange or p.desire or p.learning or p.attempt or fs[1].kind~='experience'then return false end
 local expected=S.lived_plan(m,fs)
 expected.schema=c.schema
 if c.recall then expected.recall=c.recall end
 for k,v in pairs(expected)do if c[k]~=v then return false end end;for k in pairs(c)do if expected[k]==nil then return false end end
 local used={[1]=true};local owner=fs[1].owner==m.participants[1].id and 1 or 2
 local owner_need,peer_fact
 for i=2,#fs do local f=fs[i]
  if f.owner==fs[1].owner then
   if owner_need or f.kind~='need' and not (c.recall and f.kind=='need_resolution') or not S.lived_relevant(fs[1].token,f.token)then return false end;owner_need=i
  else
   if peer_fact or f.kind~='need' and f.kind~='experience' or f.kind=='need' and not S.lived_relevant(fs[1].token,f.token) or
    f.kind=='experience' and f.token~=fs[1].token then return false end;peer_fact=i
  end
 end
 if c.focus~=owner_need or c.listener_fact~=peer_fact then return false end
 if owner_need then used[owner_need]=true end
 local steps=S.lived_steps(owner,c);if #steps~=#m.turns then return false end
 for i,s in ipairs(steps)do local t=m.turns[i];local a=t.meaning
  if t.speaker_id~=m.participants[s[1]].id or not a or a.act~=s[2] or a.fact~=s[3] or a.realization_key~='lived.'..s[2]:sub(7)then return false end
  used[s[3]]=true
  if (s[2]=='lived_state' or s[2]=='lived_answer' or s[2]=='lived_compare' or s[2]=='lived_listener_need' or s[2]=='lived_recall_state' or s[2]=='lived_recall_answer') and fs[s[3]].owner~=t.speaker_id then return false end
 end
 for i=1,#fs do if not used[i]then return false end end
 return true
end
-- Use a current assignment as conversational context, without assuming
-- the task has started, succeeded, or produced anything.
local everyday_jobs={
    StoreItemInStockpile='move something into stock',
    StoreItemInBin='put something in a bin',
    StoreItemInBarrel='put something in a barrel',
    ConstructBuilding='work on a building',
    DetailFloor='smooth a floor',
    DetailWall='smooth a wall',
    MakeCrafts='make some crafts',
    PrepareMeal='make a meal',
    Fish='go fishing',
    PlantSeeds='sow some seeds',
    HarvestPlants='bring in a harvest',
    Eat='get something to eat',
    Drink='get something to drink',
    DrinkItem='get something to drink',
}
S.everyday_jobs=everyday_jobs

function S.everyday_sample(scene,when,now)
    local source=scene.source
    local sampled=type(source)=='table' and source.everyday_sample_tick
    if type(sampled)~='number' or sampled%1~=0 or sampled<0 or sampled>now or
        math.abs(sampled-when)>1200 or source.participants_explicit~=true or
        source.emotion_link_inferred~=true then return nil end
    if source.method=='exact_two_person_socialize' and source.pool_complete==true or
        source.method=='reciprocal_relation_contact' and source.reciprocal==true and
        source.unique_contact==true and source.first_hf_id==scene.participants[1].histfig_id and
        source.second_hf_id==scene.participants[2].histfig_id then return sampled end
end

function S.everyday_activity(person,sampled,when)
    if math.abs(sampled-when)<=120 and everyday_jobs[person.current_activity] then
        return person.current_activity
    end
end

local activity_topics={
    StoreItemInStockpile='stockpile',StoreItemInBin='container',StoreItemInBarrel='container',
    ConstructBuilding='building',DetailFloor='smoothing',DetailWall='smoothing',
    MakeCrafts='crafts',PrepareMeal='meal',Fish='fishing',PlantSeeds='sowing',
    HarvestPlants='harvest',Eat='eating',Drink='drinking',DrinkItem='drinking',
}
local measured_activity={building=true,smoothing=true}
local activity_exchanges={
    stockpile={
        "I've got a load for the stockpile. Where can I put it without blocking the way?",
        "If the stockpile's full, this load can learn to walk itself.",
        "I'm taking a load to the stockpile. I want the doorway kept clear.",
        {"Try along the wall. Keep the middle clear.", "I'd check behind the bins. Leave room for the next load."},
        {"I'll check the wall first.", "Right. Someone still needs to get a bin past me."},
    },
    container={
        "I've got something to put away. Should I look for a half-full container first?",
        "I need to put this away. Knowing my luck, the only empty container will be at the far end.",
        "Before I put this away, I want to check what's already in the container.",
        {"I'd check what's open first. No point starting another one.", "See what belongs with it. It'll be easier to find later."},
        {"I'll check before I make another trip.", "I'll put it with the rest if there's room."},
    },
    building={
        "I'm off to work on a building. I'd like to keep a way through while we work.",
        nil,
        "I'm working on a building. Where can we stack materials without losing the way in?",
        {"I'd leave the doorway clear, even if it means another trip.", "Stack them where you can carry the long pieces straight in."},
        {"I'll keep the doorway clear.", "Good. I'd rather make the turn without a load in my arms."},
    },
    smoothing={
        "I'm about to smooth some stone. How do you spot the places you've missed?",
        nil,
        "I'm going to smooth the stone in strips so I can see what's left.",
        {"Look from the side. A ridge shows up better at an angle.", "Leave the edge until last. It's easier to check in one pass."},
        {"I'll look along it before I put the tools away.", "Then I'll finish the middle first."},
    },
    crafts={
        "I'm making some crafts. What would you make out of an offcut too small for a cup?",
        "I'm making some crafts. If I make a cup and it's too small, I'm calling it a thimble.",
        "I've got crafts to make. I'd test the shape on an offcut first.",
        {"Try a button. You'll know soon enough if the piece splits.", "I'd start with something small enough to finish in one sitting."},
        {"A button would tell me how it takes a hole.", "Good. I can try the shape without wasting a big piece."},
    },
    meal={
        "I'm making a meal. How would you keep a stew from tasting the same all the way through?",
        "I'm making a meal. I'd like the spoon to have better news than 'more stew.'",
        "I'm making a meal. I'd keep some of the ingredients whole if they'll hold up.",
        {"Save a little for the end so there's still something to bite.", "Taste it before you add the last handful. You may want to keep some aside."},
        {"Something with a bit of bite would help.", "I'll taste it while I can still change it."},
    },
    fishing={
        "I'm going fishing. Would you try the shallows or start farther out?",
        "I'm going fishing. If the fish won't bite, I hope they at least admire my patience.",
        "I'm going fishing. I'll try one spot long enough to see if anything's biting.",
        {"I'd start where the water's quieter. Give it a little time before you move.", "If nothing bites, try a different spot before you blame the bait."},
        {"I'll try the quieter water first.", "Makes sense. I'll move before I change the bait."},
    },
    sowing={
        "I'm going to sow some seeds. What do you use to mark the last row?",
        "I'm off to sow. The seeds can keep their secrets, but I'd like to know where I put them.",
        "I'm sowing rows. I want an easy way to tell what's already planted.",
        {"A marker at the end of a row would do. Move it when you finish the next one.", "Start at one edge and work across. Leave a marker if you stop in the middle."},
        {"One marker's enough if I remember to move it.", "I'll leave a mark where I stop."},
    },
    harvest={
        "I'm bringing in a harvest. Where would you leave a full basket while you fetch the next one?",
        "I'm off to bring in a harvest. If a basket starts to groan, that's my cue to stop filling it.",
        "I'm bringing in a harvest. I'll use two trips if one basket won't hold it safely.",
        {"Leave it by the edge so nobody has to step over it.", "Keep the basket light enough to lift without grabbing it by the rim."},
        {"I'll keep the path clear.", "I'd rather make a second trip than pick it all up twice."},
    },
    eating={
        "I'm getting something to eat. I'd like a seat where I can put my bowl down.",
        "I'm getting something to eat. If I eat standing up again, my knees can file a complaint.",
        "I'm getting something to eat. I want to sit down and finish it before I go back.",
        {"Try the end of the table. You'll have somewhere to set your bowl.", "If the table's full, I'd wait for a seat rather than eat in the passage."},
        {"I'll take the end if it's free.", "A few minutes' wait would be worth it."},
    },
    drinking={
        "I'm getting a drink. Would you pick something dry or something sweet?",
        "I'm getting a drink. If it's sweet enough to stand a spoon in, it's pudding.",
        "I'm getting a drink. I'd rather have a small taste before I fill the cup.",
        {"Try a little first. Dry sounds good if you've just eaten.", "I'd start with a sip. You can always ask for more if you like it."},
        {"Dry first, then. I can try something sweeter another time.", "A sip first sounds right."},
    },
}

function S.activity_turns(people,owner,variant,job)
    local context=activity_topics[job]
    local exchange=activity_exchanges[context]
    if not exchange then return end
    local speaker=people[owner]
    local tone=tones[speaker.emotion]
    local phrasing=everyday_voice(speaker,tone,exchange[2]~=nil)
    local voice=phrasing or voice_style(speaker,tone)
    local line=exchange[1]
    if phrasing and phrasing.style=='wry' then
        line=exchange[2]
    elseif phrasing or measured_activity[context] or S.everyday_wants_space(speaker) then
        line=exchange[3]
    end
    local peer=3-owner
    return {
        {who=owner,act='name_activity',text=line,voice=voice},
        {who=peer,act='activity_reply',text=exchange[4][variant],voice=voice_style(people[peer],tones[people[peer].emotion])},
        {who=owner,act='activity_decision',text=exchange[5][variant],voice=voice},
    }
end

local everyday_openings={
    check_in={{"Hey. How's your day going?",'check_in'},{'How are you holding up?','check_in'}},
    familiar={{'There you are. How are you doing?','check_in'},{"Hey, you. How's it going?",'check_in'}},
    activity={{"Hey. What are you up to?",'ask_activity'},{"Got much on today?",'ask_activity'}},
    greeting={{'Hey there.','greet'},{'Oh, hello.','greet'}},
    passing={{'Hey. Got a minute?','ask_time'},{'How are things?','check_in'}},
}

function S.everyday_wants_space(person)
    local tone=tones[person.emotion]
    local voice=voice_style(person,tone)
    return tone=='low' or tone=='guarded' or tone=='angry' or tone=='uneasy' or
        voice and voice.style=='reserved'
end

-- These are proposals, not reports of past events, jobs or possessions.
local bond_topics={
    cook_tip={
        {open="How do you tell when a thick stew is ready?",brief="Try a piece from the middle.",
            reply="I press the biggest root against the side of the pot.",close="Ah, so the little pieces can fool you."},
        {open="How do you get a whole pie out in one piece?",brief="Give it time to cool.",
            reply="Let it rest until the filling stops bubbling.",close="Waiting may be the hardest part of cooking."},
    },
    cook_pair={
        {open="Do you brown the onions before the mushrooms go in?",brief="I give the onions a head start.",
            reply="I cook them apart. Otherwise the mushrooms give up too much water.",close="That would leave more room for the onions to brown."},
        {open="When you bake a pie, how thick do you leave the crust?",brief="Thin on top, thick underneath.",
            reply="Thick enough to carry a slice in one hand. You?",close="About the same. I like an edge I can dip in gravy."},
    },
    cook_gain={
        {open="I'm getting better at cooking. I want to try a feast next.",brief="A feast sounds grand.",
            reply="What would you serve first?",close="A little soup. I'd like them to save room for the pie."},
        {open="I can feel my cooking improving. I'm itching to try a new filling.",brief="I'd happily taste it.",
            reply="Sweet or savory this time?",close="Savory, with a little fruit to keep people guessing."},
    },
    verse_tip={
        {open="When I write a verse I run out of breath. Where would you cut it?",brief="Try reading it aloud slowly.",
            reply="Say it as if you were telling me a secret. Listen for the pause.",close="Then I'll put the line break where I lean closer."},
        {open="How do you find a good last word for a poem?",brief="I start with the ending.",
            reply="Which word would you like to hear echo in a big hall?",close="Home. I think I could end a poem on that."},
    },
    verse_pair={
        {open="Would you repeat the first line at the end of a poem?",brief="Only for a short poem.",
            reply="I might change a single word. People listen for it.",close="A door at the start and a window at the end, perhaps."},
        {open="Do you count the beats of a verse on your fingers?",brief="Sometimes I tap my foot.",
            reply="On my knuckles. What do you use?",close="My footsteps. Stairs play havoc with the meter."},
    },
    verse_gain={
        {open="My verses are coming along. I think I'm ready for a longer poem.",brief="I'd like to hear the first few lines.",
            reply="How long a poem are you thinking of?",close="Long enough for a journey down and a journey back."},
        {open="I'm getting the hang of verse. Even the pauses feel right.",brief="Those silences take practice.",
            reply="How long would you hold the very last pause?",close="Until someone leans forward to catch the next word."},
    },
    dance_tip={
        {open="I lose the beat when I turn. What should I listen for?",brief="Keep an ear on the drum.",
            reply="Hum the beat before the turn and keep humming through it.",close="I can try that even without a musician."},
        {open="How do you keep your place in a circle dance?",brief="Watch the dancers beside you.",
            reply="Keep the same space on each side. Let the circle move around you.",close="So I can stop staring at my feet."},
    },
    dance_pair={
        {open="Do you take a long step or two short ones before a turn?",brief="Two little steps for me.",
            reply="One long step. I like the sweep of it. You?",close="Two short ones. I like to save a beat for the landing."},
        {open="Would you rather lead a line dance from the front or the middle?",brief="The front, if there's room.",
            reply="The middle. I can feel both ends pulling. And you?",close="The front. I like choosing which way we turn."},
    },
    dance_gain={
        {open="My dancing feels steadier. I'm ready to try a faster tune.",brief="A quick tune would suit you.",
            reply="Would you start fast or build up to it?",close="A little faster each time the tune comes round."},
        {open="I'm getting better at dancing. I want to add a turn to the last step.",brief="That could be quite a finish.",
            reply="Which way would you turn?",close="Toward the musicians. I owe them a bow."},
    },
    poetry={
        {open="I like a poem that saves a surprise for the last line. How about you?",brief="A good ending helps.",
            reply="I'd sooner have a first line that stops me in my tracks.",close="Then let's find one that does both."},
        {open="I like hearing a poem twice. Once for the sound, once for the words.",brief="That makes sense to me.",
            reply="And if you want to hear it a third time?",close="Then I know it's one I want to learn by heart."},
    },
    music={
        {open="I love a tune I can whistle. What makes a tune stick with you?",brief="A steady beat, usually.",
            reply="One note where I expected a different one.",close="That's the bit I'd keep whistling until I got it right."},
        {open="I like listening for the quietest part of a song.",brief="Easy to miss, that part.",
            reply="Even when everyone else is joining in?",close="Especially then. It takes a good ear."},
    },
    dance={
        {open="I like watching a dance from above. You can see the patterns.",brief="I can see why.",
            reply="I'd rather be close enough to see the footwork.",close="We could swap places halfway through."},
        {open="My favorite part of a dance is the turn. Everyone has to get it just right.",brief="The timing must be tricky.",
            reply="What if someone turns the wrong way?",close="If the rest follow, they've got a new dance."},
    },
    fatigue={
        {open="My eyes keep closing. I could sleep on a bench.",brief="I'll let you get some rest.",
            reply="Wouldn't you rather have a bed?",close="A bed would be grand. The bench was my second choice."},
        {open="I've lost the end of my sentence. I need some sleep.",brief="It can wait until you wake up.",
            reply="Shall I remind you where you stopped?",close="Tomorrow. I've got just enough sense left to find my bed."},
    },
    thirst={
        {open="My throat's dry. I could use a drink.",brief="Go wet your throat.",
            reply="Would you like some company on the way?",close="Yes, if you'll do the talking until I get a drink."},
        {open="I'm thirsty enough to hear a mug being filled two rooms away.",brief="Time to find a drink, then.",
            reply="Could you tell what was going into it?",close="No, but I could hear when to stop pouring."},
    },
    hunger={
        {open="My stomach's growling. I ought to get something to eat.",brief="Let's talk after you've eaten.",
            reply="What would you pick if you had the choice?",close="Something hot, with enough left for a second helping."},
        {open="I'm hungry. Even the heel of a loaf sounds good.",brief="Best get a bite, then.",
            reply="The heel's the best bit. You get more crust.",close="Then you take one end and I'll take the other."},
    },
    entertainment={
        {open="I miss having a good laugh. Know any short jokes?",brief="I'll think of one.",
            reply="How short?",close="Short enough that I can remember it on the way home."},
        {open="I'd like a little merriment. How about a guessing game?",brief="Perhaps a little later.",
            reply="Do I get a hint?",close="Two hints, if you promise to make the next riddle."},
    },
    tavern={
        {open="What makes a better tavern song, a fine tune or a loud chorus?",brief="A tune I can hum on the way home.",
            reply="A chorus even I can manage. Can you carry a tune?",close="Only if everyone else carries it with me."},
        {open="Where would you sit to hear a story in here?",brief="Close enough to hear the quiet bits.",
            reply="Right by the teller. Where would you sit?",close="Across the room. I like watching the faces."},
    },
    temple={
        {open="Do you prefer a quiet temple or one full of singing?",brief="A little quiet would be welcome.",
            reply="Singing, then a long silence. How about you?",close="I like the moment the last note fades."},
        {open="If you could carve one thing for a temple, what would it be?",brief="A simple bowl for offerings.",
            reply="A pattern of stars. What would you carve?",close="A spring flowing out of the stone."},
    },
    guildhall={
        {open="What would you ask a master to show you in a guildhall?",brief="How to spot a mistake early.",
            reply="How to start again after a mistake. What about you?",close="How to tell when a piece is worth saving."},
        {open="Where would you stand for a demonstration here?",brief="Somewhere I can see their hands.",
            reply="Off to one side. You?",close="Right in front. I always have questions."},
    },
    dining={
        {open="Long tables or little ones for a dining hall?",brief="Little ones. Less shouting.",
            reply="A long table. How else do you meet anyone?",close="Ask someone to pass the bread. That usually works."},
        {open="What smell would bring you running to the dining hall?",brief="Fresh bread, without a doubt.",
            reply="Onions browning in a pan. Can you beat that?",close="Throw in a few mushrooms and I'm there."},
    },
    chat={
        {open="Good to see you again. Got time for another chat?",brief="A few words, if we walk.",
            reply="That depends. Who gets to pick the subject?",close="You do. Surprise me."},
        {open="I enjoyed our last talk. Mind if I join you?",brief="Sure. Just for a bit.",
            reply="Pull up a stool. What have you been up to?",close="Looking for a chance to sit down, mostly."},
    },
    support={
        {open="I wanted to thank you for hearing me out last time.",brief="I'm glad you came to me.",
            reply="Any time. Do you want to talk about it again?",close="Maybe later. How are you doing?"},
        {open="You listened when I needed it. If you ever want a turn, I'm here.",brief="I'll keep that in mind. Thank you.",
            reply="What if all I want is a little company?",close="I can do that too. We can sit quietly."},
    },
    friends={
        {open="Fancy a game? I'll even let you go first.",brief="Only if we keep it short.",
            reply="And give you time to think? Nice try.",close="All right, you caught me."},
        {open="Which would you rather hear, a good story or a terrible joke?",brief="Save the story for supper.",
            reply="How terrible are we talking?",close="You'll wish you'd picked the story."},
    },
    parent={
        {open="Have you had a chance to sit down and eat?",brief="I'll make time. Don't worry.",
            reply="Will you sit with me if I do?",close="Of course. Save me a spot."},
        {open="How about a walk together when you're free?",brief="A little later, if that's all right.",
            reply="Can I pick the way this time?",close="Go on then. I'll follow you."},
    },
    siblings={
        {open="If there's one biscuit left, how do we split it?",brief="Right down the middle.",
            reply="You break it. I pick my half.",close="I'd better find a ruler."},
        {open="Race you to the dining hall?",brief="You go ahead. I'm walking.",
            reply="Only if we start side by side.",close="There goes my head start."},
    },
    spouses={
        {open="Shall we have supper together today?",brief="Yes. Somewhere quiet, please.",
            reply="Can we leave work out of the conversation?",close="Gladly. Tell me what made you smile instead."},
        {open="If we could fix up a room together, what would you put in it?",brief="Somewhere to sit together.",
            reply="A little table. What would you put on it?",close="Two cups, close together."},
    },
    lovers={
        {open="Could I steal a little of your evening?",brief="A little. Just the two of us.",
            reply="What did you have in mind?",close="A quiet corner and your company."},
        {open="If they play a slow tune, will you dance with me?",brief="One dance, then.",
            reply="Even if I step on your toes?",close="I'll wear my thickest boots."},
    },
    enemies={
        {open="Say what you need to say. Keep it short.",brief="Fine. I'll be brief.",
            reply="You could let me finish for once.",close="Go on. I'm listening."},
        {open="Let's keep out of each other's way.",brief="That suits me just fine.",
            reply="And if we need the same bench?",close="Take turns. That's all."},
    },
}

-- The direction is relative to the first speaker. Only a confirmed parent
-- initiates the parent-child exchange. Mutual hostility overrides familiarity.
function S.bond_route(people,r)
    local function hostile(score,grudge) return grudge or score and score<=-75 or false end
    local left,right=hostile(r.score,r.grudge),hostile(r.reverse_score,r.reverse_grudge)
    local friends=not r.grudge and not r.reverse_grudge and (r.score or -101)>=50 and (r.reverse_score or -101)>=50
    if r.friend~=friends or r.enemy~=(left and right) then return end
    local kin=(r.mother and 1 or 0)+(r.father and 1 or 0)+(r.child and 1 or 0)+(r.sibling and 1 or 0)
    if kin>1 or r.family~=(kin==1) or r.partner~=(r.lover or r.spouse) or r.family and r.partner then return end
    if r.enemy then return 'enemies',1 end
    if left or right or S.everyday_wants_space(people[1]) or S.everyday_wants_space(people[2]) then return end
    -- Even acquaintances may meet again if their last chat was recorded.
    if r.mother or r.father then return 'parent',2,true end
    if r.child then return 'parent',1,true end
    if r.sibling then return 'siblings',1,true end
    if r.spouse then return 'spouses',1,true end
    if r.lover then return 'lovers',1,true end
    if r.friend then return 'friends',1,true end
    return nil,nil,true
end

function S.bond_turns(people,owner,variant,route)
    local topic=bond_topics[route][variant]
    local peer=3-owner
    local tone=tones[people[peer].emotion]
    local brief=S.everyday_wants_space(people[peer]) or tone=='neutral'
    local turns={{who=owner,act='bond_open',text=topic.open},
        {who=peer,act='bond_reply',text=brief and topic.brief or topic.reply}}
    if not brief then turns[3]={who=owner,act='bond_close',text=topic.close} end
    return turns
end

-- An opening states the current assignment. The listener chooses what to
-- do with that information, and only some responses need another turn.
local everyday_activity_routes={
    container={
        open={"I'm putting this away before I fetch the next load.", "This needs putting away. I'll see what there's room in."},
        brief={"All right. I'll let you find a spot."},
        ask={"Are you looking for an empty one?", "Only if it won't fit in one that's open."},
        practical={"I'd put it with the rest if there's room.", "I'll check before I open another one."},
        company={"Want me to look in the ones on this side?", "If you don't mind. I'll start at the other end."},
        banter={"If you find an empty one, be sure to tell the next dwarf. They'll think it's a miracle.", "I'll tell them after I've put this away."},
    },
    building={
        open={"I'm heading over to work on the building.", "I've got a bit of building to do."},
        measured="I'm working on a building. Where can we stack materials without losing the way in?",
        brief={"I'll leave you to it. Mind the way in."},
        ask={"Is the way in wide enough for the materials?", "I'll try the turn before I bring anything long through."},
        practical={"I'd keep the materials near the work and clear of the way in.", "Aye. A few extra steps are better than a blocked doorway."},
        company={"Want me to keep the way clear while you bring the materials in?", "If you've a moment, that would help."},
        banter={"Leave us a way in when you're done. Some of us are wider than we look.", "Room to turn, then. I'll allow for the elbows."},
    },
    crafts={
        open={"I'm off to make a few things at the bench.", "I've got a little time at the bench."},
        brief={"Good. I'll leave you to the bench."},
        ask={"What are you thinking of making first?", "Something small, if there's a scrap worth using."},
        practical={"If you get a scrap, try the awkward part on that first.", "Aye. Easier to spoil a scrap than a nearly finished piece."},
        company={"Show me what you make when you're done, will you?", "If it turns into anything worth looking at, I will."},
        banter={"If you make a cup that won't stand up, call it a ladle.", "I'll see if I can get the handle right before I name it."},
    },
    fishing={
        open={"I'm going to try my luck fishing.", "I'm off to see if anything's biting."},
        brief={"Good luck. I'll let you find a quiet spot."},
        ask={"Would you try the shallows first?", "If I can stand there without stirring up the water."},
        practical={"If the water's too lively, try somewhere it settles.", "Aye. I can move before I start blaming the bait."},
        company={"Mind if I sit nearby for a bit?", "Come along. We can find somewhere quiet to sit."},
        banter={"Try looking as if you don't care. Gets them every time.", "Good. I've had plenty of practice at that."},
    },
    sowing={
        open={"I'm off to put some seed in.", "I've got some seeding to do."},
        brief={"I'll leave you to the rows, then."},
        ask={"How will you remember which row you stopped at?", "I'll leave a mark at the end if I have to go."},
        practical={"Start at one edge. It's easier to see what's still bare.", "I'll work across, then. That'll save me guessing."},
        company={"Shall I help you find where you stopped if you have to leave?", "I'll leave a mark. You can tell me if it's hard to spot."},
        banter={"Tell the seeds where they belong. They won't ask twice.", "I'd settle for remembering it myself."},
    },
    harvest={
        open={"I'm going to bring some of the harvest in.", "I've got a harvest to bring in."},
        brief={"Right. Don't carry more than you can set down easily."},
        ask={"Will you take it all at once?", "Only if I can lift it without holding it by the rim."},
        practical={"Put a full basket out of the way if you go back for another.", "Aye. Off to one side, where no one has to step over it."},
        company={"If you need to make two trips, want a hand with the second?", "I'll give you a shout if it comes to that."},
        banter={"If the basket complains, take something out.", "I'll take something out before I start complaining myself."},
    },
    eating={
        open={"I'm going to get something to eat.", "I'd like to sit down and have a bite."},
        brief={"Go on, then. It'll be quieter if I leave you to it."},
        ask={"Are you looking for a seat or just a quick bite?", "A seat, if there's one free. I'd like to put my bowl down."},
        practical={"Try the end of the table if there's room.", "I'll have a look. I'd rather wait than eat in the passage."},
        company={"Mind if I join you, if there's room?", "Come along. We'll look for two seats."},
        banter={"Get a seat before the bowl starts looking like a hat.", "Aye. My knees would like a seat as well."},
    },
    stockpile={
        open={"I'm taking this to the stockpile.", "This lot's for the stockpile."},
        wry="If the stockpile's full, this load can learn to walk itself.",
        measured="I'm taking a load to the stockpile. I want the doorway kept clear.",
        brief={"Leave yourself room to turn around."},
        ask={"Where are you thinking of putting it?", "Along the wall, if there's room to turn."},
        practical={"Can you leave me room to get past?", "Aye. I'll keep the middle clear."},
        company={"Here, shall I go ahead and check there's room?", "If you're going that way, I'd be glad of it."},
        banter={"One more load and they'll give you a bed in there.", "By the door, please. Think of the trips I'd save."},
    },
    meal={
        open={"I'm about to make a meal.", "I'm off to get something cooking."},
        wry="I'm making a meal. I'd like the spoon to have better news than 'more stew.'",
        measured="I'm making a meal. I'd keep some of the ingredients whole if they'll hold up.",
        brief={"I hope you get to sit down and eat some of it yourself."},
        ask={"Are you making something we can eat with a spoon?", "Maybe. Depends how much time I get at the stove."},
        practical={"If you can, leave a bit of bite in it.", "I'll taste it before I decide what to add at the end."},
        company={"Want someone to taste it when it's ready?", "Ask me again when I've got something worth tasting."},
        banter={"Save me a seat if you manage to cook something the spoon won't stand up in.", "As long as you bring a spoon that can fend for itself."},
    },
    drinking={
        open={"I'm going to get a drink.", "I could do with a drink. I'm going to see what's on."},
        wry="I'm getting a drink. If it's sweet enough to stand a spoon in, it's pudding.",
        measured="I'm getting a drink. I'd rather have a small taste before I fill the cup.",
        brief={"Go on, then. Catch you later."},
        ask={"What are you hoping to find?", "Something dry, if there's any to be had."},
        practical={"Is it worth trying a little before you fill the cup?", "Aye. A sip won't cost me a whole cup if I don't like it."},
        company={"Mind if I come with you? I could use a cup myself.", "Come on. We'll see what there is."},
        banter={"If they hand you a drink that needs a spoon, come and get me.", "Come along, then. Bring a spoon just in case."},
    },
    smoothing={
        open={"I'm off to smooth some stone.", "I've got some stone to smooth."},
        measured="I'm going to smooth the stone in strips so I can see what's left.",
        brief={"I'll leave you to the stone, then."},
        ask={"How do you tell where you've already been?", "I work in strips. Then I can tell where to start again."},
        practical={"Have a look from the side when you're done. The ridges show up better that way.", "I'll do that before I put the tools away."},
        company={"Want a second pair of eyes when you've done a bit?", "Aye. From a few steps back, where the light catches it."},
        banter={"Careful, or you'll make the rest of the stone look neglected.", "The rest can wait its turn."},
    },
}
function S.player_work(person,variant)
    local context=activity_topics[person.current_activity]
    local exchange=everyday_activity_routes[context]
    if not exchange then return end
    local voice=everyday_voice(person,tones[person.emotion] or 'neutral',exchange.wry~=nil)
    local opening=voice and voice.style=='wry' and exchange.wry or exchange.open[variant]
    local answer=context=='drinking' and "I'll see what's on before I fill a cup." or exchange.ask[2]
    return opening,exchange.ask[1],answer
end
function S.activity_routes(scene,owner,job,peer_job)
    local context=activity_topics[job]
    if not everyday_activity_routes[context] then return end
    local speaker,listener=scene.participants[owner],scene.participants[3-owner]
    if S.everyday_wants_space(listener) or S.everyday_wants_space(speaker) or
        peer_job and activity_topics[peer_job]~='drinking' and activity_topics[peer_job]~='eating' then
        return {'brief'}
    end
    local tone=tones[listener.emotion]
    local voice=voice_style(listener,tone)
    if voice and voice.style=='inquisitive' then return {'ask'} end
    local relation=S.relationship_context{verified=scene.verified,kind=scene.kind,
        source=scene.source,participants=scene.participants,relationship=scene.relationship}
    if relation then
        local attitude=everyday_voice(listener,tone,true)
        if tone=='bright' or attitude and attitude.style=='wry' then
            return {'banter','company','practical'}
        end
        return {'company','practical','ask'}
    end
    return {'ask','practical'}
end

function S.routed_activity_turns(people,owner,variant,job,route)
    local context=activity_topics[job]
    local exchange=everyday_activity_routes[context]
    local replies=exchange and exchange[route]
    if not replies then return end
    local peer=3-owner
    local speaker,listener=people[owner],people[peer]
    local tone=tones[speaker.emotion]
    local phrasing=everyday_voice(speaker,tone,exchange.wry~=nil and route~='brief')
    local line=exchange.open[variant]
    if phrasing and phrasing.style=='wry' then
        line=exchange.wry
    elseif (phrasing and phrasing.style=='measured' or measured_activity[context]) and exchange.measured then
        line=exchange.measured
    end
    local voice=phrasing or voice_style(speaker,tone)
    local listener_tone=tones[listener.emotion]
    local reply_voice=route=='banter' and everyday_voice(listener,listener_tone,true) or nil
    local result={
        {who=owner,act='name_activity',text=line,voice=voice},
        {who=peer,act='activity_reply',text=replies[1],voice=reply_voice or voice_style(listener,listener_tone)},
    }
    if replies[2] then
        result[3]={who=owner,act='activity_decision',text=replies[2],voice=voice}
    end
    return result
end

function S.recorded_greeting(scene)
    local people,source=scene.participants,scene.source
    if scene.kind~='greeting' or source.method~='direct_talk_target' or source.participants_explicit~=true or
        source.emotion_link_inferred~=true then return false end
    local actor=source.choice=='Greet' and 1 or source.choice=='GreetReply' and 2
    if not actor or source.actor_id~=people[actor].id or source.target_id~=people[3-actor].id then return false end
    for _,p in ipairs(people) do
        local mood=p.emotion_source
        if type(mood)~='table' or mood.thought~='Talked' or mood.memory~=false or
            mood.emotion~=p.emotion or mood.year~=scene.year or mood.year_tick~=scene.year_tick then return false end
    end
    return true
end

function S.greeting_turns(people,variant)
    local turns={}
    for i,p in ipairs(people) do
        local tone=tones[p.emotion]
        local line
        if S.everyday_wants_space(p) then line='Hello.'
        elseif i==2 and (tone=='warm' or tone=='bright') then line='Hey. Good to see you.'
        else line=everyday_openings.greeting[variant][1] end
        turns[i]={who=i,act=i==1 and 'greet' or 'return_greeting',text=line,voice=voice_style(p,tone)}
    end
    return turns
end

function S.everyday_modes(people,owner,job)
    if S.everyday_wants_space(people[owner]) then return {'passing','greeting'} end
    if job then return {'activity'} end
    return {'check_in','greeting'}
end

function S.everyday_turns(people,owner,mode,variant,job,relation)
    local peer=3-owner
    local tone=tones[people[owner].emotion]
    local familiar=relation=='friends' or relation=='spouses'
    local function turn(who,act,line)
        return {who=who,act=act,text=line}
    end
    if mode=='activity' then
        local open=everyday_openings.activity[variant]
        local answer="I've got to "..everyday_jobs[job]..'.'
        if variant==1 then
            return {turn(peer,open[2],open[1]),turn(owner,'name_activity',answer),
                turn(peer,'make_room',"I'll let you get to it.")}
        end
        return {turn(peer,open[2],open[1]),turn(owner,'name_activity',answer),
            turn(peer,'offer_help',familiar and 'Want a hand?' or 'Need a hand with that?'),
            turn(owner,'decline_help',"Thanks. I think I've got it.")}
    end
    local group=mode=='check_in' and familiar and everyday_openings.familiar or everyday_openings[mode]
    local open=group[variant]
    if mode=='greeting' then
        local answer=familiar and 'Hey. Good to see you.' or (variant==1 and 'Hello.' or 'Hey there.')
        return {turn(peer,open[2],open[1]),turn(owner,'return_greeting',answer)}
    end
    if mode=='passing' then
        local answer=variant==1 and "Can we talk a little later?" or "I'm not much for talking right now."
        return {turn(peer,open[2],open[1]),turn(owner,'defer_chat',answer),
            turn(peer,'give_space',variant==1 and 'Sure. See you around.' or 'All right. Take care.')}
    end
    local answer=tone=='bright' and "Pretty good, actually. You?" or
        tone=='warm' and "Doing all right. How about you?" or "Getting along. You?"
    local peer_tone=tones[people[peer].emotion]
    local reply=peer_tone=='bright' and "Good! Glad I ran into you." or
        peer_tone=='warm' and "All right. It's good to see you." or "Can't complain."
    return {turn(peer,open[2],open[1]),turn(owner,'answer_check_in',answer),turn(peer,'return_check_in',reply)}
end

local support_relations={
    [1]='family',[2]='family',[3]='family',[10]='family',[11]='family',[12]='family',
    [13]='friend',[14]='acquaintance',[16]='acquaintance',[17]='acquaintance',
}
function S.support_evidence(scene)
    local source=scene.source
    if scene.kind~='comfort' or type(source)~='table' or source.participants_explicit~=true or
        source.emotion_link_inferred~=true then return end
    local first,second=scene.participants[1],scene.participants[2]
    local owner,listener=first.emotion_source,second.emotion_source
    if type(owner)~='table' or type(listener)~='table' or owner.memory~=false or listener.memory~=false or
        owner.year~=scene.year or listener.year~=scene.year or owner.year_tick~=scene.year_tick or
        listener.year_tick~=scene.year_tick or owner.emotion~=first.emotion or listener.emotion~=second.emotion then return end
    local mode
    if owner.thought=='DiscussProblems' and listener.thought=='DiscussOthersProblems' then mode='support'
    elseif owner.thought=='Complained' and listener.thought=='ReceivedComplaint' then mode='complaint'
    else return end
    if source.method=='reciprocal_social_contact' then
        if source.reciprocal~=true or source.unique_contact~=true or source.first_hf_id~=first.histfig_id or
            source.second_hf_id~=second.histfig_id or source.contact_year~=scene.year or
            source.contact_year_tick~=scene.year_tick or source.first_thought~=owner.thought or
            source.second_thought~=listener.thought then return end
    elseif source.method=='direct_talk_target' then
        if mode~='support' or source.choice~='AskAboutProblems' or source.actor_id~=second.id or
            source.target_id~=first.id then return end
    else return end
    local relation=mode=='support' and support_relations[listener.subthought] or nil
    return mode,relation or 'unspecified'
end

local support_openers={
    family={'Can I sit with you a minute? Something has been bothering me.','Will you hear me out? I could use someone close.'},
    friend={'Hey. Have you got a minute? I need to talk.','Got a minute? I could use a friend right now.'},
    acquaintance={'Have you got a minute? Something has been on my mind.','Could I talk something through with you?'},
    unspecified={'Have you got a minute? Something has been on my mind.','Could I talk something through with you?'},
}
local support_replies={
    family={'Course. Come sit with me.','I have time. Start wherever you like.'},
    friend={'Of course. Tell me what is bothering you.','Yeah. Go on, I am listening.'},
    acquaintance={'Sure. Go ahead.','I can listen for a bit.'},
    unspecified={'Sure. Go ahead.','I can listen for a bit.'},
}
local complaint_openers={'I need to get something off my chest.','Something has been getting on my nerves.'}
local complaint_replies={'All right. I hear you.','Go on. What has been bothering you?'}
local brief_replies={'I can listen for a minute.','I only have a moment, but go ahead.'}
local support_thanks={'Thanks for hearing me out.','I am glad I could tell someone.'}
local support_closings={'Anytime.','Come find me if you want to talk again.'}

local support_topics={
    SleepNoise={'The noise woke me up.', 'Would a quieter place to sleep help?', "A quiet corner would do me good."},
    Rain={'I got caught out in the rain.', 'Could you wait it out next time?', "I'd rather wait under cover if I can."},
    SameFood={"I'm getting tired of eating the same thing.", 'Would a change do you some good?', "Even one different meal would be welcome."},
    AteRotten={'I ate something rotten. The taste still turns my stomach.', 'Would you rather try something fresh next time?', "Yes. I'd sooner wait for something fresh."},
    LackTables={'I had nowhere to set my food down.', 'Would a seat near a table help?', "Somewhere to set the food down would be enough."},
    CrowdedTables={'There was barely room to eat at the table.', 'Would you try going when it is quieter?', "I'd rather wait for a bit of room."},
    Socialize={"I miss having someone to talk with.", 'Would a little company help?', "A few words now and then would do me good."},
    BeWithFriends={"I miss spending time with my friends.", 'Would it help to look for them when they have a moment?', "A short visit would be enough."},
    BeWithFamily={"I miss spending time with my family.", 'Could you catch up with them when they have a minute?', "I'd like even a little time together."},
    CraftObject={"I want to make something of my own. I keep thinking about it when I've got other things to do.",
        'What could you make without taking on a whole new project?', 'One small piece, maybe. Something I can finish.',
        'Start with something you can get your hands around.'},
    PracticeSkill={"I keep thinking about getting some practice in.", 'Could you start with one thing you can repeat?', "One thing at a time sounds manageable."},
    LearnSomething={"I want to learn something new. It's been on my mind.", 'Is there one thing you would like to understand better?', "I'll start with one question instead of trying to learn it all."},
    BeCreative={"I've got ideas I'd like to try, and my mind keeps going back to them.",
        'Could you try just one part of one idea?', 'I could try one bit and see what comes of it.',
        "I'd like to hear what you find."},
    TakeItEasy={"I could do with a little time to myself.", 'Would a short break with no errands help?', "A little time without another thing to do would help."},
}
function S.support_topic(fact)
    return fact and support_topics[fact.token]
end

function S.support_turns(people,mode,relation,variant,fact)
    local a,b=people[1],people[2]
    local listener_tone=tones[b.emotion]
    local listener_voice=voice_style(b,listener_tone)
    local brief=listener_tone=='low' or listener_tone=='guarded' or listener_tone=='angry' or
        listener_tone=='uneasy' or listener_voice and listener_voice.style=='reserved'
    local topic=S.support_topic(fact)
    if topic then
        local turns={{mode=='complaint' and 'vent' or 'confide',topic[1]},
            {mode=='complaint' and 'acknowledge' or 'listen',topic[2]}}
        local speaker_tone=tones[a.emotion]
        if mode=='support' and not brief and (speaker_tone=='warm' or speaker_tone=='bright') then
            turns[3]={'answer',topic[3]}
            turns[4]={'leave_open',relation=='family' and 'Tell me how it goes.' or
                relation=='friend' and support_closings[variant] or topic[4] or 'I hope it goes a little easier next time.'}
        end
        return turns
    end
    if mode=='complaint' then
        return {{'vent',complaint_openers[variant]},
            {'acknowledge',brief and brief_replies[variant] or complaint_replies[variant]}}
    end
    local turns={{'confide',support_openers[relation][variant]},
        {'listen',brief and brief_replies[variant] or support_replies[relation][variant]}}
    local speaker_tone=tones[a.emotion]
    if not brief and (speaker_tone=='warm' or speaker_tone=='bright') then
        turns[3]={'thank',support_thanks[variant]}
        turns[4]={'leave_open',support_closings[variant]}
    end
    return turns
end

-- The need is native evidence. The proposed object and design are imagined.
local support_designs={
    Rain={
        "I got caught out in the rain. I hate that feeling of it working down under my collar.",
        "Is it getting wet, or staying wet afterward, that bothers you more?",
        "Afterward. You get indoors and you're still carrying the weather around on your back.",
        "Would you wait under cover if you saw it coming again?",
        "If I could. I'd sooner wait out a shower than spend the rest of the day damp.",
        "And if it settles in for the day?",
        "Then I'd head back. Standing there watching it wouldn't get me any drier.",
        "Aye. At least you could get out of the wet things once you were back.",
        finish={
            [4]="That sounds miserable. I'd be thinking about dry clothes the whole way back.",
            [6]="A short shower's worth waiting for. You can judge the sky again before setting out.",
        },
    },
    SameFood={
        "I'm getting tired of eating the same thing. Half the pleasure goes when you know every mouthful already.",
        "Would changing the way it's cooked be enough?",
        "It might. Even a different texture would give my teeth something new to think about.",
        "Something crisp instead of soft, you mean?",
        "Aye. Or something plain after a rich meal. I don't need a feast every time.",
        "Then you'd still eat the old dish if it came round less often?",
        "Gladly. I'd like to miss it before I see it again.",
        "That's fair. A favorite can wear thin when it turns up at every meal.",
        finish={
            [4]="A change of texture might do it. You'd at least notice what you were eating again.",
            [6]="Aye, something to crunch would be a change from spoonful after spoonful.",
        },
    },
    AteRotten={
        "I ate something rotten. I keep remembering the taste when I think about food.",
        "Does it put you off everything, or just the thought of that meal?",
        "That meal mostly. I'd like something plain enough that I could tell what I was biting into.",
        "Would you smell the next mouthful before trying it?",
        "I certainly will. I'd rather look fussy than taste that again.",
        "What if someone tells you it smells fine to them?",
        "They can have their opinion. It's going in my mouth, so I'll take my time.",
        "Fair enough. Nobody else has to live with the taste afterward.",
        finish={
            [4]="Something plain sounds easier to face. You could try a small bite first.",
            [6]="Aye. There's no prize for being the first to swallow a doubtful mouthful.",
        },
    },
    LackTables={
        "I had nowhere to set my food down. I wanted a free hand for once.",
        "Were you having to hold the food the whole time?",
        "Aye. A meal feels like work when you're balancing it before every bite.",
        "Would a little shelf do, or would you want a proper table?",
        "A table, if I had the choice. I'd like to sit down and stop guarding my supper.",
        "Somewhere you could put a cup within reach as well?",
        "Exactly. Put the food down, put the drink down, and eat without arranging my arms around both.",
        "That doesn't sound like much to ask of a meal.",
        finish={
            [4]="No wonder it annoyed you. You ought to be able to rest your hands while you eat.",
            [6]="A table would let you settle in. A shelf would still leave you eating on your feet.",
        },
    },
    CrowdedTables={
        "There was barely room to eat at the table. I wanted to take a mouthful without watching my elbows.",
        "Was everyone squeezing into the same stretch of table?",
        "It felt that way. You start holding yourself small instead of enjoying the food.",
        "Would you go a little earlier next time?",
        "Maybe. But I don't want every meal to turn into a race for a place.",
        "Or wait till the first crowd gets up?",
        "I'd rather do that if I weren't too hungry. A bit of room is worth a little wait.",
        "Aye. You can actually put your elbows down once there's space.",
        finish={
            [4]="That would wear on me too. A table ought to let you settle down.",
            [6]="Eating early might buy you room, but I see why you don't want to race for it.",
        },
    },
    Socialize={
        "I miss a conversation that isn't just somebody asking where something went.",
        "Something you don't have to fetch or explain away?",
        "Exactly. Ask me what I like, or tell me what made you laugh. Anything with room to answer.",
        "Would you rather sit down for it, or talk while walking?",
        "Walking, sometimes. It's easier to let a silence pass when your feet are doing something.",
        "And if the other person keeps stopping to finish a story?",
        "Then I'd stop too. I'm looking for company, not trying to get somewhere first.",
        "A slow walk with plenty of stops, then. I can see the appeal.",
        finish={
            [4]="I know what you mean. It's pleasant when an answer can be longer than a direction.",
            [6]="A walk would give the conversation room to wander as well.",
        },
    },
    BeWithFriends={
        "I miss having a bit of time with my friends. A wave in the passage hardly counts.",
        "Would you want everyone together, or one friend at a time?",
        "One at a time would be enough. In a crowd I never finish asking how someone's getting on.",
        "Would you look for them at a meal?",
        "If they weren't rushing. I'd like to hear the answer instead of catching them on the way out.",
        "And if they've only got a few minutes?",
        "Then a few minutes. I can ask about one thing and leave the rest till next time.",
        "That sounds easier to make room for than waiting till everyone has a free evening.",
        finish={
            [4]="One friend's full attention can be better than half-hearing a whole table.",
            [6]="A meal might give you both a reason to stay seated for a while.",
        },
    },
    BeWithFamily={
        "I miss sitting with my family long enough for the little stories to come out.",
        "The things nobody thinks to tell you when you're passing through?",
        "Aye. You ask how they are, they say fine, and you still don't know what their day was like.",
        "Would sharing a meal give you that time?",
        "I'd like that. Stay after the last bite instead of standing up straight away.",
        "Even if somebody wants to talk about something you know nothing about?",
        "Especially then. They can explain it to me. At least I'd learn what's holding their attention.",
        "You could ask what the best part of the day was. That might get past 'fine.'",
        finish={
            [4]="Those little stories do take time. You can't hurry somebody into remembering one.",
            [6]="Lingering over the cups could give everyone a little more time to speak.",
        },
    },
    PracticeSkill={
        "I want some practice where I can stop and do a bit again when it comes out wrong.",
        "Would you rather someone watched, or leave you to work it out?",
        "Watch one attempt. Tell me where it first starts going wrong, before I make up my own excuse.",
        "And then go straight through it again?",
        "Just that bit. If I keep starting over, I'll spend all my time doing the part I already know.",
        "How will you tell it was practice that helped, rather than one lucky attempt?",
        "Do it again slowly. If I can stop halfway and still know what comes next, I'm getting somewhere.",
        "Then save the faster attempt for afterward. I'll watch the awkward bit first.",
        finish={
            [4]="Having someone spot the first mistake could save a lot of blind repetition.",
            [6]="Working on the awkward bit makes sense. You can join it back to the rest later.",
        },
    },
    LearnSomething={
        "I want to learn something I could explain again without just repeating the words.",
        "Would you start by watching someone, or asking them to talk you through it?",
        "Watch first. Then ask why they stopped or changed their grip at a particular point.",
        "What if they say that's simply how it's done?",
        "I'd ask what happens if you do it the other way. There must be something the habit avoids.",
        "And if they're too busy for all those questions?",
        "I'd remember the question and ask later. Better one answer I understand than ten I barely hear.",
        "When you do get the answer, explain it back. They'll hear if you've missed a step.",
        finish={
            [4]="Explaining it in your own words would show you where you're still guessing.",
            [6]="Watching first might give you a better question than asking for the whole lesson at once.",
        },
    },
    TakeItEasy={
        "I want to sit down without the next thing I'm meant to do sitting beside me.",
        "Would you want company, or some time without anyone talking to you?",
        "Company's fine if nobody brings a list of things to settle.",
        "Something to keep your hands busy?",
        "I'd rather let them be idle. Give me a little job and I'll start trying to finish it properly.",
        "Even if it's something you usually enjoy?",
        "I can enjoy it tomorrow. Right now I'd like to put something down and leave it down.",
        "Then I'll leave the errands out of it. We can sit till one of us feels like moving.",
        finish={
            [4]="A quiet seat sounds fair. You can decide when you're ready to get up again.",
            [6]="Aye. It's hard to rest when a little job keeps growing in your hands.",
        },
    },
    ledger={
        "I've been thinking about a different stock ledger. I'd like to see what's been handed out without hunting down the page.",
        "You mean a second book for the things people take?",
        "Same book. Two columns. In on the left, out on the right.",
        "Where would you put an order that hasn't arrived?",
        "On a loose slip. It shouldn't count until someone can actually pick it up.",
        "What if the shelf and the page give you different counts?",
        "I'd mark the difference beside the old number. Rub it out and nobody will know where to look.",
        "Try it on one shelf first. Hand the page to someone who didn't do the counting and see if they can follow it.",
        finish={
            [4]="That'd let somebody check what went out without copying the whole page.",
            [6]="Good. If a delivery misses its day, it won't throw out the count on the shelf.",
        },
    },
    sign={
        "I want to try carving a sign you can read at a glance. A mug by the tavern door, maybe.",
        "Just the mug? What would make it stand out from the doorway?",
        "I'd cut the handle deep. A deep groove ought to show even when the light's poor.",
        "Would it still look like a mug from the other end of the hall?",
        "If it doesn't, I'll widen the handle. No point adding a lovely bit of foam nobody can see.",
        "Try looking at it from both ends. A torch on one side might light up the wrong edge.",
        "Aye, and if the picture still disappears, I'll leave more space around it.",
        "Leave a strip of stone untouched for that. You can take more off later, but you can't put it back.",
        finish={
            [4]="That deep handle might do it. I'd try the shape on a scrap before cutting the sign.",
            [6]="A wide handle should still read like a mug while you're walking past.",
        },
    },
    cup={
        "I fancy making a mug with a handle wide enough for two fingers. The narrow ones look fine until your hands are cold.",
        "Will two fingers be enough once there's drink in it?",
        "If the grip sits close to the cup. Put it too far out and the whole thing pulls at your wrist.",
        "Could you leave room for the fingers without making the handle stick out?",
        "I'd make it taller instead of wider. Then both fingers could sit one above the other.",
        "Leave room for the knuckles, too. No use if they rub against the side the whole time.",
        "I'll test it full of water. If the handle tugs, I'll know before I pour anything worth drinking.",
        "Try setting it down one-handed, too. A good handle won't help if it tips when you let go.",
        finish={
            [4]="Keeping the grip close makes sense. I'd leave the bottom wide enough to sit steady, too.",
            [6]="A taller opening would work. Leave a bit of room for your knuckles at the top.",
        },
    },
    noise={
        "The noise woke me up. Then I lay there listening for it to start again.",
        "The waiting was the worst of it, then?",
        "Aye. I'd nearly drift off and then I'd be listening again.",
        "If it happens again, would you get up for a bit or stay put?",
        "I'd get up. I'd rather sit somewhere quiet than spend another hour counting the sounds.",
        "If we hear it during the day, point it out to me. I might recognize the sound.",
        "Good. I've got no idea what's causing it. Everything sounds closer when you're lying in the dark.",
        "Then let's listen from the doorway. If it sounds closer there, at least we'll know which way to look.",
        finish={
            [4]="I can see why you couldn't get back to sleep. You were listening harder every time it went quiet.",
            [6]="Aye. At least if you're sitting up, you can decide when you feel ready to try sleeping again.",
        },
    },
}
local support_routes={
    BeCreative={
        {
            "I'd like to make a tune you could recognize from the other side of the room.",
            "Louder than the rest, you mean?",
            "Something with three notes you can hum even after you've forgotten the rest.",
            "Would you start with those three or make them turn up later?",
            "I'd start with them. Then you could notice when they came back in a different place.",
            "Try humming it to someone once and see what they hum back.",
            finish={[4]="Three notes might stick better if there's a little gap before they return."},
            alternative="I keep thinking about a short tune somebody might still be humming after they walk away.",
        },
        {
            "I'd like to lay out a floor pattern you can see from the stairs, before you're standing on it.",
            "Would it have to cover the whole floor?",
            "I'd start with one wide band that changes direction at the bottom of the stairs.",
            "Could someone coming up see the turn as clearly as someone coming down?",
            "I'd mark it out loosely first and walk both ways. A good shape from one end might vanish from the other.",
            "If you lose the turn, widen the band there before adding any detail.",
            finish={[4]="One wide band would let you judge the shape before having to fill the whole floor."},
            alternative="There's a floor pattern I'd like to try. The shape ought to meet you while you're still on the stairs.",
        },
    },
    PracticeSkill={
        {
            "I want to practice stopping where I mean to, instead of only getting through the whole motion.",
            "Where would you try to stop?",
            "At the awkward bit. If I carry straight on every time, I can't tell whether it was steady there.",
            "And if you can't start again from there?",
            "Then I'll try the bit just before it, and see what I left myself to work with.",
            "That's something I could watch for. I'll look at where you are before the pause.",
            finish={[4]="A pause would show you what you usually rush straight past."},
            alternative="I want to be able to stop in the middle and still know how to carry on.",
        },
        {
            "I'd like to practice the same thing twice and tell you what changed between the two tries.",
            "Would you change anything on purpose?",
            "Just one thing. Otherwise I'd never know which change made the difference.",
            "And if the second try turns out worse?",
            "Put that one change back and see if the first way works again.",
            "Keep the rest steady while you compare. Your hands might be doing more than you think.",
            finish={[4]="You'll have something to compare as soon as you keep the other parts the same."},
            alternative="I want a practice run where I change one thing and can actually tell whether it helped.",
        },
    },
    LearnSomething={
        {
            "I'd like to watch somebody fix a mistake. That's the part you miss when the lesson goes too well.",
            "Would you ask them to do something wrong on purpose?",
            "If there were a scrap to try it on. Then they could show me the first sign that something was off.",
            "Would you ask for the repair as well?",
            "Yes, and where they'd stop trying to save it. I'd like to know when to start over.",
            "Ask about that first sign before the repair. You'll have a better chance of spotting it next time.",
            finish={[4]="Seeing the first sign might teach you more than watching another perfect attempt."},
            alternative="I'd learn more from watching somebody catch a mistake than from another flawless demonstration.",
        },
        {
            "I want to ask two people how they'd start the same job. They might each notice something different.",
            "What if they give you opposite answers?",
            "I'd ask when each way works. They might be thinking of different pieces of work.",
            "Would you try both ways yourself?",
            "On something I could afford to get wrong. Then I'd have a question of my own to bring back.",
            "Carry the same piece to both if you can. You'll hear how they read it differently.",
            finish={[4]="Asking when each way works would give you a better answer than asking which of them is right."},
            alternative="I want to hear two ways of starting the same job and find out why each makes sense to somebody.",
        },
    },
    SleepNoise={
        {
            "The noise woke me up. By morning I was cross before anyone had even spoken to me.",
            "Was it the same sound each time?",
            "I couldn't tell. I'd like to listen while I'm properly awake before blaming someone.",
            "You might hear it better from the doorway.",
            "Aye. The walls make it hard to judge where a sound starts.",
            "Point it out if we hear it together. Two sets of ears might narrow it down.",
            finish={[4]="Hearing it awake might save you guessing at every sound in the dark."},
            alternative="That noise cost me my sleep, and now even an innocent question grates.",
        },
        {
            "The noise woke me up. I'd like one night when getting to bed is the end of the day's trouble.",
            "Would you want quiet company before trying to sleep again?",
            "Maybe. As long as I don't have to keep answering questions.",
            "We could sit without making a conversation of it.",
            "That would suit me. I'm tired of having to find a pleasant answer when I'm worn out.",
            "Then just give me a nod when you've had enough company.",
            finish={[4]="You could have company without having to entertain anyone."},
            alternative="After being woken like that, even making small talk feels like another job.",
        },
    },
    SameFood={
        {
            "I'm tired of the same food. I'd like a meal I couldn't name with my eyes shut.",
            "Would you try somebody else's favorite if you had the choice?",
            "A little of it. Enough to find out what they see in it.",
            "Even if their taste was nothing like yours?",
            "Especially then. They might suggest something I'd never pick for myself.",
            "Ask for a taste before a whole helping. A recommendation needn't fill your plate.",
            finish={[4]="Trying a little would give you a change without committing a whole meal to it."},
            alternative="Same food again. I'm ready to let somebody with completely different taste choose a bite for me.",
        },
        {
            "I'm getting bored of the same food. Do you think being hungry makes it taste any different?",
            "For the first few bites, perhaps. Would you want every meal to start that way?",
            "No. I'd rather have a change than earn my appetite by waiting.",
            "Even a different way of serving it might help.",
            "Put something crisp beside it and I'd at least have a choice of mouthfuls.",
            "Aye. Two different bites on the plate would break it up.",
            finish={[4]="Going hungry would be a steep price for making a familiar meal interesting."},
            alternative="I've started wondering whether the only seasoning left is being hungry.",
        },
    },
    Socialize={
        {
            "I'd like a conversation where we can disagree without either of us rushing off.",
            "Something small enough that nobody has to win?",
            "Exactly. Which seat we'd choose, what we'd put on a sign. I'd like to hear another answer.",
            "Would you let me change the subject halfway through?",
            "If it reminded you of something, yes. That's how you find out what someone's thinking.",
            "Then I might ask about the sign before we've settled the chair.",
            finish={[4]="A question with room for two answers would be a good start."},
            alternative="I'm hungry for a proper back-and-forth, even over something as small as where to sit.",
        },
        {
            "I miss talking with someone who asks a second question.",
            "What sort of second question?",
            "If I say I'm busy, ask what with. Otherwise we've barely said hello.",
            "You'd want the answer to take a while, then.",
            "A little while. Long enough to hear why someone cares about what they're doing.",
            "All right. Next time you say you're busy, I'll leave room for the long answer.",
            finish={[4]="Asking what you're busy with would at least give you somewhere to begin."},
            alternative="A 'how are you' is fine, but I'd like someone to wait for more than 'fine.'",
        },
    },
    BeWithFriends={
        {
            "I'd like to find a friend when neither of us has to keep an eye on the door.",
            "Would you ask them to stay, or see how much time they've got?",
            "Ask first. I don't want them pretending they've got time just to be kind.",
            "And if it's only a short visit?",
            "I'd ask about the thing they most wanted to tell me. The rest can wait.",
            "That would leave them wanting another visit instead of feeling late for everything.",
            finish={[4]="Asking first would let you both settle in for the time you've actually got."},
            alternative="I want time with a friend where neither of us spends half of it preparing to leave.",
        },
        {
            "I miss my friends. I'd even listen to a story I've already heard if we could sit over it.",
            "Wouldn't you tell them you've heard it?",
            "Maybe after the good bit. Sometimes the way they tell it is half the pleasure.",
            "You'd let them improve it a little with each telling?",
            "I'd tease them if the hallway kept getting longer every time they ran down it.",
            "That sounds like a story worth hearing together.",
            finish={[4]="Hearing a familiar voice can be pleasant even when you know the ending."},
            alternative="At this point I'd happily hear an old friend's oldest story again.",
        },
    },
    BeWithFamily={
        {
            "I'd like to ask my family about the little things before they stop seeming worth mentioning.",
            "Would you ask each person the same question?",
            "I'd ask what they hadn't had a chance to tell anyone yet.",
            "Even if they just wanted to complain?",
            "They can complain. I'd rather hear it than have everyone trying to sound cheerful for me.",
            "That might make it easier for the next person to speak honestly too.",
            finish={[4]="That question would leave them room to choose what mattered."},
            alternative="I want to hear the bits of family life that never make it into a quick 'we're all fine.'",
        },
        {
            "I want a little family time with nothing we have to decide before we can enjoy it.",
            "Would you leave the plans until afterward?",
            "If they can wait. I'd like to finish one cup before someone starts assigning the next day.",
            "What if someone enjoys making those plans?",
            "They can tell me what they're looking forward to. That feels different from handing out duties.",
            "Aye. You could hear the plan as something they care about, with room to answer.",
            finish={[4]="One cup together before the arrangements start seems reasonable."},
            alternative="I'd like a family visit that doesn't begin with tomorrow's list.",
        },
    },
    TakeItEasy={
        {
            "I'd like a break I don't have to explain the usefulness of.",
            "Would sitting doing nothing suit you?",
            "For a while, yes. I don't want to turn the break into something else to be good at.",
            "You wouldn't want someone counting the minutes for you either.",
            "I'd rather notice for myself when I'm ready to move.",
            "Then I can leave the next errand until you've got up of your own accord.",
            finish={[4]="Sitting still can just be sitting still. You can decide when you've had enough."},
            alternative="Even my rests seem to need a reason lately. I'd like one that doesn't.",
        },
        {
            "I need a little time when nobody asks me to keep track of anything.",
            "Even a friendly game would feel like keeping track?",
            "If there's a score, I'll start caring about it. Then I'm watching another number.",
            "Something you could leave halfway without spoiling it, then.",
            "A walk with nowhere in particular to reach would do.",
            "And turn back whenever you feel like it. No distance to make up afterward.",
            finish={[4]="A score would give you one more thing to mind. I can see why you'd leave it."},
            alternative="I want to stop counting for a while, even the little things.",
        },
    },
    Rain={
        {
            "I got caught in the rain. It makes every little pause outside feel much longer.",
            "Would you wait under cover with somebody, or make straight for indoors?",
            "I'd wait if there were somewhere to stay dry. Watching it fall is easier when it isn't falling on you.",
            "Company could make the wait pass more easily.",
            "As long as they didn't keep telling me the rain would stop any moment.",
            "I'd leave the weather predictions to the sky and find something else to talk about.",
            finish={[4]="A dry place to watch from would change the whole wait."},
            alternative="Rain makes a short wait outdoors feel like you've been forgotten there.",
        },
        {
            "I got caught in the rain. I'm tired of being told it's only water.",
            "Easy to say when your own collar's dry.",
            "Exactly. They can admire the weather after they've worn it for a while.",
            "You'd let them complain afterward, I take it.",
            "Of course. I'd even try not to say it's only water.",
            "That would be a generous effort on your part.",
            finish={[4]="A wet collar is harder to shrug off than a remark about the weather."},
            alternative="I've had enough rain and quite enough cheerful remarks about it.",
        },
    },
    CrowdedTables={
        {
            "The table was so crowded I wanted to finish before I'd properly tasted anything.",
            "To get out of everyone's way?",
            "Aye. You start feeling as if taking another bite is holding somebody up.",
            "You deserve time to finish your own meal.",
            "I'd like to remember that while I'm eating, instead of counting the people waiting.",
            "Sit with someone who isn't rushing you, if you can. It might make the wait feel less pointed.",
            finish={[4]="Feeling hurried can take the taste out of a good meal."},
            alternative="I could hardly taste my food for wanting to get out of the crowd.",
        },
        {
            "There was barely room at the table. I don't want to spend supper negotiating for elbow space.",
            "Would you ask someone to shift along?",
            "If there were actually somewhere to shift to. I'd look first.",
            "Otherwise you're only passing the squeeze to the next person.",
            "Exactly. I'd rather wait a bit than start a whole row shuffling along for no gain.",
            "Then wait where you can see a place open up. You shouldn't have to hover over somebody's plate.",
            finish={[4]="Looking first would save asking someone to move when they can't."},
            alternative="I want enough room for supper without making everyone else fold themselves smaller.",
        },
    },
}
local support_design_acts={'confide','clarify','answer','question','propose','complicate','revise','test','respond'}
S.support_design_acts=support_design_acts

function S.choose_support_route(people,topic,seed,recent)
    if not support_routes[topic.token] then return end
    local scores={0,0,0}
    local newest
    for _,old in ipairs(recent or {}) do
        if old.topic==topic.token and type(old.route)=='number' and scores[old.route] then
            scores[old.route]=scores[old.route]+1
            newest=newest or old.route
        end
    end
    if newest then scores[newest]=scores[newest]+2 end
    local route,best
    for offset=0,2 do
        local candidate=1+(seed+offset)%3
        if not best or scores[candidate]<best then route,best=candidate,scores[candidate] end
    end
    local voice=voice_style(people[1],tones[people[1].emotion])
    local wording=voice and (voice.style=='considerate' and 1 or voice.style=='direct' and 2) or
        1+math.floor(seed/13)%2
    return route,wording
end

function S.support_design(people,mode,topic,seed,length,route,wording)
    if not topic or (mode~='support' and mode~='complaint') then return end
    local design
    if topic.kind=='experience' and topic.token=='SleepNoise' then
        design=support_designs.noise
    elseif topic.kind=='experience' then
        design=support_designs[topic.token]
    elseif topic.kind~='need' then
        return
    elseif topic.token=='CraftObject' then
        design=seed%2==0 and support_designs.cup or support_designs.sign
    elseif topic.token=='BeCreative' then
        local occupation=people[1].occupation
        local clerk=type(occupation)=='table' and occupation.source=='unit.profession' and
            (occupation.profession=='CLERK' or occupation.profession2=='CLERK')
        design=clerk and support_designs.ledger or support_designs.sign
    else
        design=support_designs[topic.token]
    end
    if not design then return end
    if route~=nil then
        local options=support_routes[topic.token]
        if not options or type(route)~='number' or route%1~=0 or route<1 or route>3 or
            (wording~=1 and wording~=2) then return end
        if route>1 then design=options[route-1] end
    elseif wording~=nil then return end
    local tone=tones[people[2].emotion]
    local voice=voice_style(people[2],tone)
    local brief=tone=='low' or tone=='guarded' or tone=='angry' or tone=='uneasy' or voice and voice.style=='reserved'
    local limit=(brief or mode=='complaint') and 3 or #design
    local count=length
    if not count then
        local endings={}
        for i=3,limit do
            local line=design.finish[i] or design[i]
            if line:sub(-1)~='?' then endings[#endings+1]=i end
        end
        if #endings==0 then return end
        count=endings[1+math.floor(seed/17)%#endings]
    end
    if count<3 or count>limit then return end
    local turns={}
    for i=1,count do
        local ending=i==count and design.finish[count]
        local line=ending or i==1 and wording==2 and design.alternative or design[i]
        turns[i]={ending and 'respond' or support_design_acts[i],line}
    end
    return turns
end

local need_openings={
    Socialize="Who would you sit with if you had a bit of time to talk?",
    BeWithFriends="Anyone you'd like to catch up with, just the two of you?",
    BeWithFamily="Anyone at home you'd like to sit down with for a bit?",
    CraftObject="What'd you make if you had the bench to yourself?",
    PracticeSkill="If you could do one part of the job over, which would it be?",
    LearnSomething="Would you rather watch the first time or give it a go with someone there?",
    BeCreative="Got anything you'd like to make your own way?",
    TakeItEasy="Where would you go if the next errand could wait?",
}
local need_pressure={
    company="I keep thinking about who I'd ask.",
    rest="It's getting hard to think past the next errand.",
    practice="I keep working out the details when I'm supposed to be doing other things.",
}
function S.need_render(step,fs,c)
    local f=fs[step.fact]
    if not f or f.kind~='need' then return end
    local direct_open=step.stage==1 and not step.reply_to and step.act=='desire_open'
    if direct_open then return need_openings[f.token] end
    local direct_state=step.stage==1 and step.act=='desire_state' and step.reply_act~='desire_state'
    if not direct_state and c.mode~='share' and c.mode~='consider' and not (c.mode=='space' and not c.partner) then return end
    local design=support_designs[f.token] or
        (f.token=='BeCreative' and support_designs.sign or f.token=='CraftObject' and support_designs.cup)
    local index=({desire_state=1,desire_question=2,desire_answer=3,
        desire_risk=4,desire_adjust=5,desire_boundary=3})[step.act]
    local line=design and index and design[index]
    if line and direct_state and (f.state=='badly_distracted' or f.state=='distracted') then
        local group=S.lived_need_group(f.token) or 'practice'
        return line..' '..need_pressure[group]
    end
    return line
end

return S
