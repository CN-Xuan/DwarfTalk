--@ module = true
-- Small skill relations + shared teaching acts. No native writes or skill gains.
local L={};instruction=L
local D=semantics or reqscript('internal/dwarf-talk/semantics').semantics
local N=needs or reqscript('internal/dwarf-talk/needs').needs
local function plain(v)return type(v)=='table' and getmetatable(v)==nil end
local function int(v,a,b)return type(v)=='number' and v==v and v%1==0 and v>=a and v<=(b or 2147483647)end
local function ascii(v,n)return type(v)=='string' and #v>0 and #v<=(n or 2048) and not v:find('[^ -~]')end
-- World identifiers are opaque native bytes, not English prose.
local function world_key(v)return type(v)=='string' and #v>0 and #v<=4096 and not v:find('[%z\1-\31\127]')end
local function copy(v)if type(v)~='table'then return v end;local out={};for k,x in pairs(v)do out[k]=copy(x)end;return out end
local function tick(s)return int(s.year,0) and int(s.year_tick,0,403199) and s.year*403200+s.year_tick end
local function sentence(v,q)return v:sub(1,1):upper()..v:sub(2)..(q and '?' or '.')end
local skills={
 SHIELD={label='shield practice',issues={
  {label='keeping a view past the shield',check='raise the shield slowly and check the view',reason='a guard is little use if it hides the movement you need to watch',obstacle='the shield blocked the view',adjust='lower it enough to see before repeating the movement'},
  {label='returning to a guard',check='check where the shield finishes after a movement',reason='the next movement starts from that position',obstacle='the shield finished too far to one side',adjust='reset the starting position before another slow repetition'}}},
 DODGING={label='dodging practice',issues={
  {label='leaving room for the next step',check='look at the landing place before trying a slow step',reason='a first step should leave somewhere for the next one',obstacle='the landing place left no room',adjust='choose a clearer direction before another attempt'},
  {label='recovering balance',check='pause after a slow step and check the footing',reason='moving again before settling can carry the same imbalance into the next step',obstacle='the position still felt unsteady',adjust='shorten the step before trying again'}}},
 ARMOR={label='moving in armor',issues={
  {label='finding a restriction',check='try one slow bend and notice where movement is restricted',reason='a restriction is easier to locate in one movement than a whole sequence',obstacle='one joint still felt restricted',adjust='check that part before adding another movement'},
  {label='keeping a steady stance',check='check the stance before linking two movements',reason='a second movement can make an unsettled start harder to correct',obstacle='the first movement upset the stance',adjust='return to the starting stance and separate the two movements'}}},
}
function L.supported(token)return skills[token]~=nil end
function L.catalog()return copy(skills)end
local short_reasons={
 SHIELD={'you still need to see','the next move starts there'},
 DODGING={'leave room for another step','settle your balance first'},
 ARMOR={'one movement is easier to check','start from a steady stance'},
}
for token,list in pairs(short_reasons)do for i,text in ipairs(list)do skills[token].issues[i].short_reason=text end end
local modes={method_first=true,reason_first=true,risk_first=true,question_first=true,brief=true}
local professions={ARMORER='reason_first',WEAPONSMITH='reason_first',BLACKSMITH='reason_first',
 CARPENTER='reason_first',MASON='reason_first',CLOTHIER='reason_first',WEAVER='reason_first',
 DOCTOR='risk_first',SURGEON='risk_first',DIAGNOSER='risk_first'}
local function facet(p,token)
 local x=p.personality
 if plain(x) and x.source=='unit_personality.traits' and plain(x.traits) and int(x.traits[token],0,100)then return x.traits[token]end
