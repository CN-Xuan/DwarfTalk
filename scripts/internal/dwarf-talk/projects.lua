--@ module = true
-- Small authored domains + shared discourse rules, not complete exchanges.
-- All objects and actions below are hypothetical proposals, never native jobs.
local X={SCHEMA=1};projects=X
local N=needs or reqscript('internal/dwarf-talk/needs').needs
local P=preferences or reqscript('internal/dwarf-talk/preferences').preferences
local function plain(v)return type(v)=='table' and getmetatable(v)==nil end
local function copy(v)if type(v)~='table'then return v end;local out={};for k,x in pairs(v)do out[k]=copy(x)end;return out end
local function int(v,a,b)return type(v)=='number' and v==v and v%1==0 and v>=a and v<=(b or 2147483647)end
local domains={
 wood={object='a small box',activity='making a small box',category='wood',issues={
  {label='a lid catching at one corner',question='how would you find which corner is catching',shortcut='trim every edge',risk='a loose lid',action='test the corners one at a time',small='test one corner',follow='test the fit again after each cut',reason='it is easier to take another shaving off than put wood back'},
  {label='finishing the inside of the box',question='would you finish the inside before putting the box together',shortcut='leave the inside until the end',risk='corners that are awkward to reach',action='finish the hard-to-reach surfaces first',small='check which surfaces would be hidden',follow='check that the joints still meet after finishing',reason='a smooth surface is little help if the parts no longer fit'},
 }},
 stone={object='a small stone block',activity='shaping an even stone edge',category='stone',issues={
  {label='an edge becoming uneven',question='what would you check before taking more stone off',shortcut='keep cutting until it looks even',risk='a smaller block with the same crooked edge',action='mark one reference edge first',small='mark a reference edge',follow='compare the next edge with the reference',reason='changing both edges at once makes it harder to see which one drifted'},
  {label='deciding which face to finish first',question='would you shape the outline before polishing a face',shortcut='polish the face first',risk='a finished surface that still has to be cut back',action='settle the outline before the final finish',small='mark the outline',follow='check the outline before polishing',reason='polishing cannot put a chipped corner back'},
 }},
 metal={object='a small metal hook',activity='shaping a metal hook',category='metal',issues={
  {label='choosing the bend of a hook',question='how would you judge the bend before finishing the hook',shortcut='finish the surface before checking the bend',risk='a smooth hook with the wrong shape',action='compare the bend with the intended shape first',small='compare the bend with a sketch',follow='look at the bend from the side as well',reason='a neat outline from one angle can hide a twist'},
  {label='keeping room behind the hook',question='how would you leave room for whatever the hook is meant to hold',shortcut='close the bend as far as possible',risk='a hook with no useful opening',action='allow for the opening before closing the bend',small='mark the opening on a sketch',follow='check the opening after adjusting the bend',reason='changing the bend also changes the room inside it'},
 }},
 cloth={object='a narrow strip of cloth',activity='weaving an even strip',category='cloth',issues={
  {label='a strip narrowing at the edges',question='what would you watch if the edges started drawing inward',shortcut='pull every row tighter',risk='an even narrower strip',action='compare the width as each row is added',small='compare two neighbouring rows',follow='check both edges before adding another row',reason='an even middle does not guarantee that both edges stayed straight'},
  {label='spotting a change in tension',question='would you stop at an uneven row or wait until the strip was longer',shortcut='leave an uneven row until the end',risk='more work resting on the same uneven start',action='check the uneven row before continuing',small='inspect one uneven row',follow='compare the corrected row with the one before it',reason='one correction can pull on the row beside it'},
 }},
 pottery={object='a small clay bowl',activity='shaping a clay bowl',category='pottery',issues={
  {label='an uneven bowl rim',question='how would you check the rim before cutting it lower',shortcut='trim the whole rim to match the lowest spot',risk='a shallower bowl than you intended',action='find the high and low spots before trimming',small='compare the height around the rim',follow='check the rim from more than one side',reason='one view can hide a low spot on the far side'},
  {label='keeping the bowl steady',question='what would you check if the bowl rocked on a flat surface',shortcut='keep reshaping the rim',risk='a neat rim on a bowl that still rocks',action='inspect the base before changing the rim',small='check where the base touches',follow='test the base again after adjusting it',reason='a change on one side can shift where the bowl rests'},
 }},
 company={object='a short visit',activity='making time for company',category='company',issues={
  {label='a short visit or a large gathering',question='would you stop by for a word before trying to get everyone together',shortcut='wait until everyone could be free at once',risk='putting off every chance to talk',action='make room for one short visit first',small='leave room for a short conversation',follow="ask if they've a moment before pulling up a stool",reason='some folk only have time for a word or two'},
  {label='finding time without interrupting someone',question='would you stop and talk if they were halfway through a job',shortcut='expect someone to stop whatever they are doing',risk='company that feels like another demand',action='ask when a quiet moment would suit them',small='ask about a convenient moment',follow='come back after the work instead of waiting beside them',reason="it's easier to talk once their hands are free"},
 }},
 rest={object='a short break',activity='leaving room to rest',category='rest',issues={
  {label='leaving a stopping point',question='would you choose a stopping point before starting another task',shortcut='keep adding one more thing',risk='a break that never starts',action='choose one stopping point in advance',small='choose a stopping point',follow='leave the next task for after the break',reason='finishing one thing need not mean beginning the next'},
  {label='keeping a break free of new tasks',question='would you leave a break unplanned or fill it with small errands',shortcut='fill every spare moment with another errand',risk='a different list of work instead of a break',action='leave a little time without a task attached',small='leave one quiet moment unplanned',follow='ask before turning that moment into another plan',reason='even a small task can use the moment meant for rest'},
 }},
}
local professions={CARPENTER='wood',WOODWORKER='wood',WOODCRAFTER='wood',
 MASON='stone',STONECRAFTER='stone',ENGRAVER='stone',BLACKSMITH='metal',METALCRAFTER='metal',
 WEAPONSMITH='metal',ARMORER='metal',WEAVER='cloth',POTTER='pottery'}
