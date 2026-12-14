-- Drive the real collector and optional adapter against changing native data.
local file=debug.getinfo(1,'S').source:sub(2):gsub('\\','/')
local root=file:match('^(.*)/tests/[^/]+$') or '..'
local F=assert(loadfile(root..'/tests/SocialFixture.lua'))()
local social,f,defs,modules=F.fixture('scripts/internal/dwarf-talk/social.lua',8)
local news=assert(loadfile(root..'/scripts/internal/dwarf-talk/news.lua'))()
modules.news.is_daily_thought=news.is_daily_thought
modules.news.collect_experiences=news.collect_experiences
modules.news.MAX_NATIVE=news.MAX_NATIVE
-- DFHack vectors start at zero, and a replacement can keep the same length.
for id=1,2 do
    local vector=f.units[id].status.current_soul.personality.emotions
    local length=#vector
    for i=0,length-1 do vector[i]=vector[i+1] end
    vector[length]=nil
    setmetatable(vector,{__len=function()return length end,__ipairs=function(v)
        return function(_,i) if i+1<length then return i+1,v[i+1] end end,v,-1
    end})
end
local vector=f.units[1].status.current_soul.personality.emotions
defs.emotion_type.HAPPINESS=0
f.tokens[5]='GoodMeal'
rawset(defs.unit_thought_type,'GoodMeal',5)
vector[0].thought=5
local callbacks,features,services={},{},{}
local enabled,fail=true,nil
local m={id='dwarf_talk'}
function m:feature(key,_,read) features[key]=read end
function m:removeFeature(key) features[key]=nil end
function m:enabled(key) return features[key]() end
function m:provide(key,fn) services[key]=fn end
function m:withdraw(key) services[key]=nil end
function m:on(event,key,fn)
    assert((key=='collector' or key=='dialogues' and event=='interaction.end') and not callbacks[event])
    if event==fail then error('partial subscription') end
    callbacks[event]=fn
end
function m:off(event,key) assert(key=='collector' or key=='dialogues');callbacks[event]=nil end
function m:isListening(event,key) return key=='collector' and callbacks[event]~=nil end
function m:unitsWithState()
    if fail=='roster' then error('unavailable') end
    local rows={}
    for i=1,7 do rows[i]={id=i} end -- resident 8 is not covered
    return rows
end
local aw={API=1,COOP_API=1,SOCIAL_API=1,VERSION='1.2.0',register=function()end,tryMod=function()return m end}
local env=setmetatable({dfhack={},reqscript=function()return aw end},{__index=_G})
assert(loadfile(root..'/scripts/internal/dwarf-talk/anvilweave.lua','t',env))()
local host={config={},state={model={history={}}},unread_count=function()return 0 end,
    isEnabled=function()return enabled end}
local b=env.new(host,'0.79.0-alpha.1')
local function compare(a,c,path)
    assert(type(a)==type(c),path)
    if type(a)~='table' then assert(a==c,path);return end
    for k,v in pairs(a) do compare(v,c[k],path..'.'..k) end
    for k in pairs(c) do assert(a[k]~=nil,path..'.'..k) end
end
local captures=0
local function capture(tick,full,force,world)
    defs.global.cur_year_tick=tick
    local p=assert(b.prepare(world or 'mock-scan-world',105*403200+tick,force))
    assert((not not p.full)==full)
    local got=social.capture{active_moods=true,contact_candidates=true,news=true,event_scan=p}
    compare(got,social.capture{active_moods=true,contact_candidates=true,news=true},'snapshot')
    p.commit()
    captures=captures+1
    return p,got
