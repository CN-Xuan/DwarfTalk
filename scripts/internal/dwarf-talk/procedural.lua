--@ module = true
-- Bounded semantic planning and English realization. No native objects, IO,
-- model service, invented inventory or private per-resident memory database.
local G={SCHEMA=1,VERSION='english-rules-2',MAX_FACTS=3}
procedural=G
local L=instruction
if not L and type(reqscript)=='function'then local ok,m=pcall(reqscript,'internal/dwarf-talk/instruction');if ok then L=m.instruction end end
local N=needs
if not N and type(reqscript)=='function'then
 local ok,m=pcall(reqscript,'internal/dwarf-talk/needs');if ok then N=m.needs end
end
local X=projects
if not X and type(reqscript)=='function'then
 local ok,m=pcall(reqscript,'internal/dwarf-talk/projects');if ok then X=m.projects end
end
local W=news
if not W and type(reqscript)=='function'then local ok,m=pcall(reqscript,'internal/dwarf-talk/news');if ok then W=m.news end end
local function plain(t)return type(t)=='table' and getmetatable(t)==nil end
local function integer(n,lo,hi)return type(n)=='number' and n==n and n%1==0 and n>=lo and n<=(hi or 2147483647)end
local function copy(v)if type(v)~='table'then return v end;local r={};for k,x in pairs(v)do r[k]=copy(x)end;return r end
local function ascii(s,n)return type(s)=='string' and #s>0 and #s<=(n or 512) and not s:find('[^ -~]')end
-- World identifiers are opaque native bytes, not English prose.
local function world_key(v)return type(v)=='string' and #v>0 and #v<=4096 and not v:find('[%z\1-\31\127]')end
local function hash(s)local h=0;for i=1,#s do h=(h*31+s:byte(i))%2147483647 end;return h end
local function dialogue_seed(scene,options)
 local attempt=options.variation_attempt
 local seed=hash(tostring(scene.key))
 if attempt==1 or attempt==2 then seed=(seed+attempt*104729)%2147483647 end
 return seed
end
local resolved_dependencies={}
local function dependency(name,export)
 local value=export=='preferences' and preferences or semantics
 if type(value)=='table'then return value end
 if resolved_dependencies[export]then return resolved_dependencies[export]end
 if type(reqscript)=='function'then local ok,m=pcall(reqscript,'internal/dwarf-talk/'..name);if ok and type(m)=='table' and type(m[export])=='table'then resolved_dependencies[export]=m[export];return m[export]end end
end
local function deps()return dependency('preferences','preferences'),dependency('semantics','semantics')end
local function pair(ps)
 if not plain(ps) or #ps~=2 or not plain(ps[1]) or not plain(ps[2]) or not integer(ps[1].id,0) or not integer(ps[2].id,0) or ps[1].id==ps[2].id then return nil end
 return math.min(ps[1].id,ps[2].id)..':'..math.max(ps[1].id,ps[2].id)
end
local function stamp(s)if integer(s.year,0) and integer(s.year_tick,0,403199)then return s.year*403200+s.year_tick end end
local trades={
 MINER={name='mining',focus='the digging order',effect='which passage opens first',other='access',other_effect='how easily someone can reach the work'},
 CARPENTER={name='woodworking',focus='the grain',effect='how wood splits',other='the order of cuts',other_effect='which surfaces remain easy to reach'},
 MASON={name='stonework',focus='the shape',effect='how the pieces fit',other='the finish',other_effect='how clearly a surface can be judged'},
 BLACKSMITH={name='metalwork',focus='the fit',effect='how the parts meet',other='the order of finishing',other_effect='which surfaces remain accessible'},
 PLANTER={name='growing crops',focus='the planting season',effect='which crops have time to mature',other='keeping seed types apart',other_effect='how quickly the next planting can be prepared'},
 BREWER={name='brewing',focus='access to the vessels',effect='how easily the work can be reached',other='the order of preparation',other_effect='what must be ready before the next step'},
 COOK={name='cooking',focus='the timing',effect='which preparation must come first',other='the arrangement of ingredients',other_effect='how much searching interrupts the work'},
 WEAVER={name='weaving',focus='the tension',effect='how evenly the threads lie',other='a steady rhythm',other_effect='how easily an uneven row can be noticed'},
 ANIMAL_TRAINER={name='animal handling',focus='a slow approach',effect='how much time an animal has to settle',other='a consistent routine',other_effect='how easily an animal can learn what comes next'},
 DOCTOR={name='medical care',focus='access to supplies',effect='how much searching interrupts care',other='quiet',other_effect='how easily someone can rest'},
 AXEMAN={name='military practice',focus='repetition',effect='how readily a movement comes back under pressure',other='clear instruction',other_effect='how easily a correction can be understood'},
 WOODCRAFTER={name='craftwork',focus='the intended use',effect='which details deserve attention',other='the order of finishing',other_effect='which details remain easy to reach'},
 MECHANIC={name='mechanisms',focus='clearance',effect='whether moving parts can pass without catching on each other',other='access',other_effect='how easily a part can be inspected'},
 FISHERMAN={name='fishing',focus='keeping still',effect='how much disturbance reaches the water',other='a safe place to stand',other_effect='whether a long wait is bearable'},
}
G.trades=function()return copy(trades)end
local causes={
 DrinkVomit={noun='drinking vomit',guarded='revolting',angry='intolerable'},
 DrinkWaterWithoutWell={noun='drinking water without a well',guarded='irritating',angry='infuriating',uneasy='unsettling'},
 GoodDrink={noun='a good drink',bright='welcome',warm='comforting',confident='worth appreciating'},
 SatisfiedAtWork={noun='that work',bright='satisfying',confident='worth taking pride in',warm='rewarding'},
 AdmireBuilding={noun='that building',curious='worth a closer look',bright='pleasing'},
 AdmireArrangedBuilding={noun='that arrangement',bright='pleasing',curious='worth a closer look'},
 WatchPerform={noun='that performance',curious='worth thinking about',bright='enjoyable',warm='comforting'},
}
-- Shared language rules: subjects, verbs, objects, auxiliaries and adjuncts.
-- Domain records above are vocabulary/relations, not four/six-turn scripts.
local verbs={like={'like','likes'},appeal={'appeal','appeals'},choose={'choose','chooses'},
 change={'change','changes'},notice={'notice','notices'},leave={'leave','leaves'},
 allow={'allow','allows'},decide={'decide','decides'},consider={'consider','considers'}}
local function clause(s,v,o,features)
 features=features or {};local third=s~='I' and s~='you' and s~='we' and s~='they'
 local word=assert(verbs[v]);local verb=word[third and 2 or 1]
 if features.modal then verb=features.modal..' '..word[1]end
 if features.negative then verb=features.modal and features.modal..' not '..word[1] or (third and 'does not ' or 'do not ')..word[1]end
 if features.adverb then verb=features.adverb..' '..verb end
 return s..' '..verb..(o and ' '..o or '')
end
local function sentence(s,question)
 s=s:gsub('%s+',' '):gsub('^%s+',''):gsub('%s+$','')
 return s:sub(1,1):upper()..s:sub(2)..(question and '?' or '.')
end
local function style(p,tone,D)
 return D and D.voice_style and D.voice_style(p,tone) or nil
