-- Exercise generation, replay and negative cases without a DFHack runtime.
local dir=debug.getinfo(1,'S').source:sub(2):gsub('\\','/'):match('^(.*/)')
local R=assert(loadfile(dir..'ProceduralRuntime.lua'))()
local function module(name,env)
    return assert(loadfile(dir..'../scripts/internal/dwarf-talk/'..name..'.lua','t',
        setmetatable(env or {},{__index=_G})))()
end
local G,C=R.procedural,module('core')
local J,V=module('journal',R),module('presentation',{core=C})
local world,now='bond-world',C.tick(105,100)
local function scene(mood)
    return {key='two',kind='chat',year=105,year_tick=100,verified=true,
        participants={{id=1,histfig_id=11,name='First'..string.char(130),emotion=mood or 'INTEREST'},
            {id=2,histfig_id=22,name='Second',emotion=mood or 'INTEREST'}},
        source={method='exact_two_person_socialize',pool_complete=true,participants_explicit=true,
            emotion_link_inferred=true,everyday_sample_tick=now}}
end
local function row(fields)
    local r={source_id=1,unit_id=2,mother=false,father=false,child=false,sibling=false,family=false,
        spouse=false,lover=false,partner=false,friend=false,enemy=false,grudge=false,reverse_grudge=false,
        recent=true,contact_age=0,extra=function()error('must never persist')end}
    for k,v in pairs(fields or {})do r[k]=v end
    return r
