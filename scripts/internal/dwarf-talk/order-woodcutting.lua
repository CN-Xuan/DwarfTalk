--@ module = true
local W={}
order_woodcutting=W

local function coord(p) return xyz2pos(p.x,p.y,p.z) end
local function plain(p) return {x=p.x,y=p.y,z=p.z} end
local function tree_at(p)
    local tile=dfhack.maps.getTileType(coord(p))
    return tile and df.tiletype.attrs[tile].material==df.tiletype_material.TREE
end

function W.axe(unit)
    for _,entry in ipairs(unit.inventory) do
        local item=entry.item
        if item and entry.mode==df.inv_item_role_type.Weapon and df.item_weaponst:is_instance(item) and
                item.subtype.skill_melee==df.job_skill.AXE then return item end
    end
end

local function stockpile_at(pos)
    local b=pos and dfhack.buildings.findAtTile(pos)
    return b and df.building_stockpilest:is_instance(b) and b or nil
end

local function stored_axes()
    local axes={}
    for _,item in ipairs(df.global.world.items.other.WEAPON) do
        if item.subtype.skill_melee==df.job_skill.AXE and not dfhack.items.getHolderUnit(item) then
            local x,y,z=dfhack.items.getPosition(item)
            local pile=x and stockpile_at(xyz2pos(x,y,z))
            if pile then axes[tostring(item.id)]=pile.id end
        end
    end
    return axes
end

function W.target(unit,route)
    local world=df.global.world
    local best,nearest=nil,math.huge
    local function consider(p,job_id)
        if not tree_at(p) then return end
        local dest,score=route(unit,p)
        if dest and score<nearest then best,nearest={pos=plain(p),posted_id=job_id},score end
    end
    local jobs={}
    for _,job in require('utils').listpairs(world.jobs.list) do
        if job and job.job_type==df.job_type.FellTree then
            local p=job.pos
            jobs[('%d,%d,%d'):format(p.x,p.y,p.z)]=true
            if not job.flags.suspend and not job.flags.special and not dfhack.job.getWorker(job) then
                consider(p,job.id)
            end
        end
    end
    for _,block in ipairs(world.map.map_blocks) do
        if block.flags.designated then
            local p=block.map_pos
            for dx=0,15 do
                for dy=0,15 do
                    local d=block.designation[dx][dy]
                    if d.dig==df.tile_dig_designation.Default and not d.hidden and
                            df.tiletype.attrs[block.tiletype[dx][dy]].material==df.tiletype_material.TREE then
                        local x,y,z=p.x+dx,p.y+dy,p.z
                        if not jobs[('%d,%d,%d'):format(x,y,z)] then consider({x=x,y=y,z=z}) end
                    end
                end
            end
        end
    end
    return best
end

function W.job(id)
    if not id then return end
    for _,job in pairs(select(2,dfhack.job.listNewlyCreated(id)) or {}) do
        if job.id==id then return job end
    end
end

function W.reserve(unit,target)
    local pos=coord(target.pos)
    local d=dfhack.maps.getTileFlags(pos)
    if not d or d.hidden or not tree_at(pos) then return false end
    local job=W.job(target.posted_id)
    if job then
        local p=job.pos
        if dfhack.job.getWorker(job) or job.flags.suspend or job.job_type~=df.job_type.FellTree or
                p.x~=pos.x or p.y~=pos.y or p.z~=pos.z then return false end
    elseif not target.posted_id and d.dig==df.tile_dig_designation.Default then
        job=dfhack.job.createLinked()
        job.job_type=df.job_type.FellTree
        job.pos=pos
        job.flags.dessource=true
        job.flags.do_now=true
        d.dig=df.tile_dig_designation.No
        target.created=true
    else
        return false
    end
    job.flags.suspend=true
    local axe=W.axe(unit)
    target.job_id=job.id
    target.initial_axe=axe and axe.id
    target.axe_sources=not axe and stored_axes() or nil
    return true
end

function W.release(target)
    local job=W.job(target.job_id)
    if not job or job.job_type~=df.job_type.FellTree or not job.flags.suspend or dfhack.job.getWorker(job) then return end
    if target.created then
        dfhack.job.removeJob(job)
        local pos=coord(target.pos)
        local d=dfhack.maps.getTileFlags(pos)
        if d and d.dig==df.tile_dig_designation.No and tree_at(pos) then
            d.dig=df.tile_dig_designation.Default
            dfhack.maps.getTileBlock(pos).flags.designated=true
        end
    else
        job.flags.suspend=false
    end
    dfhack.job.checkDesignationsNow()
end

function W.felled(target) return not tree_at(target.pos) end

function W.returned(target)
    local item=df.item.find(target.borrowed_axe)
    if not item or dfhack.items.getHolderUnit(item) then return false end
    local x,y,z=dfhack.items.getPosition(item)
    local pile=x and stockpile_at(xyz2pos(x,y,z))
    if pile and (not target.storage_id or pile.id==target.storage_id) then return true end
    return false
end

return W
