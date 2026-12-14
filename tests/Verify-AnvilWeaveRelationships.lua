-- Run paused after a natural collection period in a disposable portable QA_ save.
-- Check the actual journal separately from synthetic chats using real pairs.
-- Neither the generated samples nor a relation graph enter the live journal.
local guard=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local world=dfhack.getSavePath()
assert(world:find(root..'/save/QA_',1,true)==1)
local t=reqscript('dwarf-talk')
local aw=reqscript('anvilweave')
local s=t.status()
assert(s.fortress_dialogue=='offline' and s.enabled and not s.journal_error and s.error_count==0)
assert(s.procedural_failures==0 and s.anvilweave.relationships and s.anvilweave.relationship_errors==0)
assert(s.anvilweave.relationship_queries>0,'Wait for real conversations before checking')
local c=aw.mod('dwarf_talk')
local G=reqscript('internal/dwarf-talk/procedural').procedural
local J=reqscript('internal/dwarf-talk/journal').journal
local year,tick=df.global.cur_year,df.global.cur_year_tick
local now=year*403200+tick
local h,key=t.state.model.history,t.state.store_key
local count=#h
local function roundtrip(history)
    local data=assert(J.pack(history,key,now,{compact=true,unread={}}))
    local restored=assert(J.restore(data,key,now)).history
    assert(#restored==#history)
    for i,m in ipairs(restored) do
        assert(#m.turns==#history[i].turns)
        for j,turn in ipairs(m.turns) do
            local old=history[i].turns[j]
            assert(old.text==turn.text and old.speaker_name==turn.speaker_name)
        end
    end
    return restored
end
local natural={}
for _,m in ipairs(roundtrip(h)) do
    local plan=m.procedural and m.procedural.everyday
    if plan and plan.mode=='bond' then natural[plan.route]=(natural[plan.route] or 0)+1 end
end
print(('Real journal %d, queries %d, new bond dialogues %d, errors %d'):format(
    count,s.anvilweave.relationship_queries,s.anvilweave.bond_dialogues,s.anvilweave.relationship_errors))
for route,total in pairs(natural) do print('Real journal',route,total) end
local function person(u)
    return {id=u.id,histfig_id=u.hist_figure_id,emotion='INTEREST',name='QA'}
end
local samples,seen={},{}
for _,a in ipairs(c:citizens()) do
    for _,r in ipairs(c:relationships(a)) do
        if r.friend or r.enemy or r.family or r.partner then
            local b=assert(c:unit(r.unit_id))
            local scene={kind='chat',verified=true,key='qa-bond',year=year,year_tick=tick,
                source={method='exact_two_person_socialize',pool_complete=true,participants_explicit=true,
                    emotion_link_inferred=true,everyday_sample_tick=now},
                participants={person(a),person(b)}}
            local m=G.generate(scene,{world=world,now=now,relationship=function(x,y)return c:relationship(x,y)end})
            if m then
                local p=m.procedural.everyday
                assert(p.mode=='bond' and G.valid(m,world,now))
                local expected=r.enemy and 'enemies' or (r.mother or r.father or r.child) and 'parent'
                    or r.sibling and 'siblings' or r.spouse and 'spouses' or r.lover and 'lovers' or 'friends'
                assert(p.route==expected)
                if expected=='parent' then assert(m.turns[1].speaker_id==(r.child and a.id or b.id)) end
                if not seen[expected] then
                    m.serial=#samples+1
                    samples[m.serial]=m
                    seen[expected]=0
                end
                seen[expected]=seen[expected]+1
            end
        end
    end
end
assert(#samples>0)
roundtrip(samples)
for route,total in pairs(seen)do print('Synthetic chat with real directed pair',route,total)end
assert(#h==count and t.status().anvilweave.relationship_queries==s.anvilweave.relationship_queries)
print('PASS compact journal and '..#samples..' sampled routes, no live entries added')