end
local function strategy(p,need)
 local tone=D.emotion_tones[p.emotion]
 if tone=='low' or tone=='angry' or tone=='uneasy'then
  return {mode=tone=='low' and 'brief' or tone=='uneasy' and 'risk_first' or 'method_first',basis='emotion',token=p.emotion}
 end
 if need then
  local mode=need.token=='TakeItEasy' and 'brief' or need.token=='LearnSomething' and 'question_first' or 'method_first'
  return {mode=mode,basis='need',token=need.token}
 end
 local best,score
 for _,v in ipairs{{'THOUGHTLESSNESS','risk_first',true},{'CURIOUS','question_first',false},
  {'GREGARIOUSNESS','brief',true},{'ASSERTIVENESS','method_first',false}}do
  local value=facet(p,v[1]);local n=value and (v[3] and 50-value or value-50)
  if n and n>=10 and (not score or n>score)then best={mode=v[2],basis='facet',token=v[1],value=value};score=n end
 end
 if best then return best end
 local o=p.occupation
 if plain(o) and o.source=='unit.profession'then
  for _,v in ipairs{{o.profession,o.profession_id},{o.profession2,o.profession2_id}}do
   if professions[v[1]] and int(v[2],0)then return {mode=professions[v[1]],basis='profession',token=v[1],id=v[2]}end
  end
 end
 return {mode='method_first',basis='default'}
end
local function selected_need(p,now,when)
 local best,rank
 for _,f in ipairs(N.facts(p,now))do
  if (f.token=='TakeItEasy' or f.token=='LearnSomething' or f.token=='PracticeSkill') and
   f.state~='unfocused' and N.valid(f,p,now,when)then
   local n=(f.token=='TakeItEasy' and 100 or 0)+(f.state=='badly_distracted' and 10 or 0)+math.min(f.entry.need_level,9)
   if not rank or n>rank then best=f;rank=n end
  end
 end
 return best
end
local function same_strategy(a,b)
 if not plain(a) or not plain(b)then return false end
 for k,v in pairs(a)do if b[k]~=v then return false end end
 for k,v in pairs(b)do if a[k]~=v then return false end end
 return true
end
local function strategic_text(act,plan,q,token,issue,voice)
 local method=q.check
 if voice and voice.style=='reserved'then method='I would '..method
 elseif voice and voice.style=='considerate'then method='you could '..method end
 if act=='lecture_check'then return sentence('Try it this way: '..q.check)end
 if act=='lecture_adjust'then
  return sentence('If '..q.obstacle..', '..(voice and voice.style=='considerate' and 'you could ' or voice and voice.style=='reserved' and 'I would ' or '')..q.adjust)
 end
 if plan.mode=='risk_first'then return sentence('If '..q.obstacle..', '..q.adjust)..' '..sentence(q.reason)end
 if plan.mode=='question_first'then return sentence('What would you change if '..q.obstacle,true)..' '..sentence(method)..' '..sentence(q.reason)end
 if plan.mode=='reason_first'then return sentence(q.reason)..' '..sentence("That's why I'd "..q.check)end
 if plan.mode=='brief'then return sentence(method..'; '..q.short_reason)end
 return sentence(method)..' '..sentence(q.reason)
end
local function evidence(s)
 if not plain(s) or s.kind~='teaching' or s.verified~=true or not tick(s) or (type(s.key)~='string' and not int(s.key,0)) or not ascii(tostring(s.key),512) or
  not plain(s.participants) or #s.participants~=2 or not plain(s.source) or not int(s.skill_id,0) or not L.supported(s.skill_token)then return end
 local src=s.source
 if src.method~='explicit_instructor_and_single_student' or src.participants_explicit~=true or src.teacher_id~=s.teacher_id or
  src.skill_id~=s.skill_id or src.skill_token~=s.skill_token then return end
 local teacher,student
 for _,p in ipairs(s.participants)do
  if not plain(p) or not int(p.id,0) or not D.emotion_tones[p.emotion]then return end
  if p.id==s.teacher_id and p.role=='teacher'then teacher=p elseif p.role=='student'then student=p else return end
 end
 if not teacher or not student or teacher.id==student.id or src.student_id~=student.id then return end
 for _,p in ipairs{teacher,student}do local e=p.emotion_source
  if not plain(e) or e.thought~=(p==teacher and 'TeachSkill' or 'LearnSkill') or e.emotion~=p.emotion or e.subthought~=s.skill_id or
   e.year~=s.year or e.year_tick~=s.year_tick or e.memory then return end
 end
 return teacher,student
