--@ module = true
-- Read-only DF 53.16 visible preference evidence. No inferred dislikes,
-- inventory claims, native pointers, or generated names leave this adapter.
local P={SOURCE='unit.status.current_soul.preferences',MAX_ENTRIES=128}
preferences=P
local MAX_ID=2147483647
local function integer(n,lo,hi) return type(n)=='number' and n%1==0 and n>=lo and n<=hi end
local function plain(t) return type(t)=='table' and getmetatable(t)==nil end
local function ascii(s) return type(s)=='string' and #s>0 and #s<=160 and not s:find('[^ -~]') end
local function copy(t) local out={};for k,v in pairs(t)do out[k]=type(v)=='table' and copy(v) or v end;return out end
local catalog={}
local function known(key,token,label,kind,category)
    catalog[key]={target=key,token=token,label=label,kind=kind,category=category,
        type=kind=='drink' and 'LikeFood' or 'LikeMaterial',type_id=kind=='drink' and 2 or 0}
end
for _,name in ipairs{'iron','copper','silver','gold','steel','platinum'}do
    known(name,'INORGANIC:'..name:upper(),name,'material','metal')
end
for _,name in ipairs{'granite','marble'}do known(name,'INORGANIC:'..name:upper(),name,'material','stone')end
known('dwarven_wine','PLANT:MUSHROOM_HELMET_PLUMP:DRINK','dwarven wine','drink','drink')
known('dwarven_ale','PLANT:GRASS_TAIL_PIG:DRINK','dwarven ale','drink','drink')
known('dwarven_beer','PLANT:GRASS_WHEAT_CAVE:DRINK','dwarven beer','drink','drink')
known('dwarven_rum','PLANT:POD_SWEET:DRINK','dwarven rum','drink','drink')
function P.catalog() return copy(catalog) end
-- Owned by one synchronous capture only. Cache detached evidence, never native
-- units/material pointers or a world's data across frames.
function P.new_capture_context()
    return {owner=P,entries={},count=0,hits=0,misses=0}
end
-- Pure eligibility gate for a bounded authored vocabulary. Unknown names may
-- be inspected as evidence but cannot become spoken preferences by guessing.
function P.supported(entry)
    if not plain(entry) or entry.source~=P.SOURCE or not integer(entry.index,0,P.MAX_ENTRIES-1) or
        not integer(entry.mattype,0,MAX_ID) or not integer(entry.matindex,-1,MAX_ID) or
        not integer(entry.item_type_id,-1,MAX_ID) or not integer(entry.item_subtype,-1,MAX_ID) or
        not integer(entry.mat_state,0,5) or entry.visible~=true then return nil end
    local target=catalog[entry.target]
    if not target or entry.token~=target.token or entry.label~=target.label or entry.supported_label~=target.label or
        entry.type~=target.type or entry.type_id~=target.type_id or entry.kind~=target.kind or entry.category~=target.category then return nil end
    if target.kind=='drink' and (entry.item_type~='DRINK' or entry.item_type_id<0) then return nil end
    if target.kind=='material' and entry.item_type~=nil then return nil end
    return copy(target)
end
local food_types={DRINK={kind='drink',category='drink',slot='AnyDrink'},
    MEAT={kind='food',category='meat',slot='Meat'},CHEESE={kind='food',category='cheese',slot='EdibleCheese'},
    PLANT={kind='food',category='plant_food',slot='EdiblePlant'},
    LIQUID_MISC={kind='food',category='cooking_liquid',slot='CookableLiquid'},
    POWDER_MISC={kind='food',category='cooking_powder',slot='CookablePowder'},
    SEEDS={kind='food',category='seed',slot='CookableSeed'},
    PLANT_GROWTH={kind='food',category='plant_growth',slot='CookablePlantGrowth'}}
local function enum_name(enums,id)
    if not enums or not integer(id,0,MAX_ID) then return nil end
    local token=enums[id]
    if type(token)=='string' and enums[token]==id then return token end