-- A finite set of conditions and next checks, rather than extra full scripts.
-- These remain hypothetical: no outcome is asserted to have happened.
local obstacles={
 wood={
  {'the lid still caught at that corner','mark where it touched before taking off another shaving'},
  {'a finished joint no longer met cleanly','check the meeting surfaces before smoothing anything else'}},
 stone={
  {'the next edge still drifted from the reference','check the mark before cutting the block any smaller'},
  {'the outline showed a chipped corner','revise the outline before spending time on the polish'}},
 metal={
  {'the side view showed a twist','correct the twist before working on the surface'},
  {'adjusting the bend left too little room','compare the opening with its intended use before bending it further'}},
 cloth={
  {'one edge still drew inward','check the turn at that edge before pulling the whole row tighter'},
  {'correcting one row disturbed the next','compare those two rows before adding any more'}},
 pottery={
  {'the far side still looked low','turn the bowl and compare that spot before lowering the whole rim'},
  {'the bowl still rocked after that adjustment','check the new contact points before changing the base again'}},
 company={
  {'the other person had no time for even a short visit','leave the invitation open rather than press for an answer'},
  {'the suggested moment did not suit them','let them suggest another time instead of deciding for them'}},
 rest={
  {'another task appeared at that stopping point','leave it for later rather than move the stopping point again'},
  {'someone suggested an errand during the break','ask whether it could wait instead of agreeing at once'}},
}
function X.domains()return copy(domains)end
local function people_by_id(people)local out={};for _,p in ipairs(people)do out[p.id]=p end;return out end
local function material(p,category)
 local b=p.preferences
 if not plain(b) or b.source~=P.SOURCE or b.unit_id~=p.id or b.histfig_id~=p.histfig_id or not plain(b.entries) or #b.entries>128 then return nil end
 for _,e in ipairs(b.entries)do local t=P.supported(e)
  if t and t.category==category then return {owner=p.id,histfig=p.histfig_id,target=t.target,entry=copy(e)}end
 end
end
local function valid_material(m,p,category)
 local t=plain(m) and P.supported(m.entry)
 return t and p and m.owner==p.id and m.histfig==p.histfig_id and t.target==m.target and t.category==category