end
b.connect(true)
assert(b.status().social=='active' and services.status().social==nil)
assert(capture(1000,true).action_skips==0)
local clean,initial=capture(1010,false)
assert(clean.action_skips==7 and clean.experience_skips>0)
assert(initial.scenes[6].participants[1].experiences.entries[1].index==0)
vector[0].thought=0
local function moods(id) return f.units[id].status.current_soul.personality.emotions end
moods(4)[1].thought=1
callbacks['unit.talk.start']{unit_id=5,target_id=4}
local dirty,snap=capture(1020,false)
assert(dirty.action_skips==5 and #snap.emotions[4]==1)
assert(#snap.scenes[6].participants[1].experiences.entries==0)
moods(4)[1].thought=0 -- no callback, a previous positive must be rescanned
moods(8)[1].thought=1 -- uncovered
moods(3)[1].thought=1 -- teaching participant
moods(6)[31]=moods(3)[1] -- count changed
local _,updated=capture(1030,false)
assert(#updated.emotions[4]==0 and #updated.emotions[8]==1 and #updated.emotions[6]==1)
f.units[5].hist_figure_id=1006
moods(5)[1].thought=1
local _,replaced=capture(1040,false)
assert(#replaced.emotions[5]==1)
local saved=callbacks['unit.emotion.new']
for _,name in ipairs{'unit.talk.stop','unit.social.start','unit.social.change','unit.social.stop',
        'unit.emotion.new','unit.stress.category'} do callbacks[name]{unit_id=7} end
moods(7)[1].thought=1
assert(capture(1050,false).dirty[7] and b.status().events==7)
-- A newly opened conversation must be inspected before the next shared poll.
local events=defs.global.world.activities.all[1].events
events[#events+1]={event_id=7,flags={},getType=function()return 3 end,
    participants={{unit_id=4}},spec_flag={monologue=false}}
moods(4)[1].thought=1
assert(capture(1060,false).action_skips==6)
events[#events]=nil
moods(4)[1].thought=0
capture(1070,false)
moods(4)[1].thought=1 -- same length, no signal, before the refresh boundary
local _,early=capture(1080,false)
assert(#early.emotions[4]==1)
capture(1120,true)
capture(1121,true,true)
capture(1122,true,false,'another-world')
capture(1000,true,false,'another-world')
assert(b.status().scans==captures and b.status().resyncs==5)
enabled=false;b.sync()
assert(b.status().social=='idle' and not next(callbacks) and not b.prepare('x',1))
enabled=true;b.sync()
saved{unit_id=5}
assert(b.status().events==0 and capture(1000,true).dirty[5]==nil)
callbacks['unit.social.change']=nil
assert(not b.prepare('x',2) and b.status().social=='unavailable' and not next(callbacks))
assert(services.status().enabled)
fail='unit.social.stop';b.connect(true)
assert(not next(callbacks) and b.status().connected and b.status().social=='unavailable')
fail='roster';b.connect(true)
assert(not b.prepare('x',3) and not next(callbacks) and services.status().enabled)
fail=nil;b.connect(true)
features.auto_start=nil
assert(not b.prepare('x',4) and not next(callbacks) and not b.status().connected)
aw.SOCIAL_API=2;b.connect(true)
assert(not next(callbacks) and b.status().social=='standalone' and b.status().connected)
aw.SOCIAL_API=1;b.connect(true)
assert(not b.status().relationships and not b.relationship(1,2))
aw.RELATIONSHIP_API=1;b.connect(true)
assert(not b.status().relationships)
function m:relationship(a,c)
    assert(a==1 and c==2)
    if fail then error('unavailable') end
    return {source_id=a,unit_id=c}
end
aw.RELATIONSHIP_API=2;b.connect(true)
assert(not b.status().relationships and not b.relationship(1,2))
aw.RELATIONSHIP_API=1;b.connect(true)
assert(b.status().relationships and b.relationship(1,2).unit_id==2)
fail='relationships'
assert(not b.relationship(1,2) and b.status().relationship_errors==1)
assert(b.status().relationship_queries==2 and b.status().social=='active' and b.prepare('x',1))
fail=nil
function m:emit(name,event) assert(name=='dialogue.delivered' and not event.evidence) end
b.delivered{template_id='procedural-everyday-bond',preview=true}
assert(b.status().bond_dialogues==0)
b.delivered{template_id='procedural-everyday-bond'}
assert(b.status().bond_dialogues==1)
assert(not b.status().memory and not b.prior(1,2))
local events,records=0,{}
function m:emit(_,event)
    assert(not event.memory and not event.turns)
    events=events+1
end
function m:unit(id)return {hist_figure_id=10+id}end
function m:remember(id,kind,opts)
    if fail then error('write error') end
    local r={actor_id=id,kind=kind,opts=opts}
    records[#records+1]=r
    return r,true
end
function m:memories(id,opts)
    if fail then error('read error') end
    assert(id==1 and opts.source=='dwarf_talk' and opts.other==2 and opts.limit==1)
    return records
end
aw.MEMORY_API=1;b.connect(true)
assert(b.status().memory)
local msg={serial=1,year=20,year_tick=140,verified=true,kind='chat',procedural={},
    participants={{id=1,histfig_id=11},{id=2,histfig_id=12}},turns={{speaker_id=2,text='private'}}}
msg.preview=true;b.delivered(msg);assert(events==0 and #records==0)
msg.preview=nil;b.delivered(msg)
local r=assert(b.prior(1,2))
assert(r.kind=='chat' and r.actor_id==2 and r.opts.other==1 and r.opts.tag=='conversation')
assert(r.opts.year==20 and r.opts.year_tick==140 and not r.opts.text and not r.opts.serial)
msg.kind='comfort';msg.procedural.support={mode='support'};b.delivered(msg)
assert(records[2].actor_id==2 and records[2].kind=='support' and records[2].opts.other==1)
msg.procedural.support.mode='complaint';b.delivered(msg)
assert(records[3].actor_id==1 and records[3].kind=='complaint')
msg.participants[2].histfig_id=13;b.delivered(msg);msg.participants[2].histfig_id=12
msg.turns[1].ai_text='private';b.delivered(msg);msg.turns[1].ai_text=nil
host.config.ai={fortress='api'};b.delivered(msg);host.config.ai=nil
assert(#records==3 and b.status().memory_writes==3)
fail='memory';b.delivered(msg);assert(not b.prior(1,2))
assert(b.status().memory_errors==2 and b.status().social=='active' and events==7)
fail=nil
assert(not b.shared_room(1,2) and not b.status().spatial)
function m:sharedRoom(a,c,radius)
    if fail then error('room failure') end
    assert(a==1 and c==2 and radius==5)
    return {location='TEMPLE'}
end
aw.SPATIAL_API=1;b.connect(true)
assert(b.status().spatial and b.shared_room(1,2).location=='TEMPLE')
fail=true
assert(not b.shared_room(1,2) and b.status().room_errors==1 and b.status().room_queries==2)
assert(b.status().social=='active')
fail=nil
msg.template_id='procedural-everyday-place'
b.delivered(msg)
assert(b.status().place_dialogues==1)
assert(not b.needs(1) and not b.status().needs)
env.df={global={world={frame_counter=42}}}
function m:needs(id)
    if fail then error('optional lookup') end
    return {unit_id=id,histfig_id=id+10,tick=42,hunger=20}
end
aw.NEEDS_API=1;b.connect(true)
assert(b.status().needs and b.pair_needs(1,2)[2].histfig_id==12)
env.df.global.world.frame_counter=43
assert(not b.needs(1))
fail=true
assert(not b.needs(1) and b.status().need_errors==1 and b.status().need_queries==4)
fail=nil
msg.template_id='procedural-everyday-condition'
b.delivered(msg)
assert(b.status().need_dialogues==1 and b.status().social=='active')
assert(not b.personality(1) and not b.preferences(1))
function m:personality(id,keys)
    if fail then error('optional traits') end
    return {unit_id=id,tick=43,traits={[keys[1]]=79}}
end
function m:preferences(id)
    return {{unit_id=id,tick=43,visible=not fail,kind='music'}}
end
m.interests=m.preferences
aw.PERSONALITY_API=1;b.connect(true)
assert(b.status().personality and b.personality(1,{'CURIOUS'}).traits.CURIOUS==79)
assert(b.preferences(1)[1].kind=='music' and b.pair_interests(1,2)[2][1].unit_id==2)
fail=true
assert(not b.preferences(1) and not b.personality(1,{'CURIOUS'}) and b.status().personality_errors==1)
fail=nil;env.df.global.world.frame_counter=44
assert(not b.preferences(1) and not b.personality(1,{'CURIOUS'}))
msg.template_id='procedural-everyday-interest'
b.delivered(msg)
assert(b.status().interest_dialogues==1 and b.status().social=='active')
assert(not b.pair_skills(1,2) and not b.status().skills)
function m:skill(id,key)
    if fail==true then error('skills offline') end
    return {unit_id=id,histfig_id=id*11,skill=key,tick=fail=='stale' and 43 or env.df.global.world.frame_counter,
        level=5,effective=3,experience=10,trained=key=='COOK'}
end
aw.SKILLS_API=1;b.connect(true)
local gained=assert(callbacks['unit.skill.levelup'])
assert(b.status().skills and #b.pair_skills(1,2)==1)
gained{unit_id=2,histfig_id=99,skill='COOK',level=5,previous_level=4,tick=44}
assert(not b.pair_skills(1,2)[1].gain)
gained{unit_id=2,histfig_id=22,skill='COOK',level=5,previous_level=4,tick=44}
local r=b.pair_skills(1,2)[1]
assert(r.gain==2 and r.age==0 and r.before==4 and r.second_effective==3)
env.df.global.world.frame_counter=1245
assert(not b.pair_skills(1,2)[1].gain)
fail='stale';assert(#b.pair_skills(1,2)==0)
fail=true;assert(not b.pair_skills(1,2) and b.status().skill_errors==1)
fail=nil;msg.template_id='procedural-everyday-practice';b.delivered(msg)
assert(b.status().skill_dialogues==1 and b.status().levelups==2)
assert(not b.dispatch_policy())
local seen
function m:pickEvent(rows,turn,window)
    if fail then error('offline') end
    assert(turn==4 and window==6000)
    return #rows,'oldest'
end
function m:recordEvent(topic,outcome,data)
    if fail then error('offline') end
    seen={topic,outcome,data}
end
aw.DISPATCH_API=1;b.connect(true)
local policy=assert(b.dispatch_policy())
assert(policy.pick({{},{}},4,6000)==2)
policy.record('practice.verse_pair','queued',{age_ms=0})
assert(seen[1]=='practice.verse_pair' and b.status().dispatch_reports==1 and b.status().dispatch_queries==1)
fail=true;assert(not policy.pick({{}},1,1));policy.record('chat','queued',{})
assert(b.status().dispatch_errors==2 and b.status().social=='active')
fail=nil
assert(not policy.busy and not b.status().interactions)
aw.INTERACTION_API=1
local starts,cancels=0,0
function m:isInteracting(id)
    if fail then error('offline') end
    return id==2
end
function m:interact(kind,ids,o)
    assert(kind=='dialogue' and #ids==2 and ids[1].id==1 and ids[2].histfig_id==12)
    assert(not ids[1].name and not ids[1].text and o.duration==30 and o.radius==4)
    starts=starts+1
    return starts
end
function m:cancelInteraction(id)cancels=cancels+1;assert(id==2)end
b.connect(true)
local session=assert(b.dispatch_policy())
assert(b.status().interactions and session.busy(msg.participants))
fail=true;assert(not session.busy(msg.participants));fail=nil
assert(b.status().interaction_errors==1)
msg.preview=true;b.delivered(msg);msg.preview=nil
msg.verified=false;b.delivered(msg);msg.verified=true
assert(starts==0)
b.delivered(msg)
callbacks['interaction.end']{owner='dwarf_talk',id=1}
b.delivered(msg)
assert(starts==2 and b.status().interaction_starts==2)
b.unload()
assert(cancels==1 and not session.busy(msg.participants))
assert(not policy.pick({{}},4,6000) and not b.dispatch_policy())
assert(not b.relationship(1,2) and b.status().relationship_queries==0)
assert(not next(callbacks) and not next(features) and not next(services))
print(('AnvilWeave social: %d paired captures, listener lifecycle and fallback passed.'):format(captures))