end
local function pair(a,b)return math.min(a,b)..':'..math.max(a,b)end
local function sequence(e)
 local acts={'lesson_focus',e.response=='decline' and 'lesson_decline' or e.response=='challenge' and 'lesson_obstacle' or e.response=='boundary' and 'lesson_limit' or 'lesson_question'}
 if e.response~='decline'then
  acts[3]=e.response=='challenge' and 'lesson_adjust' or e.response=='boundary' and 'lesson_narrow' or 'lesson_reason'
  if e.length==6 then acts[4]='lesson_obstacle';acts[5]='lesson_adjust';acts[6]='lesson_takeaway'else acts[4]='lesson_takeaway'end
 end
 return acts
end
local function render(act,e,style,tone,previous)
 local skill=skills[e.token];local q=skill.issues[e.issue];local quiet=style=='reserved';local caring=style=='considerate'
 if act=='lesson_focus'then
  local lead=previous and sentence('Last time, we considered how to '..skill.issues[previous].check)..' ' or ''
  return lead..sentence(quiet and "I'd "..q.check or q.check)
 elseif act=='lesson_question'then
  return sentence(style=='inquisitive' and 'What makes that check useful before the next movement' or 'Why start with that check',true)
 elseif act=='lesson_reason'then
  return sentence((caring and 'It may help because ' or '')..q.reason)
 elseif act=='lesson_obstacle'then return sentence((tone=='angry' or tone=='guarded') and 'And if '..q.obstacle or 'What if '..q.obstacle,true)
 elseif act=='lesson_adjust'then return sentence((tone=='angry' or tone=='guarded') and 'Then '..q.adjust or 'Then I would '..q.adjust)
 elseif act=='lesson_limit'then return sentence('Could we keep this to one part instead of a whole sequence',true)
 elseif act=='lesson_narrow'then return sentence('Just '..q.check..', then')..(quiet and '' or ' '..sentence('The rest could wait'))
 elseif act=='lesson_decline'then return sentence('Not just now; I would rather leave that question for another time')
 elseif act=='lesson_takeaway'then
  if e.response=='boundary'then return sentence('One part, then; I would leave the rest for later')end
  if tone=='angry' or tone=='guarded'then return sentence('I would check that before trusting the position')end
  return sentence(quiet and 'One check before going further, then' or "Right. Next time, I'll "..q.check)
 end
end
function L.context(history,s,world,now,valid)
 local teacher,student=evidence(s);if not teacher or s.preview or tick(s)>now then return end
 for i=#history,math.max(1,#history-149),-1 do local old=history[i];local meta=old.procedural
  if old.kind=='teaching' and plain(meta) and meta.pair==pair(teacher.id,student.id)then
   if not valid(old,world,now) or old.preview or meta.closed or not int(old.serial,1) or
    old.teacher_id~=teacher.id or old.skill_id~=s.skill_id or old.skill_token~=s.skill_token or
    tick(s)-tick(old)<300 or tick(s)-tick(old)>8400 or old.scene_key==s.key then return end
   return {world=world,pair=meta.pair,stage=2,previous_serial=old.serial,previous_tick=tick(old),previous_scene=old.scene_key,
    lesson=copy(meta.lesson)}
  end
 end
