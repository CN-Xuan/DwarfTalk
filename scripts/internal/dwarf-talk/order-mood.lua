--@ module = true
local M={}
order_mood=M

local pressure_scale={[0]=200,[1]=160,[2]=125}
local leisure_needs={Socialize={'Socialize','BeWithFriends','BeWithFamily'},
    Prayer={'PrayOrMeditate'}, Worship={'PrayOrMeditate'},
    Read={'LearnSomething'}, Performance={'MakeMerry','BeCreative'}, Play={'TakeItEasy'}}
local animal_targets={UNIT_MILKEE=true,UNIT_TRAINEE=true,UNIT_SLAUGHTEREE=true,
    UNIT_SHEAREE=true,UNIT_GELDEE=true}

local function personality(unit)
    local soul=unit and unit.status.current_soul
    return soul and soul.personality
end

local function pressing_need(unit,tokens)
    for _,token in ipairs(tokens) do
        local need=df.need_type[token]
        if need and dfhack.units.getFocusPenalty(unit,need)<=-1000 then return true end
    end
    return false
end

function M.interrupted_activity(unit)
    if unit.job.current_job or not personality(unit) then return false end
    local event=dfhack.units.getMainSocialEvent(unit)
    local tokens=event and leisure_needs[df.activity_event_type[event:getType()]]
    return tokens~=nil and pressing_need(unit,tokens)
end

local function recent_bad_work(p,job_type)
    local year,tick=df.global.cur_year,df.global.cur_year_tick
    for _,e in ipairs(p.emotions) do
        if e.thought==df.unit_thought_type.SatisfiedAtWork and e.subthought==job_type and
                (e.severity>=50 or e.strength>=50) then
            local age=(year-e.year)*403200+tick-e.year_tick
            local emotion=df.emotion_type.attrs[e.type]
            if age>=0 and age<=100800 and emotion and emotion.divider>0 and
                    not (e.flags.remembered_longterm or e.flags.remembered_shortterm or e.flags.remembered_reflected_on) then
                return true
            end
        end
    end
    return false
end

local function preferences(prefs,job,consuming,working_material)
    local liked=false
    for _,pref in ipairs(prefs) do
        if not pref.flags.visible then goto next_preference end
        if pref.type==df.unitpref_type.HateCreature then
            for _,ref in ipairs(job.general_refs) do
                if animal_targets[df.general_ref_type[ref:getType()]] then
                    local animal=ref:getUnit()
                    if animal and pref.creature_id==animal.race then return liked,true end
                end
            end
        elseif consuming and pref.type==df.unitpref_type.LikeFood or
                working_material and pref.type==df.unitpref_type.LikeMaterial then
            if working_material and job.mat_type>=0 and job.mat_index>=0 and
                    job.mat_type==pref.mattype and job.mat_index==pref.matindex then liked=true end
            for _,ref in ipairs(job.items) do
                local item=ref.item
                if item and (not consuming or item:getType()==pref.item_type) and
                        item:getMaterial()==pref.mattype and item:getMaterialIndex()==pref.matindex then liked=true end
            end
        end
        ::next_preference::
    end
    return liked,false
end

local function task_points(unit,job,p,interrupted)
    local attrs=df.job_type.attrs[job.job_type]
    local class=df.job_type_class[attrs.type]
    local crafting=job.job_type==df.job_type.MakeCrafts or
        class=='Manufacture' and attrs.item>=0 and attrs.item~=df.item_type.FOOD
    local drink=job.job_type==df.job_type.DrinkItem
    local meal=job.job_type==df.job_type.Eat
    local liked,disliked=preferences(unit.status.current_soul.preferences,job,meal or drink,
        crafting or class=='Improvement' or class=='Carving')
    if disliked or recent_bad_work(p,job.job_type) then return 300 end
    if interrupted then return 180 end
    if liked or drink and pressing_need(unit,{'DrinkAlcohol'}) or meal and pressing_need(unit,{'EatGoodMeal'}) or
            crafting and pressing_need(unit,{'CraftObject'}) then return 40 end
    return 100
end

function M.measure(unit,job,interrupted)
    local p=personality(unit)
    if not p then return end
    local points=task_points(unit,job,p,interrupted)
    local scale=pressure_scale[dfhack.units.getStressCategory(unit)] or 100
    local stress=math.min(p.stress+math.min(600,math.floor((points*scale+50)/100)),2147483647)
    return stress-p.stress,p,stress
end

return M