end
local function facts(scene,P,now)
 local out={}
 for _,p in ipairs(scene.participants)do
  local pref=p.preferences
  if plain(pref) and pref.source==P.SOURCE and pref.unit_id==p.id and integer(p.histfig_id,0) and pref.histfig_id==p.histfig_id and plain(pref.entries) and #pref.entries<=128 then
   local seen={}
   for _,e in ipairs(pref.entries)do local t=P.supported(e)
    if t and not seen[t.target]then
     out[#out+1]={kind='liking',owner=p.id,histfig=p.histfig_id,target=t.target,category=t.category,label=t.label,entry=copy(e)}
     seen[t.target]=true
    end
   end
  end
 end
 if #out==0 then for _,p in ipairs(scene.participants)do
  local o=p.occupation
  if plain(o) and o.source=='unit.profession'then for _,field in ipairs{'profession','profession2'}do
   local token=o[field];local id=o[field..'_id']
   if trades[token] and integer(id,0)then
    out[#out+1]={kind='trade',owner=p.id,token=token,profession_id=id,label=trades[token].name,category='trade'};break
   end
  end end
 end end
 if N then for _,p in ipairs(scene.participants)do for _,f in ipairs(N.facts(p,now or stamp(scene)))do
  if f.sampled_tick>=stamp(scene) and f.sampled_tick-stamp(scene)<=1200 then
   local o=p.occupation
   if N.vocabulary(f.token).group=='making' and plain(o) and o.source=='unit.profession'then
    for _,field in ipairs{'profession','profession2'}do if trades[o[field]] and integer(o[field..'_id'],0)then
     f.occupation_context={source=o.source,token=o[field],profession_id=o[field..'_id']};break
    end end
   end
   out[#out+1]=f
  end
 end end end
 if W then for _,p in ipairs(scene.participants)do for _,f in ipairs(W.experience_facts(p,now or stamp(scene)))do
  if f.sampled_tick>=stamp(scene) and f.sampled_tick-stamp(scene)<=1200 and f.entry.year*403200+f.entry.year_tick<=stamp(scene) then out[#out+1]=f end
 end end end
 if W then for _,p in ipairs(scene.participants)do for _,f in ipairs(W.facts(p,now or stamp(scene)))do
  if f.sampled_tick>=stamp(scene) and f.sampled_tick-stamp(scene)<=1200 then out[#out+1]=f end
 end end end
 table.sort(out,function(a,b)return a.owner==b.owner and (a.target or a.token)<(b.target or b.token) or a.owner<b.owner end)
 return out
end
local function samefact(a,b)return a.kind==b.kind and a.owner==b.owner and a.target==b.target and a.token==b.token end
local function fact_valid(f,people,P,now,when)
 if not plain(f) or not people[f.owner]then return false end
 if f.kind=='liking'then local t=P.supported(f.entry)
  return t and f.histfig==people[f.owner].histfig_id and f.target==t.target and f.category==t.category and f.label==t.label
 elseif f.kind=='trade'then local o=people[f.owner].occupation
  return trades[f.token] and f.category=='trade' and f.label==trades[f.token].name and integer(f.profession_id,0) and plain(o) and o.source=='unit.profession' and
   ((o.profession==f.token and o.profession_id==f.profession_id) or (o.profession2==f.token and o.profession2_id==f.profession_id))
 elseif f.kind=='need'then return N and N.valid(f,people[f.owner],now,when)
 elseif f.kind=='need_resolution'then return N and N.resolution_valid(f,people[f.owner],now,when)
 elseif f.kind=='news'then return W and W.valid(f,people[f.owner],now,when)
 elseif f.kind=='experience'then return W and W.experience_valid(f,people[f.owner],now,when)
 elseif f.kind=='utterance'then
  local c=causes[f.thought];local _,D=deps()
  return c and f.label==c.noun and D and c[D.emotion_tones[f.emotion]]~=nil
 end
 return false
end
local acts={state_liking=true,ask_choice=true,share_liking=true,compare_liking=true,ask_scope=true,challenge_scope=true,challenge_focus=true,
 clarify_scope=true,acknowledge_tastes=true,offer_space=true,decline=true,ask_trade=true,state_focus=true,ask_reason=true,explain_effect=true,
 acknowledge_focus=true,propose_autonomy=true,accept_autonomy=true,propose_turns=true,consider_constraint=true,accept_constraint=true,
 evaluate_utterance=true,reflect_utterance=true,express_need=true,invite_need=true,ask_need_step=true,
 connect_need=true,propose_need_step=true,acknowledge_need=true,revisit_need=true,revise_need=true,need_boundary=true,defer_need=true,
 balance_focus=true,ask_need_tradeoff=true}
local casual_acts={casual_open=true,casual_state=true,casual_share=true,casual_question=true,casual_reflect=true,casual_close=true}
for act in pairs(casual_acts)do acts[act]=true end
local _,smalltalk_semantics=deps()
if smalltalk_semantics then for act in pairs(smalltalk_semantics.smalltalk_acts or {})do casual_acts[act]=true;acts[act]=true end end
if smalltalk_semantics then for act in pairs(smalltalk_semantics.conversation_acts or {})do casual_acts[act]=true;acts[act]=true end end
if smalltalk_semantics then for act in pairs(smalltalk_semantics.lived_acts or {})do acts[act]=true end end
if X then for act in pairs(X.acts)do acts[act]=true end end
if N then for act in pairs(N.desire_acts or {})do acts[act]=true end end
-- A casual exchange shares owned facts without converting them into a task.
local function casual_steps(owner,second,c)
 if c and c.revision==6 then
  return {{owner,'casual_state',1},{3-owner,second and 'casual_share' or 'casual_question',second and 2 or 1},
   {owner,'casual_reflect',1},{3-owner,'casual_close',1}}
 end
 if c and c.revision==5 then local _,D=deps();return D.situated_steps(owner,c)end
 if c and c.revision==4 then local _,D=deps();return D.conversation_steps(owner,c)end
 if c and c.revision==3 then local _,D=deps();return D.smalltalk_steps(owner,c)end
 if owner==2 and c and c.revision==2 and c.purpose=='share_wish'then
  return {{1,'casual_open',1},{2,'casual_reflect',1},{1,second and 'casual_share' or 'casual_question',second and 2 or 1},{2,'casual_close',1}}
 end
 if owner==1 then return {{1,'casual_state',1},{2,second and 'casual_share' or 'casual_question',second and 2 or 1},
  {1,'casual_reflect',1},{2,'casual_close',1}}end
 return {{1,'casual_open',1},{2,'casual_state',1},{1,second and 'casual_share' or 'casual_question',second and 2 or 1},{2,'casual_reflect',1}}
end
local function casual_valid(m)
 local meta=m.procedural;local c=meta.casual;local fs=meta.facts
 if plain(c) and c.revision==5 then local _,D=deps()
  return meta.exchange==nil and meta.learning==nil and meta.attempt==nil and meta.desire==nil and meta.lived==nil and meta.generator==G.VERSION and m.kind=='chat' and D and D.situated_valid(m,N)
 end
 if plain(c) and c.revision==4 then local _,D=deps()
  return meta.exchange==nil and meta.learning==nil and meta.attempt==nil and meta.generator==G.VERSION and m.kind=='chat' and D and D.conversation_valid(m)
 end
 if plain(c) and c.revision==3 then local _,D=deps()
  return meta.exchange==nil and meta.learning==nil and meta.attempt==nil and meta.generator==G.VERSION and m.kind=='chat' and D and D.smalltalk_valid(m)
 end
 if not plain(c) or c.schema~=1 or
  (c.revision~=nil and c.revision~=2 and (c.revision~=6 or c.purpose~='share_report')) or
  meta.exchange~=nil or meta.generator~=G.VERSION or m.kind~='chat' or
  meta.stage~=1 or not meta.closed or meta.previous_serial~=nil or #m.turns~=4 then return false end
 local f,other=fs[1],fs[2]
 local kind=({share_liking='liking',share_wish='need',share_report='news'})[c.purpose]
 if c.owner~=f.owner or not kind or f.kind~=kind then return false end
 if other and (other.owner==f.owner or other.kind~=f.kind or other.category~=f.category)then return false end
 if kind=='news' and other and other.target~=f.target then return false end
 local response=not other and 'listen' or (f.kind=='liking' and other.target==f.target or f.kind=='need' and other.token==f.token or kind=='news') and 'shared' or 'parallel'
 if c.response~=response then return false end
 local owner=f.owner==m.participants[1].id and 1 or 2
 for i,s in ipairs(casual_steps(owner,other~=nil,c))do
  local t=m.turns[i];local a=t.meaning
  if not plain(a) or t.speaker_id~=m.participants[s[1]].id or a.act~=s[2] or a.fact~=s[3]then return false end
  if (type(a.realization_key)=='string' and a.realization_key:sub(-7)=='.detail')~=(c.revision==2 or c.revision==6)then return false end
 end
 return true
end
-- A bounded choice and consequence, rather than another confirmation of the
-- same feeling. These are hypothetical uses, not native material properties.
local liking_choices={
 drink={question='If we were choosing for a whole table, would everyone have to drink the same thing',
  answer='I could choose %s for my own cup and ask what the others wanted',
  consequence='Then one order would not have to settle everyone\'s choice'},
 metal={question='For a part that had to fit another piece, would the fit or the finish come first',
  answer='I would check the fit before judging the finish; liking %s would not settle whether the part worked',
  consequence='Then the fitting surfaces would need attention before the decorative ones'},
 stone={question='For a carved piece, would you settle its shape before the finer details',
  answer='I would work out the shape first; my liking for %s would not tell me which details belonged on it',
  consequence='Then a fine detail could wait until there was room for it in the shape'},
}
local function casual_detail(step,fs,c,tone)
 local f=fs[step.fact];local first=fs[1];local act=step.act
 local wish=c.purpose=='share_wish';local report=c.purpose=='share_report'
 local key='casual.'..act:sub(8)..(report and '.report' or wish and '.wish' or '.liking')..'.detail'
 if report then
  if act=='casual_open'then return sentence('Have you heard anything of '..first.entry.subject_name,true),key
  elseif act=='casual_state'then return W.summary(f),key
  elseif act=='casual_question'then return W.follow_question(first),key
  elseif act=='casual_share'then return 'The account I know is from '..W.date(f)..' too. '..W.follow_question(first),key
  elseif act=='casual_reflect'then return W.caution(f),key
  elseif act=='casual_close'then return W.consequence(first),key end
 end
 local function question()
  if wish and step.reply_act=='casual_reflect'then return 'What would you leave for later?'end
  return sentence(wish and 'What would make '..N.vocabulary(first.token).label..' worthwhile to you' or liking_choices[first.category].question,true)
 end
 if act=='casual_open'then
  return sentence(wish and 'What would make '..N.vocabulary(first.token).label..' worthwhile to you' or
   'If you were choosing a '..(first.category=='drink' and 'drink' or 'material')..', what would appeal to you',true),key
 elseif act=='casual_state'then
  if wish then return sentence((tone=='uneasy' and 'If I get a moment, I would like to ' or 'I would like to ')..N.vocabulary(f.token).goal),key end
  return sentence(clause('I','like',f.label)),key
 elseif act=='casual_question'then return question(),key
 elseif act=='casual_share'then
  local own=c.response=='shared' and (wish and 'I would like that too' or 'I like '..f.label..' too') or
   wish and 'For myself, I would like to '..N.vocabulary(f.token).goal or 'For my part, '..clause('I','like',f.label)
  return sentence(own)..' '..question(),key
 elseif act=='casual_reflect'then
  if wish then
   local v=N.vocabulary(f.token)
   local urgency=(f.state=='distracted' or f.state=='badly_distracted') and 'It keeps pulling at my attention. ' or ''
   return urgency..sentence('I would want '..v.aim..', without '..v.pitfall),key
  end
  return sentence(liking_choices[f.category].answer:format(f.label)),key
 elseif act=='casual_close'then
  if wish then return sentence((step.speaker==first.owner and 'I could leave ' or 'Then you could leave ')..N.vocabulary(first.token).limit),key end
  return sentence(liking_choices[first.category].consequence),key
 end
end
local function casual_render(step,fs,c,tone,seed)
 if c.revision==5 then local _,D=deps();return D.situated_render(step,fs,c,trades,N,seed)end
 if c.revision==4 then local _,D=deps();return D.conversation_render(step,fs,c,trades)end
 if c.revision==3 then local _,D=deps();return D.smalltalk_render(step,fs,c,trades,W)end
 if c.revision==2 or c.revision==6 then return casual_detail(step,fs,c,tone)end
 local f=fs[step.fact];local act=step.act;local wish=c.purpose=='share_wish';local short=step.style=='reserved'
 if c.purpose=='share_report'then
  local key='casual.'..act:sub(8)..'.report'
  if act=='casual_open'then return 'Have you heard any news?',key
  elseif act=='casual_state'then return sentence('I have heard a report about '..f.entry.subject_name),key
  elseif act=='casual_share'then return 'I have heard that report too.',key
  elseif act=='casual_question'then return W.question(f),key
  elseif act=='casual_reflect'then return (c.response=='shared' and 'We may have heard the same report. ' or '')..W.statement(f),key
  elseif act=='casual_close'then return W.response(f),key end
 end
 local key='casual.'..act:sub(8)..(wish and '.wish' or '.liking')
 if act=='casual_open'then return sentence(wish and 'Would you like to '..N.vocabulary(f.token).goal:gsub('%f[%a]my%f[%A]','your') or 'What catches your fancy',true),key
 elseif act=='casual_state'then
  if wish then return sentence((short and 'I want to ' or tone=='uneasy' and 'If I get a moment, I would like to ' or 'I would like to ')..N.vocabulary(f.token).goal),key end
  return sentence(clause('I','like',f.label)),key
 elseif act=='casual_share'then
  if c.response=='shared'then return sentence(wish and 'I would like that too' or 'I like it too'),key end
  return sentence('For my part, '..(wish and 'I would like to '..N.vocabulary(f.token).goal or clause('I','like',f.label))),key
 elseif act=='casual_question'then
  return sentence(wish and 'Is it taking up your attention' or 'Would you choose '..f.label..' if you had the chance',true),key
 elseif act=='casual_reflect'then
  if not wish then return sentence(c.response=='shared' and 'Then that is one taste we share' or
   c.response=='parallel' and 'There is room for both tastes' or 'Given the choice, I would'),key end
  local strong=f.state=='distracted' or f.state=='badly_distracted'
  local small_wish='even time for '..N.vocabulary(f.token).step..' would be welcome'
  if c.response=='parallel'then
   return 'I hear you. '..sentence('As for '..f.label..', '..(strong and 'I find it hard to put the thought aside' or small_wish)),key
  end
  local lead=c.response=='shared' and 'Then I am not the only one. ' or strong and 'Yes. ' or 'A little. '
  return lead..sentence(strong and 'It is hard to put the thought aside' or small_wish),key
 elseif act=='casual_close'then
  return sentence(wish and 'We can just talk about it for now' or short and 'Good to know' or 'That tells me a little about your taste'),key
 end
end
local craft_goals={MASON='shape a small piece of stonework',CARPENTER='make a small wooden object',
 BLACKSMITH='work a small piece of metal',WEAVER='weave a small piece of cloth',WOODCRAFTER='carve a small wooden object'}
local function need_goal(f,fs)
 local v=N.vocabulary(f.token);local goal=v.goal
 local context=f.occupation_context
 if context and trades[context.token]then
  if f.token=='PracticeSkill'then return 'practise '..trades[context.token].name end
  if craft_goals[context.token]then return craft_goals[context.token]end
 end
 if v.group=='making'then for _,other in ipairs(fs)do if other.kind=='trade' and other.owner==f.owner then
  if f.token=='PracticeSkill'then goal='practise '..other.label
  elseif craft_goals[other.token]then goal=craft_goals[other.token]end
 end end end
 return goal
end
-- Learning has a small set of reasoning methods, not a list of conversations.
-- Each method carries a question, a check and a possible failure. None is a
-- native subject, acquired skill or completed attempt. Recent traffic only
-- helps choose a method; a callback requires an actually displayed plan.
local study_order={'example','compare','explain'}
local studies={
 example={activity='following a worked example',
  opening="Getting the answer's one thing. I'd like to watch how someone gets there.",
  question='would you follow the steps before looking at the answer',
  action='follow each step and note where it stopped making sense',reason='an answer alone would not show me how to reach it',
  effect='the unclear step would give you a question to ask',
  check='try the steps without looking at the answer',obstacle='one step did not seem to follow from the last',
  adjustment='find which assumption that step depended on',
  next_obstacle='you found a step you could copy but could not justify',
  next_adjustment='work back to the given information and check what that step used'},
 compare={activity='comparing two ways of answering the same question',
  opening="I'd like to put two answers to the same question side by side and see where they part company.",
  question='would you keep the question the same while changing the approach',
  action='keep the question the same and change one part of the approach',reason='otherwise I could not tell what made the difference',
  effect='a difference would be something to investigate, rather than just another answer',
  check='see whether the difference remained with the same starting point',obstacle='the two approaches seemed to give different answers',
  adjustment='check whether they started from the same assumptions',
  next_obstacle='the approaches still disagreed after you matched the starting assumptions',
  next_adjustment='find the first step where the approaches made different choices'},
 explain={activity='explaining an answer without repeating its wording',
  opening="I'd like to say why an answer works in my own words. That's the bit I want to get right.",
  question='would you check the reason for each step rather than repeat the answer',
  action='try explaining why each step was needed',reason='repeating an answer would not tell me whether I understood it',
  effect='a gap in the explanation would show you where to ask another question',
  check='explain the steps without borrowing the wording',obstacle='you could repeat the answer but not explain a step',
  adjustment='go back to that step instead of collecting another answer',
  next_obstacle='your explanation sounded clear but did not cover an exception',
  next_adjustment='test it against that exception before moving on'},
}
local study_acts={study_open=true,study_state=true,study_question=true,study_answer=true,study_close=true,
 study_revisit=true,study_refine=true,study_obstacle=true,study_adjust=true}
for act in pairs(study_acts)do acts[act]=true end
local function study_steps(owner,stage,shared)
 local peer=3-owner;local f=shared and 2 or 1
 if stage==1 then
  if owner==1 then return {{owner,'study_state',1},{peer,'study_question',f},{owner,'study_answer',1},{peer,'study_close',1}}end
  return {{peer,'study_open',1},{owner,'study_answer',1},{peer,'study_obstacle',1},{owner,'study_adjust',1}}
 end
 if owner==1 then return {{owner,'study_revisit',1},{peer,'study_obstacle',1},{owner,'study_adjust',1},{peer,'study_close',1}}end
 return {{peer,'study_revisit',1},{owner,'study_refine',1},{peer,'study_obstacle',1},{owner,'study_adjust',1}}
end
local function study_choose(people,owner,recent,seed)
 local counts={example=0,compare=0,explain=0};local last
 for i=1,math.min(#(recent or {}),32)do local e=recent[i].procedural_learning or recent[i]
  if plain(e) and counts[e.method]then counts[e.method]=counts[e.method]+1;last=last or e.method end
 end
 local traits=people[owner].personality;traits=plain(traits) and traits.source=='unit_personality.traits' and traits.traits
 local preferred=plain(traits) and integer(traits.CURIOUS,60,100) and 'compare' or
  plain(traits) and integer(traits.THOUGHTLESSNESS,0,40) and 'explain' or nil
 local best,score
 for offset=0,2 do local method=study_order[1+(seed+offset)%3];local rank=counts[method]*4+(method==last and 2 or 0)+(method==preferred and 0 or 1)
  if not score or rank<score then best=method;score=rank end
 end
 return best
end
local function study_valid(m)
 local meta=m.procedural;local e=meta.learning;local fs=meta.facts;local f=fs[1]
 if not plain(e) or e.schema~=1 or not studies[e.method] or meta.generator~=G.VERSION or m.kind~='chat' or
  meta.exchange~=nil or meta.casual~=nil or f.kind~='need' or f.token~='LearnSomething' or #m.turns~=4 or
  meta.closed~=(meta.stage==2) then return false end
 local other=fs[2];if other and (other.kind~='need' or other.owner==f.owner or
  other.token~='LearnSomething' and N.vocabulary(other.token).group~='making')then return false end
 local owner=f.owner==m.participants[1].id and 1 or 2
 for i,s in ipairs(study_steps(owner,meta.stage,other~=nil))do local t=m.turns[i];local a=t.meaning
  if not plain(a) or t.speaker_id~=m.participants[s[1]].id or a.act~=s[2] or a.fact~=s[3]then return false end
 end
 return true
end
local function study_render(step,fs,e)
 local v=studies[e.method];local act=step.act;local key='study.'..act:sub(7)
 if act=='study_open'then return sentence('If you were '..v.activity..', '..v.question,true),key
 elseif act=='study_state'then return v.opening,key
 elseif act=='study_question'then
  local other=step.fact==2 and fs[2]
  local prefix=other and (other.token=='LearnSomething' and 'I would like to learn something new too. ' or sentence('For my part, I would like to '..need_goal(other,fs))..' ') or ''
  return prefix..sentence(v.question,true),key
 elseif act=='study_answer'then return sentence('I would '..v.action)..' '..sentence(v.reason),key
 elseif act=='study_close'then return sentence(step.stage==2 and 'Then the next question could wait until that was clearer' or 'Then '..v.effect),key
 elseif act=='study_revisit'then
  local own=step.speaker==fs[1].owner
  return sentence('We talked about '..v.activity)..' '..sentence(own and 'I would try to '..v.check or 'What would you check next',not own),key
 elseif act=='study_refine'then return sentence('I would '..v.check),key
 elseif act=='study_obstacle'then return sentence('What if '..(step.stage==2 and v.next_obstacle or v.obstacle),true),key
 elseif act=='study_adjust'then return sentence('I would '..(step.stage==2 and v.next_adjustment or v.adjustment)),key end
end
-- Generic making/practice plans are used only when no supported occupational
-- project or real rest boundary takes priority. These checks are hypothetical;
-- no piece, supplies, skill level or successful practice is inferred.
local attempt_order={CraftObject={'purpose','sequence'},PracticeSkill={'repeatable','diagnose'},BeCreative={'variation','contrast'}}
local attempts={
 purpose={action='decide what the piece should do before adding decoration',
  question='how would you tell whether the basic shape suited its intended use',
  answer='check the plain shape against that use before spending time on the surface',reason='a polished surface would not make up for the wrong shape',
  effect='the intended use would decide which details earned their place',
  obstacle='the shape suited one use but got in the way of another',adjustment='choose which use mattered most and change the shape around that',
  check='test the plain version against its intended use before adding anything',
  next_obstacle='a change improved one part but made another part less useful',next_adjustment='check what the intended use required from both parts before changing either again',
  next_effect='each change would have to preserve what the piece was meant to do'},
 sequence={action='work out which surfaces would become hard to reach',
  question='would you leave the awkward surfaces until after putting the parts together',
  answer='finish those surfaces before closing off access',reason='putting it together could hide the very surface that still needed work',
  effect='you could judge the finish without losing sight of the fit',
  obstacle='finishing an inside surface changed how the parts met',adjustment='check the fit again before joining anything',
  check='test how the finished parts would go into place',
  next_obstacle='the parts fitted separately but caught when brought together',next_adjustment='test their full path into place rather than just the final position',
  next_effect='the route into place would matter as much as the final fit'},
 repeatable={action='try the same part twice without changing the starting conditions',
  question='what would you keep the same so the attempts were worth comparing',
  answer='use the same order of steps and watch where the results began to differ',reason='changing everything at once would hide which part needed practice',
  effect='a difference would point to a particular step to practise',
  obstacle='the second attempt looked better only because you took much longer',adjustment='keep the pace the same before deciding whether it was more consistent',
  check='compare the first troublesome step at a fixed pace',
  next_obstacle='keeping the pace made the same error return',next_adjustment='slow just that step down and check what changed',
  next_effect='you could work on that step without treating the whole attempt as a failure'},
 diagnose={action='stop at the first step that went wrong and work back from there',
  question='would you repeat the whole thing or isolate that step',
  answer='try that step on its own before folding it back into the full sequence',reason='another full attempt could hide the same mistake in a different place',
  effect='you could distinguish trouble in a step from trouble getting into it',
  obstacle='that step worked alone but failed in the full sequence',adjustment='check the transition into it instead of repeating it in isolation',
  check='try that step with the step immediately before it',
  next_obstacle='changing the transition shifted the error to the next step',next_adjustment='check those two steps together before speeding up',
  next_effect='the join between the steps would become part of the practice'},
 variation={action='keep the basic idea and change one feature',
  question='what would you keep so it still felt like the same idea',
  answer='keep the central part and change the shape around it',reason='replacing every part would make the comparison harder',
  effect='you could tell whether the change strengthened the idea or distracted from it',
  obstacle='the change drew attention away from that central part',adjustment='bring that part forward again before changing anything else',
  check='judge the changed part together with the parts beside it',
  next_obstacle='the changed part made the rest of the design feel disconnected',next_adjustment='adjust how it met its neighbours rather than adding another feature',
  next_effect='the relationship between the parts would be the next thing to judge'},
 contrast={action='sketch two versions around the same central idea',
  question='would you compare the versions side by side before choosing',
  answer='look at what each version made clearer and what it lost',reason='a new detail would not help if it hid the point of the idea',
  effect='you would be choosing between effects rather than just adding details',
  obstacle='one version was clearer but lost a detail you wanted to keep',adjustment='try that detail in the clearer version without changing its central part',
  check='try one extra detail in the clearer version',
  next_obstacle='the extra detail made that version harder to read',next_adjustment='simplify the detail rather than rebuilding the whole design',
  next_effect='the simpler detail could be judged against the same central idea'},
}
local attempt_acts={attempt_offer=true,attempt_open=true,attempt_question=true,attempt_answer=true,attempt_obstacle=true,
 attempt_adjust=true,attempt_close=true,attempt_revisit=true,attempt_check=true}
for act in pairs(attempt_acts)do acts[act]=true end
local function attempt_method(token,method)
 for _,m in ipairs(attempt_order[token] or {})do if m==method then return attempts[m]end end
end
local function attempt_steps(owner,stage,other)
 local peer=3-owner
 if stage==1 then
  if owner==1 then return {{owner,'attempt_offer',1},{peer,'attempt_question',other and 2 or 1},{owner,'attempt_answer',1},{peer,'attempt_close',1}}end
  return {{peer,'attempt_open',1},{owner,'attempt_answer',1},{peer,'attempt_obstacle',other and 2 or 1},{owner,'attempt_adjust',1}}
 end
 if owner==1 then return {{owner,'attempt_revisit',1},{peer,'attempt_obstacle',1},{owner,'attempt_adjust',1},{peer,'attempt_close',1}}end
 return {{peer,'attempt_revisit',1},{owner,'attempt_check',1},{peer,'attempt_obstacle',1},{owner,'attempt_adjust',1}}
end
local function attempt_choose(token,p,recent,seed)
 local order=attempt_order[token];local counts={[order[1]]=0,[order[2]]=0};local last
 for i=1,math.min(#(recent or {}),8)do local e=recent[i]
  if plain(e) and e.token==token and counts[e.method]then counts[e.method]=counts[e.method]+1;last=last or e.method end
 end
 local traits=p.personality;traits=plain(traits) and traits.source=='unit_personality.traits' and traits.traits
 local preferred=plain(traits) and integer(traits.THOUGHTLESSNESS,0,40) and order[1] or
  plain(traits) and integer(traits.CURIOUS,60,100) and order[2] or nil
 local best,score
 for offset=0,1 do local method=order[1+(seed+offset)%2]
  local rank=counts[method]*4+(method==last and 2 or 0)+(method==preferred and 0 or 1)
  if not score or rank<score then best=method;score=rank end
 end
 return best
end
local function attempt_valid(m)
 local meta=m.procedural;local e=meta.attempt;local f=meta.facts[1]
 if not plain(e) or e.schema~=1 or not attempt_method(e.token,e.method) or f.kind~='need' or f.token~=e.token or
  meta.generator~=G.VERSION or m.kind~='chat' or meta.learning~=nil or meta.exchange~=nil or meta.casual~=nil or
  #m.turns~=4 or meta.closed~=(meta.stage==2) or (e.proposal~='offer' and e.proposal~='answer')then return false end
 local other=meta.facts[2]
 if other and (other.kind~='need' or other.owner==f.owner or other.token~='LearnSomething' and N.vocabulary(other.token).group~='making')then return false end
 local owner=f.owner==m.participants[1].id and 1 or 2
 if meta.stage==1 and e.proposal~=(owner==1 and 'offer' or 'answer')then return false end
 for i,s in ipairs(attempt_steps(owner,meta.stage,other~=nil))do local t=m.turns[i];local a=t.meaning
  if not plain(a) or t.speaker_id~=m.participants[s[1]].id or a.act~=s[2] or a.fact~=s[3]then return false end
 end
 return true
end
local function attempt_render(step,fs,e)
 local v=attempts[e.method];local act=step.act;local key='attempt.'..act:sub(9)
 local prefix=''
 if step.fact==2 and (act=='attempt_question' or act=='attempt_obstacle') then
  local other_goal=need_goal(fs[2],fs)
  prefix=other_goal==need_goal(fs[1],fs) and 'Me too. ' or sentence('I would like to '..other_goal)..' '
 end
 if act=='attempt_offer'then return sentence('I want to '..need_goal(fs[1],fs))..' '..sentence("First, I'd "..v.action),key
 elseif act=='attempt_open'then return sentence('If you got the chance to '..need_goal(fs[1],fs):gsub('%f[%a]my%f[%A]','your')..', you could '..v.action)..' '..sentence(v.question,true),key
 elseif act=='attempt_question'then
  return prefix..sentence(v.question,true),key
 elseif act=='attempt_answer'then return sentence('I would '..v.answer)..' '..sentence(v.reason),key
 elseif act=='attempt_obstacle'then
  return prefix..sentence('What if '..(step.stage==2 and v.next_obstacle or v.obstacle),true),key
 elseif act=='attempt_adjust'then return sentence('I would '..(step.stage==2 and v.next_adjustment or v.adjustment)),key
 elseif act=='attempt_close'then return sentence('Then '..(step.stage==2 and v.next_effect or v.effect)),key
 elseif act=='attempt_check'then return sentence('I would '..v.check),key
 elseif act=='attempt_revisit'then
  local prior=e.proposal=='offer' and v.action or v.answer;local own=step.speaker==fs[1].owner
  return sentence('We talked about whether to '..prior)..' '..sentence(own and 'I would now '..v.check or 'What would you check next',not own),key
 end
end
local function realize(step,fs,tone,seed,exchange,casual,learning,attempt,discourse,desire,lived)
 if lived then local _,D=deps();return D.lived_render(step,fs,lived,W,N)end
 if desire and N.desire_acts[step.act]then
  local _,D=deps()
  local text=D.need_render(step,fs,desire)
  if text then return text,'desire.'..step.act:sub(8) end
  return N.desire_render(step,fs,desire,step.stage)
 end
 if attempt_acts[step.act]then return attempt_render(step,fs,attempt)end
 if study_acts[step.act]then return study_render(step,fs,learning)end
 if casual_acts[step.act]then return casual_render(step,fs,casual,tone,seed)end
 if X and X.acts[step.act]then return X.render(step,exchange,tone,fs)end
 local f=fs[step.fact];local act=step.act;local short=step.style=='reserved';local n=f.label
 local variant=(seed+step.speaker)%3
 if act=='express_need'then
  local goal=need_goal(f,fs);local lead=short and 'I want to ' or variant==0 and 'I would like to ' or variant==1 and 'I could use a chance to ' or 'Perhaps I could '
  if tone=='low'then lead='Even now, I would like to '
  elseif tone=='uneasy'then lead='If I can find the right moment, I would like to '
  elseif tone=='angry' or tone=='guarded'then lead='I want to 'end
  return sentence(lead..goal),'need.express'
 elseif act=='invite_need'then return sentence('Would you like to '..need_goal(f,fs):gsub('%f[%a]my%f[%A]','your'),true),'need.invite'
 elseif act=='ask_need_step'then
  if step.style=='assertive'then return sentence('If you tried that, how small would you keep it',true),'need.constraint'end
  return sentence('For '..n..', what would be a small enough beginning',true),'need.question'
 elseif act=='defer_need'then return sentence('We can leave that open for now; it does not have to become another task'),'need.defer'
 elseif act=='connect_need'then
  local other=fs[step.fact==1 and 2 or 1];local relation=N.relation(f,other);local v=N.vocabulary(f.token)
  local body='I would like to '..need_goal(f,fs)
  if relation=='shared_rest'then
   return sentence(body..' too')..' '..sentence('Could we keep this brief and leave time for a break',true),'need.rest'
  elseif relation=='shared_learning'then
   return sentence(body..' too')..' '..sentence('Could we choose one question to think through',true),'need.learn_shared'
  elseif relation=='different_pace'then
   return sentence(body)..' '..sentence(v.group=='rest' and 'Could we leave room for a break' or 'Would a very small attempt leave you room to rest',true),'need.pace'
  elseif relation=='learn_together'then
   return sentence(v.group=='learning' and 'Could you talk me through how you would begin' or 'Would you want to think through a first attempt with me',true),'need.learn'
  elseif relation=='shared_goal' or relation=='try_small'then
   local question=sentence(relation=='shared_goal' and 'Could we compare two first attempts, rather than plan a whole project' or 'Would you try the idea once before deciding how far to take it',true)
   return (need_goal(f,fs)~=v.goal and sentence(body)..' ' or '')..question,'need.shared'
  end
  return sentence(body..(need_goal(f,fs)==need_goal(other,fs) and ' too' or ''))..' '..sentence('Could we each leave some time for that',true),'need.company'
 elseif act=='propose_need_step' or act=='revise_need'then
  local v=N.vocabulary(f.token)
  if act=='revise_need'then
   local bridge=step.reply_act~='revisit_need' and sentence('We talked about starting with '..v.step)..' ' or ''
   return bridge..sentence('I would want '..v.aim..', without '..v.pitfall),'need.revise'
  end
  return sentence((act=='revise_need' and 'For '..n..', ' or '')..'I would start with '..v.step..', if I get the chance'),act=='revise_need' and 'need.revise' or 'need.propose'
 elseif act=='ask_need_tradeoff'then
  return sentence(step.style=='assertive' and 'What would you leave for later to keep it that way' or
   step.style=='considerate' and 'What could wait, so that it would not become too much' or 'What would you leave out to keep it that way',true),'need.tradeoff'
 elseif act=='need_boundary'then
  if step.stage==2 then return sentence('I would leave '..N.vocabulary(f.token).limit),'need.boundary'end
  return sentence((tone=='angry' or tone=='guarded') and 'I would decide how far to take it myself' or variant==0 and 'I would stop after '..N.vocabulary(f.token).step or 'Just '..N.vocabulary(f.token).step..' to begin with'),'need.boundary'
 elseif act=='revisit_need'then
  local prior=N.vocabulary(f.token).step:gsub('%f[%a]I%f[%A]','you'):gsub('%f[%a]my%f[%A]','your')
  return sentence('We talked about starting with '..prior)..' '..sentence('What would you want to get out of that',true),'need.revisit'
 elseif act=='acknowledge_need'then
  local group=N.vocabulary(f.token).group
  local close=group=='making' and 'That would keep the first attempt focused on one part' or group=='learning' and
   'Then we could work through one question at a time' or group=='rest' and 'Then the next task could wait until after the break' or 'That would leave room for a short visit'
  if step.stage==2 then close='Then you could '..need_goal(f,fs):gsub('%f[%a]my%f[%A]','your')..' without taking on more at once'end
  return sentence((tone=='angry' or tone=='guarded') and 'You can decide whether to try it' or close),'need.acknowledge'
 elseif act=='state_liking' or act=='share_liking' or act=='compare_liking'then
  local prefix=act=='compare_liking' and 'For my own taste, ' or ''
  local body=variant==0 and clause('I','like',n,{adverb=act=='share_liking' and 'also' or nil}) or
   variant==1 and clause(n,'appeal','to me') or 'I have a liking for '..n
  local key=variant==0 and (act=='share_liking' and 'liking.also' or 'liking.basic') or variant==1 and 'liking.appeal' or 'liking.nominal'
  if tone=='low' or tone=='uneasy'then body=clause('I','like',n,{adverb='still'});key='liking.still'end
  if tone=='guarded' or tone=='angry'then body=clause('I','like',n)..', whatever else I have to put up with';key='liking.resolute'end
  return sentence(prefix..body),key
 elseif act=='ask_choice'then
  return sentence('If you had the choice, which '..(f.category=='drink' and 'drink' or 'material')..' would appeal to you',true),'choice.open'
 elseif act=='ask_scope'then
  return sentence(f.category=='drink' and 'Would you choose '..n..' for yourself, or for the whole table' or
   'Would '..n..' be your first choice, or would the job decide',true),'choice.scope'
 elseif act=='challenge_scope'then
  return sentence('A liking for '..n..' cannot '..(f.category=='drink' and 'choose a drink for everyone' or 'decide what every job needs')),'choice.challenge'
 elseif act=='clarify_scope'then
  return sentence(clause('I','like',n)..(short and ', for myself' or f.category=='drink' and ', but your taste can stay yours' or ', but the work would still have to suit it')),'choice.personal'
 elseif act=='acknowledge_tastes'then
  return sentence(clause('We','allow','different tastes',{modal='can'})),'choice.acknowledge'
 elseif act=='offer_space'then
  return sentence('There is no need to settle a choice about '..n..' just now'),'choice.space'
 elseif act=='decline'then
  return sentence((tone=='angry' and 'I would rather drop ' or 'I have little to add about ')..(f.kind=='trade' and f.label or n)..' just now'),'exchange.decline'
 elseif act=='ask_trade'then
  return sentence('What would you pay attention to in '..n,true),'trade.open'
 elseif act=='state_focus'then
  local t=trades[f.token];local focus=step.stage==2 and t.other or t.focus
  local bridge=step.stage==2 and sentence('We had '..t.focus..' in mind last time')..' ' or ''
  if tone=='angry' or tone=='guarded'then return bridge..sentence('I would not ignore '..focus..' in '..n),'trade.focus.negative'end
  return bridge..sentence((short and 'For ' or 'When I think about ')..n..', '..(tone=='uneasy' and 'I keep wondering about ' or 'I would pay attention to ')..focus),
   tone=='uneasy' and 'trade.focus.uneasy' or short and 'trade.focus.short' or 'trade.focus.reflect'
 elseif act=='challenge_focus'then
  local t=trades[f.token];local other=step.stage==2 and t.focus or t.other
  return sentence((tone=='angry' or tone=='guarded') and 'And what about '..other or
   'Wouldn\'t '..other..' need attention as well',true),'trade.challenge'
 elseif act=='ask_reason'then
  if discourse==2 and step.stage==2 then local t=trades[f.token]
   return sentence('Could checking '..t.focus..' alone tell you '..t.other_effect,true),'trade.reason'
  end
  local t=trades[f.token];return sentence('What makes '..(step.stage==2 and t.other or t.focus)..' worth that attention',true),'trade.reason'
 elseif act=='explain_effect'then
  if discourse==2 and step.stage==2 then local t=trades[f.token]
   return sentence('No; I would need to check '..t.other..' for that')..' '..sentence('It can change '..t.other_effect),'trade.effect'
  end
  local t=trades[f.token];return sentence((step.stage==2 and t.other or t.focus)..' can change '..(step.stage==2 and t.other_effect or t.effect)),'trade.effect'
 elseif act=='balance_focus'then
  local t=trades[f.token];local first=step.stage==2 and t.other or t.focus;local next=step.stage==2 and t.focus or t.other
  return sentence('True; I would check '..first..', then '..next)..(short and '' or ' '..sentence('Neither check would replace the other')),'trade.balance'
 elseif act=='acknowledge_focus'then
  if step.reply_act=='balance_focus'then
   local t=trades[f.token];return sentence('I would check '..(step.stage==2 and t.focus or t.other)..' as well'),'trade.acknowledge.balance'
  end
  local t=trades[f.token]
  if discourse==2 then return sentence('Then I would check '..(step.stage==2 and t.other or t.focus)..' before deciding about '..(step.stage==2 and t.focus or t.other)),'trade.acknowledge'end
  return sentence(clause('I','consider',step.stage==2 and t.other or t.focus,{modal='would'})),'trade.acknowledge'
 elseif act=='propose_autonomy'then
  return sentence('About '..n..': '..clause('we','leave','each person room to choose',{modal='could'})),'choice.autonomy'
 elseif act=='accept_autonomy'then
  return sentence(clause('I','choose','for myself',{modal='can'})..', without making a rule for you'),'choice.accept'
 elseif act=='propose_turns'then
  return sentence('If one choice had to serve both of us, we could take turns choosing'),'choice.turns'
 elseif act=='consider_constraint'then
  return sentence('Even with '..n..' in mind, '..clause('I','consider','what the work needs',{modal='would'})),'choice.constraint'
 elseif act=='accept_constraint'then
  return sentence('Then '..clause('a liking','decide','everything',{negative=true})),'choice.balance'
 elseif act=='evaluate_utterance' or act=='reflect_utterance'then
  local c=causes[f.thought];local adj=assert(c[tone]);local subject=c.noun
  return sentence((act=='reflect_utterance' and 'I find '..subject or subject..' is')..' '..adj),act=='reflect_utterance' and 'utterance.reflect' or 'utterance.evaluate'
 end
end
local realization_keys={}
for _,key in ipairs{'liking.basic','liking.also','liking.appeal','liking.nominal','liking.still','liking.resolute',
 'choice.open','choice.scope','choice.challenge','choice.personal','choice.acknowledge','choice.space','exchange.decline',
 'trade.open','trade.focus.negative','trade.focus.uneasy','trade.focus.short','trade.focus.reflect','trade.challenge',
 'trade.reason','trade.effect','trade.acknowledge','choice.autonomy','choice.accept','choice.turns','choice.constraint','choice.balance',
 'utterance.evaluate','utterance.reflect','need.express','need.invite','need.question','need.pace','need.learn','need.shared','need.company',
 'need.propose','need.revise','need.boundary','need.revisit','need.acknowledge','need.constraint','need.defer','need.rest','need.learn_shared','trade.balance','trade.acknowledge.balance','need.tradeoff'}do realization_keys[key]=true end
if X then for key in pairs(X.realization_catalog())do realization_keys[key]=true end end
if L then for key in pairs(L.keys())do realization_keys[key]=true end end
for _,act in ipairs{'lecture_focus','lecture_reason','lecture_adjust','lecture_check'}do realization_keys['lecture.'..act]=true end
for act in pairs(casual_acts)do for _,purpose in ipairs{'wish','liking','report'}do realization_keys['casual.'..act:sub(8)..'.'..purpose]=true end end
for act in pairs(casual_acts)do for _,purpose in ipairs{'wish','liking','report'}do realization_keys['casual.'..act:sub(8)..'.'..purpose..'.detail']=true end end
for act in pairs(study_acts)do realization_keys['study.'..act:sub(7)]=true end
for act in pairs(attempt_acts)do realization_keys['attempt.'..act:sub(9)]=true end
if smalltalk_semantics then for key in pairs(smalltalk_semantics.smalltalk_keys())do realization_keys[key]=true end end
if smalltalk_semantics then for key in pairs(smalltalk_semantics.conversation_keys())do realization_keys[key]=true end end
if smalltalk_semantics then for key in pairs(smalltalk_semantics.situated_keys())do realization_keys[key]=true end end
if smalltalk_semantics then for key in pairs(smalltalk_semantics.lived_keys())do realization_keys[key]=true end end
if N then for key in pairs(N.desire_keys())do realization_keys[key]=true end end
for _,act in ipairs{'greet','return_greeting','check_in','answer_check_in','return_check_in',
 'ask_activity','name_activity','make_room','offer_help','decline_help','ask_time','defer_chat','give_space',
 'activity_reply','activity_decision','bond_open','bond_reply','bond_close'}do
 realization_keys['everyday.'..act]=true
end
for _,act in ipairs{'confide','listen','thank','answer','leave_open','vent','acknowledge'}do realization_keys['support.'..act]=true end
if smalltalk_semantics then
 for _,act in ipairs(smalltalk_semantics.support_design_acts)do realization_keys['support.'..act]=true end
end
function G.realization_catalog()return copy(realization_keys)end

-- Keep a small, detached witness. Never persist callbacks, names from another
-- mod or the full relationship graph. Recheck it on replay without a live API.
local bond_flags={'mother','father','child','sibling','family','spouse','lover','partner',
 'friend','enemy','grudge','reverse_grudge'}
local function bond_pair(scene,when,tick,sampled)
 local a,b=scene.participants[1],scene.participants[2]
 return scene.verified==true and integer(a.histfig_id,0) and integer(b.histfig_id,0) and
  a.histfig_id~=b.histfig_id and integer(tick,when,when+1200) and sampled<=tick and tick-sampled<=1200
end
local function bond_evidence(people,row,tick)
 local a,b=people[1],people[2]
 if not plain(row) or row.source_id~=a.id or row.unit_id~=b.id or
  row.score~=nil and not integer(row.score,-100,100) or
  row.reverse_score~=nil and not integer(row.reverse_score,-100,100) then return end
 local e={source_id=a.id,unit_id=b.id,source_hf=a.histfig_id,target_hf=b.histfig_id,
  sampled_tick=tick,score=row.score,reverse_score=row.reverse_score}
 for _,key in ipairs(bond_flags) do
  if type(row[key])~='boolean' then return end
  e[key]=row[key]
 end
 return e
end

-- Use the previous event time, never the time it reached the delivery queue.
-- The recipient can thank the listener even if participant order reversed.
local function reunion(people,r,when)
 if not plain(r) or r.source~='dwarf_talk' or not integer(r.tick,when-8400,when-1200) or r.tick<0 or
    not ((r.kind=='chat' and r.tag=='conversation') or (r.kind=='support' and r.tag=='listener')) then return end
 local actor=r.actor_id==people[1].id and 1 or 2
 local a,b=people[actor],people[3-actor]
 if a.id~=r.actor_id or a.histfig_id~=r.actor_hf or b.id~=r.target_id or b.histfig_id~=r.target_hf then return end
 return {kind=r.kind,tag=r.tag,source=r.source,tick=r.tick,actor_id=a.id,actor_hf=a.histfig_id,
  target_id=b.id,target_hf=b.histfig_id},3-actor
end

-- A location is only a prompt for an already verified encounter. Do not
-- retrofit a room observed later onto an old contact or a queued exchange.
local place_routes={INN_TAVERN='tavern',TEMPLE='temple',GUILDHALL='guildhall'}
local function place_evidence(people,r,when,sampled,observed)
 local a,b=people[1],people[2]
 if sampled~=observed or observed-when>30 or not plain(r) or r.active~=true or r.room~=true or
    not integer(r.id,0) or not integer(r.distance,0,5) or not integer(r.z,0,32767) or
    r.first_id~=a.id or r.second_id~=b.id or r.first_hf~=a.histfig_id or r.second_hf~=b.histfig_id then return end
 local route
 if r.type=='MeetingHall' and integer(r.location_id,0) then route=place_routes[r.location]
 elseif r.type=='DiningHall' and r.location_id==nil and r.location==nil then route='dining' end
 if not route then return end
 return {id=r.id,active=true,room=true,type=r.type,location=r.location,location_id=r.location_id,
  distance=r.distance,z=r.z,first_id=a.id,first_hf=a.histfig_id,second_id=b.id,second_hf=b.histfig_id},route
end

-- Dialogue cutoffs are local writing choices. Preserve revision 7 cutoffs
-- for replays, and only keep the one value used by the actual speaker.
local cutoffs={fatigue=50000,thirst=20000,hunger=40000,entertainment=1000}
local function condition_evidence(people,r,when,sampled,observed)
 if sampled~=observed or observed-when>30 or not plain(r) or not cutoffs[r.kind]
    or not integer(r.value,cutoffs[r.kind]) then return end
 for i,p in ipairs(people) do
  if r.unit_id==p.id and r.histfig_id==p.histfig_id then
   return {kind=r.kind,unit_id=p.id,histfig_id=p.histfig_id,value=r.value},r.kind,i
  end
 end
end
local function choose_condition(people,rows,when,sampled,now)
 if not plain(rows) then return end
 for _,key in ipairs{'fatigue','thirst','hunger','entertainment'} do
  for i,p in ipairs(people) do
   local r=rows[i]
   if plain(r) and p.id==r.unit_id and p.histfig_id==r.histfig_id and integer(r[key],cutoffs[key]) then
    return condition_evidence(people,{kind=key,unit_id=p.id,histfig_id=p.histfig_id,value=r[key]},when,sampled,now)
   end
  end
 end
end
local art_types={poetry='LikePoeticForm',music='LikeMusicalForm',dance='LikeDanceForm'}
local function interest_evidence(people,r,when,sampled,observed)
 if sampled~=observed or observed-when>30 or not plain(r) or not art_types[r.kind]
    or r.type~=art_types[r.kind] or r.visible~=true or r.opinion~='like'
    or not integer(r.form_id,0) or not integer(r.index,0,127) then return end
 for i,p in ipairs(people) do
  if r.unit_id==p.id and r.histfig_id==p.histfig_id then
   return {unit_id=p.id,histfig_id=p.histfig_id,index=r.index,type=r.type,kind=r.kind,
     form_id=r.form_id,visible=true,opinion='like'},r.kind,i
  end
 end
end
local function choose_interest(people,rows,when,sampled,now,seed)
 if not plain(rows) then return end
 local choices={}
 for i,p in ipairs(people) do
  local list=rows[i]
  if plain(list) and #list<=128 then
   for _,r in ipairs(list) do
    local proof,_,owner=interest_evidence(people,r,when,sampled,now)
    if proof and owner==i then choices[#choices+1]={proof=proof,owner=i} end
   end
  end
 end
 if #choices==0 then return end
 local c=choices[1+seed%#choices]
 return c.proof,c.proof.kind,c.owner
end
-- Rank comparisons can support a question, but never prove a past lesson.
local trades={POETRY='verse',DANCE='dance',COOK='cook'}
local function practice_evidence(people,r,when,sampled,observed)
 if sampled~=observed or observed-when>30 or not plain(r) or not trades[r.skill] then return end
 local proof={skill=r.skill}
 for i,side in ipairs{'first_','second_'} do
  local id,hf,level,effective=r[side..'id'],r[side..'hf'],r[side..'level'],r[side..'effective']
  if id~=people[i].id or hf~=people[i].histfig_id or not integer(level,0) or not integer(effective,0) then return end
  local xp=r[side..'xp']
  if not integer(xp,0) or (level==0 and xp==0) then return end
  proof[side..'xp']=xp
  proof[side..'id'],proof[side..'hf']=id,hf
  proof[side..'level'],proof[side..'effective']=level,effective
 end
 local a,b=r.first_level,r.second_level
 if r.gain~=nil then
  if not integer(r.gain,1,2) or not integer(r.before,0,(r.gain==1 and a or b)-1)
      or not integer(r.age,observed-when,1200) then return end
  proof.gain,proof.before,proof.age=r.gain,r.before,r.age
  return proof,trades[r.skill]..'_gain',r.gain,3
 end
 if r.age~=nil or r.before~=nil then return end
 if math.min(a,b)<=2 and math.max(a,b)>=12 and
    (a>b and r.first_effective or r.second_effective)>=8 then
  return proof,trades[r.skill]..'_tip',a>b and 2 or 1,2
 end
 if math.min(a,b)>=2 and math.abs(a-b)<=2 then
  return proof,trades[r.skill]..'_pair',a>=b and 1 or 2,1
 end
end
local function choose_practice(people,rows,when,sampled,now,seed)
 if not plain(rows) or #rows==0 or #rows>3 then return end
 local best,route,owner,priority=nil,nil,nil,0
 for i=1,#rows do
  local proof,topic,who,score=practice_evidence(people,rows[1+(seed+i-1)%#rows],when,sampled,now)
  if proof and score>priority then best,route,owner,priority=proof,topic,who,score end
 end
 return best,route,owner
end
local shared_modes={[4]='bond',[5]='reunion',[6]='place',[7]='condition',[8]='interest',[9]='practice'}
local function everyday_valid(m,D,people,now)
 local meta=m.procedural
 local plan=meta.everyday
 if not plain(plan) or meta.generator~=G.VERSION or meta.stage~=1 or not meta.closed or
    meta.casual or meta.exchange or meta.lived or meta.learning or meta.attempt or meta.desire or #meta.facts~=1 or
    (plan.revision~=nil and not integer(plan.revision,2,9)) or
    (plan.revision~=9 and plan.practice~=nil) or
    (plan.revision~=8 and plan.interest~=nil) or
    (plan.revision~=7 and plan.condition~=nil) or
    (not shared_modes[plan.revision] and plan.evidence~=nil) or
    (plan.revision~=6 and plan.place~=nil) or
    (plan.revision~=5 and plan.memory~=nil) then return false end
 local f=meta.facts[1]
 local owner=plain(f) and people[f.owner]
 if not owner or f.kind~='encounter' or type(plan.mode)~='string' or f.token~=plan.mode or not integer(plan.variant,1,2) or
    m.template_id~='procedural-everyday-'..plan.mode then return false end
 local when=stamp(m)
 local index=owner.id==m.participants[1].id and 1 or 2
 local turns
 if m.kind=='greeting' then
  if index~=1 or plan.mode~='greeting' or plan.revision~=3 or f.activity~=nil or
   plan.route~=nil or not D.recorded_greeting(m) then return false end
  turns=D.greeting_turns(m.participants,plan.variant)
 else
  local sampled=D.everyday_sample(m,when,now)
  if not sampled then return false end
  local job=D.everyday_activity(owner,sampled,when)
  if shared_modes[plan.revision] then
   local r=plan.evidence
   if plan.mode~=shared_modes[plan.revision] or f.activity~=nil or not plain(r) or
      not bond_pair(m,when,r.sampled_tick,sampled) or r.sampled_tick>now then return false end
   local clean=bond_evidence(m.participants,r,r.sampled_tick)
   if not clean then return false end
   for k,v in pairs(clean)do if r[k]~=v then return false end end
   for k in pairs(r)do if clean[k]==nil then return false end end
   local route,who,open=D.bond_route(m.participants,clean)
   if plan.revision==5 then
    local prior,owner=reunion(m.participants,plan.memory,when)
    if not open or not prior then return false end
    for k in pairs(plan.memory) do if prior[k]==nil then return false end end
    route,who=prior.kind,owner
   elseif plan.revision==9 then
    local proof,topic,speaker=practice_evidence(m.participants,plan.practice,when,sampled,r.sampled_tick)
    if not open or route or not proof then return false end
    for k in pairs(plan.practice) do if proof[k]==nil then return false end end
    route,who=topic,speaker
   elseif plan.revision==8 then
    local proof,kind,speaker=interest_evidence(m.participants,plan.interest,when,sampled,r.sampled_tick)
    if not open or route or not proof then return false end
    for k in pairs(plan.interest) do if proof[k]==nil then return false end end
    route,who=kind,speaker
   elseif plan.revision==7 then
    local proof,kind,speaker=condition_evidence(m.participants,plan.condition,when,sampled,r.sampled_tick)
    if not open or route or not proof then return false end
    for k in pairs(plan.condition) do if proof[k]==nil then return false end end
    route,who=kind,speaker
   elseif plan.revision==6 then
    local room,topic=place_evidence(m.participants,plan.place,when,sampled,r.sampled_tick)
    if not open or route or not room then return false end
    for k in pairs(plan.place) do if room[k]==nil then return false end end
    route,who=topic,1
   end
   if not route or route~=plan.route or who~=index then return false end
   turns=D.bond_turns(m.participants,index,plan.variant,route)
  elseif plan.revision then
   if plan.mode~='activity' or not job or job~=f.activity then return false end
   if plan.revision==3 then
    local peer_job=D.everyday_activity(m.participants[3-index],sampled,when)
    local allowed=false
    for _,route in ipairs(D.activity_routes(m,index,job,peer_job) or {})do
     if plan.route==route then allowed=true;break end
    end
    if not allowed then return false end
    turns=D.routed_activity_turns(m.participants,index,plan.variant,job,plan.route)
   else
    turns=D.activity_turns(m.participants,index,plan.variant,job)
   end
  else
   -- The original greetings and deferrals remain readable in saved journals.
   local allowed=false
   for _,mode in ipairs(D.everyday_modes(m.participants,index,job))do if mode==plan.mode then allowed=true end end
   if not allowed or f.activity~=(plan.mode=='activity' and job or nil) then return false end
   local relation=D.relationship_context(m)
   turns=D.everyday_turns(m.participants,index,plan.mode,plan.variant,f.activity,relation and relation.kind)
  end
 end
 if not turns or #turns~=#m.turns then return false end
 for i,expected in ipairs(turns)do
  local t=m.turns[i]
  local p=m.participants[expected.who]
  local meaning=plain(t) and t.meaning
  if not plain(meaning) or t.text~=expected.text or t.speaker_id~=p.id or t.emotion~=p.emotion or
    meaning.act~=expected.act or meaning.fact~=1 or meaning.stage~=1 or meaning.speaker~=p.id or
    meaning.realization_key~='everyday.'..expected.act or meaning.reply_to~=(i>1 and i-1 or nil) or
    meaning.reply_act~=(i>1 and turns[i-1].act or nil) then return false end
  if plan.revision then
   local voice=expected.voice
   if meaning.style~=(voice and voice.style or 'plain') or
     (voice and (not plain(t.voice) or t.voice.style~=voice.style or t.voice.trait~=voice.trait or
       t.voice.value~=voice.value)) or (not voice and t.voice~=nil) then return false end
  end
 end
 return true
end
local function recall_valid(m,people,P,D,now)
 local p=m.procedural;local c=p.lived;if not plain(c)then return false end;local r=c.recall
 if r==nil then return true end
 if not plain(r) or r.schema~=1 or not integer(r.serial,1) or m.serial~=nil and not integer(m.serial,r.serial+1) or
  not integer(r.tick,0,stamp(m)-300) or stamp(m)-r.tick>8400 or not ascii(r.scene,512) or r.scene==(m.scene_key or m.key) or
  r.owner~=p.facts[1].owner or r.target~=p.facts[1].target then return false end
 for k in pairs(r)do if not ({schema=true,serial=true,tick=true,scene=true,owner=true,target=true,focus=true,progress=true})[k]then return false end end
 local f=p.facts[1];if f.kind~='experience' or f.entry.year*403200+f.entry.year_tick>r.tick then return false end
 if r.focus~=nil and (not plain(r.focus) or r.focus.kind~='need' or r.focus.owner~=r.owner or not N.valid(r.focus,people[r.owner],now,r.tick))then return false end
 local focus=c.focus and p.facts[c.focus]
 if focus and (focus.kind~='need' and focus.kind~='need_resolution' or focus.owner~=r.owner)then return false end
 if focus and focus.kind=='need_resolution' and (not r.focus or focus.token~=r.focus.token or focus.prior_focus~=r.focus.entry.focus_level)then return false end
 return type(r.progress)=='string' and r.progress==D.lived_progress(focus,r.focus)
end
local function support_valid(m,P,D,now)
 local p=m.procedural
 local plan=p.support
 local when=stamp(m)
 if m.verified~=true or not when or when>now or not pair(m.participants) or p.pair~=pair(m.participants) or
    p.stage~=1 or p.closed~=true or p.generator~=G.VERSION or p.previous_serial~=nil or
    m.topic~='general' or m.topic_source~='authored' or not plain(plan) or not integer(plan.variant,1,2) then return false end
 local mode,relation=D.support_evidence(m)
 if not mode or plan.mode~=mode or plan.relation~=relation or m.template_id~='procedural-comfort-'..mode then return false end
 local fact=p.facts[1]
 if not plain(fact) or fact.kind~='support' or fact.owner~=m.participants[1].id or fact.token~=mode then return false end
 local topic=p.facts[2]
 if plan.topic~=nil then
  if #p.facts~=2 or not plain(topic) or topic.token~=plan.topic or topic.owner~=fact.owner or
     (topic.kind~='experience' and topic.kind~='need') or not D.support_topic(topic) or
     not fact_valid(topic,{[fact.owner]=m.participants[1]},P,now,when) then return false end
 elseif #p.facts~=1 then return false end
 local turns
 if plan.length~=nil then
  if not integer(plan.length,3,8) then return false end
  turns=D.support_design(m.participants,mode,topic,p.seed,plan.length,plan.route,plan.wording)
 else
  turns=D.support_turns(m.participants,mode,relation,plan.variant,topic)
 end
 if not turns or #turns~=#m.turns then return false end
 for i,expected in ipairs(turns)do
  local t=m.turns[i]
  local person=m.participants[1+(i-1)%2]
  local s=plain(t) and t.meaning
  if not plain(s) or t.speaker_id~=person.id or t.emotion~=person.emotion or
     t.speaker_name~=person.name or not ascii(t.text,2048) or s.stage~=1 or s.fact~=(topic and 2 or 1) or
     s.speaker~=person.id or s.act~=expected[1] or s.realization_key~='support.'..expected[1] or
     s.reply_to~=(i>1 and i-1 or nil) or s.reply_act~=(i>1 and turns[i-1][1] or nil) then return false end
 end
 return true
end
function G.valid(m,world,now)
 if plain(m) and m.kind=='lecture'then return L and L.lecture_valid(m,world,now) or false end
 if plain(m) and m.kind=='teaching'then return L and L.valid(m,world,now) or false end
 local P,D=deps();local meta=plain(m) and m.procedural
 if not P or not D or not world_key(world) or not integer(now,0,9007199254740991) or not plain(meta) or meta.schema~=1 or
  (meta.generator~=G.VERSION and meta.generator~='english-rules-1') or meta.world~=world or
  meta.basis~='authored_semantic_plan' or meta.discourse~=nil and meta.discourse~=2 or not integer(meta.seed,0) or not integer(meta.stage,1,2) or type(meta.closed)~='boolean' or
  m.branch~=nil or m.flow~=nil or m.continuity~=nil or m.preference_wording~=nil or m.relationship_wording~=nil or
  m.authored~=true or m.language~='en' or not plain(m.source) or not plain(m.participants) or not plain(m.turns) or not plain(meta.facts) or
  #meta.facts<1 or #meta.facts>(plain(meta.lived) and 3 or 2) or
  (m.kind~='chat' and m.kind~='mutter' and m.kind~='comfort' and m.kind~='greeting')then return false end
 local people={};for _,p in ipairs(m.participants)do
  if not plain(p) or not integer(p.id,0) or people[p.id] or not D.emotion_tones[p.emotion]then return false end;people[p.id]=p
 end
 if #m.participants~=(m.kind=='mutter' and 1 or 2)then return false end
 if m.kind=='comfort'then return support_valid(m,P,D,now) end
 if m.kind=='greeting'then
  return m.verified==true and meta.pair==pair(m.participants) and m.topic=='general' and m.topic_source=='authored' and
   stamp(m)~=nil and stamp(m)<=now and meta.previous_serial==nil and meta.previous_tick==nil and meta.previous_scene==nil and
   everyday_valid(m,D,people,now)
 end
 if m.kind=='chat'then
  if meta.pair~=pair(m.participants) or m.topic~='general' or m.topic_source~='authored' or not stamp(m) or stamp(m)>now then return false end
  if meta.previous_serial~=nil then
   if not integer(m.serial,2) or not integer(meta.previous_serial,1,m.serial-1) or meta.stage~=2 or not meta.closed or
    not integer(meta.previous_tick,0,stamp(m)-300) or stamp(m)-meta.previous_tick>8400 or not ascii(meta.previous_scene,512) or meta.previous_scene==(m.scene_key or m.key)then return false end
  elseif meta.stage~=1 or meta.previous_tick~=nil or meta.previous_scene~=nil then return false end
 else
  if #meta.facts~=1 or meta.stage~=1 or not meta.closed or meta.previous_serial~=nil or m.source.method~='explicit_utterance_tuple' or
   not plain(meta.facts[1]) or meta.facts[1].kind~='utterance' or
   meta.facts[1].thought~=m.source_thought or meta.facts[1].emotion~=m.participants[1].emotion or not stamp(m) or stamp(m)>now then return false end
 end
 if meta.everyday~=nil then return m.kind=='chat' and everyday_valid(m,D,people,now) end
 for _,f in ipairs(meta.facts)do if not fact_valid(f,people,P,now,stamp(m)) or (m.kind=='chat' and f.kind=='utterance')then return false end end
 local prior
 if meta.exchange~=nil and (not X or not X.valid(m))then return false end
 if meta.casual~=nil and not casual_valid(m)then return false end
 if meta.lived~=nil and (not N or not recall_valid(m,people,P,D,now) or not D.lived_valid(m,N))then return false end
 if meta.learning~=nil and not study_valid(m)then return false end
 if meta.attempt~=nil and not attempt_valid(m)then return false end
 if meta.desire~=nil and (not N or not N.desire_valid(m,D))then return false end
 local migrated=plain(meta.casual) and (meta.casual.revision==4 or meta.casual.revision==5) or plain(meta.exchange) and (meta.exchange.revision==4 or meta.exchange.revision==5) or plain(meta.desire) or plain(meta.lived)
 local limit=migrated and 5 or meta.exchange and 6 or 4
 if #m.turns~=(m.kind=='mutter' and 1 or #m.turns) or #m.turns<1 or #m.turns>limit or m.kind=='chat' and
  (migrated and #m.turns<2 or not migrated and #m.turns~=2 and #m.turns~=4 and #m.turns~=6)then return false end
 for i,t in ipairs(m.turns)do local p=people[t.speaker_id];local s=t.meaning
  if not p or prior==p.id or t.emotion~=p.emotion or not ascii(t.text,2048) or not plain(s) or not acts[s.act] or
   not integer(s.fact,1,#meta.facts) or s.speaker~=p.id or s.stage~=meta.stage or not realization_keys[s.realization_key]then return false end
  if meta.generator==G.VERSION and (i==1 and s.reply_to~=nil or i>1 and s.reply_to~=i-1)then return false end
  if meta.generator==G.VERSION and (i==1 and s.reply_act~=nil or i>1 and s.reply_act~=m.turns[i-1].meaning.act)then return false end
  if (s.act=='evaluate_utterance' or s.act=='reflect_utterance')~=(m.kind=='mutter')then return false end
  if X and X.acts[s.act] and not meta.exchange then return false end
  if casual_acts[s.act] and not meta.casual then return false end
  if D.lived_acts[s.act] and not meta.lived then return false end
  if study_acts[s.act] and not meta.learning then return false end
  if attempt_acts[s.act] and not meta.attempt then return false end
  if N and N.desire_acts[s.act] and not meta.desire then return false end
  if (s.act=='state_liking' or s.act=='share_liking' or s.act=='compare_liking' or s.act=='state_focus' or s.act=='explain_effect' or s.act=='evaluate_utterance' or s.act=='reflect_utterance') and meta.facts[s.fact].owner~=p.id then return false end
  if s.act=='clarify_scope' and meta.facts[s.fact].owner~=p.id then return false end
  local need_act=s.act:find('need',1,true)~=nil
  if need_act and meta.facts[s.fact].kind~='need'then return false end
  if (s.act=='express_need' or s.act=='connect_need' or s.act=='propose_need_step' or s.act=='revise_need' or s.act=='need_boundary') and meta.facts[s.fact].owner~=p.id then return false end
  if s.act=='connect_need' and (not N or #meta.facts~=2 or not N.relation(meta.facts[s.fact],meta.facts[s.fact==1 and 2 or 1]))then return false end
  if s.act:find('liking',1,true) or s.act=='clarify_scope'then if meta.facts[s.fact].kind~='liking'then return false end end
  if s.act=='state_focus' or s.act=='ask_trade' or s.act=='ask_reason' or s.act=='explain_effect' or s.act=='acknowledge_focus' or s.act=='challenge_focus' or s.act=='balance_focus'then if meta.facts[s.fact].kind~='trade'then return false end end
  if s.act=='balance_focus' and meta.facts[s.fact].owner~=p.id then return false end
  prior=p.id
 end
 return true
end
local function thread_key(f)
 return (f.kind=='need_resolution' and 'need' or f.kind)..':'..f.owner..':'..tostring(f.target or f.token)
end
function G.context(history,scene,world,now,trace)
 if plain(scene) and scene.kind=='lecture'then return L and L.lecture_context(history,scene,world,now)end
 if plain(scene) and scene.kind=='teaching'then return L and L.context(history,scene,world,now,G.valid)end
 local function note(reason)if type(trace)=='table'then trace[reason]=(trace[reason] or 0)+1 end end
 if not plain(scene) or scene.preview or scene.verified~=true or scene.kind~='chat' or scene.topic~=nil or not pair(scene.participants)then return nil,'outside_scope'end
 local tick=stamp(scene);if not tick or tick>now then return nil,'invalid_time'end
 local P=deps();if not P then return nil,'dependency_unavailable'end;local current=facts(scene,P,now)
 local seen,found_pair,skipped,last_reason,memory={},false,0,nil,{}
 local function unavailable(reason)
  note(reason)
  if not last_reason or last_reason=='closed_subject' then last_reason=reason end
 end
 for i=#history,math.max(1,#history-149),-1 do local old=history[i]
  if old.kind=='chat' and pair(old.participants)==pair(scene.participants)then
   if not G.valid(old,world,now) or old.preview or not integer(old.serial,1)then return nil,'invalid_history'end
   local when=stamp(old)
   if not found_pair then
    found_pair=true
    if old.scene_key==scene.key then return nil,'same_scene'end
    if tick-when<300 then return nil,'too_soon'end
   end
   local key=thread_key(old.procedural.facts[1])
   if seen[key]then note('superseded_subject')
   else
    seen[key]=true
    if old.procedural.closed then
     local lived=old.procedural.lived
     note(lived and 'closed_experience' or 'closed_other_subject')
     if lived and tick-when>8400 then note('experience_recall_expired')end
     if #memory<4 and tick-when>=300 and tick-when<=8400 and lived and lived.mode~='brief' and lived.mode~='care' then memory[#memory+1]=copy(old);note('experience_recall_offered')end
     note('closed_subject');last_reason=last_reason or 'closed_subject';skipped=skipped+1
    elseif tick-when>8400 then unavailable('expired')
    elseif tick-when<300 or old.scene_key==scene.key then unavailable('too_soon')
    else
     for _,f in ipairs(current)do if samefact(f,old.procedural.facts[1])then
      if old.procedural.exchange and (not X or not X.can_resume(old.procedural.exchange,scene,current))then return nil,'changed_plan_basis'end
      note('eligible')
      return {world=world,pair=pair(scene.participants),previous_serial=old.serial,previous_tick=when,previous_scene=old.scene_key,
       fact=copy(f),stage=2,exchange=copy(old.procedural.exchange),learning=copy(old.procedural.learning),attempt=copy(old.procedural.attempt),
       casual=copy(old.procedural.casual),intervening_subjects=skipped},skipped>0 and 'eligible_after_other_topic' or 'eligible'
     end end
     if N and old.procedural.facts[1].kind=='need'then
      for _,p in ipairs(scene.participants)do if p.id==old.procedural.facts[1].owner then
       local eased=N.resolution(p,old.procedural.facts[1],now)
       if eased then return {world=world,pair=pair(scene.participants),previous_serial=old.serial,previous_tick=when,
        previous_scene=old.scene_key,fact=eased,stage=2,intervening_subjects=skipped},'eligible_eased'end
      end end
     end
     unavailable('fact_unavailable')
    end
   end
  end
 end
 return nil,last_reason or 'no_previous_pair',#memory>0 and memory or nil
end
local function everyday_message(scene,world,D,seed,fact,plan,turns)
 local people=scene.participants
 local p={schema=1,discourse=2,generator=G.VERSION,basis='authored_semantic_plan',world=world,
  seed=seed,stage=1,pair=pair(people),closed=true,everyday=plan,facts={fact}}
 local result={key=scene.key,scene_key=scene.key,kind=scene.kind,verified=true,authored=true,language='en',
  topic='general',topic_source='authored',source=copy(scene.source),year=scene.year,year_tick=scene.year_tick,
  participants=copy(people),turns={},template_id='procedural-everyday-'..plan.mode,
  relationship=copy(D.relationship_context(scene)),procedural=p}
 for _,person in ipairs(result.participants)do
  person.preferences=nil;person.needs=nil;person.news=nil;person.experiences=nil
 end
 for i,step in ipairs(turns)do
  local speaker=people[step.who]
  local tone=D.emotion_tones[speaker.emotion]
  local voice=step.voice
  result.turns[i]={speaker_id=speaker.id,speaker_name=speaker.name,emotion=speaker.emotion,emotion_tone=tone,
   emotion_source=copy(speaker.emotion_source),source=copy(speaker.source),voice=copy(voice),text=step.text,
   meaning={act=step.act,fact=1,speaker=speaker.id,stage=1,style=voice and voice.style or 'plain',
    realization_key='everyday.'..step.act,reply_to=i>1 and i-1 or nil,reply_act=i>1 and turns[i-1].act or nil}}
 end
 return result
end

local function generate_bond(scene,options,D,seed,has_subject,sampled,when)
 local now=options.now or when
 if type(options.relationship)~='function' or not bond_pair(scene,when,now,sampled) then return end
 local people=scene.participants
 local ok,row=pcall(options.relationship,people[1].id,people[2].id)
 if not ok then return end
 local evidence=bond_evidence(people,row,now)
 if not evidence then return end
 local route,owner,open=D.bond_route(people,evidence)
 local prior
 if open and type(options.prior)=='function' then
  local found,record=pcall(options.prior,people[1].id,people[2].id)
  if found then
   local memory,speaker=reunion(people,record,when)
   if memory then prior,route,owner=memory,memory.kind,speaker end
  end
 end
 local place
 if open and not route and sampled==now and now-when<=30 and type(options.shared_room)=='function' then
  local found,record=pcall(options.shared_room,people[1].id,people[2].id)
  if found then
   place,route=place_evidence(people,record,when,sampled,now)
   if place then owner=1 end
  end
 end
 local condition
 if open and not route and sampled==now and now-when<=30 and type(options.pair_needs)=='function' then
  local found,rows=pcall(options.pair_needs,people[1].id,people[2].id)
  if found then condition,route,owner=choose_condition(people,rows,when,sampled,now) end
 end
 local practice,topic,who
 if open and not route and sampled==now and now-when<=30 and type(options.pair_skills)=='function' then
  local found,rows=pcall(options.pair_skills,people[1].id,people[2].id)
  if found then practice,topic,who=choose_practice(people,rows,when,sampled,now,seed) end
  if practice and (practice.gain or seed%2==0) then route,owner=topic,who end
 end
 local interest
 if open and not route and sampled==now and now-when<=30 and type(options.pair_interests)=='function' then
  local found,rows=pcall(options.pair_interests,people[1].id,people[2].id)
  if found then interest,route,owner=choose_interest(people,rows,when,sampled,now,seed) end
 end
 if interest then practice=nil elseif practice then route,owner=topic,who end
 if not route then return end
 local revision=prior and 5 or place and 6 or condition and 7 or interest and 8 or practice and 9 or 4
 local mode=shared_modes[revision]
 -- Eligible pairs are rare. Give the first encounter room to surface, then
 -- rotate back to ordinary subjects while a recent bond chat is in memory.
 if not prior and has_subject and route~='enemies' then
  for _,old in ipairs(options.recent_exchanges or {}) do
   if old.template_id=='procedural-everyday-'..mode and (old.same_pair or seed%3~=0) then return end
  end
 end
 for offset=0,1 do
  local variant=1+(math.floor(seed/3)+offset)%2
  local turns=D.bond_turns(people,owner,variant,route)
  local repeated=false
  for _,old in ipairs(options.recent_exchanges or {}) do
   if old.first_text==turns[1].text then repeated=true;break end
  end
  if not repeated then
   local plan={mode=mode,revision=revision,route=route,variant=variant,evidence=evidence,
     memory=prior,place=place,condition=condition,interest=interest,practice=practice}
   local fact={kind='encounter',token=plan.mode,owner=people[owner].id}
   return everyday_message(scene,options.world,D,seed,fact,plan,turns)
  end
 end
end

local function generate_everyday(scene,options,D,seed,has_subject)
 local when=stamp(scene)
 local sampled=D.everyday_sample(scene,when,options.now or when)
 if not sampled then return nil end
 local bond=generate_bond(scene,options,D,seed,has_subject,sampled,when)
 if bond then return bond end
 if has_subject and seed%4~=0 then return nil end
 local people=scene.participants
 local owner=1+math.floor(seed/4)%2
 local jobs={D.everyday_activity(people[1],sampled,when),D.everyday_activity(people[2],sampled,when)}
 if not jobs[owner] then owner=3-owner end
 local job=jobs[owner]
 if not job then return end
 local routes=D.activity_routes(scene,owner,job,jobs[3-owner])
 if not routes and jobs[3-owner] then
  local other=D.activity_routes(scene,3-owner,jobs[3-owner],job)
  if other then owner,job,routes=3-owner,jobs[3-owner],other end
 end
 local plan,chosen,score
 for offset=0,(routes and #routes or 1)-1 do
  local route=routes and routes[1+(math.floor(seed/8)+offset)%#routes]
  for v=0,1 do
   local variant=1+(math.floor(seed/16)+v)%2
   local turns=route and D.routed_activity_turns(people,owner,variant,job,route) or D.activity_turns(people,owner,variant,job)
   local repeats=0
   for i=1,math.min(#(options.recent_exchanges or {}),8) do
    local old=options.recent_exchanges[i]
    if old.first_text==turns[1].text then repeats=repeats+2 end
    if old.template_id=='procedural-everyday-activity' and old.last_text==turns[#turns].text then repeats=repeats+1 end
    local prior=old.activity
    if route and prior and prior.route==route and prior.job==job then
     repeats=repeats+(old.same_pair and 4 or 1)
    end
   end
   if not score or repeats<score then
    score,chosen=repeats,turns
    plan={mode='activity',variant=variant,revision=route and 3 or 2,route=route}
   end
  end
 end
 if has_subject and score>=3 then return nil end
 return everyday_message(scene,options.world,D,seed,{kind='encounter',token='activity',owner=people[owner].id,activity=job},plan,chosen)
end

local function support_topic(scene,options,P,D)
 local owner=scene.participants[1]
 local when=stamp(scene)
 local now=options.now or when
 local recent={}
 for _,old in ipairs(options.recent_exchanges or {})do
  local f=old.procedural_facts and old.procedural_facts[2]
  if f and D.support_topic(f)then recent[f.token]=(recent[f.token] or 0)+1 end
 end
 local best,best_score
 local function consider(f,priority)
  if not D.support_topic(f) or not fact_valid(f,{[owner.id]=owner},P,now,when)then return end
  local score=priority+(recent[f.token] or 0)*10
  if not best_score or score<best_score then best,best_score=f,score end
 end
 if W then for _,f in ipairs(W.experience_facts(owner,now))do consider(f,0) end end
 if N then for _,f in ipairs(N.facts(owner,now))do
  local severity=f.state=='badly_distracted' and 2 or f.state=='distracted' and 3 or 4
  consider(f,severity)
 end end
 return best
end

local function generate_support(scene,options,P,D)
 local mode,relation=D.support_evidence(scene)
 if not mode then return nil,'unsupported_comfort_evidence' end
 local topic=support_topic(scene,options,P,D)
 if not topic then return nil,'unsupported_comfort_topic' end
 local seed=dialogue_seed(scene,options)
 local people=scene.participants
 local variant=1+seed%2
 local route,wording=D.choose_support_route(people,topic,seed,options.recent_support)
 local design=D.support_design(people,mode,topic,seed,nil,route,wording)
 local steps=design or D.support_turns(people,mode,relation,variant,topic)
 local result={key=scene.key,scene_key=scene.key,kind='comfort',verified=true,authored=true,language='en',
  topic='general',topic_source='authored',source=copy(scene.source),year=scene.year,year_tick=scene.year_tick,
  participants=copy(people),turns={},template_id='procedural-comfort-'..mode,
  procedural={schema=1,discourse=2,generator=G.VERSION,basis='authored_semantic_plan',world=options.world,
   seed=seed,stage=1,pair=pair(people),closed=true,support={mode=mode,relation=relation,variant=variant,topic=topic.token,
    length=design and #design or nil,route=route,wording=wording},
   facts={{kind='support',owner=people[1].id,token=mode},copy(topic)}}}
 for i,step in ipairs(steps)do
  local speaker=people[1+(i-1)%2]
  local tone=D.emotion_tones[speaker.emotion]
  local voice=style(speaker,tone,D)
  result.turns[i]={speaker_id=speaker.id,speaker_name=speaker.name,emotion=speaker.emotion,emotion_tone=tone,
   emotion_source=copy(speaker.emotion_source),voice=copy(voice),text=step[2],
   meaning={act=step[1],fact=2,speaker=speaker.id,stage=1,style=voice and voice.style or 'plain',
    realization_key='support.'..step[1],reply_to=i>1 and i-1 or nil,reply_act=i>1 and steps[i-1][1] or nil}}
 end
 return result
end

function G.generate(scene,options)
 if plain(scene) and scene.kind=='lecture'then if L then return L.lecture_generate(scene,options)end;return nil,'instruction_unavailable'end
 if plain(scene) and scene.kind=='teaching'then return L and L.generate(scene,options)end
 local P,D=deps();options=options or {};options.report_selection=nil
 if not P or not D or not plain(scene) or (scene.kind~='chat' and scene.kind~='comfort' and scene.kind~='greeting') or scene.verified~=true or scene.preview or scene.topic~=nil or
  not pair(scene.participants) or not stamp(scene) or (type(scene.key)~='string' and not integer(scene.key,0)) or not ascii(tostring(scene.key),512) or not world_key(options.world)then return nil,'outside_procedural_scope'end
 local people=scene.participants;for _,p in ipairs(people)do if not D.emotion_tones[p.emotion]then return nil,'unknown_emotion'end end
 if scene.kind=='greeting'then
  if not plain(scene.source) or not D.recorded_greeting(scene) then return nil,'unsupported_greeting_evidence' end
  local seed=dialogue_seed(scene,options)
  local variant=1+seed%2
  return everyday_message(scene,options.world,D,seed,{kind='encounter',token='greeting',owner=people[1].id},
   {mode='greeting',variant=variant,revision=3},D.greeting_turns(people,variant))
 end
 if scene.kind=='comfort'then return generate_support(scene,options,P,D) end
 local ctx=options.procedural_context
 if not (plain(ctx) and plain(ctx.fact) and ctx.world==options.world and ctx.pair==pair(people) and ctx.stage==2 and
  integer(ctx.previous_serial,1) and integer(ctx.previous_tick,0,stamp(scene)-300) and stamp(scene)-ctx.previous_tick<=8400 and
  ascii(ctx.previous_scene,512) and ctx.previous_scene~=scene.key)then ctx=nil end
 local choices=facts(scene,P,options.now or stamp(scene))
 -- Only validated, already displayed pair history can establish a recollection.
 -- Queued/global variety hints never enter this proof channel.
 local memory={}
 if not ctx and plain(options.procedural_memory) and #options.procedural_memory<=4 then
  for _,old in ipairs(options.procedural_memory)do local when=plain(old) and stamp(old)
   if when and integer(old.serial,1) and old.kind=='chat' and pair(old.participants)==pair(people) and
    old.scene_key~=scene.key and stamp(scene)-when>=300 and stamp(scene)-when<=8400 and
    G.valid(old,options.world,options.now or stamp(scene)) and old.procedural.closed and old.procedural.lived and
    old.procedural.lived.mode~='brief' and old.procedural.lived.mode~='care'then memory[#memory+1]=old end
  end
 end
 local function previous(f)
  for _,old in ipairs(memory)do if samefact(f,old.procedural.facts[1])then return old end end
 end
 local kept={}
 for _,f in ipairs(choices)do local old=f.kind=='experience' and previous(f);local exhausted=false
  if old and old.procedural.lived.recall then
   local l=old.procedural.lived;local focus=l.focus and old.procedural.facts[l.focus];exhausted=true
   for _,n in ipairs(choices)do if n.owner==f.owner and n.kind=='need' and D.lived_relevant(f.token,n.token) and
    (not focus or focus.kind~='need' or n.token~=focus.token or n.state~=focus.state)then exhausted=false end end
   if focus and focus.kind=='need'then for _,p in ipairs(people)do if p.id==f.owner and N.resolution(p,focus,options.now or stamp(scene))then exhausted=false end end end
  end
  if not exhausted then kept[#kept+1]=f end
 end
 choices=kept
 if ctx and ctx.fact.kind=='need_resolution' and N then for _,p in ipairs(people)do if p.id==ctx.fact.owner then
  local eased=N.resolution(p,ctx.fact,options.now or stamp(scene));if eased then choices[#choices+1]=eased end
 end end end
 local report={available=0,eligible=0,mood_filtered=0,recent_filtered=0,selected=false,continuation=false}
 options.report_selection=report
 for _,f in ipairs(choices)do if f.kind=='news'then report.available=report.available+1 end end
 local seed=dialogue_seed(scene,options)
 if not ctx and #memory==0 and plain(scene.source) then
  local everyday=generate_everyday(scene,options,D,seed,#choices>0)
  if everyday then return everyday end
 end
 if #choices==0 then return nil,#memory>0 and 'closed_experience_unchanged' or 'no_supported_facts'end
 local tones={D.emotion_tones[people[1].emotion],D.emotion_tones[people[2].emotion]}
 local news_allowed=W and N and X
 for _,tone in ipairs(tones)do if tone=='angry' or tone=='guarded' or tone=='low'then news_allowed=false end end
 if not news_allowed then local kept={};for _,f in ipairs(choices)do if f.kind~='news'then kept[#kept+1]=f else report.mood_filtered=report.mood_filtered+1 end end;choices=kept end
 -- Prefer another available subject over a report already in recent traffic.
 -- Queued hints affect selection only; they never establish native knowledge.
 local seen_news,alternatives={},false
 for i=1,math.min(#(options.recent_exchanges or {}),32)do
  local fs=options.recent_exchanges[i].procedural_facts or {}
  for n=1,math.min(#fs,2)do if fs[n].kind=='news'then seen_news[fs[n].target]=true end end
 end
 for _,f in ipairs(choices)do if f.kind~='news'then alternatives=true;break end end
 if alternatives then local kept={};for _,f in ipairs(choices)do if f.kind~='news' or not seen_news[f.target]then kept[#kept+1]=f else report.recent_filtered=report.recent_filtered+1 end end;choices=kept end
 for _,f in ipairs(choices)do if f.kind=='news'then report.eligible=report.eligible+1 end end
 local base,wants={},{}
 for _,f in ipairs(choices)do local pool=f.kind=='need' and wants or base;pool[#pool+1]=f end
 -- Rotate actual available subjects, not just synonymous openings. Soft
 -- preference only: a sole supported subject still remains reachable.
 local recent_subjects={}
 local function subject(f)return f.kind..':'..tostring(f.kind=='experience' and f.token or f.target or f.token)end
 for i=1,math.min(#(options.recent_exchanges or {}),32)do
  for n,f in ipairs(options.recent_exchanges[i].procedural_facts or {})do
   if n>2 then break end
   if f.kind=='trade' or f.kind=='liking' or f.kind=='news' or f.kind=='experience'then local k=subject(f);recent_subjects[k]=(recent_subjects[k] or 0)+1 end
  end
 end
 local least,rotated=nil,{}
 for _,f in ipairs(base)do
  local count=recent_subjects[subject(f)] or 0
  if least==nil or count<least then least=count;rotated={}end
  if count==least then rotated[#rotated+1]=f end
 end
 if #rotated>0 then base=rotated end
 local desire=N and N.choose(wants,options.recent_exchanges,seed)
 -- The low ternary digit chooses need vs other facts. Consume that digit
 -- before selecting within base, so three candidates do not collapse to #1.
 local index_seed=desire and math.floor(seed/3) or seed
 local selected=desire and (#base==0 or seed%3~=0) and desire or #base>0 and base[1+index_seed%#base] or desire
 if plain(ctx) and plain(ctx.fact) and ctx.world==options.world and ctx.pair==pair(people) and ctx.stage==2 and integer(ctx.previous_serial,1) and integer(ctx.previous_tick,0,stamp(scene)-300) and
  stamp(scene)-ctx.previous_tick<=8400 and ascii(ctx.previous_scene,512) and ctx.previous_scene~=scene.key then
  local found;for _,f in ipairs(choices)do if samefact(f,ctx.fact)then found=f;break end end
  if found then selected=found else ctx=nil end
 else ctx=nil end
 if not selected then return nil,'recent_needs_exhausted'end
 report.selected=selected.kind=='news';report.continuation=ctx~=nil
 local owner=selected.owner==people[1].id and 1 or 2;local listener=3-owner
 local share_desire=selected.kind=='need' and not ctx and math.floor(seed/4)%4==0
 local casual=not ctx and N and X and selected.kind=='news'
 for _,tone in ipairs(tones)do if tone=='angry' or tone=='guarded'then casual=false end end
 if tones[listener]=='low'then casual=false end
 local migrated=selected.kind=='liking' or selected.kind=='trade'
 if migrated and not D.conversation_plan then return nil,'conversation_planner_unavailable'end
 local lived=selected.kind=='experience' and D.lived_plan
 local smalltalk=false
 if migrated or smalltalk then casual=true end
 local fs={copy(selected)}
 if selected.kind=='need'then
  local compatible={};for _,f in ipairs(wants)do if N.relation(selected,f)then compatible[#compatible+1]=f end end
  local second=N.choose(compatible,options.recent_exchanges,seed+1)
  for _,f in ipairs(compatible)do
   if f.token=='TakeItEasy' or ctx and ctx.exchange and f.owner==ctx.exchange.context.owner and f.token==ctx.exchange.need_token then second=f;break end
  end
  if second then fs[2]=copy(second)
  elseif N.vocabulary(selected.token).group=='making'then
   for _,p in ipairs(people)do if p.id==selected.owner then local o=p.occupation
    if plain(o) and o.source=='unit.profession'then for _,field in ipairs{'profession','profession2'}do
     if trades[o[field]] and integer(o[field..'_id'],0)then fs[2]={kind='trade',owner=p.id,token=o[field],profession_id=o[field..'_id'],label=trades[o[field]].name,category='trade'};break end
    end end
   end end
  end
 end
 if selected.kind=='liking'then for _,f in ipairs(choices)do if f.owner~=selected.owner and f.kind=='liking' and f.category==selected.category then fs[2]=copy(f);break end end end
 local situated=migrated and not (ctx and ctx.casual and ctx.casual.revision==4)
 if situated and N then
  local pool={};for _,f in ipairs(wants)do if f.owner==selected.owner and D.situated_relevant(selected,f,people[owner])then pool[#pool+1]=f end end
  local focus=N.choose(pool,options.recent_exchanges,seed+selected.owner)or N.choose(pool,nil,seed+selected.owner)
  for _,f in ipairs(pool)do if f.token=='TakeItEasy'then focus=f;break end end
  if focus then fs[2]=copy(focus)end
 end
 if lived then
  local function need_for(id)
   local pool={};for _,f in ipairs(wants)do if f.owner==id and D.lived_relevant(selected.token,f.token)then pool[#pool+1]=f end end
   return N.choose(pool,options.recent_exchanges,seed+id) or N.choose(pool,nil,seed+id)
  end
  local own=need_for(selected.owner);if own then fs[#fs+1]=copy(own)end
  local peer_id=people[listener].id;local other=need_for(peer_id);local shared
  for _,f in ipairs(choices)do if f.owner==peer_id and f.kind=='experience' and f.token==selected.token then shared=f;break end end
  local voice=D.voice_style(people[listener],tones[listener]);local rel=D.relationship_context(scene)
  if shared and (not other or voice and voice.style=='expressive' or rel and (rel.kind=='friends' or rel.kind=='spouses'))then other=shared end
  if other then fs[#fs+1]=copy(other)end
  local plan=D.lived_plan(scene,fs);local kept={fs[1]}
  if plan.focus then kept[#kept+1]=fs[plan.focus]end
  if plan.listener_fact then kept[#kept+1]=fs[plan.listener_fact]end
  fs=kept
  local old=previous(selected)
  if old then
   local oldplan=old.procedural.lived;local oldfocus=oldplan.focus and old.procedural.facts[oldplan.focus]
   if oldfocus and oldfocus.kind=='need'then for _,p in ipairs(people)do if p.id==selected.owner then
    local eased=N.resolution(p,oldfocus,options.now or stamp(scene))
    if eased then fs={fs[1],eased};break end
   end end end
   -- Do not make the listener retell a need or dated experience already spoken.
   local fresh={fs[1]};for i=2,#fs do local f=fs[i];local spoken=false
    if f.owner~=selected.owner then for _,was in ipairs(old.procedural.facts)do if samefact(f,was) and f.state==was.state then spoken=true end end end
    if not spoken then fresh[#fresh+1]=f end
   end;fs=fresh
   local plan=D.lived_plan(scene,fs);local focus=plan.focus and fs[plan.focus]
   local prior=oldfocus and oldfocus.kind=='need' and copy(oldfocus) or nil
   if prior then prior.occupation_context=nil end
   local progress=D.lived_progress(focus,prior)
   if progress=='quiet' or progress=='eased'then
    fs=focus and {fs[1],focus} or {fs[1]}
   end
   lived={schema=1,serial=old.serial,tick=stamp(old),scene=old.scene_key,owner=selected.owner,target=selected.target,focus=prior,progress=progress}
  end
 end
 if casual and selected.kind=='need'then
  local others={};for _,f in ipairs(wants)do if f.owner~=selected.owner then others[#others+1]=f end end
  fs[2]=copy(N.choose(others,options.recent_exchanges,seed+1))
  for _,f in ipairs(fs)do f.occupation_context=nil end
 end
 if selected.kind=='news'then for _,f in ipairs(choices)do if f.kind=='news' and f.owner~=selected.owner and f.target==selected.target then fs[2]=copy(f);break end end end
 local stage=ctx and 2 or 1
 local result={key=scene.key,scene_key=scene.key,kind='chat',verified=true,authored=true,language='en',topic='general',topic_source='authored',
  source=copy(scene.source),year=scene.year,year_tick=scene.year_tick,participants={},turns={},template_id='procedural-'..selected.category..'-'..(selected.kind=='need' and selected.token..'-' or '')..stage,
  procedural={schema=1,discourse=2,generator=G.VERSION,basis='authored_semantic_plan',world=options.world,seed=seed,stage=stage,pair=pair(people),closed=stage==2,facts=fs}}
 if ctx then for _,k in ipairs{'previous_serial','previous_tick','previous_scene'}do result.procedural[k]=ctx[k]end end
 if D.relationship_context then result.relationship=copy(D.relationship_context(scene))end
 for i,p in ipairs(people)do result.participants[i]=copy(p);result.participants[i].preferences=nil;result.participants[i].needs=nil;result.participants[i].news=nil;result.participants[i].experiences=nil end
 local voices={style(people[1],tones[1],D),style(people[2],tones[2],D)}
 local function add(i,act,fact)
  local opening,opening_voice
  if act=='lived_state' then opening,opening_voice=D.lived_opening(people[i],result.procedural.lived,fs[fact or 1])end
  local voice=opening_voice or voices[i];local s={act=act,fact=fact or 1,speaker=people[i].id,stage=stage,style=voice and voice.style or 'plain'}
  s.reply_to=#result.turns>0 and #result.turns or nil
  s.reply_act=#result.turns>0 and result.turns[#result.turns].meaning.act or nil
  local text,key=opening,'lived.state'
  if not text then
   text,key=realize(s,fs,tones[i],seed,result.procedural.exchange,result.procedural.casual,result.procedural.learning,result.procedural.attempt,result.procedural.discourse,result.procedural.desire,result.procedural.lived)
  end
  s.realization_key=key
  result.turns[#result.turns+1]={speaker_id=people[i].id,speaker_name=people[i].name,emotion=people[i].emotion,emotion_tone=tones[i],
   emotion_source=copy(people[i].emotion_source),source=copy(people[i].source),voice=copy(voice),meaning=s,text=text}
  if voice then result.participants[i].voice=copy(voice)end
 end
 if lived then
  result.procedural.lived=D.lived_plan(scene,fs);result.procedural.closed=true
  result.procedural.lived.schema=2
  if type(lived)=='table'then result.procedural.lived.recall=lived end
  for _,s in ipairs(D.lived_steps(owner,result.procedural.lived))do add(s[1],s[2],s[3])end
 elseif casual then
  if migrated then
   result.procedural.casual=(situated and D.situated_plan or D.conversation_plan)(scene,fs,stage,seed,options.recent_exchanges)
   if result.procedural.casual.mode~='compare' and not result.procedural.casual.focus then fs[2]=nil end
   result.procedural.closed=D.conversation_closed(result.procedural.casual)
  elseif smalltalk then
   result.procedural.casual=D.smalltalk_plan(scene,fs,stage,seed)
   if result.procedural.casual.mode~='compare'then fs[2]=nil end
   result.procedural.closed=stage==2 or result.procedural.casual.mode=='brief' or selected.kind=='experience'
  else
   result.procedural.casual={schema=1,revision=selected.kind=='news' and 6 or 2,purpose=selected.kind=='liking' and 'share_liking' or selected.kind=='news' and 'share_report' or 'share_wish',owner=selected.owner,
    response=not fs[2] and 'listen' or (selected.kind=='liking' and fs[2].target==selected.target or selected.kind=='need' and fs[2].token==selected.token or selected.kind=='news') and 'shared' or 'parallel'}
   result.procedural.closed=true
  end
  result.template_id='procedural-casual-'..result.procedural.casual.purpose
  for _,s in ipairs(casual_steps(owner,fs[2]~=nil,result.procedural.casual))do add(s[1],s[2],s[3])end
 elseif selected.kind=='need_resolution'then
  result.procedural.desire=N.desire_plan(scene,fs,stage,voices,tones)
  result.procedural.closed=true
  for _,s in ipairs(N.desire_steps(owner,result.procedural.desire))do add(s[1],s[2],s[3])end
 elseif selected.kind=='need'then
  local plan=not share_desire and X and X.plan(scene,fs,seed,stage,voices,tones,ctx and ctx.exchange,options.recent_exchanges)
  if plan then
   result.procedural.exchange=plan.meta;result.procedural.closed=plan.closed
   for _,step in ipairs(plan.steps)do add(step.person,step.act,step.fact)end
  else
  local brief=tones[2]=='low' or voices[1] and voices[2] and voices[1].style=='reserved' and voices[2].style=='reserved'
  local defer=owner==1 and (tones[1]=='low' or tones[1]=='uneasy') and voices[2] and voices[2].style=='considerate'
  brief=brief or defer
  local learning=not share_desire and selected.token=='LearnSomething' and not brief and (stage==1 or ctx and plain(ctx.learning) and studies[ctx.learning.method])
  for _,tone in ipairs(tones)do if tone=='angry' or tone=='guarded' or tone=='low' or tone=='uneasy'then learning=false end end
  if fs[2] and (fs[2].kind~='need' or fs[2].token~='LearnSomething' and N.vocabulary(fs[2].token).group~='making')then learning=false end
  local attempt=not share_desire and attempt_order[selected.token] and not brief and (stage==1 or ctx and plain(ctx.attempt) and attempt_method(selected.token,ctx.attempt.method))
  if voices[listener] and voices[listener].style=='assertive'then attempt=false end
  for _,tone in ipairs(tones)do if tone=='angry' or tone=='guarded' or tone=='low' or tone=='uneasy'then attempt=false end end
  if fs[2] and fs[2].kind=='need' and fs[2].token~='LearnSomething' and N.vocabulary(fs[2].token).group~='making'then attempt=false end
  -- A changed boundary cannot fall back to recalling an unspoken generic step.
  local paused=ctx and (ctx.attempt and not attempt and 'practice' or ctx.learning and not learning and 'learning') or nil
  if learning then
   result.procedural.learning={schema=1,method=stage==2 and ctx.learning.method or study_choose(people,owner,options.recent_learning or options.recent_exchanges,seed)}
   for _,s in ipairs(study_steps(owner,stage,fs[2]~=nil))do add(s[1],s[2],s[3])end
  elseif attempt then
   if fs[2] and fs[2].kind=='trade'then fs[2]=nil end
   result.procedural.attempt={schema=1,token=selected.token,method=stage==2 and ctx.attempt.method or attempt_choose(selected.token,people[owner],options.recent_attempts,seed),
    proposal=stage==2 and ctx.attempt.proposal or owner==1 and 'offer' or 'answer'}
   for _,s in ipairs(attempt_steps(owner,stage,fs[2]~=nil))do add(s[1],s[2],s[3])end
  else
   result.procedural.desire=N.desire_plan(scene,fs,stage,voices,tones,paused)
   local c=result.procedural.desire
   if c.mode~='shared' and c.mode~='contrast' and not c.partner then fs[2]=nil end
   result.procedural.closed=N.desire_closed(c,stage)
   for _,s in ipairs(N.desire_steps(owner,c))do add(s[1],s[2],s[3])end
  end
  end
 else return nil,'unsupported_conversation_kind'end
 -- An early refusal must not mark the partner's unspoken wish as discussed.
 if not result.procedural.lived and not (result.procedural.casual and result.procedural.casual.focus) and fs[2] and fs[2].kind=='need'then
  local used=false;for _,t in ipairs(result.turns)do if t.meaning.fact==2 then used=true end end
  if not used then fs[2]=nil end
 end
 return result
end
local spoken_mutter={
 DrinkVomit={guarded="Ugh. I can still taste that vomit.",angry="I'd sooner go thirsty than drink vomit again."},
 DrinkWaterWithoutWell={guarded="Water again. We could do with a proper well.",angry="Is a decent well too much to ask?",uneasy="I hope we get a well before I have to drink that again."},
 GoodDrink={bright="Aye, that was a good cup.",warm="A sip of that was just what I needed.",confident="I'd pour myself another cup of that."},
 SatisfiedAtWork={bright="That's the sort of work I like doing.",confident="Aye. I'm pleased with how that came out.",warm="Good to have work that feels worth doing."},
 AdmireBuilding={curious="I'd like another look at how they put that together.",bright="That's a fine bit of building."},
 AdmireArrangedBuilding={bright="I like the way they've set that out.",curious="What is it about that arrangement? I keep looking back at it."},
 WatchPerform={curious="I'm still thinking about that performance.",bright="I'd happily stay for another turn of that.",warm="I could do with another evening like that."},
}
function G.generate_mutter(scene,world)
 local _,D=deps();local p=plain(scene) and plain(scene.participants) and scene.participants[1]
 local c=plain(scene) and causes[scene.source_thought]
 if not D or not c or scene.verified~=true or scene.kind~='mutter' or #scene.participants~=1 or not plain(p) or
  not integer(p.id,0) or not plain(scene.source) or scene.source.method~='explicit_utterance_tuple' or
  (scene.utterance_type~='EmotionalOutburstMinor' and scene.utterance_type~='EmotionalOutburstMajor') or not stamp(scene) or
  not ascii(tostring(scene.key),512) or not world_key(world)then return nil end
 local tone=D.emotion_tones[p.emotion];if not tone or not c[tone]then return nil end
 local fact={kind='utterance',owner=p.id,thought=scene.source_thought,emotion=p.emotion,label=c.noun}
 local seed=hash(tostring(scene.key));local v=style(p,tone,D)
 local step={act=v and v.style=='reserved' and 'evaluate_utterance' or 'reflect_utterance',fact=1,speaker=p.id,stage=1,style=v and v.style or 'plain'}
 local text=spoken_mutter[fact.thought][tone]
 step.realization_key=step.act=='evaluate_utterance' and 'utterance.evaluate' or 'utterance.reflect'
 local result=copy(scene);result.participants[1].preferences=nil;result.authored=true;result.language='en';result.template_id='procedural-utterance-'..scene.source_thought
 result.topic='general';result.source_thought=scene.source_thought;result.context_key=scene.source_thought..':'..tone
 result.turns={{speaker_id=p.id,speaker_name=p.name,emotion=p.emotion,emotion_tone=tone,emotion_source=copy(p.emotion_source),voice=copy(v),meaning=step,text=text}}
 result.procedural={schema=1,generator=G.VERSION,basis='authored_semantic_plan',world=world,seed=seed,stage=1,closed=true,facts={fact}}
 return result
end
return G
