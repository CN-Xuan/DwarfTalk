--@ module = true
-- Owned, dated native reports. These are rumours, never omniscient world facts.
local W={SOURCE='native_personal_rumor',MAX_NATIVE=512,MAX_AGE=403200,MAX_FACTS=2,MAX_RESOLVED_REPORTS=8,
 EXPERIENCE_SOURCE='unit_personality.emotions',EXPERIENCE_AGE=8400}
news=W
local function plain(v)return type(v)=='table' and getmetatable(v)==nil end
local function int(v,lo,hi)return type(v)=='number' and v==v and v%1==0 and v>=lo and v<=(hi or 2147483647)end
local function ascii(v)return type(v)=='string' and #v>0 and #v<=160 and not v:find('[^ -~]')end
local function copy(v)if type(v)~='table'then return v end;local o={};for k,x in pairs(v)do o[k]=copy(x)end;return o end
local kinds={
 artifact_in_site={family='artifact',subject='artifact_id',object='site_id',subject_type='artifact',object_type='site',phrase='being at'},
 artifact_in_inventory={family='artifact',subject='artifact_id',object='hist_figure_id',subject_type='artifact',object_type='figure',phrase='being held by'},
 artifact_was_destroyed={family='artifact',subject='artifact_id',subject_type='artifact',phrase='being destroyed'},
 founded={family='settlement',subject='site_id',subject_type='site',phrase='being founded'},
 reclaimed={family='settlement',subject='site_id',subject_type='site',phrase='being reclaimed'},
 invasion={family='conflict',subject='site_id',subject_type='site',phrase='being approached by an army'},
}
local sources={['unit.enemy.rumor_info.events']=true,['historical_figure.info.known_info.rumor_info.events']=true}
local function dated(r,now)
 return int(r.year,0) and int(r.year_tick,0,403199) and r.year*403200+r.year_tick<=now and now-r.year*403200-r.year_tick<=W.MAX_AGE
end
local function identity(r)
 return table.concat({r.token,r.subject_id,r.object_id or -1,r.year,r.year_tick},':')
end
local function description(e)
 local v=kinds[e.token];if not v then return end
 return e.subject_name..' '..v.phrase..(v.object and ' '..e.object_name or '')
end
local function entry(e,now)
 local v=plain(e) and kinds[e.token]
 return v and sources[e.path] and int(e.index,0,W.MAX_NATIVE-1) and e.outmoded==false and dated(e,now) and
  int(e.subject_id,0) and ascii(e.subject_name) and
  (v.object and int(e.object_id,0) and ascii(e.object_name) or not v.object and e.object_id==nil and e.object_name==nil)