end
function L.generate(s,options)
 options=options or {};local teacher,student=evidence(s);local now=options.now or plain(s) and tick(s)
 if not teacher or s.preview or not world_key(options.world) or not int(now,0,9007199254740991) or tick(s)>now then return nil,'unsupported_teaching_evidence'end
 local hash=0;for i=1,#tostring(s.key)do hash=(hash*31+tostring(s.key):byte(i))%2147483647 end
 local ctx=options.procedural_context;local old=plain(ctx) and ctx.lesson
 if not plain(old) or ctx.world~=options.world or ctx.pair~=pair(teacher.id,student.id) or ctx.stage~=2 or
  old.teacher~=teacher.id or old.student~=student.id or old.token~=s.skill_token or old.skill_id~=s.skill_id or not int(old.issue,1,2) or
  not int(ctx.previous_serial,1) or not int(ctx.previous_tick,0,tick(s)-300) or tick(s)-ctx.previous_tick>8400 or not ascii(ctx.previous_scene,512) or ctx.previous_scene==s.key then ctx=nil;old=nil end
 local stage=ctx and 2 or 1;local tones={D.emotion_tones[teacher.emotion],D.emotion_tones[student.emotion]}
 local voices={D.voice_style(teacher,tones[1]),D.voice_style(student,tones[2])}
 local need
 for _,p in ipairs{student,teacher}do for _,f in ipairs(N.facts(p,now))do
  if f.sampled_tick>=tick(s) and f.sampled_tick-tick(s)<=1200 and
   (f.token=='TakeItEasy' or p==student and (f.token=='LearnSomething' or f.token=='PracticeSkill'))then
   if not need or f.token=='TakeItEasy'then need=f end
  end
 end end
 local style=voices[2] and voices[2].style
 local response=tones[2]=='low' and 'decline' or need and need.token=='TakeItEasy' and 'boundary' or
  (tones[2]=='angry' or tones[2]=='guarded' or style=='assertive') and 'challenge' or 'question'
 local length=response=='decline' and 2 or response=='question' and style~='reserved' and tones[1]~='low' and tones[1]~='angry' and
  tones[2]=='curious' and (style=='inquisitive' or need and need.token=='LearnSomething') and 6 or 4
 local e={schema=1,teacher=teacher.id,student=student.id,token=s.skill_token,skill_id=s.skill_id,issue=old and 3-old.issue or 1+hash%2,
  previous_issue=old and old.issue,response=response,length=length}
 local fs={{kind='instruction',owner=teacher.id,student=student.id,token=s.skill_token,skill_id=s.skill_id,label=skills[s.skill_token].label}}
 if need then fs[2]=copy(need)end
 local m=copy(s);m.authored=true;m.language='en';m.topic='general';m.topic_source='authored';m.turns={};m.scene_key=s.key
 m.template_id='procedural-lesson-'..s.skill_token..'-'..stage
 m.procedural={schema=1,generator='english-rules-2',basis='authored_semantic_plan',world=options.world,pair=pair(teacher.id,student.id),stage=stage,
  closed=stage==2 or response=='decline' or response=='boundary',facts=fs,lesson=e,seed=hash}
 if ctx then for _,k in ipairs{'previous_serial','previous_tick','previous_scene'}do m.procedural[k]=ctx[k]end end
 for _,p in ipairs(m.participants)do p.preferences=nil;p.needs=nil end
 for i,act in ipairs(sequence(e))do local who=i%2==1 and 1 or 2;local p=who==1 and teacher or student;local voice=voices[who]
  local meaning={act=act,fact=1,speaker=p.id,stage=stage,style=voice and voice.style or 'plain',realization_key='lesson.'..act,
   reply_to=i>1 and i-1 or nil,reply_act=i>1 and m.turns[i-1].meaning.act or nil}
  m.turns[i]={speaker_id=p.id,speaker_name=p.name,emotion=p.emotion,emotion_tone=tones[who],emotion_source=copy(p.emotion_source),voice=copy(voice),meaning=meaning,
   text=render(act,e,meaning.style,tones[who],e.previous_issue)}
 end
 return m
