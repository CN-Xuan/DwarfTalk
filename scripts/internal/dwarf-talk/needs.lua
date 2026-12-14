--@ module = true
-- Read-only, bounded native needs and semantic vocabulary. No trigger or IO.
local N={SOURCE='unit.status.current_soul.personality.needs',MAX_NATIVE=128}
needs=N
local function plain(t)return type(t)=='table' and getmetatable(t)==nil end
local function int(n,a,b)return type(n)=='number' and n==n and n%1==0 and n>=a and n<=(b or 2147483647)end
local function copy(v)if type(v)~='table'then return v end;local r={};for k,x in pairs(v)do r[k]=copy(x)end;return r end
local catalog={
 Socialize={label='social company',goal='spend some time talking',step='a short conversation',group='company'},
 BeWithFriends={label='time with friends',goal='spend some time with friends',step='a quiet moment with a friend',group='company'},
 BeWithFamily={label='family company',goal='spend some time with family',step='a quiet family moment',group='company'},
 CraftObject={label='making an object',goal='make something with my own hands',step='one small piece',group='making'},
 PracticeSkill={label='practising a skill',goal='put a skill into practice',step='one careful attempt',group='making'},
 LearnSomething={label='learning something',goal='learn something new',step='one question I can work through',group='learning'},
 BeCreative={label='creative expression',goal='try an idea of my own',step='one small experiment',group='making'},
 TakeItEasy={label='taking a break',goal='take things easy for a while',step='a short break',group='rest'},
}
-- Bounded motives and limits for a later exchange; not reports of completion.
local followups={
 Socialize={'a little back-and-forth','doing all the talking','room for the other person to choose the subject'},
 BeWithFriends={'time to hear how a friend is getting on','turning the visit into another demand','the timing open for my friend to choose'},
 BeWithFamily={'a little time together','planning every moment for everyone','room for everyone to suggest something'},
 CraftObject={'one piece that fits its intended use','adding more details than the piece needs','extra decoration until the basic shape works'},
 PracticeSkill={'one part I can repeat carefully','rushing straight to a harder attempt','a harder variation for another attempt'},
 LearnSomething={'one question I can explain in my own words','collecting answers I do not understand','the next question until I can explain this one'},
 BeCreative={'room to change one part of the idea','trying to settle every detail at once','the other changes for a separate experiment'},
 TakeItEasy={'time with no task attached','filling it with different work','the next errand until after the break'},
}
for token,v in pairs(followups)do catalog[token].aim=v[1];catalog[token].pitfall=v[2];catalog[token].limit=v[3]end
local signs={
 Socialize='room for the other person to choose where the conversation went',
 BeWithFriends="a visit that fit my friend's timing, rather than an interruption",
 BeWithFamily='a chance for each family member to suggest something',
 CraftObject='a basic shape that suited the intended use before any decoration',
 PracticeSkill='one part I could repeat carefully before attempting a harder variation',
 LearnSomething='a reason I could explain without simply repeating an answer',
 BeCreative='one change that made the central idea clearer',
 TakeItEasy='a break with no errand taking its place',
}
for token,sign in pairs(signs)do catalog[token].sign=sign end
function N.catalog()return copy(catalog)end
function N.vocabulary(token)return catalog[token] and copy(catalog[token])end
function N.state(focus)
 if not int(focus,-2147483648) or focus>-1000 then return nil end
 return focus<=-100000 and 'badly_distracted' or focus<=-10000 and 'distracted' or 'unfocused'
end
local function entry(e)
 return plain(e) and catalog[e.token] and int(e.id,0) and int(e.index,0,N.MAX_NATIVE-1) and
  int(e.focus_level,-2147483648) and int(e.need_level,0,1000)
