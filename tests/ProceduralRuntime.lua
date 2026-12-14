-- Shared test dependencies: intentionally never loads the retired dialogue banks.
local root=assert(debug.getinfo(1,'S').source:sub(2):gsub('\\','/'):match('^(.*/)'))..'../scripts/internal/dwarf-talk/'
local function module(name,values)
 return assert(loadfile(root..name..'.lua','t',setmetatable(values or {},{__index=_G})))()
end
local R={}
R.semantics=module('semantics');R.preferences=module('preferences')
R.needs=module('needs');R.news=module('news');R.projects=module('projects',R)
R.instruction=module('instruction',R)
R.procedural=module('procedural',R);R.identity=module('identity')
return R