end
local function context(p,f)
 local group=N.vocabulary(f.token).group
 if group=='company' or group=='rest'then
  return {kind='need',owner=p.id,token=f.token},group=='company' and 'company' or 'rest'
 end
 local o=p.occupation
 if plain(o) and o.source=='unit.profession'then for _,field in ipairs{'profession','profession2'}do
  if professions[o[field]] and int(o[field..'_id'],0)then
   return {kind='profession',owner=p.id,token=o[field],profession_id=o[field..'_id']},professions[o[field]]
  end
 end end
 -- A liking can inspire a proposed craft, but cannot establish a practised skill.
 if f.token=='CraftObject' or f.token=='BeCreative'then for _,category in ipairs{'metal','stone'}do
  local m=material(p,category)
  if m then return {kind='liking',owner=p.id},category,m end
 end end
end
local function context_valid(e,people,fs,current)
 local d=domains[e.domain];local c=e.context;local p=plain(c) and people[c.owner]
 local f=fs[e.fact]
 if not d or not p or not plain(f) or f.kind~='need' or f.owner~=p.id or e.need_token~=f.token then return false end
 if c.kind=='profession'then local o=p.occupation
  if not plain(o) or o.source~='unit.profession' or professions[c.token]~=e.domain or not int(c.profession_id,0) or
   not ((o.profession==c.token and o.profession_id==c.profession_id) or (o.profession2==c.token and o.profession2_id==c.profession_id))then return false end
 elseif c.kind=='need'then
  if c.token~=f.token or (N.vocabulary(f.token).group~='company' and N.vocabulary(f.token).group~='rest') or
   e.domain~=(N.vocabulary(f.token).group=='company' and 'company' or 'rest')then return false end
 elseif c.kind=='liking'then
  if (f.token~='CraftObject' and f.token~='BeCreative') or (e.domain~='metal' and e.domain~='stone') or not valid_material(e.material,p,d.category)then return false end
 else return false end
 if e.material then
  if not valid_material(e.material,p,d.category)then return false end
  if current then local latest=material(p,d.category);if not latest or latest.target~=e.material.target then return false end end
 end
 return true