end
-- resolve(kind,id) is supplied by the adapter. Native names are translated to
-- English and checked before inclusion; no material decode or world scan.
function W.collect(u,hf,enums,now,resolve,stats)
 if not u or not int(u.id,0) or not int(u.hist_figure_id,0) or hf and hf.id~=u.hist_figure_id or
  not int(now,0,9007199254740991) or type(resolve)~='function'then return end
 stats=stats or {};stats.reads=(stats.reads or 0)+1
 local paths={{'unit.enemy.rumor_info.events',u.enemy and u.enemy.rumor_info and u.enemy.rumor_info.events},
  {'historical_figure.info.known_info.rumor_info.events',hf and hf.info and hf.info.known_info and hf.info.known_info.rumor_info.events}}
 local pool,latest,latest_signature,conflict={},{},{},{}
 for _,p in ipairs(paths)do local list=p[2]
  if list and #list<=W.MAX_NATIVE then for i=0,#list-1 do local r=list[i];stats.entries=(stats.entries or 0)+1
   local token=enums[r.type];local spec=kinds[token];local artifact=type(token)=='string' and token:find('artifact_',1,true)==1
   if int(r.year,0) and int(r.year_tick,0,403199) and r.year*403200+r.year_tick<=now and (spec or artifact)then
    local data=r.data[token=='artifact_was_destroyed' and 'artifact_destroyed' or token]
    local subject=data and data[spec and spec.subject or 'artifact_id'];local key=(artifact and 'artifact:' or spec and spec.family=='conflict' and 'conflict:' or 'site:')..tostring(subject)
    local when=r.year*403200+r.year_tick
    if int(subject,0)then
     local signature=token..':'..tostring(spec and spec.object and data[spec.object] or -1)
     if not latest[key] or when>latest[key]then latest[key]=when;latest_signature[key]=signature;conflict[key]=nil
     elseif when==latest[key] and latest_signature[key]~=signature then conflict[key]=true end
     if spec and enums[token]==r.type and not r.flag.outmoded and dated(r,now)then
      local e={token=token,path=p[1],index=i,outmoded=false,year=r.year,year_tick=r.year_tick,subject_id=subject,
       object_id=spec.object and data[spec.object] or nil}
      if not spec.object or int(e.object_id,0)then pool[#pool+1]={entry=e,key=key,when=when}end
     end
    end
   end
  end elseif list then stats.oversized=(stats.oversized or 0)+1;return nil end
 end
 table.sort(pool,function(a,b)return a.when==b.when and identity(a.entry)<identity(b.entry) or a.when>b.when end)
 local out={source=W.SOURCE,unit_id=u.id,histfig_id=u.hist_figure_id,sampled_tick=now,entries={}};local seen={};local attempts=0
 for _,p in ipairs(pool)do if #out.entries<W.MAX_FACTS and attempts<W.MAX_RESOLVED_REPORTS and p.when==latest[p.key] and not conflict[p.key] and not seen[p.key]then
  seen[p.key]=true;local e=p.entry;local v=kinds[e.token];local ambiguous=false
  for _,other in ipairs(pool)do if other.key==p.key and other.when==p.when and identity(other.entry)~=identity(e)then ambiguous=true;break end end
  if not ambiguous then
   attempts=attempts+1
   e.subject_name=resolve(v.subject_type,e.subject_id)
   if v.object then e.object_name=resolve(v.object_type,e.object_id)end
   if entry(e,now)then out.entries[#out.entries+1]=e end
  end
 end end
 return out
end
function W.facts(p,now)
 local b=p.news;local out={}
 if not plain(b) or b.source~=W.SOURCE or b.unit_id~=p.id or b.histfig_id~=p.histfig_id or not int(p.histfig_id,0) or
  not int(b.sampled_tick,0,now) or not plain(b.entries) or #b.entries>W.MAX_FACTS then return out end
 local seen={};for _,e in ipairs(b.entries)do if entry(e,now) and not seen[identity(e)]then
  seen[identity(e)]=true;out[#out+1]={kind='news',owner=p.id,histfig=p.histfig_id,source=W.SOURCE,category='report',
   token=e.token,target=identity(e),label=description(e),sampled_tick=b.sampled_tick,entry=copy(e)}
 end end
 return out
end
function W.valid(f,p,now,when)
 return plain(f) and f.kind=='news' and f.source==W.SOURCE and p and f.owner==p.id and int(f.histfig,0) and f.histfig==p.histfig_id and
  f.category=='report' and entry(f.entry,when or now) and f.token==f.entry.token and f.target==identity(f.entry) and
  f.label==description(f.entry) and int(f.sampled_tick,0,now) and (not when or f.sampled_tick>=when and f.sampled_tick-when<=1200)
end
function W.date(f)
 return ({'spring','summer','autumn','winter'})[1+math.floor(f.entry.year_tick/100800)]..' of '..f.entry.year
end
function W.question(f)
 return (f.token=='artifact_in_site' or f.token=='artifact_in_inventory') and 'Did it say where it was?' or 'What did the report say?'
end
function W.statement(f)
 local e=f.entry;local date=W.date(f);local prefix='The report from '..date
 if e.token=='invasion'then return prefix..' said an army was marching toward '..e.subject_name..'. I do not know what happened afterward.'end
 if e.token=='artifact_in_site'then return prefix..' placed '..e.subject_name..' at '..e.object_name..'. I do not know if it is still there.'
 elseif e.token=='artifact_in_inventory'then return prefix..' placed '..e.subject_name..' with '..e.object_name..'. I do not know who holds it now.'
 elseif e.token=='artifact_was_destroyed'then return prefix..' said '..e.subject_name..' had been destroyed. I only have the report to go on.'
 end
 return prefix..' said '..e.subject_name..' had been '..(e.token=='founded' and 'founded' or 'reclaimed')..'. I do not know how it has fared since.'
end
function W.response(f)
 if f.token=='invasion'then return 'I hope they had time to prepare. I would want a newer account before assuming how it ended.'end
 if f.token=='artifact_in_site'then return 'I would be curious to hear whether it is still there.'
 elseif f.token=='artifact_in_inventory'then return 'If that is right, I wonder how it came into those hands.'
 elseif f.token=='founded'then return 'If it is still there, I wonder what sort of place it has become.'
 elseif f.token=='reclaimed'then return 'If that is right, I wonder how the place has changed.'end
 return 'I would want to check before repeating that as fact.'
end
-- Revision-2 small talk separates the dated claim from its limits. It never
-- upgrades a personal report into current or universally shared knowledge.
function W.summary(f)
 local e=f.entry;local prefix='The report from '..W.date(f)
 if e.token=='invasion'then return prefix..' said an army was marching toward '..e.subject_name..'.'end
 if e.token=='artifact_in_site'then return prefix..' placed '..e.subject_name..' at '..e.object_name..'.'
 elseif e.token=='artifact_in_inventory'then return prefix..' placed '..e.subject_name..' with '..e.object_name..'.'end
 return prefix..' said '..e.subject_name..' had been '..(e.token=='artifact_was_destroyed' and 'destroyed' or e.token=='founded' and 'founded' or 'reclaimed')..'.'
end
function W.follow_question(f)
 if f.token=='invasion'then return 'Any word from the people there since?'end
 if f.token=='artifact_in_site'then return 'Think it might still be there?'
 elseif f.token=='artifact_in_inventory'then return "Any word on whose hands it's in now?"
 elseif f.token=='artifact_was_destroyed'then return 'Has anyone else said the same?'
 end
 return "Have you heard how they're getting on there?"
end
function W.caution(f)
 if f.token=='invasion'then return "I don't know if the army ever got there."end
 if f.token=='artifact_was_destroyed'then return "I haven't heard anyone else say it was destroyed."end
 return (f.token=='artifact_in_site' and 'It could have moved since.' or f.token=='artifact_in_inventory' and
  'It might be in other hands by now.' or "I don't know how things are there now.")
end
function W.consequence(f)
 if f.token=='invasion'then return 'I hope they had time to prepare.'end
 if f.token=='artifact_in_site' then return "I'll look out for newer word. That saves sending anyone on a wild chase."end
 if f.token=='artifact_in_inventory' then return "If I hear it's changed hands, I'll tell you."end
 if f.token=='artifact_was_destroyed' then return "I'll say that's what you heard, if anyone asks."end
 return "If anyone comes from that way, I'd like to hear how the place looks now."
end
-- Small, owner-specific daily experiences. These supply topics only after a
-- separately verified encounter; a thought alone never creates dialogue.
local daily={
 SleepNoise={label='sleep disturbed by noise',event='sleep disturbed by noise',judgement='unrestful',negative=true,
  account='Noise disturbed my sleep recently. I would rather not have another rest like that.',
  question='Would a quieter place help, or was it a brief interruption',
  answer='I would choose a quieter place if I could; I would rather not have the same interruption again',close='I hope your next rest is quieter'},
 Rain={label='being caught in the rain',event='being caught in the rain',judgement='unpleasant',negative=true,
  account='I was caught in the rain recently. I would rather have stayed dry.',
  question='Would you wait for a drier moment before going out again',
  answer='If I had the choice, I would wait until it was drier',close='I hope the next trip is drier'},
 GoodMeal={label='a recent meal',event='a meal',judgement='good',positive=true,
  question='Would you have that again, or try something different next time',answer='I would happily have it again, though a different meal could be good too',
  close='Now you have given me something to think about before my next meal'},
 SameFood={label='repetitive food',event='the same food again',judgement='tiresome',negative=true,
  question='Would you prefer a familiar meal done differently, or something new',answer='Something different for a change. Even a familiar meal could stand a little variety',close='I hope your next meal brings a change'},
 AteRotten={label='rotten food',event='rotten food',judgement='revolting',negative=true,
  question='Would you be wary of eating the same thing again',answer='I would rather avoid another meal like that',close='I hope your next meal is better'},
 GoodDrink={label='a recent drink',event='a drink',judgement='enjoyable',positive=true,
  question='Would you pick that again, or try a different drink',answer='I would have it again. There may be other drinks I would enjoy too',close='That gives me another possibility to think about'},
 LackTables={label='dining without a table',event='a meal without a table',judgement='uncomfortable',negative=true,
  question='Would somewhere to set the meal down help',answer='Somewhere to set it down would help',close='I hope you find a better place to eat'},
 CrowdedTables={label='crowded dining',event='a meal at a crowded table',judgement='uncomfortable',negative=true,
  question='Would a little more room help',answer='A little more room would be welcome',close='I hope your next meal is less crowded'},
 WatchPerform={label='a recent performance',event='a performance',judgement='enjoyable',positive=true,
  question='Would you go back for another performance, or wait for something different',answer='I would welcome another, though I would be curious about something different too',close='It sounds like something worth making time for'},
}
local positive={HAPPINESS=true,JOY=true,DELIGHT=true,ENJOYMENT=true,PLEASURE=true,SATISFACTION=true,CONTENTMENT=true,INTEREST=true}
local negative={DISGUST=true,REVULSION=true,ANNOYANCE=true,IRRITATION=true,FRUSTRATION=true,DISPLEASURE=true,UNHAPPINESS=true}
local function experience(e,now)
 local v=plain(e) and daily[e.token]
 return v and int(e.index,0,W.MAX_NATIVE-1) and e.path==W.EXPERIENCE_SOURCE and
  int(e.year,0) and int(e.year_tick,0,403199) and e.year*403200+e.year_tick<=now and
  now-e.year*403200-e.year_tick<=W.EXPERIENCE_AGE and e.remembered==false and
  int(e.subthought,-2147483648) and int(e.severity,-2147483648) and
  (v.positive and positive[e.emotion] or v.negative and negative[e.emotion])
end
local function experience_id(e)return table.concat({e.token,e.emotion,e.year,e.year_tick,e.subthought,e.severity},':')end
function W.is_daily_thought(token) return daily[token]~=nil end
function W.collect_experiences(u,thoughts,emotions,now,stats,indices)
 local status=u and u.status;local soul=status and status.current_soul
 local p=soul and soul.personality
 if not u or not int(u.id,0) or not int(u.hist_figure_id,0) or not int(now,0,9007199254740991) or not p then return end
 local native=p.emotions
 if not native or not thoughts or not emotions then return end
 stats=stats or {};stats.experience_reads=(stats.experience_reads or 0)+1
 if #native>W.MAX_NATIVE then stats.experience_oversized=(stats.experience_oversized or 0)+1;return end
 local rows={};local tokens={}
 -- Count every screened entry as before. In an indexed capture social.lua
 -- has already checked each thought and kept the original vector positions.
 if #native>0 then stats.experience_entries=(stats.experience_entries or 0)+#native end
 for n=1,indices and #indices or #native do
  local i=indices and indices[n] or n-1
  local e=native[i]
  local thought=e.thought;local token=tokens[thought]
  if token==nil then
   token=thoughts[thought] or false
   if thought~=nil and thought==thought then tokens[thought]=token end
  end
  if daily[token] and thoughts[token]==thought then
   local year,tick=e.year,e.year_tick
   if int(year,0) and int(tick,0,403199) and year*403200+tick<=now and now-year*403200-tick<=W.EXPERIENCE_AGE then
    local kind=e.type;local emotion=emotions[kind];local flags=e.flags
    if type(emotion)=='string' and flags and emotions[emotion]==kind and
     not (flags.remembered_shortterm or flags.remembered_longterm or flags.remembered_reflected_on)then
     local row={token=token,emotion=emotion,index=i,path=W.EXPERIENCE_SOURCE,
      year=year,year_tick=tick,subthought=e.subthought,severity=e.severity,remembered=false}
     if experience(row,now)then rows[#rows+1]=row end
    end
   end
  end
 end
 table.sort(rows,function(a,b)local x,y=a.year*403200+a.year_tick,b.year*403200+b.year_tick
  return x==y and experience_id(a)<experience_id(b) or x>y end)
 local out={source=W.EXPERIENCE_SOURCE,unit_id=u.id,histfig_id=u.hist_figure_id,sampled_tick=now,entries={}};local seen={}
 for _,e in ipairs(rows)do if not seen[e.token] and #out.entries<2 then seen[e.token]=true;out.entries[#out.entries+1]=e end end
 return out
end
function W.experience_facts(p,now)
 local b=p.experiences;local out={}
 if not plain(b) or b.source~=W.EXPERIENCE_SOURCE or b.unit_id~=p.id or not int(p.histfig_id,0) or b.histfig_id~=p.histfig_id or
  not int(b.sampled_tick,0,now) or not plain(b.entries) or #b.entries>2 then return out end
 local seen={};for _,e in ipairs(b.entries)do if experience(e,now) and not seen[e.token]then
  seen[e.token]=true;out[#out+1]={kind='experience',source=W.EXPERIENCE_SOURCE,owner=p.id,histfig=p.histfig_id,
   token=e.token,target=experience_id(e),category='daily',label=daily[e.token].label,sampled_tick=b.sampled_tick,entry=copy(e)}
 end end;return out
end
function W.experience_valid(f,p,now,when)
 return plain(f) and f.kind=='experience' and f.source==W.EXPERIENCE_SOURCE and p and f.owner==p.id and int(f.histfig,0) and f.histfig==p.histfig_id and
  experience(f.entry,when or now) and f.token==f.entry.token and f.target==experience_id(f.entry) and f.category=='daily' and f.label==daily[f.token].label and
  int(f.sampled_tick,0,now) and (not when or f.sampled_tick>=when and f.sampled_tick-when<=1200)
end
function W.experience_vocabulary(f)return copy(daily[f.token])end
return W
