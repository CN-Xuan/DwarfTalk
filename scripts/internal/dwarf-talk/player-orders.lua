--@ module = true
-- Only explicit requests reach the native job API. Sessions keep IDs and
-- coordinates so a removed job or an unloaded map cannot leave stale pointers.
local O={}
player_orders=O
local mood=reqscript('internal/dwarf-talk/order-mood').order_mood
local labor_override=reqscript('internal/dwarf-talk/order-labor').order_labor
local woodcutting=reqscript('internal/dwarf-talk/order-woodcutting').order_woodcutting
local latest,active={},{}
local poll_id
local site_loaded=false
local storage_key='dwarf-talk/player-orders-v1'
local poll_ticks=8
local time_limit=7200
local work_wait=120
local force_wait=1200
local temporary_work_wait=3600
local force_scan_interval=80
local craft_products={FIGURINE=true,AMULET=true,SCEPTER=true,CROWN=true,RING=true,EARRING=true,BRACELET=true}

local phrases={
    haul={['haul']=true,['haul something']=true,['haul goods']=true,['haul an item']=true,['do some hauling']=true},
    haul_wood={['haul wood']=true,['move some logs']=true,['take some wood to the stockpile']=true},
    haul_stone={['haul stone']=true,['move some stone']=true,['take some stone to the stockpile']=true},
    haul_food={['haul food']=true,['move some food']=true,['take some food to the stockpile']=true},
    craft={['make stone crafts']=true,['make a stone craft']=true,['craft something from stone']=true},
    work={['go to work']=true,['get to work']=true,['go do your work']=true,['start working']=true,
        ['get back to work']=true,['resume your work']=true,['do your assigned work']=true,
        ['get on with your work']=true,['get on with your assigned work']=true},
    status={['how s that job going']=true,['how is the job going']=true,['did you finish that job']=true,
        ['what about that job']=true},
    help={['do a job for me']=true,['help me with a job']=true},
}
local haul_categories={
    haul_wood={labor='HAUL_WOOD',label='wood hauling'},
    haul_stone={labor='HAUL_STONE',label='stone hauling'},
    haul_food={labor='HAUL_FOOD',label='food hauling'},
}
local haul_items={BARREL='a barrel',BIN='a bin',BOULDER='a boulder',
    BUCKET='a bucket',BOX='a chest',LOG='a log',WOOD='a log',BAG='a bag'}