end
function N.collect(u,enums,now,stats,lookup)
 stats=stats or {};stats.reads=(stats.reads or 0)+1
 if not u or not enums or not int(now,0,9007199254740991) or not int(u.id,0) or not int(u.hist_figure_id,0) then return nil end
 local list,offset=nil,0
 if type(lookup)=='function' then
  local ok,s=pcall(lookup,u.id)
  if ok and plain(s) and s.unit_id==u.id and s.histfig_id==u.hist_figure_id and
      plain(s.entries) and #s.entries<=N.MAX_NATIVE then
   local valid=true
   for i=1,#s.entries do
    local e=s.entries[i]
    if not plain(e) or e.index~=i-1 or not int(e.id,0) or enums[e.id]~=e.token or
       not int(e.focus_level,-2147483648) or not int(e.need_level,0,1000) then valid=false;break end
   end
   if valid then list,offset=s.entries,1;stats.shared=(stats.shared or 0)+1 end
  end
 end
 if not list then
  local soul=u.status and u.status.current_soul
  list=soul and soul.personality and soul.personality.needs
 end
 if not list then return nil end
 if #list>N.MAX_NATIVE then stats.oversized=(stats.oversized or 0)+1;return nil end
 local collected,counts={},{}
 for i=0,#list-1 do local n=list[i+offset]
  stats.entries=(stats.entries or 0)+1
  local token=int(n.id,0) and enums[n.id] or nil
  if catalog[token] and enums[token]==n.id then
   counts[token]=(counts[token] or 0)+1
   local e={token=token,id=n.id,index=i,focus_level=n.focus_level,need_level=n.need_level}
   if entry(e)then collected[token]=e end
  end
 end
 local out={source=N.SOURCE,unit_id=u.id,histfig_id=u.hist_figure_id,sampled_tick=now,entries={}}
 for token,e in pairs(collected)do if counts[token]==1 then out.entries[#out.entries+1]=e end end
 table.sort(out.entries,function(a,b)return a.index<b.index end)
 return out
end
function N.facts(p,now)
 local bundle=p and p.needs;local out={}
 if not plain(bundle) or bundle.source~=N.SOURCE or bundle.unit_id~=p.id or bundle.histfig_id~=p.histfig_id or
  not int(p.histfig_id,0) or not int(bundle.sampled_tick,0,now) or not plain(bundle.entries) or #bundle.entries>8 then return out end
 local counts={};for _,e in ipairs(bundle.entries)do if entry(e)then counts[e.token]=(counts[e.token] or 0)+1 end end
 for _,e in ipairs(bundle.entries)do if entry(e) and counts[e.token]==1 and e.need_level>0 and N.state(e.focus_level)then
  local v=catalog[e.token]
  out[#out+1]={kind='need',owner=p.id,histfig=p.histfig_id,source=N.SOURCE,token=e.token,
   label=v.label,category='need',sampled_tick=bundle.sampled_tick,state=N.state(e.focus_level),entry=copy(e)}
 end end
 return out
end
function N.valid(f,p,now,when)
 if plain(f) and f.occupation_context~=nil then
  local c=f.occupation_context;local o=p and p.occupation
  if not plain(c) or c.source~='unit.profession' or not plain(o) or o.source~=c.source or not int(c.profession_id,0) or
   not ((c.token==o.profession and c.profession_id==o.profession_id) or (c.token==o.profession2 and c.profession_id==o.profession2_id))then return false end
 end
 return plain(f) and p and f.kind=='need' and f.owner==p.id and f.histfig==p.histfig_id and int(f.histfig,0) and
  f.source==N.SOURCE and entry(f.entry) and f.token==f.entry.token and f.category=='need' and
  f.label==catalog[f.token].label and f.entry.need_level>0 and N.state(f.entry.focus_level)~=nil and
  f.state==N.state(f.entry.focus_level) and int(f.sampled_tick,0,now) and
  (when==nil or f.sampled_tick>=when and f.sampled_tick-when<=1200)
end
function N.relation(a,b)
 local x,y=catalog[a.token],catalog[b.token];if not x or not y or a.owner==b.owner then return nil end
 if a.token==b.token then
  return x.group=='company' and 'company' or x.group=='rest' and 'shared_rest' or x.group=='learning' and 'shared_learning' or 'shared_goal'
 end
 if x.group=='rest' or y.group=='rest'then return 'different_pace' end
 if x.group=='learning' and y.group=='making' or y.group=='learning' and x.group=='making'then return 'learn_together'end
 if x.group=='making' and y.group=='making'then return 'try_small'end
 if x.group=='company' and y.group=='company'then return 'company'end
end
-- Selection-only use of bounded recent/queued hints. They never become memory.
function N.choose(list,recent,seed)
 local seen,subjects={},{}
 for i=1,math.min(#(recent or {}),32)do local batch={};local fs=recent[i].procedural_facts or {}
  for k=1,math.min(#fs,3)do local used=fs[k]
   if used.kind=='need'then seen[used.owner..':'..used.token]=true;batch[used.token]=true end
  end
  for token in pairs(batch)do subjects[token]=(subjects[token] or 0)+1 end
 end
 local best,rank
 for _,f in ipairs(list)do
  local repeated=seen[f.owner..':'..f.token]
  if not repeated then
   local score=(f.state=='badly_distracted' and 3 or f.state=='distracted' and 2 or 1)*1000+math.min(f.entry.need_level,100)
   score=score-(subjects[f.token] or 0)*1500
   -- Stable, bounded tie-breaking; native vector order does not decide alone.
   score=score+((seed+f.owner+f.entry.id*31)%97)/100
   if not rank or score>rank then best=f;rank=score end
  end
 end
 return best
end
-- A changed focus is evidence about attention, never proof of a completed act.
function N.resolution(p,old,now)
 local b=p and p.needs
 local prior=plain(old) and (old.kind=='need_resolution' and old.prior_focus or plain(old.entry) and old.entry.focus_level)
 if not p or not plain(old) or not catalog[old.token] or old.owner~=p.id or old.histfig~=p.histfig_id or not N.state(prior) or
  not plain(b) or b.source~=N.SOURCE or b.unit_id~=p.id or b.histfig_id~=p.histfig_id or not int(b.sampled_tick,0,now) or
  not plain(b.entries) or #b.entries>8 then return end
 local found
 for _,e in ipairs(b.entries)do if entry(e) and e.token==old.token then if found then return end;found=e end end
 if not found or found.need_level<=0 or found.focus_level<=-1000 then return end
 return {kind='need_resolution',source=N.SOURCE,owner=p.id,histfig=p.histfig_id,token=old.token,target=old.token,
  category='need_resolution',label=catalog[old.token].label,state='eased',prior_focus=prior,sampled_tick=b.sampled_tick,entry=copy(found)}
end
function N.resolution_valid(f,p,now,when)
 return plain(f) and p and f.kind=='need_resolution' and f.owner==p.id and f.histfig==p.histfig_id and int(f.histfig,0) and
  f.source==N.SOURCE and entry(f.entry) and f.token==f.entry.token and f.target==f.token and f.category=='need_resolution' and
  f.label==catalog[f.token].label and f.state=='eased' and N.state(f.prior_focus)~=nil and f.entry.focus_level>-1000 and f.entry.need_level>0 and
  int(f.sampled_tick,0,now) and (not when or f.sampled_tick>=when and f.sampled_tick-when<=1200)
end
N.desire_acts={desire_open=true,desire_state=true,desire_question=true,desire_answer=true,desire_risk=true,desire_adjust=true,
 desire_offer=true,desire_boundary=true,desire_brief=true,desire_eased=true,desire_pause=true,desire_follow_question=true,desire_follow_answer=true}
function N.desire_plan(scene,fs,stage,voices,tones,paused)
 local f=fs[1];local owner=f.owner==scene.participants[1].id and 1 or 2;local peer=3-owner
 local voice=voices[peer] and voices[peer].style;local second=fs[2] and fs[2].kind=='need' and fs[2].owner~=f.owner and fs[2] or nil
 local mode=f.kind=='need_resolution' and 'eased' or paused and 'pause' or
  (tones[peer]=='low' or tones[peer]=='angry' or tones[peer]=='guarded' or voices[owner] and voices[owner].style=='reserved' and voice=='reserved') and 'brief' or
  (f.token=='TakeItEasy' or second and second.token=='TakeItEasy' or voice=='assertive' or voice=='considerate' and (tones[owner]=='low' or tones[owner]=='uneasy')) and 'space' or
  stage==2 and 'follow' or
  second and (second.token==f.token and 'shared' or 'contrast') or
  (voice=='inquisitive' or tones[peer]=='curious') and 'consider' or 'share'
 return {schema=1,owner=f.owner,token=f.token,mode=mode,paused_method=paused,progress=mode=='follow' and 'evaluate' or nil,
  partner=mode=='space' and f.token~='TakeItEasy' and second and second.token=='TakeItEasy' and second.token or nil}
end
function N.desire_steps(owner,c)
 local peer=3-owner;local out={};local function add(i,act,fact)out[#out+1]={i,act,fact or 1}end
 if c.mode=='eased'then
  if owner==1 then add(owner,'desire_eased');add(peer,'desire_brief')else add(peer,'desire_open');add(owner,'desire_eased')end
 elseif c.mode=='brief'then
  if owner==1 then add(owner,'desire_state');add(peer,'desire_brief')else add(peer,'desire_brief');add(owner,'desire_state')end
 elseif c.mode=='pause'then
  if owner==2 then add(peer,'desire_open')end;add(owner,'desire_pause');add(peer,'desire_brief')
 elseif c.mode=='shared' or c.mode=='contrast'then
  add(1,'desire_state',owner==1 and 1 or 2);add(2,'desire_state',owner==1 and 2 or 1)
  add(1,'desire_offer',owner==1 and 1 or 2);add(2,'desire_boundary',owner==1 and 2 or 1)
 elseif c.mode=='space' and c.partner then
  if owner==2 then add(peer,'desire_state',2)end
  add(owner,'desire_state');add(peer,owner==1 and 'desire_state' or 'desire_question',owner==1 and 2 or 1);add(owner,'desire_boundary')
 elseif c.mode=='follow'then
  if owner==2 then add(peer,'desire_open')end
  add(owner,'desire_state');add(peer,c.progress=='evaluate' and 'desire_follow_question' or 'desire_question');add(owner,c.progress=='evaluate' and 'desire_follow_answer' or 'desire_boundary')
 else
  if owner==2 then add(peer,'desire_open')end;add(owner,'desire_state');add(peer,'desire_question')
  add(owner,c.mode=='space' and 'desire_boundary' or 'desire_answer')
  if c.mode=='consider' and owner==1 then add(peer,'desire_risk');add(owner,'desire_adjust')end
 end
 return out
end
function N.desire_closed(c,stage)return stage==2 or c.mode=='brief' or c.mode=='space' or c.mode=='eased' or c.mode=='pause'end
function N.desire_render(step,fs,c,stage)
 local f=fs[step.fact];local v=catalog[f.token];local act=step.act
 local intro=stage==2 and not step.reply_to and 'We spoke about '..fs[1].label..' last time. ' or ''
 local line
 if act=='desire_open'then line=c.mode=='eased' and 'Is '..f.label..' still on your mind?' or 'Would you like to talk about '..f.label..'?'
 elseif act=='desire_state'then
  if c.mode=='shared' and step.reply_act=='desire_state' then
   line='I do too. For me, it is about '..v.aim..', without '..v.pitfall..'.'
  else line=(f.state=='badly_distracted' or f.state=='distracted') and 'I keep wanting to '..v.goal..'.' or 'I would like to '..v.goal..'.'end
 elseif act=='desire_question'then line=c.mode=='space' and 'Could we keep a little time free, without filling it with more work?' or
  c.mode=='follow' and 'What would you leave for later if you made time for that?' or 'What part of '..f.label..' would matter most to you?'
 elseif act=='desire_answer'then line='I would want '..v.aim..', without '..v.pitfall..'.'
 elseif act=='desire_risk'then line=stage==2 and 'What would you change if that started to feel like another obligation?' or 'What if it started to feel like another obligation?'
 elseif act=='desire_adjust'then line='I could keep it to '..v.step..', and leave '..v.limit..'.'
 elseif act=='desire_offer'then
  local relation=fs[2] and N.relation(fs[1],fs[2])
  line=relation=='learn_together' and 'We could choose a small thing to try and talk through the questions together.' or
   c.mode=='shared' and 'We could each make a little room for that, without fixing everything now.' or 'We could leave each other room to choose what to spend time on.'
 elseif act=='desire_boundary'then line='For myself, I would leave '..v.limit..'.'
 elseif act=='desire_brief'then line=c.mode=='eased' and 'Then we can leave it there for now.' or c.mode=='pause' and 'We can leave that idea for another time.' or 'I can only give this a moment just now.'
 elseif act=='desire_eased'then line='It is not pulling at my attention as much now. I can leave it for a while.'
 elseif act=='desire_pause'then line='I would rather set that earlier idea aside for now.'end
 if act=='desire_follow_question'then line='What would tell you it had been time well spent?'
 elseif act=='desire_follow_answer'then line='I would look for '..v.sign..'.'end
 return intro..assert(line),'desire.'..act:sub(8)
end
function N.desire_keys()local out={};for act in pairs(N.desire_acts)do out['desire.'..act:sub(8)]=true end;return out end
function N.desire_valid(m,D)
 local c=m.procedural.desire;local fs=m.procedural.facts;local f=fs[1]
 if not plain(c) or m.procedural.casual or m.procedural.exchange or m.procedural.learning or m.procedural.attempt or
  c.schema~=1 or c.owner~=f.owner or c.token~=f.token or (f.kind~='need' and f.kind~='need_resolution')then return false end
 local people=m.participants;local tones,voices={},{}
 -- Participants keep the exact native emotion. Tone is supplied by the
 -- shared semantic mapping, not inferred from turn position or spelling.
 if not D then return false end
 for i,p in ipairs(people)do tones[i]=D.emotion_tones[p.emotion];voices[i]=D.voice_style(p,tones[i])end
 local expected=N.desire_plan(m,fs,m.procedural.stage,voices,tones,c.paused_method)
 -- Earlier development journals keep their already displayed deferral exchange.
 if c.mode=='follow' and c.progress==nil then expected.progress=nil end
 if c.paused_method~=nil and (m.procedural.stage~=2 or c.paused_method~='learning' and c.paused_method~='practice')then return false end
 for k,v in pairs(expected)do if c[k]~=v then return false end end;for k in pairs(c)do if expected[k]==nil then return false end end
 if (f.kind=='need_resolution')~=(c.mode=='eased') or c.mode=='eased' and m.procedural.stage~=2 then return false end
 if (c.mode=='shared' or c.mode=='contrast' or c.partner) then
  if #fs~=2 or fs[2].kind~='need' or fs[2].owner==f.owner then return false end
 elseif #fs~=1 then return false end
 if m.procedural.closed~=N.desire_closed(c,m.procedural.stage)then return false end
 local owner=f.owner==people[1].id and 1 or 2;local steps=N.desire_steps(owner,c)
 if #m.turns~=#steps then return false end
 for i,s in ipairs(steps)do local t=m.turns[i];local a=t.meaning
  if not a or t.speaker_id~=people[s[1]].id or a.act~=s[2] or a.fact~=s[3] or a.realization_key~='desire.'..s[2]:sub(8)then return false end
  if (s[2]=='desire_state' or s[2]=='desire_answer' or s[2]=='desire_boundary' or s[2]=='desire_adjust' or s[2]=='desire_eased' or s[2]=='desire_pause' or s[2]=='desire_follow_answer') and fs[s[3]].owner~=t.speaker_id then return false end
 end
 return true
end
return N