end
local cases={
    {'parent',2,{mother=true,family=true}}, {'parent',2,{father=true,family=true}},
    {'parent',1,{child=true,family=true}},
    {'siblings',1,{sibling=true,family=true,friend=true,score=50,reverse_score=51}},
    {'spouses',1,{spouse=true,partner=true,lover=true}},
    {'lovers',1,{lover=true,partner=true,friend=true,score=99,reverse_score=60}},
    {'friends',1,{friend=true,score=50,reverse_score=100}},
    {'enemies',1,{enemy=true,score=-75,reverse_score=-100}},
    {'enemies',1,{enemy=true,grudge=true,reverse_score=-75,lover=true,partner=true}},
}
local n=0
for _,case in ipairs(cases) do
    for _,mood in ipairs{'INTEREST','ACCEPTANCE'} do
        local x,r=scene(mood),row(case[3])
        local recent={}
        local opts={world=world,now=now,relationship=function(a,b)assert(a==1 and b==2);return r end,
            recent_exchanges=recent}
        for v=1,2 do
            local m=assert(G.generate(x,opts));m.serial=v
            local plan=m.procedural.everyday
            assert(plan.route==case[1] and m.turns[1].speaker_id==case[2])
            assert(not plan.evidence.extra and not plan.evidence.recent and plan.evidence~=r)
            assert(#m.turns==(mood=='INTEREST' and 3 or 2))
            for _,t in ipairs(m.turns)do assert(G.realization_catalog()[t.meaning.realization_key]) end
            assert(G.valid(m,world,now))
            local saved=assert(J.pack({m},world,now))
            local old=assert(J.restore(saved,world,now+403200)).history[1]
            assert(old.turns[1].text==m.turns[1].text and old.participants[1].name==x.participants[1].name)
            assert(table.concat(V.details(old,R.semantics.emotion_labels,120),' '):find('AnvilWeave identified'))
            assert(not recent[1] or recent[1].first_text~=m.turns[1].text)
            recent[v]={first_text=m.turns[1].text}
            for _,bad in ipairs{{unit_id=3},{source_hf=1},{target_hf=11},{score=101},{sampled_tick=now+1},
                    {extra=43},{grudge='true'},{family=not plan.evidence.family}} do
                local forged=C.copy(m)
                for k,value in pairs(bad)do forged.procedural.everyday.evidence[k]=value end
                assert(not G.valid(forged,world,now))
            end
            local forged=C.copy(m);forged.turns[1].text='Other words.'
            assert(not G.valid(forged,world,now))
            forged=C.copy(m);forged.procedural.everyday.route='unconfirmed'
            assert(not G.valid(forged,world,now))
            forged=C.copy(m);forged.procedural.facts[1].owner=3-case[2]
            assert(not G.valid(forged,world,now))
            n=n+1
        end
        assert(not G.generate(x,opts),'both recent topics should rest')
    end
end
local calls=0
local function query()
    calls=calls+1
    return row{lover=true,partner=true}
end
local opts={world=world,relationship=query}
for _,patch in ipairs{{emotion_link_inferred=false},{pool_complete=false},{everyday_sample_tick=now-1201},
        {method='direct_talk_target'},{participants_explicit=false},{everyday_sample_tick=now+1}} do
    local x=scene()
    for k,v in pairs(patch)do x.source[k]=v end
    assert(not G.generate(x,opts))
end
for _,patch in ipairs{{verified=false},{preview=true},{topic='profession'}} do
    local x=scene()
    for k,v in pairs(patch)do x[k]=v end
    assert(not G.generate(x,opts))
end
local x=scene();x.participants[2].histfig_id=11
assert(not G.generate(x,opts))
assert(not G.generate(scene(),{world=world,relationship=query,now=now+1201}))
assert(calls==0)
for _,mood in ipairs{'ANGER','SADNESS','WORRY','ANNOYANCE'} do assert(not G.generate(scene(mood),opts)) end
for _,fields in ipairs{{},{friend=true,score=49,reverse_score=90},{enemy=true,grudge=true},
    {spouse=true,partner=true,grudge=true},{lover=true,partner=true,family=true,sibling=true},
    {mother=true,father=true,family=true},{lover=true,partner=true,source_id=2},{partner=true},
    {lover=true,partner=true,reverse_score=-76},{lover=true,partner=true,score=1.5}} do
    assert(not G.generate(scene(),{world=world,relationship=function()return row(fields)end}))
end
x=scene();x.participants[1].current_activity='PrepareMeal'
local baseline=assert(G.generate(x,{world=world}))
for _,bad in ipairs{function()error('missing')end,function()end,function()return {}end,
        function()return setmetatable({},{__index=function()error('borrowed')end})end} do
    local m=assert(G.generate(x,{world=world,relationship=bad}))
    assert(m.turns[1].text==baseline.turns[1].text and G.valid(m,world,now))
end
for i=1,12 do
    local y=scene()
    y.key='profession-'..i
    y.participants[1].occupation={source='unit.profession',profession='MINER',profession_id=7}
    local first=assert(G.generate(y,{world=world,relationship=query}))
    assert(first.procedural.everyday.route=='lovers')
    local recent={{template_id=first.template_id,first_text=first.turns[1].text,same_pair=true}}
    local next_chat=assert(G.generate(y,{world=world,relationship=query,recent_exchanges=recent}))
    assert(next_chat.procedural.facts[1].kind=='trade' and G.valid(next_chat,world,now))
end
x=scene()
x.source={method='reciprocal_relation_contact',unique_contact=true,reciprocal=true,
    participants_explicit=true,first_hf_id=11,second_hf_id=22,emotion_link_inferred=true,
    contact_year=105,contact_year_tick=100,everyday_sample_tick=now}
for _,p in ipairs(x.participants)do p.emotion_source={thought='Talked',year=105,year_tick=100,emotion=p.emotion} end
local m=assert(G.generate(x,opts));m.serial=1
assert(J.pack({m},world,now))
x.source.second_hf_id=99
assert(not G.generate(x,opts))
local recalls=0
local neutral=function(a,b)return row{source_id=a,unit_id=b}end
local prior={source='dwarf_talk',actor_id=2,actor_hf=22,target_id=1,target_hf=11,kind='support',tag='listener',tick=now-1200}
local function recall(s,record,relationship,recent)
    return G.generate(s,{world=world,relationship=relationship or neutral,
        prior=function()return record end,recent_exchanges=recent})
end
for _,kind in ipairs{'chat','support'} do for _,age in ipairs{1200,8400} do
    for _,reverse in ipairs{true,false} do for _,mood in ipairs{'INTEREST','ACCEPTANCE'} do
        local p=C.copy(prior);p.kind=kind;p.tag=kind=='chat' and 'conversation' or 'listener'
        p.tick=now-age;p.private='do not persist'
        local current=scene(mood)
        if reverse then current.participants={current.participants[2],current.participants[1]} end
        local recent={}
        for v=1,2 do
            local message=assert(recall(current,p,nil,recent))
            message.serial=v
            local plan=message.procedural.everyday
            assert(plan.mode=='reunion' and plan.route==kind and plan.memory.private==nil)
            assert(message.turns[1].speaker_id==1 and G.valid(message,world,now))
            local disk=assert(J.pack({message},world,now,{compact=true,unread={}}))
            local restored=assert(J.restore(disk,world,now+403200)).history[1]
            assert(restored.turns[1].text==message.turns[1].text and G.valid(restored,world,now+403200))
            assert(table.concat(V.details(message,R.semantics.emotion_labels,110),' '):find('AnvilWeave recalled'))
            recent[v]={first_text=message.turns[1].text}
            for _,change in ipairs{{actor_id=1},{actor_hf=23},{source='fake'},{tick=now-1199},{tag='reunion'},{extra=1}} do
                local bad=C.copy(message)
                for k,z in pairs(change) do bad.procedural.everyday.memory[k]=z end
                assert(not G.valid(bad,world,now))
            end
            recalls=recalls+1
        end
        assert(not recall(current,p,nil,recent))
    end end
end end
for _,patch in ipairs{{tick=now+1},{tick=now-1199},{tick=now-8401},{actor_hf=33},{kind='complaint'},
        {kind='chat',tag='reunion'},{target_id=2},{source='unrelated'}} do
    local r=C.copy(prior)
    for k,z in pairs(patch)do r[k]=z end
    assert(not recall(scene(),r))
end
assert(not recall(scene('SADNESS'),prior))
assert(not recall(scene(),prior,function()return row{grudge=true}end))
assert(recall(scene(),prior,function()return row{enemy=true,grudge=true,reverse_grudge=true}end).procedural.everyday.route=='enemies')
assert(not G.generate(scene(),{world=world,relationship=neutral,prior=function()error('storage')end}))
print(('Bond dialogue: %d relationship and %d reunion replays, evidence and fallback passed.'):format(n,recalls))
local hall={id=5,room=true,active=true,location='INN_TAVERN',location_id=0,type='MeetingHall',
    first_id=1,second_id=2,first_hf=11,second_hf=22,distance=5,z=23}
local places=0
local function at(room,s,extra)
    local o=extra or {}
    o.world=world;o.relationship=o.relationship or neutral;o.shared_room=function()return room end
    return G.generate(s or scene(),o)
end
for location,route in pairs{INN_TAVERN='tavern',TEMPLE='temple',GUILDHALL='guildhall',DiningHall='dining'} do
    local r=C.copy(hall);r.location=location;r.private='do not keep'
    if location=='DiningHall' then r.type=location;r.location=nil;r.location_id=nil end
    for _,tone in ipairs{'INTEREST','ACCEPTANCE'} do
        local recent={}
        for v=1,2 do
            local chat=assert(at(r,scene(tone),{recent_exchanges=recent}));chat.serial=1
            local plan=chat.procedural.everyday
            assert(plan.route==route and plan.mode=='place' and plan.place.private==nil and G.valid(chat,world,now))
            local data=assert(J.pack({chat},world,now,{compact=true,unread={}}))
            local restored=assert(J.restore(data,world,now+100000)).history[1]
            assert(restored.turns[1].text==chat.turns[1].text and G.valid(restored,world,now+100000))
            assert(table.concat(V.details(restored,R.semantics.emotion_labels,110),' '):find('AnvilWeave observed'))
            recent[v]={first_text=chat.turns[1].text}
            for _,change in ipairs{{first_hf=22},{active=false},{type='Pen'},{z=-1},{distance=6},{extra=true}} do
                local bad=C.copy(chat)
                for k,z in pairs(change) do bad.procedural.everyday.place[k]=z end
                assert(not G.valid(bad,world,now))
            end
            places=places+1
        end
        assert(not at(r,scene(tone),{recent_exchanges=recent}))
    end
end
for _,patch in ipairs{{active=false},{room=false},{distance=6},{location='HOSPITAL'},
    {second_id=1},{first_hf=9},{id=-1},{location_id=-1},{type='Office'}} do
    local r=C.copy(hall)
    for k,z in pairs(patch) do r[k]=z end
    assert(not at(r))
end
local old=scene();old.year_tick=69
assert(not at(hall,old,{now=now}))
old.year_tick=70;assert(at(hall,old,{now=now}))
assert(not at(hall,scene('ANGER')) and not at(hall,scene(),{now=now+1}))
assert(at(hall,scene(),{relationship=query}).procedural.everyday.route=='lovers')
assert(at(hall,scene(),{prior=function()return prior end}).procedural.everyday.mode=='reunion')
assert(not G.generate(scene(),{world=world,relationship=neutral,shared_room=function()error('missing')end}))
print(('Place dialogue: %d room replays, time, identity, overlap fallback and priority passed.'):format(places))
local conditions=0
for key,limit in pairs{hunger=40000,thirst=20000,fatigue=50000,entertainment=1000} do
    for index=1,2 do
        local r={unit_id=index,histfig_id=index*11,[key]=limit,entries={'private'}}
        local function lookup() return {[index]=r} end
        for _,tone in ipairs{'INTEREST','ACCEPTANCE'} do
            local recent={}
            for variant=1,2 do
                local m=assert(at(nil,scene(tone),{pair_needs=lookup,recent_exchanges=recent}))
                m.serial=1
                local plan=m.procedural.everyday
                assert(plan.mode=='condition' and plan.route==key and not plan.condition.entries)
                assert(plan.condition.value==limit and m.turns[1].speaker_id==index and G.valid(m,world,now))
                local packed=assert(J.pack({m},world,now,{compact=true,unread={}}))
                local back=assert(J.restore(packed,world,now+500000)).history[1]
                assert(back.turns[1].text==m.turns[1].text and G.valid(back,world,now+500000))
                assert(table.concat(V.details(back,R.semantics.emotion_labels,110),' '):find('AnvilWeave recorded'))
                recent[variant]={first_text=m.turns[1].text}
                for _,patch in ipairs{{histfig_id=77},{unit_id=3-index},{kind='fake'},{value=limit-1},{private=true}} do
                    local bad=C.copy(m)
                    for k,v in pairs(patch) do bad.procedural.everyday.condition[k]=v end
                    assert(not G.valid(bad,world,now))
                end
                conditions=conditions+1
            end
        end
        assert(at(hall,scene(),{pair_needs=lookup}).procedural.everyday.mode=='place')
        assert(not at(nil,scene('ANGER'),{pair_needs=lookup}))
        assert(not at(nil,scene(),{pair_needs=lookup,now=now+1}))
        r[key]=limit-1
        assert(not at(nil,scene(),{pair_needs=lookup}))
        r[key],r.histfig_id=limit,999
        assert(not at(nil,scene(),{pair_needs=lookup}))
    end
end
assert(not at(nil,scene(),{pair_needs=function()error('unavailable')end}))
print(('Condition dialogue: %d speaker and journal replays, thresholds and fallback passed.'):format(conditions))
local interests=0
for kind,token in pairs{music='LikeMusicalForm',poetry='LikePoeticForm',dance='LikeDanceForm'} do
    for index=1,2 do
        local r={unit_id=index,histfig_id=index*11,index=0,form_id=7,kind=kind,type=token,
            visible=true,opinion='like',label='unused native bytes'}
        local function query()return {[index]={r}} end
        for _,tone in ipairs{'INTEREST','ACCEPTANCE'} do
            local recent={}
            for variant=1,2 do
                local m=assert(at(nil,scene(tone),{pair_interests=query,recent_exchanges=recent}))
                m.serial=1
                local plan=m.procedural.everyday
                assert(plan.mode=='interest' and plan.route==kind and not plan.interest.label)
                assert(plan.interest.form_id==7 and m.turns[1].speaker_id==index and G.valid(m,world,now))
                local packed=assert(J.pack({m},world,now,{compact=true,unread={}}))
                local back=assert(J.restore(packed,world,now+500000)).history[1]
                assert(back.turns[1].text==m.turns[1].text and G.valid(back,world,now+500000))
                assert(table.concat(V.details(back,R.semantics.emotion_labels,110),' '):find('visible preference'))
                recent[variant]={first_text=m.turns[1].text}
                for _,patch in ipairs{{unit_id=3-index},{histfig_id=90},{type='LikeFood'},{kind='food'},
                    {index=-1},{form_id=-1},{visible=false},{opinion='dislike'},{label='extra'}} do
                    local bad=C.copy(m)
                    for k,v in pairs(patch) do bad.procedural.everyday.interest[k]=v end
                    assert(not G.valid(bad,world,now))
                end
                interests=interests+1
            end
        end
        assert(at(hall,scene(),{pair_interests=query}).procedural.everyday.mode=='place')
        assert(not at(nil,scene('ANGER'),{pair_interests=query}))
        assert(not at(nil,scene(),{pair_interests=query,now=now+1}))
        r.visible=false
        assert(not at(nil,scene(),{pair_interests=query}))
        r.visible=true;r.opinion='dislike'
        assert(not at(nil,scene(),{pair_interests=query}))
    end
end
assert(not at(nil,scene(),{pair_interests=function()error('unavailable')end}))
print(('Interest dialogue: %d speaker and journal replays, visibility and fallback passed.'):format(interests))
local practice=0
for skill,prefix in pairs{COOK='cook',POETRY='verse',DANCE='dance'} do
    for _,kind in ipairs{'gain','tip','pair'} do for index=1,2 do
        local r={skill=skill,first_id=1,second_id=2,first_hf=11,second_hf=22,first_xp=10,second_xp=0}
        local owner,other=kind=='tip' and 1 or 5,kind=='tip' and 12 or 4
        r.first_level,r.second_level=index==1 and owner or other,index==1 and other or owner
        r.first_effective,r.second_effective=r.first_level,r.second_level
        if kind=='gain' then r.gain,r.age,r.before=index,1200,4 end
        local function query()return {r} end
        for _,tone in ipairs{'INTEREST','ACCEPTANCE'} do
            local recent={}
            for variant=1,2 do
                local m=assert(at(nil,scene(tone),{pair_skills=query,recent_exchanges=recent}))
                m.serial=1
                local plan=m.procedural.everyday
                assert(plan.mode=='practice' and plan.route==prefix..'_'..kind and plan.revision==9)
                assert(m.turns[1].speaker_id==index and G.valid(m,world,now))
                local packed=assert(J.pack({m},world,now,{compact=true,unread={}}))
                local back=assert(J.restore(packed,world,now+500000)).history[1]
                assert(back.turns[1].text==m.turns[1].text and G.valid(back,world,now+500000))
                assert(table.concat(V.details(back,R.semantics.emotion_labels,110),' '):find('AnvilWeave'))
                recent[variant]={first_text=m.turns[1].text}
                for _,patch in ipairs{{first_id=2},{second_hf=66},{skill='MUSIC'},{first_level=-1},
                    {first_effective=-1},{second_xp=-1},{age=1201},{gain=3},{before=20},{extra=true}} do
                    local bad=C.copy(m)
                    for k,z in pairs(patch) do bad.procedural.everyday.practice[k]=z end
                    assert(not G.valid(bad,world,now))
                end
                practice=practice+1
            end
        end
        assert(at(hall,scene(),{pair_skills=query}).procedural.everyday.mode=='place')
        assert(not at(nil,scene('ANGER'),{pair_skills=query}))
        assert(not at(nil,scene(),{pair_skills=query,now=now+1}))
        if kind=='tip' then r.first_effective,r.second_effective=1,1
        elseif kind=='gain' then r.age=1201
        else r.first_level=9 end
        assert(not at(nil,scene(),{pair_skills=query}))
    end end
end
assert(not at(nil,scene(),{pair_skills=function()error('unavailable')end}))
print(('Practice dialogue: %d rank, speaker, fresh gain and compact journal replays passed.'):format(practice))