function O.parse(text,aliases)
    if text:match('^["\']') or text:sub(1,3)=='\226\128\156' or text:sub(1,3)=='\226\128\152' or
            text:sub(1,3)=='\227\128\140' or text:sub(1,3)=='\227\128\142' then return end
    local phrase=text:lower():gsub('[%p%s]+',' '):match('^%s*(.-)%s*$')
    phrase=phrase:gsub('^please ',''):gsub(' please$','')
    phrase=phrase:match('^can you (.+)$') or phrase:match('^could you (.+)$') or
        phrase:match('^would you (.+)$') or phrase
    phrase=phrase:gsub('^please ','')
    local work=phrase:match('^stop standing around and (.+)$') or phrase:match('^stop slacking and (.+)$') or phrase
    if phrases.work[work] then return 'work' end
    phrase=phrase:gsub('^go ','')
    local translated=text:gsub('\227\128\130','.'):gsub('\239\188\129','!'):gsub('\239\188\159','?')
        :gsub('\239\188\140',','):gsub('\227\128\128',' '):gsub('[.!?%s]+$','')
    for kind,commands in pairs(phrases) do
        local dictionary=aliases and aliases['order_'..kind]
        if commands[phrase] or dictionary and dictionary[translated] then return kind end
    end
    local leads=aliases and aliases.order_work_lead
    if leads and aliases.order_work then
        for _=1,2 do
            local longest=''
            for prefix in pairs(leads) do
                if #prefix>#longest and translated:sub(1,#prefix)==prefix then longest=prefix end
            end
            if longest=='' then break end
            translated=translated:sub(#longest+1):gsub('^[,%s]+','')
            if aliases.order_work[translated] then return 'work' end
        end
    end
end

local function command_name(text)
    return text:gsub('\227\128\130','.'):gsub('\239\188\129','!'):gsub('\239\188\159','?')
        :gsub('\239\188\140',','):gsub('\239\188\154',':'):gsub('\227\128\128',' ')
        :lower():gsub('[%p%s]+',' '):match('^%s*(.-)%s*$')
end

local function english_command(phrase)
    phrase=phrase:gsub('^please ',''):gsub(' please$','')
    return (phrase:gsub('^could you ',''):gsub('^would you ',''):gsub('^can you ',''):gsub('^please ','')
        :gsub('^go and ',''):gsub('^go ',''):gsub('^to ',''):gsub('^job ',''):gsub('^activity ',''))
end

local common_commands={
    mine='Dig', mining='Dig', ['mine stone']='Dig', ['dig a channel']='DigChannel',
    ['chop trees']='FellTree', ['chop a tree']='FellTree', ['cut down a tree']='FellTree',
    ['cut trees']='FellTree', ['cut wood']='FellTree',
    ['have a meal']='Eat', ['eat a meal']='Eat', ['eat something']='Eat',
    drink='DrinkItem', ['drink something']='DrinkItem', ['have a drink']='DrinkItem',
    ['read a book']='activity:Read', ['read book']='activity:Read', dance='activity:Dance',
    ['go dancing']='activity:Dance', ['go to sleep']='Sleep',
    ['pull a lever']='PullLever', ['pull lever']='PullLever', ['cook a meal']='PrepareMeal',
}
local native_names,native_tokens,activity_tokens
local function native_command(phrase,domain)
    if not native_names then
        native_names,native_tokens,activity_tokens={},{},{}
        local function add(label,token)
            local key=command_name(label)
            if key~='' and native_names[key]~=token then native_names[key]=native_names[key]==nil and token or false end
        end
        for id=0,df.job_type._last_item do
            local token=df.job_type[id]
            local attrs=df.job_type.attrs[id]
            if token and attrs then
                native_tokens[token:lower()]=token
                add(token:gsub('(%l)(%u)','%1 %2'),token)
                if attrs.caption then add(attrs.caption,token) end
            end
        end
        for id=0,df.activity_event_type._last_item do
            local token=df.activity_event_type[id]
            if token then
                local name='activity:'..token
                activity_tokens[token:lower()]=name
                add(token,name)
                add(token:gsub('(%l)(%u)','%1 %2'),name)
            end
        end
    end
    if domain=='activity' then
        local name=activity_tokens[phrase] or native_names[phrase]
        if name and name:match('^activity:') then return name end
        if phrase=='dance' then return 'activity:Dance' end
        return
    end
    if domain=='job' then
        local name=native_tokens[phrase] or native_names[phrase]
        return name and not name:match('^activity:') and name
    end
    return native_tokens[phrase] or native_names[phrase]
end

local function longest_prefix(text,choices)
    local longest=''
    for prefix in pairs(choices or {}) do
        if #prefix>#longest and text:sub(1,#prefix)==prefix then longest=prefix end
    end
    return longest
end

local function translated_caption(caption)
    local key=command_name(caption)
    local token=common_commands[key] or native_command(key,'job')
    if token then return token end
    local raws=df.global and df.global.world and df.global.world.raws
    local code
    for _,reaction in ipairs(raws and raws.reactions and raws.reactions.reactions or {}) do
        if command_name(reaction.name)==key then
            if code and code~=reaction.code then return end
            code=reaction.code
        end
    end
    if code then return 'CustomReaction',code end
end

local function localized_command(phrase,aliases)
    local custom=aliases.order_force or {}
    local names=aliases.force_job_names or {}
    if custom[phrase] then return custom[phrase] end
    if names[phrase]~=nil then
        if names[phrase] then return translated_caption(names[phrase]) end
        return
    end

    local verbs=aliases.order_force_verb
    local verb=longest_prefix(phrase,verbs)
    if verb=='' then return end
    local subject=phrase:sub(#verb+1)
    local counter=longest_prefix(subject,aliases.order_force_counter)
    local objects={subject}
    if counter~='' and #counter<#subject then objects[2]=subject:sub(#counter+1) end
    for _,object in ipairs(objects) do
        local token,code
        for canonical in verbs[verb]:gmatch('[^|]+') do
            local name=canonical..object
            local match,reaction=custom[name],nil
            if not match and names[name]~=nil then
                if not names[name] then return end
                match,reaction=translated_caption(names[name])
            end
            if match then
                if token and (token~=match or code~=reaction) then return end
                token,code=match,reaction
            end
        end
        if token then return token,code end
    end
end

function O.force_request(input,aliases)
    if input:match('^%s*["\']') or input:match('^%s*\226\128[\152\156]') or
            input:match('^%s*\227\128[\140\142]') then return end
    local phrase=command_name(input)
    local domain,explicit=phrase:match('^(%a+) (.+)$')
    if domain=='job' then
        local name=native_command(explicit,'job')
        return name and {job=name} or nil
    elseif domain=='activity' then
        local name=native_command(explicit,'activity')
        return name and {activity=name:sub(10)} or nil
    end
    local regular=O.parse(input,aliases)
    if regular then return {kind=regular} end
    local token,reaction
    if aliases then
        local original=phrase
        for _=1,3 do
            local prefix=longest_prefix(phrase,aliases.order_force_lead)
            if prefix=='' then break end
            phrase=phrase:sub(#prefix+1):gsub('^ +','')
        end
        if original~=phrase then
            regular=O.parse(phrase,aliases)
            if regular then return {kind=regular} end
        end
        token,reaction=localized_command(phrase,aliases)
    end
    phrase=english_command(phrase)
    token=token or common_commands[phrase] or native_command(phrase)
    if not token then return end
    local activity=token:match('^activity:(%a+)$')
    if activity and (activity=='Dance' or df.activity_event_type[activity]) then return {activity=activity} end
    if df.job_type[token] then return {job=token,reaction=reaction} end
end

local function point(pos) return xyz2pos(pos.x,pos.y,pos.z) end
local function distance(a,b) return math.abs(a.x-b.x)+math.abs(a.y-b.y)+20*math.abs(a.z-b.z) end
local function permitted(unit,pos)
    if #unit.burrows==0 then return true end
    for _,id in ipairs(unit.burrows) do
        local burrow=df.burrow.find(id)
        if burrow and dfhack.burrows.isAssignedTile(burrow,pos) then return true end
    end
    return false
end

local function item_location(item)
    local x,y,z=dfhack.items.getPosition(item)
    return x and xyz2pos(x,y,z) or nil
end

local function available_item(item,stored)
    local flags=item.flags
    return not (flags.forbid or flags.hidden or flags.removed or flags.garbage_collect or flags.dump or
        flags.hostile or flags.trader or flags.owned or flags.on_fire or flags.encased or flags.in_inventory and not stored or
        flags.in_building)
end

local function assign_worker(job,unit)
    pcall(dfhack.job.addWorker,job,unit)
    return unit.job.current_job==job and dfhack.job.getWorker(job)==unit
end

local function haul(unit,category,authorize)
    local allowed={}
    for labor=df.unit_labor.HAUL_STONE,df.unit_labor.HAUL_ANIMALS do
        if authorize or unit.status.labors[labor] then allowed[labor]=true end
    end
    if not next(allowed) then return nil,"Hauling isn't among my work details." end
    local requested=category and df.unit_labor[category.labor]
    if requested and not allowed[requested] then
        return nil,"My work details don't cover "..category.label..'.'
    end
    local best,score,has_job
    for _,job in pairs(select(2,dfhack.job.listNewlyCreated(0)) or {}) do
        if job.job_type==df.job_type.StoreItemInStockpile and not job.flags.suspend and not dfhack.job.getWorker(job) then
            local labor=job.item_subtype
            local ref=#job.items>0 and job.items[0]
            local item=ref and ref.item
            local pile=dfhack.job.getHolder(job)
            if allowed[labor] and (not requested or labor==requested) and item and available_item(item) and
                    pile and df.building_stockpilest:is_instance(pile) then
                local source,destination=item_location(item),point(job.pos)
                local cost=source and distance(unit.pos,source)+distance(source,destination)
                has_job=true
                if cost and (not score or cost<score) and permitted(unit,source) and permitted(unit,destination) and
                        dfhack.maps.canWalkBetween(unit.pos,source) and dfhack.maps.canWalkBetween(source,destination) then
                    best={job=job,item=item,source=source,destination=destination}
                    score=cost
                end
            end
        end
    end
    if not best then
        if has_job then return nil,"I can't reach the item and stockpile for that job." end
        if category then return nil,"There's no "..category.label..' job available right now.' end
        return nil,"There's no available hauling job I can take right now."
    end
    if authorize and not authorize(best.job.item_subtype) then return end
    local item=haul_items[df.item_type[best.item:getType()]] or 'a load'
    local order={job_id=best.job.id,item_id=best.item.id,destination=best.destination,status="I'm going to pick it up."}
    if not assign_worker(best.job,unit) then
        return nil,"I couldn't take that hauling job."
    end
    if not pcall(dfhack.units.setPathGoal,unit,best.source,df.unit_path_goal.SeekItemForStorage) then
        order.status="I've got the hauling job, but I couldn't set the route."
        return order,order.status
    end
    return order,"I'll take "..item..' to the stockpile.'
end

local function permits_worker(workshop,unit,labor,level)
    local profile=workshop.profile
    if profile.blocked_labors[labor] then return false end
    if level<profile.min_level or level>profile.max_level then return false end
    if #profile.permitted_workers==0 then return true end
    for _,id in ipairs(profile.permitted_workers) do if id==unit.id then return true end end
    return false
end

local function workshop_skill(job,shop,attrs,reactions)
    if job.job_type==df.job_type.CustomReaction then
        if not next(reactions) then
            for _,reaction in ipairs(df.global.world.raws.reactions.reactions) do
                reactions[reaction.code]=reaction.skill
            end
        end
        return reactions[job.reaction_name]
    end
    if attrs.skill>=0 then return attrs.skill end
    local workshop_type=df.workshop_type[shop.type]
    if workshop_type=='Carpenters' then return df.job_skill.CARPENTRY end
    if workshop_type=='Leatherworks' then return df.job_skill.LEATHERWORK end
    local filter=job.job_items.elements[0]
    if filter and attrs.skill_stone>=0 and
            (filter.item_type==df.item_type.BOULDER or filter.flags3.hard and filter.mat_type==0) then
        return attrs.skill_stone
    end
end

local function claim_workshop_job(unit)
    local best,best_level,best_distance,reactions=nil,-1,math.huge,{}
    for _,shop in ipairs(df.global.world.buildings.all) do
        if df.building_workshopst:is_instance(shop) and #shop.jobs>0 and
                shop:getBuildStage()==shop:getMaxBuildStage() and not dfhack.buildings.markedForRemoval(shop) then
            local job=shop.jobs[0]
            local flags=job.flags
            local attrs=df.job_type.attrs[job.job_type]
            -- Unclaimed production with untouched inputs uses the native fetch
            -- path once a worker is assigned, as in DFHack idle-crafting.
            if not (flags.suspend or flags.special or flags.fetching or #job.items>0 or dfhack.job.getWorker(job)) and
                    (job.job_type==df.job_type.CustomReaction or df.job_type_class[attrs.type]=='Manufacture') then
                local skill=workshop_skill(job,shop,attrs,reactions)
                local skill_attrs=skill and skill>=0 and df.job_skill.attrs[skill]
                local labor=skill_attrs and skill_attrs.labor
                if labor and labor>=0 and unit.status.labors[labor] then
                    local level=dfhack.units.getNominalSkill(unit,skill)
                    local pos=point(job.pos)
                    local range=distance(unit.pos,pos)
                    if (level>best_level or level==best_level and range<best_distance) and
                            permits_worker(shop,unit,labor,level) and permitted(unit,pos) and
                            dfhack.maps.canWalkBetween(unit.pos,pos) then
                        best,best_level,best_distance=job,level,range
                    end
                end
            end
        end
    end
    if best and assign_worker(best,unit) then
        return {job_id=best.id,status="I've taken a workshop job.",workshop_job=true},"I'll take the workshop job."
    end
end

local function usable_stone(unit,shop,items,best,score)
    for _,item in ipairs(items) do
        if df.item_boulderst:is_instance(item) and item.mat_type==0 and item.mat_index>=0 and
                item.mat_index<#df.global.plotinfo.economic_stone and
                not item.flags.in_job and available_item(item) then
            local economic=df.global.plotinfo.economic_stone[item.mat_index]
            local pos=item_location(item)
            local cost=pos and distance(unit.pos,pos)+distance(pos,shop)
            if (economic==0 or economic==false) and cost and (not score or cost<score) and permitted(unit,pos) and
                    dfhack.maps.canWalkBetween(shop,pos) then
                local material=dfhack.matinfo.decode(item)
                if material and material.material.flags.ITEMS_HARD then best,score=item,cost end
            end
        end
    end
    return best,score
end

local function craft(unit,authorize)
    local labor=df.unit_labor.STONE_CRAFT
    if not authorize and not unit.status.labors[labor] then return nil,"I'm not assigned to make stone crafts." end
    local level=dfhack.units.getNominalSkill(unit,df.job_skill.STONECRAFT)
    local workshop,stone,score,has_workshop,busy_workshop
    for _,b in ipairs(df.global.world.buildings.all) do
        if df.building_workshopst:is_instance(b) and b.type==df.workshop_type.Craftsdwarfs and
                b:getBuildStage()==b:getMaxBuildStage() and not dfhack.buildings.markedForRemoval(b) and
                permits_worker(b,unit,labor,level) then
            local pos=xyz2pos(b.centerx,b.centery,b.z)
            if permitted(unit,pos) and dfhack.maps.canWalkBetween(unit.pos,pos) then
                if #b.jobs>0 then busy_workshop=true;goto next_workshop end
                has_workshop=true
                local item,cost
                local piles=b.profile.links.take_from_pile
                if #piles==0 then
                    item,cost=usable_stone(unit,pos,df.global.world.items.other.BOULDER,nil,score)
                else
                    for _,pile in ipairs(piles) do
                        item,cost=usable_stone(unit,pos,dfhack.buildings.getStockpileContents(pile),item,cost or score)
                    end
                end
                if item then workshop,stone,score=b,item,cost end
            end
        end
        ::next_workshop::
    end
    if not has_workshop and busy_workshop then return nil,"The workshop already has work waiting." end
    if not has_workshop then return nil,"There's no craftsdwarf's workshop I can use right now." end
    if not stone then return nil,"There's no usable stone I can reach for that job." end

    if authorize and not authorize(labor) then return end
    local source=item_location(stone)
    local job=dfhack.job.createLinked()
    if not job then return nil,"I couldn't start that workshop job." end
    local ok,assigned=pcall(function()
        job.job_type=df.job_type.MakeCrafts
        job.mat_type=0
        local input=df.job_item:new()
        input.item_type=df.item_type.BOULDER
        input.mat_type=0
        input.mat_index=-1
        input.quantity=1
        input.vector_id=df.job_item_vector_id.BOULDER
        input.flags2.non_economic=true
        input.flags3.hard=true
        job.job_items.elements:insert('#',input)
        if not dfhack.job.assignToWorkshop(job,workshop) or
                not dfhack.job.attachJobItem(job,stone,df.job_role_type.Reagent,0,-1) or
                not dfhack.job.addWorker(job,unit) then return false end
        dfhack.units.setPathGoal(unit,source,df.unit_path_goal.GrabJobResources)
        job.items[0].flags.is_fetching=true
        job.flags.fetching=true
        return true
    end)
    if not ok or not assigned then
        dfhack.job.removeJob(job)
        return nil,"I couldn't start that workshop job."
    end
    return {job_id=job.id,workshop_id=workshop.id,maker=unit.hist_figure_id,status="I'm getting the stone.",
        material_index=stone.mat_index,first_output_id=df.global.item_next_id},"I'll make a batch of stone crafts."
end

local function release_labor(order)
    if not order.temporary_labor then return end
    labor_override.release(order.unit_id,order.temporary_labor)
    order.temporary_labor=nil
    order.interrupted_by_permission=nil
end

local function finish(order,status)
    if order.woodcut then woodcutting.release(order.woodcut) end
    release_labor(order)
    order.status=status
    active[order.unit_id]=nil
end

local function persist()
    if not site_loaded then return false end
    local records={}
    for id,order in pairs(latest) do
        records[#records+1]={pending=active[id]~=nil,order=order}
    end
    local ok,result=pcall(dfhack.persistent.saveSiteData,storage_key,records)
    if not ok or result==false then
        dfhack.printerr('DwarfTalk player orders: '..tostring(result))
        return false
    end
    return true
end

local function authorize_labor(unit,order,labor)
    if not labor_override.supported(labor) or unit.status.labors[labor] then return true end
    if active[unit.id]~=order or order.temporary_labor then return false end
    order.temporary_labor=labor
    order.interrupted_by_permission=mood.interrupted_activity(unit)
    if not persist() then
        order.temporary_labor=nil
        order.interrupted_by_permission=nil
        return false
    end
    if labor_override.grant(unit,labor) then return true end
    release_labor(order)
    persist()
    return false
end

local work_classes={Digging=true,Gathering=true,Hauling=true,Manufacture=true,Building=true,TidyUp=true,
    Improvement=true,Carving=true,UnitHandling=true,Medicine=true}
local function regular_work(job)
    if not job then return false end
    if job.job_type==df.job_type.CustomReaction then return true end
    local attrs=df.job_type.attrs[job.job_type]
    return attrs and work_classes[df.job_type_class[attrs.type]]
end

local function matches_request(job,request)
    if not job then return false end
    if request.job then
        return df.job_type[job.job_type]==request.job and
            (not request.reaction or job.reaction_name==request.reaction)
    end
    if request.kind=='work' then return regular_work(job) end
    if request.kind=='craft' then return job.job_type==df.job_type.MakeCrafts and job.mat_type==0 end
    local category=haul_categories[request.kind]
    return job.job_type==df.job_type.StoreItemInStockpile and
        (request.kind=='haul' or category and job.item_subtype==df.unit_labor[category.labor])
end

local designation_goals={MINING='Dig',WOODCUTTING='Chop',HERBALISM='GatherPlant',CUT_STONE='Detail',ENGRAVE_STONE='Detail'}
local function job_labor(attrs,skill)
    local labor=attrs.labor
    if (not labor or labor<0) and skill and skill>=0 then labor=df.job_skill.attrs[skill].labor end
    if labor and labor>=0 then return labor end
end

local function adjacent_route(unit,p)
    if not permitted(unit,p) then return end
    local best,nearest=nil,math.huge
    for x=p.x-1,p.x+1 do
        for y=p.y-1,p.y+1 do
            local dest=xyz2pos(x,y,p.z)
            local score=distance(unit.pos,dest)
            local designation=dfhack.maps.getTileFlags(dest)
            if score<nearest and designation and not designation.hidden and permitted(unit,dest) and
                    dfhack.maps.canWalkBetween(unit.pos,dest) then best,nearest=dest,score end
        end
    end
    return best,best and nearest
end

local function designation_route(unit,job,attrs,labor)
    local skill=df.job_skill[attrs.skill]
    local goal=df.unit_path_goal[designation_goals[skill] or (job.job_type==df.job_type.RemoveConstruction and 'Dig')]
    if not goal then return end
    if not labor then return end
    if skill=='MINING' or skill=='WOODCUTTING' then
        local tool=skill=='MINING' and df.job_skill.MINING or df.job_skill.AXE
        local equipped=false
        for _,entry in ipairs(unit.inventory) do
            local item=entry.item
            if item and entry.mode==df.inv_item_role_type.Weapon and df.item_weaponst:is_instance(item) and
                    item.subtype.skill_melee==tool then equipped=true;break end
        end
        if not equipped then return end
    end
    local dest,score=adjacent_route(unit,job.pos)
    return score,dest,goal,labor
end

local function suitable_job(unit,job,attrs,reactions)
    if job.flags.suspend or job.flags.special or job.flags.fetching or #job.items>0 or
            dfhack.job.getWorker(job) then return end
    if attrs.is_designation then return designation_route(unit,job,attrs,job_labor(attrs,attrs.skill)) end
    local holder=dfhack.job.getHolder(job)
    if not holder or holder.jobs[0]~=job then return end
    local skill=attrs.skill
    if df.building_workshopst:is_instance(holder) then skill=workshop_skill(job,holder,attrs,reactions) end
    local labor=job_labor(attrs,skill)
    if labor then
        if (df.building_workshopst:is_instance(holder) or df.building_furnacest:is_instance(holder)) and
                not permits_worker(holder,unit,labor,skill and skill>=0 and dfhack.units.getNominalSkill(unit,skill) or 0) then
            return
        end
    elseif (df.building_workshopst:is_instance(holder) or df.building_furnacest:is_instance(holder)) and
            (job.job_type~=df.job_type.DestroyBuilding or #holder.profile.permitted_workers>0) then
        -- The engine must enforce the building's worker profile when no
        -- usable labor can be derived from the native job or reaction.
        return
    end
    local pos=point(job.pos)
    if permitted(unit,pos) and dfhack.maps.canWalkBetween(unit.pos,pos) then return distance(unit.pos,pos),nil,nil,labor end
end

local function pending_job(unit,request,search)
    local best,best_score,dest,goal,labor=nil,math.huge
    search.jobs=search.jobs or select(2,dfhack.job.listNewlyCreated(0)) or {}
    search.reactions=search.reactions or {}
    for _,job in pairs(search.jobs) do
        if matches_request(job,request) then
            local score,route,path,required=suitable_job(unit,job,df.job_type.attrs[job.job_type],search.reactions)
            if score and (score<best_score or score==best_score and job.id<best.id) then
                best,best_score,dest,goal,labor=job,score,route,path,required
            end
        end
    end
    return best,dest,goal,labor
end

local function can_release(job)
    return regular_work(job) and not job.flags.special and not job.flags.fetching and
        #job.items==0 and job.completion_timer<0 and dfhack.job.getHolder(job)~=nil
end

local function handoff(unit,job)
    local old=unit.job.current_job
    if old then
        -- DFHack can hand back an untouched building job. A job that has
        -- started fetching or working must finish by the native route.
        if not can_release(old) or not dfhack.job.removeWorker(old,0) then return false end
    end
    if dfhack.units.isJobAvailable(unit,false) and assign_worker(job,unit) then return true end
    if old then assign_worker(old,unit) end
    return false
end

local function provisions(unit,drink)
    local best,best_pos,nearest=nil,nil,math.huge
    local items=df.global.world.items.other[drink and 'DRINK' or 'FOOD']
    for _,item in ipairs(items) do
        local container=dfhack.items.getContainer(item)
        local stored=container and available_item(container) and container:isFoodStorage()
        if (not container or stored) and available_item(item,stored) and not item.flags.in_job and not item.flags.rotten then
            local pos=item_location(item)
            local range=pos and distance(unit.pos,pos)
            if range and range<nearest and permitted(unit,pos) and dfhack.maps.canWalkBetween(unit.pos,pos) then
                best,best_pos,nearest=item,pos,range
            end
        end
    end
    return best,best_pos
end

local function consume(unit,drink)
    if not dfhack.units.isJobAvailable(unit,false) then return end
    local item,pos=provisions(unit,drink)
    if not item then return end
    local job=dfhack.job.createLinked()
    local owned=false
    local ok,started=pcall(function()
        job.job_type=drink and df.job_type.DrinkItem or df.job_type.Eat
        job.flags.special=true
        job.pos=pos
        if not drink then
            if item.stack_size>1 then
                local portion=item:splitStack(1,true)
                if not portion then return false end
                item=portion
                item:categorize(true)
            end
            owned=dfhack.items.setOwner(item,unit)
            if not owned then return false end
        end
        if not dfhack.job.attachJobItem(job,item,df.job_role_type.Other,-1,-1) or
                not assign_worker(job,unit) then return false end
        dfhack.units.setPathGoal(unit,pos,drink and df.unit_path_goal.SeekDrinkItem or df.unit_path_goal.SeekFoodItem)
        return true
    end)
    if ok and started then return job end
    dfhack.job.removeJob(job)
    if owned then dfhack.items.setOwner(item,nil) end
end

local function current_activity(unit,kind)
    local function matches(event)
        if not event then return false end
        local name=df.activity_event_type[event:getType()]
        return name==kind or kind=='Dance' and name=='Performance' and
            df.performance_event_type[event.type]=='DANCE' and unit.path.goal==df.unit_path_goal.Performance
    end
    if matches(dfhack.units.getMainSocialEvent(unit)) then return true end
    for _,id in ipairs(unit.individual_drills) do
        local activity=df.activity_entry.find(id)
        if activity and matches(activity.events[#activity.events-1]) then return true end
    end
    return false
end

local function force_target(unit,order,search)
    local request=order.request
    local job=unit.job.current_job
    if matches_request(job,request) then return job,nil,nil,order.interrupted_by_permission end
    local function authorize(labor) return authorize_labor(unit,order,labor) end
    if request.job=='Eat' or request.job=='DrinkItem' then
        local interrupted=mood.interrupted_activity(unit)
        return consume(unit,request.job=='DrinkItem'),nil,nil,interrupted
    end
    if request.job=='StoreItemInStockpile' or request.kind=='haul' or haul_categories[request.kind] or request.kind=='craft' then
        if not dfhack.units.isJobAvailable(unit,false) then return end
        local interrupted=mood.interrupted_activity(unit)
        local result,reply
        if request.kind=='craft' then
            if unit.hist_figure_id>=0 then result,reply=craft(unit,authorize) end
        else
            result,reply=haul(unit,haul_categories[request.kind],authorize)
        end
        return result and unit.job.current_job,result,reply,interrupted
    end
    local attrs=request.job and df.job_type.attrs[df.job_type[request.job]]
    if attrs and df.job_type_class[attrs.type]=='LifeSupport' or job and not can_release(job) or
            not job and not dfhack.units.isJobAvailable(unit,false) then return end
    local candidate,dest,goal,labor=pending_job(unit,request,search)
    if not candidate then
        if attrs and attrs.is_designation and not job and not order.temporary_labor then
            local required=job_labor(attrs,attrs.skill)
            if required and not unit.status.labors[required] and authorize(required) then
                dfhack.job.checkDesignationsNow()
            end
        end
        return
    end
    local interrupted=mood.interrupted_activity(unit)
    if authorize(labor) and handoff(unit,candidate) then
        if goal then dfhack.units.setPathGoal(unit,dest,goal) end
        return candidate,nil,nil,interrupted
    end
end

local function workshop_output(order,workshop)
    if not workshop then return false end
    for _,entry in ipairs(workshop.contained_items) do
        local item=entry.item
        if item and entry.use_mode==df.building_item_role_type.TEMP and item.id>=order.first_output_id and
                craft_products[df.item_type[item:getType()]] and item.maker==order.maker and
                item:getMaterial()==0 and item:getMaterialIndex()==order.material_index then return true end
    end
    return false
end

local function start_priority(unit,order,job,details,interrupted)
    if details then
        for key,value in pairs(details) do order[key]=value end
        order.kind=order.request.kind=='craft' and 'craft' or 'haul'
    else
        order.job_id=job.id
        order.status="I've taken the priority job."
    end
    -- A matching job that the engine had already assigned returns no mood context.
    if interrupted~=nil then
        local p=unit.pos
        order.mood={x=p.x,y=p.y,z=p.z,interrupted=interrupted}
    end
    order.started_at=order.age
    order.queued=df.global.pause_state or nil
end

local function force_available(unit)
    return unit and dfhack.units.isActive(unit) and not dfhack.units.isHidden(unit) and
        dfhack.units.isSane(unit) and dfhack.units.isCitizen(unit) and not dfhack.units.isBaby(unit) and
        unit.counters.unconscious==0
end

local no_marked_tree="There's no reachable marked tree I can take."
local function record_borrowed_axe(order,axe)
    local target=order.woodcut
    if axe and order.temporary_labor and not target.initial_axe and not target.borrowed_axe then
        target.borrowed_axe=axe.id
        target.storage_id=target.axe_sources and target.axe_sources[tostring(axe.id)]
        target.axe_sources=nil
    end
end

local function end_woodcut(order,felled)
    local target=order.woodcut
    woodcutting.release(target)
    if order.temporary_labor and target.borrowed_axe then
        release_labor(order)
        target.return_started=order.age
        target.tree_felled=felled
        order.status="I'm returning the borrowed axe."
    else
        finish(order,felled and 'The tree is down.' or "I couldn't finish cutting that tree.")
    end
end

local function poll_woodcut(unit,order)
    local target=order.woodcut
    if target.return_started then
        if woodcutting.returned(target) then
            finish(order,target.tree_felled and 'The tree is down. The axe is back in storage.' or
                "I couldn't finish cutting that tree. The axe is back in storage.")
        elseif order.age-target.return_started>=temporary_work_wait then
            finish(order,"I couldn't confirm the axe is back in storage.")
        end
        return
    end
    if not force_available(unit) then finish(order,"I can't take a job right now.");return end
    local current=unit.job.current_job
    if order.job_id then
        if not current or current.id~=order.job_id or dfhack.job.getWorker(current)~=unit then
            end_woodcut(order,woodcutting.felled(target))
        elseif order.age-order.started_at>=time_limit then
            end_woodcut(order,false)
        elseif current.completion_timer>=0 then
            order.status="I'm cutting the tree."
        end
        return
    end
    if not target.job_id then
        if order.age>=force_wait then finish(order,"I couldn't start that priority job.");return end
        if not dfhack.units.isJobAvailable(unit,false) then return end
        if not woodcutting.reserve(unit,target) then
            target=woodcutting.target(unit,adjacent_route)
            if not target or not woodcutting.reserve(unit,target) then finish(order,no_marked_tree);return end
            order.woodcut=target
        end
        target.interrupted=mood.interrupted_activity(unit)
        if not authorize_labor(unit,order,df.unit_labor.CUTWOOD) then end_woodcut(order,false);return end
        order.status="I've reserved a tree. I'm getting an axe."
    end
    local axe=woodcutting.axe(unit)
    record_borrowed_axe(order,axe)
    if order.age>=temporary_work_wait then end_woodcut(order,false);return end
    local job=woodcutting.job(target.job_id)
    if not job then end_woodcut(order,false);return end
    if not axe or not dfhack.units.isJobAvailable(unit,false) then return end
    local route=adjacent_route(unit,target.pos)
    if not route or woodcutting.felled(target) then end_woodcut(order,false);return end
    if assign_worker(job,unit) then
        job.flags.suspend=false
        dfhack.units.setPathGoal(unit,route,df.unit_path_goal.Chop)
        start_priority(unit,order,job,nil,target.interrupted)
        target.axe_sources=nil
        order.status="I have the axe. I'm heading to the tree."
    end
end

local function poll_force(order,unit,job,search)
    if order.job_id then
        if not job or job.id~=order.job_id or dfhack.job.getWorker(job)~=unit then
            finish(order,"That job is no longer assigned to me.")
        elseif job.completion_timer>=0 then
            order.status="I'm doing the priority job."
        end
    elseif not force_available(unit) then
        finish(order,"I can't take a job right now.")
    elseif order.age>=(order.temporary_labor and temporary_work_wait or force_wait) then
        finish(order,"I couldn't start that priority job.")
    elseif order.age==poll_ticks or order.age%force_scan_interval==0 or matches_request(job,order.request) then
        local target,details,_,interrupted=force_target(unit,order,search)
        if target then start_priority(unit,order,target,details,interrupted)
        elseif order.temporary_labor then order.status="I have temporary permission. I'm waiting to start." end
    end
end

local function priority_mood(unit,job,order,settlements)
    local change=order.mood
    if not change or change.delta~=nil or df.global.pause_state or not job or job.id~=order.job_id or
            dfhack.job.getWorker(job)~=unit then return end
    local p=unit.pos
    if job.completion_timer<0 and p.x==change.x and p.y==change.y and p.z==change.z then
        local item=order.item_id and df.item.find(order.item_id)
        if not item or dfhack.items.getHolderUnit(item)~=unit then return end
    end
    local delta,personality,stress=mood.measure(unit,job,change.interrupted)
    if delta then
        change.delta=delta
        settlements[#settlements+1]={change=change,personality=personality,stress=stress}
    end
end

local function poll_order(id,order,search,settlements)
    local unit=df.unit.find(id)
    local job=unit and unit.job.current_job
    order.age=order.age+poll_ticks
    order.queued=nil
    priority_mood(unit,job,order,settlements)
    if order.woodcut then
        poll_woodcut(unit,order)
    elseif order.kind=='force' then
        poll_force(order,unit,job,search)
    elseif order.kind=='work' then
        if order.job_id then
            if not job or job.id~=order.job_id then
                finish(order,'That job is no longer assigned to me.')
            elseif order.workshop_job and job.completion_timer>=0 then
                order.status="I'm doing the workshop job."
            end
        elseif regular_work(job) then
            order.job_id=job.id
            order.status="I've started one of my assigned jobs."
        elseif not unit or order.age>=work_wait then
            finish(order,"I haven't picked up any assigned work.")
        end
    elseif order.kind=='haul' then
        local item=df.item.find(order.item_id)
        local carrier=item and dfhack.items.getHolderUnit(item)
        local ref=job and job.job_type==df.job_type.StoreItemInStockpile and #job.items>0 and job.items[0]
        local same_job=ref and job.id==order.job_id and ref.item==item and distance(job.pos,order.destination)==0
        if carrier and carrier.id==id then
            order.carried=true
            order.status="I'm carrying it to the stockpile."
        end
        local pos=item and item_location(item)
        order.missing=(same_job or carrier and carrier.id==id) and 0 or order.missing+poll_ticks
        if order.carried and not carrier and pos and distance(pos,order.destination)==0 then
            finish(order,'The item is in the stockpile.')
        elseif not item or carrier and carrier.id~=id or order.missing>=24 then
            finish(order,"I couldn't confirm delivery.")
        end
    else
        order.missing=job and job.id==order.job_id and 0 or order.missing+poll_ticks
        local workshop=df.building.find(order.workshop_id)
        if workshop_output(order,workshop) then
            finish(order,'The stone crafts are finished.')
        elseif not workshop or order.missing>=24 then
            finish(order,'No craft output confirmed.')
        elseif job and job.id==order.job_id and job.completion_timer>=0 then
            order.status="I'm working on the stone crafts."
        end
    end
    if not order.woodcut and active[id] and order.age-(order.started_at or 0)>=time_limit then
        finish(order,"I couldn't confirm the job finished.")
    end
end

local function poll()
    local changed=false
    local search,settlements={},{}
    for id,order in pairs(active) do
        local previous,queued,labor=order.status,order.queued,order.temporary_labor
        local ok,err=pcall(poll_order,id,order,search,settlements)
        if not ok then
            if not order.poll_error then dfhack.printerr('DwarfTalk player order '..id..': '..tostring(err)) end
            order.poll_error=true
            if order.age>=time_limit then finish(order,"I couldn't confirm the job finished.") end
        else
            order.poll_error=nil
        end
        if previous~=order.status or queued~=order.queued or labor~=order.temporary_labor or not active[id] then changed=true end
    end
    if changed or #settlements>0 then
        local recorded=persist()
        -- Update native stress after recording the once-only marker, in the
        -- same Lua tick. A failed site write leaves the stress untouched.
        for _,settlement in ipairs(settlements) do
            if recorded then settlement.personality.stress=settlement.stress
            else settlement.change.delta=nil end
        end
    end
    poll_id=next(active) and dfhack.timeout(poll_ticks,'ticks',poll) or nil
end

local function load_site()
    if site_loaded or not (dfhack.persistent and dfhack.isMapLoaded() and dfhack.world.isFortressMode()) then return end
    local ok,records=pcall(dfhack.persistent.getSiteData,storage_key,{})
    if not ok or type(records)~='table' then
        dfhack.printerr('DwarfTalk could not read saved player orders.')
        return
    end
    site_loaded=true
    local reconciled=false
    for _,record in ipairs(records) do
        local order=record.order
        latest[order.unit_id]=order
        if record.pending then
            if order.woodcut and order.woodcut.return_started then
                active[order.unit_id]=order
            elseif order.kind=='force' and not order.job_id then
                finish(order,"I couldn't start that priority job.")
                order.queued=nil
                reconciled=true
            elseif order.temporary_labor then
                local unit=df.unit.find(order.unit_id)
                local job=unit and unit.job.current_job
                if job and job.id==order.job_id and dfhack.job.getWorker(job)==unit then
                    active[order.unit_id]=order
                elseif order.woodcut then
                    active[order.unit_id]=order
                    end_woodcut(order,woodcutting.felled(order.woodcut))
                    order.queued=nil
                    reconciled=true
                else
                    finish(order,'That job is no longer assigned to me.')
                    order.queued=nil
                    reconciled=true
                end
            else
                active[order.unit_id]=order
            end
        elseif order.temporary_labor then
            release_labor(order)
            reconciled=true
        end
    end
    if reconciled then persist() end
    -- Reconcile existing IDs on the next tick. Loading never creates or assigns a job.
    if next(active) and not poll_id then poll_id=dfhack.timeout(poll_ticks,'ticks',poll) end
end

local busy_replies={
    Eat="I'm eating right now. Ask me in a bit.",
    Drink="I'm having a drink. Ask me in a bit.",
    Sleep="I'm trying to sleep. Ask me when I'm up.",
}

local function remember(order)
    latest[order.unit_id],active[order.unit_id]=order,order
    persist()
    if not poll_id then poll_id=dfhack.timeout(poll_ticks,'ticks',poll) end
end

function O.force(id,request)
    if not request then return 'Name a fortress job or activity.' end
    if request.kind=='help' then return 'Use the job name shown in the fortress job list.' end
    if request.kind=='status' then return O.issue(id,'status') end
    load_site()
    local unit=df.unit.find(id)
    if not force_available(unit) then return "I can't take a job right now." end
    if request.activity then
        return current_activity(unit,request.activity) and "I'm already doing that activity." or
            "The fortress decides when I can start that activity."
    end
    local personal=request.job and df.job_type_class[df.job_type.attrs[df.job_type[request.job]].type]=='LifeSupport'
    if not personal and not dfhack.units.isAdult(unit) then return "I'm too young to take this work request." end
    local running=active[id]
    local current=unit.job.current_job
    if running and running.woodcut and running.woodcut.return_started then return O.display_status(id) end
    if running and running.request and (running.request.kind==request.kind and running.request.job==request.job and
            running.request.reaction==request.reaction or
            current and running.job_id==current.id and matches_request(current,request)) then
        return O.display_status(id)
    end
    if running and running.temporary_labor then
        if running.job_id and current and running.job_id==current.id then
            return "I'm still working under the temporary assignment."
        end
        if running.woodcut then
            record_borrowed_axe(running,woodcutting.axe(unit))
            end_woodcut(running,woodcutting.felled(running.woodcut))
        else
            finish(running,'The temporary assignment was replaced.')
        end
        persist()
        if active[id] then return O.display_status(id) end
    end
    local order={kind='force',request=request,unit_id=id,age=0,missing=0}
    if request.job=='FellTree' and not matches_request(current,request) then
        order.woodcut=woodcutting.target(unit,adjacent_route)
        if not order.woodcut then return no_marked_tree end
        order.status="I'll take one of the marked trees."
        order.queued=df.global.pause_state or nil
        remember(order)
        return order.queued and O.display_status(id) or order.status
    end
    local job,details,reply,interrupted=force_target(unit,order,{})
    if job then
        start_priority(unit,order,job,details,interrupted)
        remember(order)
        return order.queued and O.display_status(id) or reply or order.status
    end
    if personal and request.job~='Eat' and request.job~='DrinkItem' then
        return "The fortress decides when I can start that activity."
    end
    dfhack.job.checkBuildingsNow()
    dfhack.job.checkDesignationsNow()
    order.status="I'm waiting for a chance to take that job."
    order.queued=df.global.pause_state or nil
    remember(order)
    return order.queued and O.display_status(id) or order.status
end

function O.issue(id,kind)
    if kind=='help' then return 'Ask me to get to work, haul goods, or make stone crafts.' end
    if kind=='status' then return O.display_status(id) or "I haven't taken a job from you yet." end
    local category=haul_categories[kind]
    if kind~='haul' and kind~='craft' and kind~='work' and not category then return end
    load_site()
    if active[id] then return O.display_status(id) end
    local unit=df.unit.find(id)
    if not unit or not dfhack.units.isActive(unit) or dfhack.units.isHidden(unit) or not dfhack.units.isSane(unit) then
        return "I can't take a job right now."
    end
    if not dfhack.units.isCitizen(unit) then return "I'm not a citizen here. I can't take fortress jobs." end
    if not dfhack.units.isAdult(unit) then return "I'm too young to take this work request." end
    local job=unit.job.current_job
    if job then
        if kind=='work' and regular_work(job) then return "I'm already doing one of my assigned jobs." end
        return busy_replies[df.job_type[job.job_type]] or "I'm busy right now. Ask me again later."
    end
    if unit.counters.unconscious>0 then return "I can't take a job right now." end
    -- An explicit request may interrupt casual leisure. DFHack still checks
    -- required activities, duties, confinement and uninterruptible needs.
    if not dfhack.units.isJobAvailable(unit,false) then return "I can't step away from what I'm doing yet." end
    if dfhack.units.getStressCategory(unit)<=1 then return "I've had enough for now. Ask me again later." end
    if kind=='craft' and unit.hist_figure_id<0 then return "I couldn't start that workshop job." end
    local order,reply
    if kind=='work' then
        order,reply=claim_workshop_job(unit)
        if not order then
            order,reply=haul(unit)
            if order then kind='haul' end
        end
        if not order then
            dfhack.job.checkBuildingsNow()
            dfhack.job.checkDesignationsNow()
            order={status="I'm waiting for an assigned job."}
            reply="There isn't a job I can take right now. I'll keep an eye out."
        end
    else
        order,reply=(kind=='craft' and craft or haul)(unit,category)
    end
    if order then
        order.kind,order.unit_id,order.age=category and 'haul' or kind,id,0
        order.queued=df.global.pause_state and reply~=order.status or nil
        order.missing=0
        remember(order)
    end
    return reply
end

function O.status(id)
    load_site()
    return latest[id] and latest[id].status
end

function O.stress_cost(id)
    load_site()
    local order=latest[id]
    return order and order.mood and order.mood.delta
end

function O.display_status(id)
    local status=O.status(id)
    if active[id] and active[id].queued and df.global.pause_state then
        if active[id].request and not active[id].job_id then return 'Priority request queued while paused.' end
        return active[id].job_id and 'Job queued while paused.' or 'Work check queued while paused.'
    end
    return status
end

dfhack.onStateChange.dwarf_talk_player_orders=function(code)
    if code==SC_MAP_LOADED then
        load_site()
    elseif code==SC_MAP_UNLOADED or code==SC_WORLD_UNLOADED then
        if poll_id then dfhack.timeout_active(poll_id,nil) end
        latest,active={},{}
        poll_id,site_loaded=nil,false
    end
end

load_site()
return O