end
function L.keys()local out={};for _,act in ipairs{'lesson_focus','lesson_question','lesson_reason','lesson_obstacle','lesson_adjust','lesson_limit','lesson_narrow','lesson_decline','lesson_takeaway'}do out['lesson.'..act]=true end;return out end
function L.valid(m,world,now)
 if not plain(m) or not int(now,0,9007199254740991) or not world_key(world)then return false end
 local teacher,student=evidence(m);local meta=m.procedural;local e=plain(meta) and meta.lesson
 if not teacher or not plain(e) or m.authored~=true or m.language~='en' or not tick(m) or tick(m)>now or meta.schema~=1 or meta.generator~='english-rules-2' or
  meta.world~=world or meta.basis~='authored_semantic_plan' or meta.pair~=pair(teacher.id,student.id) or not int(meta.stage,1,2) or
  not int(meta.seed,0) or type(meta.closed)~='boolean' or e.schema~=1 or e.teacher~=teacher.id or e.student~=student.id or
  e.token~=m.skill_token or e.skill_id~=m.skill_id or not int(e.issue,1,2) or not plain(meta.facts) or #meta.facts<1 or #meta.facts>2 or
  m.branch or m.flow or m.continuity or meta.exchange or not plain(m.turns)then return false end
 local f=meta.facts[1]
 if not plain(f) or f.kind~='instruction' or f.owner~=teacher.id or f.student~=student.id or f.token~=e.token or f.skill_id~=e.skill_id or f.label~=skills[e.token].label then return false end
 if meta.facts[2]then local n=meta.facts[2];local p=n.owner==teacher.id and teacher or n.owner==student.id and student
  if not p or (n.token~='TakeItEasy' and (p~=student or n.token~='LearnSomething' and n.token~='PracticeSkill')) or not N.valid(n,p,now,tick(m))then return false end
 end
 if meta.stage==2 then
  if not int(m.serial,2) or not int(meta.previous_serial,1,m.serial-1) or not int(meta.previous_tick,0,tick(m)-300) or tick(m)-meta.previous_tick>8400 or
   not ascii(meta.previous_scene,512) or meta.previous_scene==m.scene_key or not int(e.previous_issue,1,2) or e.previous_issue==e.issue or not meta.closed then return false end
 elseif meta.previous_serial or meta.previous_tick or meta.previous_scene or e.previous_issue then return false end
 if e.response~='question' and e.response~='challenge' and e.response~='boundary' and e.response~='decline'then return false end
 if e.length~=2 and e.length~=4 and e.length~=6 or e.length==6 and e.response~='question' or e.length==2 and e.response~='decline' or
  e.response=='decline' and (e.length~=2 or not meta.closed) or e.response=='boundary' and not meta.closed then return false end
 local expected=sequence(e);if #expected~=e.length or #m.turns~=#expected then return false end
 for i,t in ipairs(m.turns)do local p=i%2==1 and teacher or student;local s=plain(t) and t.meaning
  if not plain(s) or t.speaker_id~=p.id or t.emotion~=p.emotion or not ascii(t.text) or s.act~=expected[i] or s.fact~=1 or s.speaker~=p.id or
   s.stage~=meta.stage or s.realization_key~='lesson.'..s.act or s.reply_to~=(i>1 and i-1 or nil) or s.reply_act~=(i>1 and expected[i-1] or nil)then return false end
 end
 return true
