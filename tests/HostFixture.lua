-- Supply API shapes for focused mocks that replace the real social collector
-- or never enter a fortress. If a test actually uses a method it must mock it.
local api=...
local function unused() error('Unexpected call to an unimplemented fixture method') end
api.onStateChange=api.onStateChange or {}
local function methods(group,names)
    for name in names:gmatch('%S+') do group[name]=group[name] or unused end
end
methods(api,'getDFPath getSavePath getTickCount timeout timeout_active isMapLoaded')
for key,list in pairs{
    world='isFortressMode',gui='getSelectedUnit',translation='translateName',
    units='getCitizens isCitizen isResident isActive isDead isHidden getVisibleName getReadableName getStressCategory',
} do
    api[key]=api[key] or {}
    methods(api[key],list)
end
