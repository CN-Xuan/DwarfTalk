--@ module = true
local L={}
order_labor=L

local icons={MINE='MINERS',CUTWOOD='WOODCUTTERS',HUNT='HUNTERS'}
local function detail_name(id,labor)
    return ('DwarfTalk temporary #%d %s'):format(id,df.unit_labor[labor])
end

local function details()
    return df.global.plotinfo and df.global.plotinfo.labor_info.work_details
end

function L.supported(labor)
    return type(labor)=='number' and labor>=0 and not not df.unit_labor[labor]
end

function L.grant(unit,labor)
    local work=details()
    if not work or not L.supported(labor) then return false end
    local name=detail_name(unit.id,labor)
    for _,detail in ipairs(work) do
        if detail.name==name then return false end
    end
    local detail=df.work_detail:new()
    detail.name=name
    detail.flags.mode=df.work_detail_mode.OnlySelectedDoesThis
    detail.icon=df.work_detail_icon_type[icons[df.unit_labor[labor]] or 'CUSTOM_1']
    detail.allowed_labors[labor]=true
    detail.assigned_units:insert('#',unit.id)
    work:insert('#',detail)
    dfhack.units.setAutomaticProfessions(unit)
    return unit.status.labors[labor]
end

function L.release(id,labor)
    local work=details()
    if not work or not L.supported(labor) then return end
    local name=detail_name(id,labor)
    for index,detail in ipairs(work) do
        if detail.name==name and detail.allowed_labors[labor] then
            -- Leave any other residents or edits the player added to this detail.
            for slot,assignee in ipairs(detail.assigned_units) do
                if assignee==id then detail.assigned_units:erase(slot);break end
            end
            local labor_count=0
            for _,enabled in ipairs(detail.allowed_labors) do
                if enabled then labor_count=labor_count+1 end
            end
            if #detail.assigned_units==0 and labor_count==1 and
                    detail.flags.mode==df.work_detail_mode.OnlySelectedDoesThis then
                work:erase(index)
                detail:delete()
            end
            break
        end
    end
    local unit=df.unit.find(id)
    if unit then dfhack.units.setAutomaticProfessions(unit) end
end

return L