end
local function sample(pref,index,defs,api,context)
    if not pref or not pref.flags or pref.flags.visible~=true then return nil end
    local typename=enum_name(defs.unitpref_type,pref.type)
    if typename~='LikeFood' and typename~='LikeMaterial' then return nil end
    local mattype,matindex=pref.mattype,pref.matindex
    local item_type_id,item_subtype,mat_state=pref.item_type,pref.item_subtype,pref.mat_state
    if not integer(mattype,0,MAX_ID) or not integer(matindex,-1,MAX_ID) or
        not integer(item_type_id,-1,MAX_ID) or not integer(item_subtype,-1,MAX_ID) or
        not integer(mat_state,0,5) then return nil end
    local key
    if context then
        key=table.concat({pref.type,mattype,matindex,item_type_id,item_subtype,mat_state},':')
        local cached=context.entries[key]
        if cached then
            context.hits=context.hits+1
            local entry=copy(cached);entry.index=index;return entry
        end
        context.misses=context.misses+1
    end
    local info=api.matinfo.decode(mattype,matindex)
    if not info or info.type~=mattype or info.index~=matindex or not info.material then return nil end
    local token=api.matinfo.getToken(mattype,matindex)
    if type(token)~='string' or #token>160 or not token:match('^[A-Z0-9_:]+$') then return nil end
    local material=info.material
    local kind,category,item_type,state='material','other_material',nil,defs.matter_state.Solid
    if typename=='LikeFood' then
        item_type=enum_name(defs.item_type,item_type_id)
        local food=food_types[item_type]
        if not food or not material.food_mat_index or not integer(material.food_mat_index[food.slot],0,MAX_ID) then return nil end
        kind,category=food.kind,food.category
        if kind=='drink' then state=defs.matter_state.Liquid end
    elseif material.flags then
        if material.flags.IS_METAL then category='metal'
        elseif material.flags.WOOD then category='wood'
        elseif material.flags.IS_STONE then category='stone' end
    end
    local label=material.state_name and material.state_name[state]
    local prefix=material.prefix
    if ascii(label) and (prefix==nil or prefix=='' or ascii(prefix)) then
        if prefix and prefix~='' then label=prefix..(prefix:sub(-1)==' ' and '' or ' ')..label end
        if not ascii(label) then label=nil end
    else label=nil end
    local entry={source=P.SOURCE,index=index,type=typename,type_id=pref.type,visible=true,
        item_type=item_type,item_type_id=item_type_id,item_subtype=item_subtype,mattype=mattype,matindex=matindex,
        mat_state=mat_state,kind=kind,category=category,token=token,label=label}
    for key,target in pairs(catalog)do
        if token==target.token and label==target.label and kind==target.kind and category==target.category and
            typename==target.type and pref.type==target.type_id then
            entry.target=key;entry.supported_label=target.label;break
        end
    end
    if context and context.count<512 then
        context.entries[key]=copy(entry);context.count=context.count+1
    end
    return entry
end
-- Keep the native material/food eligibility checks and authored vocabulary.
-- A shared row supplies the original scalar inputs, never a spoken label.
local function shared_rows(unit,lookup,defs)
    if type(lookup)~='function' then return end
    local ok,rows=pcall(lookup,unit.id)
    if not ok or not plain(rows) or #rows>P.MAX_ENTRIES then return end
    local previous=-1
    for _,e in ipairs(rows) do
        if not plain(e) or e.unit_id~=unit.id or e.histfig_id~=unit.hist_figure_id
            or e.visible~=true or not integer(e.index,previous+1,P.MAX_ENTRIES-1)
            or type(e.type)~='string' or enum_name(defs.unitpref_type,e.type_id)~=e.type then return end
        if e.type=='LikeMaterial' or e.type=='LikeFood' then
            if e.opinion~='like' or not integer(e.mattype,0,MAX_ID) or not integer(e.matindex,-1,MAX_ID)
                or not integer(e.item_type_id,-1,MAX_ID) or not integer(e.item_subtype,-1,MAX_ID)
                or not integer(e.mat_state,0,5) then return end
        end
        previous=e.index
    end
    return rows
end
function P.collect(unit,api,context,lookup)
    local defs=api and api.df or df
    local hack=api and api.dfhack or dfhack
    if not defs or not hack or not hack.matinfo or type(hack.matinfo.decode)~='function' or
        type(hack.matinfo.getToken)~='function' or not defs.matter_state then return nil end
    if context then
        if type(context)~='table'then context=nil
        elseif context.owner==nil then
            context.owner=P;context.entries={};context.count=0;context.hits=0;context.misses=0
        end
        if context then
            if context.owner~=P or (context.defs and (context.defs~=defs or context.api~=hack.matinfo))then context=nil
            else context.defs=defs;context.api=hack.matinfo end
        end
    end
    local ok,result=pcall(function()
        if not unit or not integer(unit.id,0,MAX_ID) then return nil end
        local soul=unit.status and unit.status.current_soul
        local native=soul and soul.preferences
        if not native then return nil end
        local shared=shared_rows(unit,lookup,defs)
        local count=shared and #shared or #native
        if not integer(count,1,P.MAX_ENTRIES) then return nil end
        local out={source=P.SOURCE,unit_id=unit.id,entries={}}
        if integer(unit.hist_figure_id,0,MAX_ID) then out.histfig_id=unit.hist_figure_id end
        for i=0,count-1 do
            local pref,index
            if shared then
                local e=shared[i+1]
                if e.type=='LikeFood' or e.type=='LikeMaterial' then
                    pref={flags={visible=true},type=e.type_id,mattype=e.mattype,matindex=e.matindex,
                        item_type=e.item_type_id,item_subtype=e.item_subtype,mat_state=e.mat_state}
                    index=e.index
                end
            else pref,index=native[i],i end
            if pref then
                local good,entry=pcall(sample,pref,index,defs,hack,context)
                if good and entry then out.entries[#out.entries+1]=entry end
            end
        end
        if #out.entries==0 then return nil end
        return out
    end)
    return ok and result or nil
end
return P