end
local function choose_variant(recent,domain,field,count,seed)
 local counts={};for i=1,count do counts[i]=0 end
 for i=1,math.min(#(recent or {}),32)do local e=recent[i].procedural_exchange
  if plain(e) and e.domain==domain and int(e[field],1,count)then counts[e[field]]=counts[e[field]]+1 end
 end
 local best,score
 for offset=0,count-1 do local n=1+(seed+offset)%count
  if score==nil or counts[n]<score then best=n;score=counts[n]end
 end;return best
end
X.acts={project_offer=true,project_invite=true,project_question=true,project_challenge=true,
 project_limit=true,project_decline=true,project_explain=true,project_repair=true,project_narrow=true,
 project_follow=true,project_refine=true,project_understand=true,project_boundary=true,
 project_obstacle=true,project_adapt=true,project_why=true,project_reason=true,project_risk=true,project_confirm=true}
local reactions={question=true,challenge=true,limit=true,decline=true}
local function facet(p,token)
 local x=p and p.personality
 return plain(x) and x.source=='unit_personality.traits' and plain(x.traits) and int(x.traits[token],0,100) and x.traits[token] or nil
end
local function intention(e,people,fs)
 if e.reaction~='question'then return e.reaction end
 local owner=e.context.owner==people[1].id and 1 or 2;local peer=people[3-owner]
 local n;for _,f in ipairs(fs)do if f.kind=='need' and f.owner==peer.id then n=f.token;break end end
 local careful=facet(peer,'THOUGHTLESSNESS');local quiet=facet(peer,'GREGARIOUSNESS');local curious=facet(peer,'CURIOUS')
 if careful and careful<=40 then return 'risk'end
 if quiet and quiet<=40 or n=='PracticeSkill'then return 'confirm'end
 if curious and curious>=60 or n=='LearnSomething'then return 'why'end
 return 'follow'
end
local function sequence(e,people,fs)
 local owner=e.context.owner==people[1].id and 1 or 2;local peer=3-owner
 local pf=e.fact;for i,f in ipairs(fs)do if f.kind=='need' and f.owner==people[peer].id then pf=i end end
 local steps={};local function add(i,act,fact)steps[#steps+1]={person=i,act=act,fact=fact}end
 if e.revision==4 or e.revision==5 then
  if e.revision==5 and e.reaction=='decline' and owner==2 then
   add(peer,'project_decline',pf);add(owner,'project_boundary',e.fact);return steps
  end
  if owner==2 then add(peer,'project_invite',pf)end
  add(owner,'project_offer',e.fact)
  if e.reaction=='decline'then
   if owner==1 then add(peer,'project_decline',pf)end
  elseif e.reaction=='limit'then
   add(peer,'project_limit',pf);add(owner,'project_narrow',e.fact)
  elseif e.domain=='company'then
   add(peer,e.reaction=='challenge' and 'project_challenge' or 'project_question',pf)
   add(owner,e.reaction=='challenge' and 'project_repair' or 'project_refine',e.fact)
  else
   local ask={why='project_why',risk='project_risk',confirm='project_confirm',follow='project_follow',challenge='project_challenge'}
   local answer={why='project_reason',risk='project_adapt',confirm='project_narrow',follow='project_refine',challenge='project_refine'}
   add(peer,ask[e.intent],pf)
   if e.revision~=5 or e.intent~='confirm' then add(owner,answer[e.intent],e.fact)end
   if owner==1 and e.depth=='extended'then add(peer,'project_obstacle',pf);add(owner,'project_adapt',e.fact)end
  end
  return steps
 end
 if e.revision==3 and (e.reaction=='question' or e.reaction=='challenge')then
  local ask={why='project_why',risk='project_risk',confirm='project_confirm',follow='project_follow',challenge='project_challenge'}
  local answer={why='project_reason',risk='project_adapt',confirm='project_narrow',follow='project_refine',challenge='project_refine'}
  if owner==2 then add(1,'project_invite',pf)end
  add(owner,'project_offer',e.fact);add(peer,ask[e.intent],pf);add(owner,answer[e.intent],e.fact)
  if owner==1 then
   if e.length==6 then add(peer,'project_obstacle',pf);add(owner,'project_adapt',e.fact)end
   add(peer,'project_understand',pf)
  end
  return steps
 end
 if owner==1 then
  add(1,'project_offer',e.fact);add(2,'project_'..e.reaction,pf)
  if e.revision==2 and e.reaction=='question'then
   -- The person proposing the craft explains it; an interested partner asks
   -- about the next check. Curiosity never turns a learner into an expert.
   steps[2].act='project_follow'
   add(1,'project_refine',e.fact)
   if e.length==6 then add(2,'project_obstacle',pf);add(1,'project_adapt',e.fact)end
   add(2,'project_understand',pf)
   return steps
  end
  if e.reaction~='decline'then
   add(1,e.reaction=='challenge' and 'project_repair' or e.reaction=='limit' and 'project_narrow' or 'project_explain',e.fact)
   add(2,e.length==6 and 'project_follow' or e.reaction=='limit' and 'project_boundary' or 'project_understand',pf)
   if e.length==6 then add(1,'project_refine',e.fact);add(2,'project_understand',pf)end
  end
 else
  add(1,'project_invite',pf);add(2,'project_offer',e.fact)
  if e.reaction~='decline'then
   add(1,'project_'..e.reaction,pf)
   add(2,e.reaction=='challenge' and 'project_repair' or e.reaction=='limit' and 'project_narrow' or 'project_refine',e.fact)
   if e.length==6 then add(1,'project_follow',pf);add(2,'project_refine',e.fact)end
  end
 end
 return steps
end
function X.can_resume(e,scene,fs)
 if not plain(e) or e.schema~=1 or not plain(e.context) or not int(e.issue,1,2)then return false end
 local next=copy(e)
 for i,f in ipairs(fs)do if f.kind=='need' and f.owner==e.context.owner and f.token==e.need_token then
  next.fact=i;return context_valid(next,people_by_id(scene.participants),fs,true)
 end end
 return false
end
function X.plan(scene,fs,seed,stage,voices,tones,previous,recent)
 if stage==2 and not previous then return nil end
 local people=scene.participants;local by_id=people_by_id(people);local e
 if previous then
  if not X.can_resume(previous,scene,fs)then return nil end
  e=copy(previous);e.previous_issue=previous.issue;e.issue=3-e.issue
  for i,f in ipairs(fs)do if f.kind=='need' and f.owner==e.context.owner and f.token==e.need_token then e.fact=i;break end end
 else
  -- A practical need on either side can ground a learning/rest negotiation.
  local order={1,2};if fs[1].kind=='need' and (N.vocabulary(fs[1].token).group=='learning' or N.vocabulary(fs[1].token).group=='rest')then order={2,1}end
  for _,i in ipairs(order)do local f=fs[i]
   if f and f.kind=='need'then local c,domain,m=context(by_id[f.owner],f)
    if c then e={schema=1,domain=domain,context=c,fact=i,need_token=f.token,material=m};break end
   end
  end
  if not e then return nil end
  e.issue=choose_variant(recent,e.domain,'issue',2,seed)
 end
 e.revision=5
 local owner=e.context.owner==people[1].id and 1 or 2;local peer=3-owner
 local peer_need;for _,f in ipairs(fs)do if f.kind=='need' and f.owner==people[peer].id then peer_need=f end end
 local voice=voices[peer] and voices[peer].style
 if tones[peer]=='low' or voice=='reserved' and tones[peer]=='angry'then e.reaction='decline'
  elseif peer_need and peer_need.token=='TakeItEasy' or voice=='considerate' and (tones[owner]=='uneasy' or tones[owner]=='low')then e.reaction='limit'
  elseif tones[peer]=='angry' or tones[peer]=='guarded' or voice=='assertive'then e.reaction='challenge'
  else e.reaction='question'end
 e.length=e.reaction=='decline' and 2 or owner==1 and voice~='reserved' and e.reaction=='question' and tones[peer]=='curious' and (voice=='inquisitive' or peer_need and peer_need.token=='LearnSomething') and 6 or 4
 if voices[owner] and voices[owner].style=='reserved' and voice=='reserved'then e.length=e.reaction=='decline' and 2 or 4 end
 e.intent=e.domain~='company' and intention(e,people,fs) or nil
 e.depth=e.domain~='company' and owner==1 and e.length==6 and (e.intent=='why' or e.intent=='follow') and 'extended' or 'ordinary'
 e.opening=choose_variant(recent,e.domain,'opening',3,seed+1)
 e.closing=choose_variant(recent,e.domain,'closing',2,seed+2)
 if not e.material then e.material=material(people[owner],domains[e.domain].category)end
 e.first_speaker=people[1].id
 local steps=sequence(e,people,fs)
 e.length=#steps
 return {meta=e,steps=steps,closed=stage==2 or e.reaction=='decline' or e.reaction=='limit' or e.intent=='confirm'}
end
local function sentence(text,question)
 text=text:gsub('%s+',' ');return text:sub(1,1):upper()..text:sub(2)..(question and '?' or '.')
end
local function object(e)
 if e.domain=='company' then
  return e.context.token=='BeWithFamily' and 'a short family visit' or e.context.token=='BeWithFriends' and 'a short visit with a friend' or 'a short conversation'
 end
 return domains[e.domain].object
end
function X.render(step,e,tone,fs)
 local d=domains[e.domain];local q=d.issues[e.issue];local act=step.act;local proposal=object(e)
 local quiet=step.style=='reserved';local caring=step.style=='considerate'
 local function question(text,key)
  return sentence(text,true),key
 end
 if e.revision==5 then
  if act=='project_confirm'then
   local f=fs[step.fact]
   return f and f.kind=='need' and f.token=='PracticeSkill' and 'One check would give me enough to practise for now.' or
    "Let's stop there. That's enough to get started.",'project.confirm.scope'
  elseif act=='project_limit'then
   local f=fs[step.fact]
   return f and f.kind=='need' and f.token=='TakeItEasy' and 'I need a little time with no task attached; could the rest wait?' or
    'Could we leave the rest for another time?','project.limit.budget'
  elseif act=='project_narrow' and e.reaction=='limit'then
   if e.domain=='company'then return 'The invitation can wait. I would rather find a time that suits us both.','project.narrow.reason'end
   return 'The rest can wait. I would rather avoid '..q.risk..'.','project.narrow.reason'
  elseif act=='project_boundary' and e.reaction=='decline'then
   return "Fair enough. We'll leave it there.",'project.boundary.defer'
  end
 end
 local function revisit()
  local previous=e.previous_issue and d.issues[e.previous_issue]
  return previous and sentence('We talked about whether to '..previous.action)..' ' or ''
 end
 if e.revision==3 or (e.revision==4 or e.revision==5) and e.domain~='company'then
  if act=='project_why'then return question('Why would you '..q.action,'project.why')end
  if act=='project_reason'then return sentence('That would help avoid '..q.risk),'project.reason'end
  if act=='project_risk'then return question('What would you check next if '..obstacles[e.domain][e.issue][1],'project.risk')end
  if act=='project_confirm'then return question('Just '..q.small..', before taking on anything more','project.confirm')end
  if act=='project_challenge'then return sentence('I would want to '..q.follow..' before going further'),'project.challenge.condition'end
  if act=='project_narrow' and e.domain=='rest'then return sentence('Just '..q.small..', then')..' '..sentence('I would leave another task for later'),'project.narrow.rest'end
  if act=='project_understand' and e.domain=='rest'then return sentence('Then I would leave the next task for after the break'),'project.understand.rest'end
  if act=='project_understand' and step.reply_act=='project_adapt'then return sentence('I would try that before changing anything else, then'),'project.understand.adjustment'end
  if act=='project_understand' and step.reply_act=='project_reason'then return sentence('Then I would '..q.small..' before doing anything more'),'project.understand.reason'end
  if act=='project_understand' and e.intent=='confirm'then return sentence('That is a small enough starting point for me'),'project.understand.confirm'end
  if act=='project_understand' and e.intent=='challenge'then return sentence('Then I would make that check before adding more'),'project.understand.condition'end
 end
 if act=='project_offer'then
  if step.speaker==e.context.owner and e.context.owner~=e.first_speaker then
   return sentence('I would '..q.action),'project.offer.answer'
  end
  if e.revision==2 or e.revision==3 or e.revision==4 or e.revision==5 then
   local approach=sentence('I would '..q.action)
   if step.stage==2 then return revisit()..sentence('For '..q.label..', I would '..q.action),'project.offer.revisit'end
   if quiet then return approach,'project.offer.short'end
   if tone=='uneasy'then return sentence('I would worry about '..q.label)..' '..approach,'project.offer.1'end
   if e.material and e.opening==1 then
    return sentence('If I could choose the material for '..proposal..', I would try '..P.supported(e.material.entry).label)..' '..approach,'project.offer.material'
   end
   if e.opening==1 then return sentence('If I tried '..d.activity..', I would '..q.action),'project.offer.1'end
   if e.opening==2 then return sentence('For '..proposal..', I would '..q.action),'project.offer.2'end
   return sentence('About '..q.label..': I would '..q.action),'project.offer.3'
  end
  local opening
  if step.stage==2 then return revisit()..sentence(q.question,true),'project.offer.revisit'
  elseif quiet then return sentence(q.question,true),'project.offer.short'
  elseif e.opening==1 and (e.domain=='company' or e.domain=='rest')then
   return sentence('I could use '..proposal)..' '..sentence(q.question,true),'project.offer.1'
  elseif tone=='uneasy' then opening='If I tried '..d.activity..', I would worry about '..q.label..'. '..q.question
  elseif e.material and e.opening==1 then
   return sentence('If I could choose the material for '..proposal..', I would try '..P.supported(e.material.entry).label)..' '..sentence(q.question,true),'project.offer.material'
  elseif e.opening==1 then opening='If I tried '..d.activity..', '..q.question
  elseif e.opening==2 then opening='For '..proposal..', '..q.question
  else opening='Here is a question about '..proposal..': '..q.question end
  return sentence(opening,true),step.stage==2 and 'project.offer.revisit' or 'project.offer.'..e.opening
 elseif act=='project_invite'then
  if step.stage==2 then return revisit()..sentence(q.question,true),'project.invite.revisit'end
  if quiet then return sentence(q.question,true),'project.invite.short'end
  if e.revision==5 then
   local subject=(e.domain=='company' or e.domain=='rest') and '' or 'For '..proposal..', '
   return sentence(subject..q.question,true),'project.invite'
  end
  if e.domain=='company' and e.issue==1 then return sentence(q.question,true),'project.invite'end
  local opening=step.stage==2 and 'About that '..(proposal:gsub('^a[n]? ',''))..' idea: ' or
   e.opening==1 and 'If you tried '..d.activity..', ' or e.opening==2 and 'For '..proposal..', ' or 'Suppose you were considering '..proposal..': '
  return sentence(opening..q.question,true),'project.invite'
 elseif act=='project_question'then
  -- Once an action is offered, ask about the next consideration, not the same
  -- either/or choice. The following refinement answers this yes/no question.
  if e.revision==5 and e.domain=='company' then return sentence('Would you '..q.follow,true),'project.question.follow'end
  if e.context.owner~=e.first_speaker then return sentence('Would you '..q.follow,true),'project.question.follow'end
  return sentence('Would you '..q.shortcut..', or '..q.action,true),'project.question'
 elseif act=='project_challenge'then
  if e.revision==2 or (e.revision==4 or e.revision==5) and e.domain=='company'then
   if e.domain=='company'then return question(e.issue==1 and 'What if they had no time to spare' or 'What if they preferred a different time','project.challenge')end
   local lead=step.style=='direct' and 'That leaves another check: ' or 'That would not settle everything. '
   return lead..sentence('Would you '..q.follow..' as well',true),'project.challenge'
  end
  if step.style=='direct'then return sentence('That could leave you with '..q.risk)..' '..sentence('Why take that shortcut',true),'project.challenge.direct'end
  return sentence('If you were to '..q.shortcut..', wouldn\'t you risk '..q.risk,true),'project.challenge'
 elseif act=='project_limit'then
  return sentence('Could we just '..q.small..', without turning it into a whole task',true),'project.limit'
 elseif act=='project_decline'then
  return sentence('I would rather leave '..q.label..' for another time'),'project.decline'
 elseif act=='project_explain'then
  if quiet then return sentence('I would '..q.action),'project.explain.short'end
  if caring then return sentence('You could '..q.action)..' '..sentence('That would be one way to avoid '..q.risk),'project.explain.considerate'end
  if step.style=='expressive'then return sentence('I would '..q.action..' rather than '..q.shortcut)..' '..sentence('That could save us from '..q.risk),'project.explain.expressive'end
  return sentence('I would '..q.action)..' '..sentence('Otherwise, you would risk '..q.risk),'project.explain'
 elseif act=='project_repair'then
  if (e.revision==2 or e.revision==4 or e.revision==5) and e.domain=='company'then
   return sentence(e.issue==1 and 'If they had no time, I would leave the invitation open' or
    'They could suggest another time, or say they would rather not'),'project.repair'
  end
  if e.revision==2 then return sentence('I would '..q.follow)..' '..sentence(q.reason),'project.repair'end
  return sentence('Then I would '..q.action)..' '..sentence(q.reason),'project.repair'
 elseif act=='project_narrow'then
  return sentence('Just '..q.small..', then')..' '..sentence('That would leave the rest of '..d.activity..' for another time'),'project.narrow'
 elseif act=='project_follow'then
  return question((caring and 'Would it help to ' or quiet and 'Would you ' or 'And would you ')..q.follow,'project.follow')
 elseif act=='project_refine'then
  if quiet then return sentence('Yes, before going any further'),'project.refine'end
  if caring then return sentence('That might help; '..q.reason),'project.refine'end
  if step.style=='expressive'then return sentence('I would; '..q.reason),'project.refine'end
  return sentence('Yes; '..q.reason),'project.refine'
 elseif act=='project_obstacle'then
  local o=obstacles[e.domain][e.issue]
  return question((step.style=='inquisitive' and 'How would you change the approach if ' or caring and 'What would you try if ' or 'What if ')..o[1],'project.obstacle')
 elseif act=='project_adapt'then
  local o=obstacles[e.domain][e.issue]
  return sentence((caring and 'You could ' or 'I would ')..o[2]),'project.adapt'
 elseif act=='project_boundary'then return sentence('Only that check, then; I would leave the rest until after a break'),'project.boundary'
 elseif act=='project_understand'then
  if e.revision==2 and e.domain=='company' and step.reply_act=='project_repair'then
   return sentence(quiet and 'Then I would not press' or 'Then there would be no need to press for an answer'),'project.understand.guarded'
  end
  if step.reply_act=='project_adapt'then return sentence('That would make '..q.risk..' less likely'),'project.understand.adjustment'end
  if step.reply_act=='project_repair'then return sentence('I would '..q.follow..', rather than assume the first step was enough'),'project.understand.guarded'end
  if tone=='guarded' or tone=='angry'then return sentence('I would '..q.small..' before trusting the rest'),'project.understand.guarded'end
  if quiet then return sentence('One check at a time, then'),'project.understand.short'end
  if caring then return sentence('You could stop after that check, if you wanted'),'project.understand.considerate'end
  if step.style=='expressive'then return sentence('That would help avoid '..q.risk)..' '..sentence('I would rather catch it at that stage'),'project.understand.expressive'end
  return sentence(e.closing==1 and 'So I would '..q.small..' before committing to the rest' or 'That would help avoid '..q.risk),'project.understand.'..e.closing
 end
end
function X.realization_catalog()
 local out={};for _,k in ipairs{'project.offer.material','project.offer.revisit','project.offer.1','project.offer.2','project.offer.3','project.offer.answer','project.question.follow','project.understand.guarded',
  'project.invite','project.question','project.challenge','project.limit','project.decline','project.explain','project.repair',
  'project.narrow','project.follow','project.refine','project.boundary','project.understand.1','project.understand.2',
  'project.offer.short','project.invite.short','project.invite.revisit','project.explain.short','project.explain.considerate',
  'project.explain.expressive','project.challenge.direct','project.obstacle','project.adapt','project.understand.adjustment','project.understand.short','project.understand.considerate','project.understand.expressive',
  'project.confirm.scope','project.limit.budget','project.narrow.reason','project.boundary.defer','project.why','project.reason','project.risk','project.confirm','project.challenge.condition','project.understand.confirm','project.understand.condition','project.narrow.rest','project.understand.rest','project.understand.reason'}do out[k]=true end;return out
end
function X.valid(m)
 local e=plain(m.procedural) and m.procedural.exchange
 if plain(e) and e.revision==5 and m.procedural.closed~=(m.procedural.stage==2 or e.reaction=='decline' or e.reaction=='limit' or e.intent=='confirm')then return false end
 if not plain(e) or e.schema~=1 or not domains[e.domain] or not int(e.fact,1,#m.procedural.facts) or not int(e.issue,1,2) or
  e.first_speaker~=m.participants[1].id or not int(e.opening,1,3) or not int(e.closing,1,2) or not reactions[e.reaction] or
  ((e.revision==4 or e.revision==5) and not int(e.length,2,5) or e.revision~=4 and e.revision~=5 and e.length~=2 and e.length~=4 and e.length~=6) or
  not context_valid(e,people_by_id(m.participants),m.procedural.facts,false)then return false end
 if e.revision~=nil and e.revision~=2 and e.revision~=3 and e.revision~=4 and e.revision~=5 then return false end
 if m.procedural.generator=='english-rules-2' and e.revision~=2 and e.revision~=3 and e.revision~=4 and e.revision~=5 then return false end
 if e.revision==3 then
  if e.domain=='company' or e.intent~=intention(e,m.participants,m.procedural.facts) or
   e.length==6 and e.intent~='why' and e.intent~='follow'then return false end
 elseif e.revision==4 or e.revision==5 then
  if e.domain=='company' and e.intent~=nil or e.domain~='company' and e.intent~=intention(e,m.participants,m.procedural.facts) or
   (e.depth~='ordinary' and e.depth~='extended') or e.depth=='extended' and
   (e.domain=='company' or e.context.owner~=e.first_speaker or e.reaction~='question' or e.intent~='why' and e.intent~='follow')then return false end
 elseif e.intent~=nil then return false end
 if e.revision==2 or e.revision==3 or e.revision==4 or e.revision==5 then
  if m.procedural.stage==2 then
   if not int(e.previous_issue,1,2) or e.previous_issue==e.issue then return false end
  elseif e.previous_issue~=nil then return false end
 end
 if e.length==6 and (e.reaction~='question' or e.context.owner~=e.first_speaker)then return false end
 local expected=sequence(e,m.participants,m.procedural.facts)
 if #expected~=#m.turns or e.length~=#expected then return false end
 for i,t in ipairs(m.turns)do local s=plain(t) and t.meaning;local v=expected[i]
  if not plain(s) or t.speaker_id~=m.participants[v.person].id or s.act~=v.act or s.fact~=v.fact then return false end
 end
 return true
end
function X.describe(e)
 local d=domains[e.domain];return d and object(e),d and d.issues[e.issue] and d.issues[e.issue].label
end
return X
