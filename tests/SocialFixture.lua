-- Minimal resident data for the offline AnvilWeave integration test.
local ROOT=assert(debug.getinfo(1,'S').source:sub(2):gsub('\\','/'):match('^(.*/)'))..'../'
local R=assert(loadfile(ROOT..'tests/ProceduralRuntime.lua'))()
local Contacts=assert(loadfile(ROOT..'scripts/internal/dwarf-talk/contacts.lua'))()
local C=assert(loadfile(ROOT..'scripts/internal/dwarf-talk/core.lua'))()
local function fixture(path,n)
 local state={units={},figures={},scripts={},enum_reads=0,missing={},tokens={[0]='Other',[1]='Talked',[2]='TeachSkill',[3]='LearnSkill',[4]='Argument',TeachSkill=2}}
 local function emotion(thought,kind)
  return {thought=thought,type=kind or 0,subthought=thought==2 and 42 or 0,year=105,year_tick=995,
   severity=0,strength=10,relative_strength=1,flags={remembered_shortterm=false,remembered_longterm=false,remembered_reflected_on=false}}
 end
 for id=1,n do
  local emotions={};for _=1,30 do emotions[#emotions+1]=emotion(0)end
  if id<=2 then emotions[#emotions+1]=emotion(1,id-1)end
  if id==1 then emotions[#emotions+1]=emotion(2)end
  state.units[id]={id=id,hist_figure_id=1000+id,name='Dwarf '..id..string.char(0x95),profession=0,profession2=0,actions={},relationship_ids={Spouse=-1},
   status={current_soul={preferences={},personality={emotions=emotions,traits={}}}},focus=5}
  state.figures[1000+id]={histfig_links={},info={relationships={hf_visual={}}}}
 end
 for id=1,n do local links=state.figures[1000+id].info.relationships.hf_visual
  if id<=2 then links[#links+1]={histfig_id=1003-id,last_meet_year=105,last_meet_season_tick=995,meet_count=3,core={love=75}}end
  for k=1,5 do links[#links+1]={histfig_id=2000+k,last_meet_year=100,last_meet_season_tick=900,meet_count=1,core={love=0}}end
 end
 local events={}
 for i=1,5 do events[#events+1]={event_id=i,flags={dismissed=false},unit_id=1,skill=42,getType=function()return 1 end,
  participants={units={1,2,3},free_units={},histfigs={},free_histfigs={}}}end
 events[#events+1]={event_id=6,flags={dismissed=false},getType=function()return 2 end,
  participants={units={1,2},free_units={},histfigs={},free_histfigs={}}}
 local defs={global={cur_year=105,cur_year_tick=1000,world={activities={all={{id=10,events=events}}}}},
  unit_thought_type=setmetatable({},{__index=function(_,key)if type(key)=='number'then state.enum_reads=state.enum_reads+1 end;return state.tokens[key]end}),
  emotion_type={[0]='HAPPINESS',[1]='INTEREST'},profession={[0]='MINER',MINER=0},personality_facet_type={},job_skill={[42]='SHIELD'},
  activity_event_type={SkillDemonstration=1,Socialize=2,Conversation=3},unit_action_type={Talk=1},need_type={},
  historical_figure={find=function(id)return state.figures[id]end}}
 local modules={contacts=Contacts,instruction=R.instruction,
  preferences={collect=function(u)return {unit_id=u.id,entries={{focus=u.focus}}}end},
  needs={collect=function(u,_,_,stats)stats.reads=stats.reads+1;stats.entries=stats.entries+1;return {unit_id=u.id,focus=u.focus}end},
  news={collect=function(u,_,_,_,_,stats)stats.reads=stats.reads+1;return {focus=u.focus}end,
   collect_experiences=function(u)return {focus=u.focus}end}}
 local env=setmetatable({df=defs},{__index=_G})
 env.reqscript=function(name)
  local key=assert(name:match('([^/]+)$'));state.scripts[key]=(state.scripts[key]or 0)+1
  if state.missing[key]then error('temporary '..key..' failure')end
  return {[key]=assert(modules[key])}
 end
 env.dfhack={getSavePath=function()return 'mock-scan-world' end,
  units={getCitizens=function()return state.units end,isCitizen=function()return true end,isResident=function()return false end,
   isActive=function()return true end,isDead=function()return false end,getVisibleName=function(u)return u.name end},
  translation={translateName=function(name)return name end}}
 local adapter=assert(loadfile(ROOT..path,'t',env))()
 return adapter,state,defs,modules
end
return {fixture=fixture}