end
-- Group demonstrations have one identified speaker. The audience is evidence,
-- never a set of inferred replies. Bound the complete roster for journal IO.
L.MAX_AUDIENCE=64
function L.audience(ids,teacher)
 if not plain(ids) or not int(teacher,0)then return end
 local count=0;for k in pairs(ids)do if not int(k,1,#ids)then return end;count=count+1 end
 if count~=#ids or count>L.MAX_AUDIENCE+1 then return end
 local seen,out={},{}
 for _,id in ipairs(ids)do
  if not int(id,0) or seen[id]then return end;seen[id]=true
  if id~=teacher then out[#out+1]=id;if #out>L.MAX_AUDIENCE then return end end
 end
 if #out<2 or #out>L.MAX_AUDIENCE then return end
 table.sort(out);return out
end
local function classroom(s)
 if not plain(s) or s.kind~='lecture' or s.verified~=true or not tick(s) or not ascii(s.key,512) or not ascii(s.class_key,512) or
  not plain(s.participants) or #s.participants~=1 or not plain(s.source) or not L.supported(s.skill_token) or not int(s.skill_id,0)then return end
 local p=s.participants[1];local src=s.source
 if not plain(p) or p.id~=s.teacher_id or p.role~='teacher' or not int(p.id,0) or (not D.emotion_tones[p.emotion] and p.emotion~='UNOBSERVED') or
  src.method~='explicit_group_instructor' or src.pool_complete~=true or src.teacher_id~=p.id or src.skill_id~=s.skill_id or
  src.skill_token~=s.skill_token or not int(src.activity_id,0) or not int(src.event_id,0) or
  s.class_key~=table.concat({'lecture',src.activity_id,src.event_id,p.id,s.skill_id},':') or not plain(src.audience_ids) or
  src.audience_count~=#src.audience_ids then return end
 local roster=L.audience(src.audience_ids,p.id)
 if not roster or #roster~=#src.audience_ids then return end
 for i,id in ipairs(roster)do if id~=src.audience_ids[i]then return end end
 local e=p.emotion_source
 if p.emotion=='UNOBSERVED'then if e~=nil then return end;return p end
 local when=plain(e) and tick(e)
 if not when or when>tick(s) or tick(s)-when>1200 or e.memory or e.thought~='TeachSkill' or e.subthought~=s.skill_id or e.emotion~=p.emotion then return end
 return p
end
local function same_roster(a,b)
 if not plain(a) or not plain(b) or #a~=#b then return false end
 local count=0;for k in pairs(a)do if not int(k,1,#a)then return false end;count=count+1 end
 if count~=#b then return false end
 for i,id in ipairs(b)do if a[i]~=id then return false end end
 return true
end
local function same_skill(a,b)return a.teacher_id==b.teacher_id and a.skill_id==b.skill_id and a.skill_token==b.skill_token end
local function prior_class(key,s)
 if not ascii(key,512)then return false end
 local activity,event,teacher,skill=key:match('^lecture:(%d+):(%d+):(%d+):(%d+)$')
 return activity and tonumber(activity)==s.source.activity_id and int(tonumber(event),0) and
  tonumber(teacher)==s.teacher_id and tonumber(skill)==s.skill_id
end
local function phase_plan(form,phase,first)
 local compact=form=='compact-4' or form=='session-4' or form=='strategy-4'
 if form~=nil and not compact then return end
 if (form=='session-4' or form=='strategy-4') and not int(first,1,2)then return end
 local limit=compact and 4 or 6
 if not int(phase,1,limit)then return end
 local issue=phase<=(compact and 2 or 3) and (first or 1) or 3-(first or 1)
 local act=compact and (phase%2==1 and 'lecture_focus' or 'lecture_adjust') or ({'lecture_focus','lecture_reason','lecture_adjust'})[1+(phase-1)%3]
 return limit,issue,act
end
function L.lecture_context(history,s,world,now)
 if not classroom(s) or s.preview or tick(s)>now then return end
 local latest,last_issue,completed
 for i=#history,math.max(1,#history-149),-1 do local m=history[i]
  if plain(m) and m.kind=='lecture' and m.teacher_id==s.teacher_id and not m.preview and
   int(m.serial,1) and tick(m) and tick(m)<=tick(s) and L.lecture_valid(m,world,now)then
   latest=latest or m
   if same_skill(m,s)then
    if not last_issue and tick(s)-tick(m)<=8400 then last_issue=m.procedural.lecture.issue end
    if m.class_key==s.class_key and same_roster(m.source.audience_ids,s.source.audience_ids) and m.procedural.closed then completed=completed or m end
   end
  end
 end
 if completed then
  local e=completed.procedural.lecture
  return {world=world,class_key=s.class_key,phase=e.phase+1,form=e.form or 'legacy-6',first_issue=e.first_issue,previous_serial=completed.serial}
 end
 if latest and same_skill(latest,s) and latest.source.activity_id==s.source.activity_id and
  same_roster(latest.source.audience_ids,s.source.audience_ids) and tick(s)-tick(latest)<=8400 and not latest.procedural.closed then
  local e=latest.procedural.lecture;local same=latest.class_key==s.class_key
  if same or e.form=='session-4' or e.form=='strategy-4' or e.form=='compact-4' then
   local result={world=world,class_key=s.class_key,phase=e.phase+1,form=same and (e.form or 'legacy-6') or 'strategy-4',
    first_issue=e.first_issue or 1,previous_serial=latest.serial,previous_tick=tick(latest),previous_scene=latest.scene_key}
   if result.form=='strategy-4' and result.phase%2==0 then result.prior_mode=e.strategy and e.strategy.mode or 'method_first'end
   if not same then result.previous_class_key=latest.class_key;result.previous_audience_ids=copy(latest.source.audience_ids)end
   return result
  end
 end
 -- A new audience can hear a different point without claiming shared history.
 return {world=world,class_key=s.class_key,phase=1,form='strategy-4',first_issue=last_issue==1 and 2 or 1}
end
function L.lecture_generate(s,options)
 options=options or {};local p=classroom(s);local now=options.now or plain(s) and tick(s)
 if not p or s.preview or not int(now,0,9007199254740991) or tick(s)>now or not world_key(options.world)then return nil,'unsupported_classroom_evidence'end
 local ctx=options.procedural_context;local phase=1
 local matched=plain(ctx) and ctx.world==options.world and ctx.class_key==s.class_key
 local form=matched and ctx.form or 'strategy-4'
 if form=='legacy-6' then form=nil end
 local first=(form=='session-4' or form=='strategy-4') and (matched and ctx.first_issue or 1) or nil
 local compact=form~=nil;local limit=compact and 4 or 6
 if form~=nil and form~='compact-4' and form~='session-4' and form~='strategy-4' or
  (form=='session-4' or form=='strategy-4') and not int(first,1,2)then return nil,'unsupported_classroom_context'end
 if matched and ctx.phase==limit+1 and int(ctx.previous_serial,1)then return nil,'lecture_complete'end
 if matched and int(ctx.phase,2,limit) and int(ctx.previous_tick,0) and
  tick(s)-ctx.previous_tick<60 then return nil,'lecture_waiting'end
 if matched and int(ctx.phase,2,limit+1) and int(ctx.previous_serial,1) and
  int(ctx.previous_tick,0,tick(s)-60) and tick(s)-ctx.previous_tick<=8400 and ascii(ctx.previous_scene,512) and ctx.previous_scene~=s.key then
  if ctx.phase==limit+1 then return nil,'lecture_complete'end;phase=ctx.phase
 else ctx=nil end
 local _,issue,act=phase_plan(form,phase,first)
 local need,plan,prior
 if form=='strategy-4' then
  need=selected_need(p,now,tick(s));plan=strategy(p,need)
  if plan.basis~='need'then need=nil end
  prior=phase%2==0 and ctx and ctx.prior_mode or nil
  if phase%2==0 and not modes[prior]then return nil,'unsupported_classroom_context'end
  if prior=='risk_first'then act='lecture_check'end
 end
 local q=skills[s.skill_token].issues[issue];local tone=D.emotion_tones[p.emotion] or 'neutral';local voice=D.voice_style(p,tone)
 local text
 if act=='lecture_focus'then text=sentence((phase==(compact and 3 or 4) and 'Another point is ' or 'For '..skills[s.skill_token].label..', consider ')..q.label)..' '..sentence('I would '..q.check)
 elseif act=='lecture_reason'then text=sentence('For '..q.label..', '..q.reason)
 else text=sentence('If '..q.obstacle..', I would '..q.adjust)end
 if voice and voice.style=='reserved' and act=='lecture_focus'then text=sentence('For '..q.label..', I would '..q.check)end
 if voice and voice.style=='considerate' and act=='lecture_adjust'then text=sentence('If '..q.obstacle..', you could '..q.adjust)end
 if compact and act=='lecture_focus'then text=text..' '..sentence(q.reason)end
 if form=='session-4' then
  if act=='lecture_focus'then
   local opening=q.check
   if voice and voice.style=='reserved'then opening='I would '..opening
   elseif voice and voice.style=='considerate'then opening='you could '..opening end
   if phase==3 then opening='Next, '..opening end
   text=sentence(opening)..' '..sentence(q.reason)
   if voice and voice.style=='inquisitive'then text=sentence('Suppose '..q.obstacle)..' '..text end
  elseif not voice or voice.style~='reserved' and voice.style~='considerate' then
   text=sentence('If '..q.obstacle..', '..q.adjust)
  end
 end
 if plan then text=strategic_text(act,plan,q,s.skill_token,issue,voice)end
 local m=copy(s);m.authored=true;m.language='en';m.topic='general';m.topic_source='authored';m.scene_key=s.key
 m.template_id='procedural-lecture-'..s.skill_token..'-'..phase
 local meaning={act=act,fact=1,speaker=p.id,stage=phase,style=voice and voice.style or 'plain',realization_key='lecture.'..act}
 m.turns={{speaker_id=p.id,speaker_name=p.name,emotion=p.emotion,emotion_tone=tone,emotion_source=copy(p.emotion_source),voice=copy(voice),meaning=meaning,text=text}}
 for _,person in ipairs(m.participants)do person.needs=nil;person.preferences=nil end
 m.procedural={schema=1,generator='english-rules-2',basis='authored_semantic_plan',world=options.world,stage=phase,closed=phase==limit,
  lecture={phase=phase,issue=issue,class_key=s.class_key,form=form,first_issue=first,strategy=plan,prior_mode=prior},facts={{kind='instruction',owner=p.id,token=s.skill_token,skill_id=s.skill_id,label=skills[s.skill_token].label}}}
 if need then m.procedural.facts[2]=copy(need)end
 if ctx then for _,k in ipairs{'previous_serial','previous_tick','previous_scene'}do m.procedural[k]=ctx[k]end end
 if ctx and ctx.previous_class_key~=nil then
  m.procedural.lecture.previous_class_key=ctx.previous_class_key;m.procedural.lecture.previous_audience_ids=copy(ctx.previous_audience_ids)
 end
 -- Fail closed for malformed caller-supplied continuation evidence.
 local probe=copy(m);probe.serial=ctx and int(ctx.previous_serial,1) and ctx.previous_serial+1 or 1
 if not L.lecture_valid(probe,options.world,now)then return nil,'unsupported_classroom_context'end
 return m
end
function L.lecture_valid(m,world,now)
 if not plain(m) or not int(now,0,9007199254740991) or not world_key(world)then return false end
 local p=classroom(m);local meta=m.procedural;local e=plain(meta) and meta.lecture
 if not plain(e)then return false end
 local limit,issue,act=phase_plan(e.form,e.phase,e.first_issue)
 local current=e.form=='strategy-4'
 if not limit or e.form~='session-4' and not current and (e.first_issue~=nil or e.previous_class_key~=nil or e.previous_audience_ids~=nil)then return false end
 if not current and (e.strategy~=nil or e.prior_mode~=nil)then return false end
 if not p or tick(m)>now or not int(e.phase,1,limit) or meta.schema~=1 or meta.generator~='english-rules-2' or
  meta.world~=world or meta.basis~='authored_semantic_plan' or meta.stage~=e.phase or meta.closed~=(e.phase==limit) or e.class_key~=m.class_key or
  e.issue~=issue or m.authored~=true or m.language~='en' or not plain(meta.facts) or #meta.facts<1 or #meta.facts>(current and 2 or 1) or
  meta.lesson or meta.exchange or m.flow or m.branch or m.continuity or not plain(m.turns) or #m.turns~=1 then return false end
 local f=meta.facts[1];local t=m.turns[1];local s=plain(t) and t.meaning
 if current then
  local need=meta.facts[2]
  if need and (not p or not N.valid(need,p,now,tick(m)) or need.state=='unfocused' or
   need.token~='TakeItEasy' and need.token~='LearnSomething' and need.token~='PracticeSkill')then return false end
  if not p or not same_strategy(e.strategy,strategy(p,need)) or need and e.strategy.basis~='need'then return false end
  if e.phase%2==0 then if not modes[e.prior_mode]then return false end
  elseif e.prior_mode~=nil then return false end
  if e.prior_mode=='risk_first'then act='lecture_check'end
 end
 if not plain(f) or f.kind~='instruction' or f.owner~=p.id or f.student~=nil or f.token~=m.skill_token or f.skill_id~=m.skill_id or
  f.label~=skills[m.skill_token].label or not plain(s) or not ascii(t.text) or t.speaker_id~=p.id or t.emotion~=p.emotion or
  s.act~=act or s.fact~=1 or s.speaker~=p.id or s.stage~=e.phase or s.realization_key~='lecture.'..act then return false end
 if e.phase==1 then return meta.previous_serial==nil and meta.previous_tick==nil and meta.previous_scene==nil and e.previous_class_key==nil and e.previous_audience_ids==nil end
 if e.form=='session-4' or current then
  local origin=e.previous_class_key or m.class_key
  if e.previous_class_key~=nil then
   if origin==m.class_key or not prior_class(origin,m) or not same_roster(e.previous_audience_ids,m.source.audience_ids)then return false end
  elseif e.previous_audience_ids~=nil then return false end
  if type(meta.previous_scene)~='string' or (meta.previous_scene~=origin and
   not(meta.previous_scene:sub(1,#origin+1)==origin..'@' and meta.previous_scene:sub(#origin+2):match('^%d+$')))then return false end
 end
 return int(m.serial,2) and int(meta.previous_serial,1,m.serial-1) and int(meta.previous_tick,0,tick(m)-60) and
  tick(m)-meta.previous_tick<=8400 and ascii(meta.previous_scene,512) and meta.previous_scene~=m.scene_key
end
return L
