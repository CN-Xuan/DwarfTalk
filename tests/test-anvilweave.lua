-- Exercise the shipped adapter with and without a provider, no installed mods.
local source=debug.getinfo(1,'S').source:sub(2):gsub('\\','/')
local root=source:match('^(.*)/tests/[^/]+$') or '..'
local mode,loads,writes='missing',0,0
local features,services,events={},{},{}
local m={id='dwarf_talk'}
function m:feature(key,_,read,write)
    if mode=='partial' and key=='show_mutters' then error('cant add feature') end
    features[key]={read=read,write=write}
end
function m:removeFeature(key) features[key]=nil end
function m:enabled(key) return features[key].read(self) end
function m:provide(key,fn) services[key]=fn end
function m:withdraw(key) services[key]=nil end
function m:emit(topic,value)
    if mode=='bus_error' then error('bus stopped') end
    assert(topic=='dialogue.delivered')
    events[#events+1]=value
end
local registered
local aw={VERSION='1.1.0',API=1,COOP_API=1}
function aw.register(id,spec)
    assert(id==m.id and spec.version=='0.71.0' and spec.optional.anvilweave=='^1.1.0')
    registered=true
end
function aw.unregister(id) assert(id==m.id);registered=false end
function aw.tryMod(id,api)
    assert(id==m.id and api==1 and registered)
    if mode=='blocked' then return nil,'missing dependency' end
    return m
end
local env=setmetatable({
    dfhack={findScript=function(name)
        assert(name=='anvilweave')
        if mode~='missing' then return 'anvilweave.lua' end
    end},
    reqscript=function(name)
        assert(name=='anvilweave')
        loads=loads+1
        if mode=='error' then error('private path') end
        if mode=='legacy' then return {API=1,VERSION='1.0.0'} end
        return aw
    end,
},{__index=_G})
assert(loadfile(root..'/scripts/internal/dwarf-talk/anvilweave.lua','t',env))()
local active=false
local c={auto_start=false,speech_bubbles=true,show_mutters=true,pacing='balanced',speech_bubble_seconds=4,
    ai={key='not public'},followed={['123']=true}}
local host={config=c,state={model={history={{text='private'}}},speech_turn={text='keep'}},
    isEnabled=function()return active end, set_session_enabled=function(v) active=v end,
    unread_count=function()return 1 end}
for key,fn in pairs{auto_start='set_auto_start',speech_bubbles='set_speech_bubbles',show_mutters='set_mutters'} do
    host[fn]=function(v)
        writes=writes+1
        c[key]=v
        if key=='speech_bubbles' and not v then host.state.speech_turn=nil end
        return mode~='save_error'
    end
end
local b=env.new(host,'0.71.0-alpha.1')
local function connect(which, expected, loaded)
    mode=which
    b.connect(loaded~=false)
    local s=b.status()
    assert(s.state==expected and s.connected==(expected=='connected'),s.state)
    if not s.connected then assert(not next(services) and not next(features)) end
end
connect('missing','missing')
assert(loads==0)
connect('legacy','incompatible')
connect('error','unavailable')
assert(not registered)
connect('ok','waiting_for_fortress',false)
connect('blocked','blocked')
connect('partial','unavailable')
connect('ok','connected')
connect('ok','connected')
assert(writes==0 and not m:enabled('enabled') and not m:enabled('auto_start'))
features.enabled.write(m,true)
assert(m:enabled('enabled') and not c.auto_start and writes==0)
features.show_mutters.write(m,false)
assert(not c.show_mutters and writes==1)
c.show_mutters=true
assert(m:enabled('show_mutters'))
mode='save_error'
assert(not pcall(features.speech_bubbles.write,m,false))
assert(c.speech_bubbles and host.state.speech_turn.text=='keep')
mode='ok'
local public=services.status()
local fields={version=true,enabled=true,auto_start=true,show_mutters=true,speech_bubbles=true,
    speech_bubble_seconds=true,pacing=true,history=true,unread=true}
for k,v in pairs(public) do assert(fields[k] and type(v)~='table');fields[k]=nil end
assert(not next(fields) and public.history==1 and public.unread==1 and public.enabled)
local msg={serial=4,kind='mutter',year=10,year_tick=33,participants={{id=32,name='private'}},
    turns={{speaker_id=32,text='private'}},source={file='private'},preview=true}
b.delivered(msg)
assert(#events==0)
msg.preview=nil
b.delivered(msg)
local e=assert(events[1])
assert(#events==1 and e.serial==4 and e.speaker_id==32 and e.participant_ids[1]==32)
assert(not e.turns and not e.participants and not e.source and not e.text)
e.participant_ids[1]=999
assert(msg.participants[1].id==32)
mode='bus_error'
b.delivered(msg)
assert(not b.status().connected and not next(features) and not next(services) and active)
connect('ok','connected')
features={}
assert(not b.status().connected and not next(services))
connect('ok','connected')
b.unload()
b.delivered(msg)
assert(#events==1 and not next(features) and not next(services))
connect('ok','connected')
b.retire()
assert(not registered and not next(features) and not next(services))
print('DwarfTalk optional AnvilWeave integration tests passed')
