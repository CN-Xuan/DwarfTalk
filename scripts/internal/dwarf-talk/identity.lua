--@ module = true
-- Same live map, new save slot: copy ancestry, never merge destination futures.
local I={};identity=I
local function copy(v)if type(v)~='table'then return v end;local r={};for k,x in pairs(v)do r[k]=copy(x)end;return r end
local function path(v)return type(v)=='string' and #v>0 and #v<=4096 and not v:find('[%z\r\n]')end
local function stamp(m)
 if type(m.year)=='number' and type(m.year_tick)=='number' then return m.year*403200+m.year_tick end
end
function I.same_context(a,b)
 return type(a)=='table' and type(b)=='table' and type(a.site)=='number' and a.site>=0 and
  type(a.ref)=='string' and a.ref~='' and a.site==b.site and a.name==b.name and a.ref==b.ref
end
local function rebase(m,from,to,now)
 if type(m)~='table' or type(m.procedural)~='table' or m.procedural.world~=from then return nil end
 local t=stamp(m);if not t or t>now then return nil end
 for _,f in ipairs(m.procedural.facts or {})do if f.sampled_tick and f.sampled_tick>now then return nil end end
 local out=copy(m);out.procedural.world=to;return out
end
function I.copy_slot(model,from,to,now,on_drop)
 if type(model)~='table' or model.world~=from or not path(from) or not path(to) or from==to or
  type(now)~='number' or now~=now or now<(model.last_tick or 0)then return nil,'incompatible_slot_transition'end
 local history,queue,dropped={},{},{}
 for _,m in ipairs(model.history or {})do local r=rebase(m,from,to,now);if r then history[#history+1]=r end end
 for _,p in ipairs(model.queue or {})do local r=rebase(p.message,from,to,now);if r then
  local next=copy(p);next.message=r;queue[#queue+1]=next
 elseif on_drop then dropped[#dropped+1]=p end end
 model.history=history;model.queue=queue;model.world=to
 for _,p in ipairs(dropped)do on_drop(model,p)end
 return {from=from,to=to,history=#history,queue=#queue}
end
return I
