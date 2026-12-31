-- Vehicle Repair Overhaul ++
-- Read-only helpers shared by client UI and server validation.

VRO = VRO or {}

VRO.BLOOD_AREAS = {
    { id = "Front", area = "Engine" },
    { id = "Rear", area = "TruckBed" },
    { id = "Left", area = "SeatLeft" },
    { id = "Left", area = "SeatFrontLeft" },
    { id = "Right", area = "SeatRight" },
    { id = "Right", area = "SeatFrontRight" },
}

local scratchList = nil
local activeVisitor = nil

local function visitItemCallback(item)
    activeVisitor(item)
    return false
end

-- Single-pass inventory visitor.  The visitor only reads values; the Java list
-- and callback are reused to avoid allocations on every UI/tooltip/timed-action
-- validation pass.  save/restore keeps nested visits safe.
local function visitInventory(player, visitor)
    if not player or not visitor then return end
    if not scratchList then
        scratchList = ArrayList.new()
    else
        scratchList:clear()
    end
    local previous = activeVisitor
    activeVisitor = visitor
    player:getInventory():getAllEvalRecurse(visitItemCallback, scratchList)
    activeVisitor = previous
end

function VRO.NowMs()
    return getTimestampMs and getTimestampMs() or 0
end

-- Returns a fresh ArrayList of carried items (main inventory and bags) matching predicate.
function VRO.GetInventoryItems(player, predicate)
    local list = ArrayList.new()
    if not player or not predicate then return list end
    player:getInventory():getAllEvalRecurse(predicate, list)
    return list
end

function VRO.GetMechanicsLevel(player)
    if not player then return 0 end
    return player:getPerkLevel(Perks.Mechanics) or 0
end

function VRO.IsWreck(vehicle)
    if not vehicle then return false end
    local script = vehicle:getScript()
    local name = script and script:getName() or ""
    return string.find(name, "Burnt", 1, true) ~= nil
        or string.find(name, "Smashed", 1, true) ~= nil
end

function VRO.HasAlternateSkins(vehicle)
    return vehicle ~= nil and vehicle:getSkinCount() > 1
end

-- Mirrors vanilla ISVehicleHSV: a skin index of -1 means no selectable skin set.
function VRO.IsValidSkinIndex(vehicle, index)
    if not vehicle or type(index) ~= "number" then return false end
    if index ~= math.floor(index) then return false end
    return index >= 0 and index < vehicle:getSkinCount()
end

function VRO.CanRepaintVehicle(vehicle)
    if not vehicle or VRO.IsWreck(vehicle) then return false end
    if not VRO.HasAlternateSkins(vehicle) then return false end
    local current = vehicle:getSkinIndex()
    return current ~= nil and current >= 0 and current < vehicle:getSkinCount()
end

function VRO.IsFullPaintBucket(item)
    if not item then return false end
    if not item:hasTag(ItemTag.PAINT) then return false end
    return item:getCurrentUses() >= VRO_Config.paintUsesRequired
end

-- Prefers a bucket that is not currently held; still returns a held bucket as fallback.
function VRO.FindFullPaintBucket(player)
    if not player then return nil end
    local primary = player:getPrimaryHandItem()
    local secondary = player:getSecondaryHandItem()
    local fallback = nil
    local found = nil
    visitInventory(player, function(item)
        if found then return end
        if not VRO.IsFullPaintBucket(item) then return end
        if item ~= primary and item ~= secondary then
            found = item
        elseif not fallback then
            fallback = item
        end
    end)
    return found or fallback
end

function VRO.GetCleaningTool(player)
    if not player then return nil end
    local tool = nil
    visitInventory(player, function(item)
        if not tool and item:hasTag(ItemTag.CLEAN_STAINS) and not item:isBroken() then
            tool = item
        end
    end)
    return tool
end

function VRO.HasCleaningTool(player)
    return VRO.GetCleaningTool(player) ~= nil
end

function VRO.GetWaterAmount(player)
    if not player then return 0 end
    local total = 0
    visitInventory(player, function(item)
        local fc = item:getFluidContainer()
        if fc and fc:getAmount() > 0
                and (fc:contains(Fluid.Water) or fc:contains(Fluid.TaintedWater)) then
            total = total + fc:getAmount()
        end
    end)
    return total
end

-- Single inventory pass for menus, tooltips and timed-action validation.
function VRO.GetCleanResources(player)
    if not player then return nil, 0 end
    local tool, water = nil, 0
    visitInventory(player, function(item)
        if not tool and item:hasTag(ItemTag.CLEAN_STAINS) and not item:isBroken() then
            tool = item
        end
        local fc = item:getFluidContainer()
        if fc and fc:getAmount() > 0
                and (fc:contains(Fluid.Water) or fc:contains(Fluid.TaintedWater)) then
            water = water + fc:getAmount()
        end
    end)
    return tool, water
end

function VRO.HasWater(player)
    return VRO.GetWaterAmount(player) + 0.0001 >= VRO_Config.waterUnits
end

function VRO.FindWrench(player)
    if not player then return nil end
    local wrench = nil
    visitInventory(player, function(item)
        if not wrench and item:hasTag(ItemTag.WRENCH) and not item:isBroken()
                and item:getCondition() > 0 then
            wrench = item
        end
    end)
    return wrench
end

function VRO.HasRustOrBlood(vehicle)
    if not vehicle then return false end
    if vehicle:getRust() > 0.005 then return true end
    local script = vehicle:getScript()
    if not script then return false end
    for _, area in ipairs(VRO.BLOOD_AREAS) do
        if script:getAreaById(area.area) and vehicle:getBloodIntensity(area.id) > 0 then
            return true
        end
    end
    return false
end

function VRO.GetEnginePart(vehicle)
    if not vehicle then return nil end
    local part = vehicle:getPartById("Engine")
    if part == nil and type(vehicle.getEngine) == "function" then
        part = vehicle:getEngine()
    end
    return part
end

function VRO.IsPlayerNearVehicle(player, vehicle)
    if not player or not vehicle or not vehicle:getSquare() then return false end
    local dist = player:DistTo(vehicle:getX(), vehicle:getY())
    return dist ~= nil and dist <= VRO_Config.interactDistance
end

-- Returns everything the UI and server need to decide whether / how much Engine Quality can be restored.
function VRO.GetEngineRestorePlan(player, vehicle)
    local plan = {
        canRestore = false,
        quality = 0,
        gap = 100,
        level = VRO.GetMechanicsLevel(player),
        hasWrench = false,
        installed = false,
        availableParts = 0,
        neededParts = 0,
        usedParts = 0,
        gain = 0,
        newQuality = 0,
        wreck = false,
        part = nil,
    }
    if not vehicle then return plan end

    plan.wreck = VRO.IsWreck(vehicle)
    local part = VRO.GetEnginePart(vehicle)
    plan.part = part
    -- An Engine part can be installed without a removable inventory item (common on
    -- custom/modded vehicles). Vanilla Repair Engine treats the Engine entry itself
    -- as proof of installation, so do the same here.
    plan.installed = part ~= nil

    local quality = tonumber(vehicle:getEngineQuality()) or 0
    quality = math.max(0, math.min(100, math.floor(quality)))
    plan.quality = quality
    plan.gap = 100 - quality

    -- One inventory pass counts Spare Engine Parts and looks for a usable wrench.
    local hasWrench, availableParts = false, 0
    if player then
        visitInventory(player, function(item)
            if item:getType() == "EngineParts" then
                availableParts = availableParts + 1
            elseif not hasWrench and item:hasTag(ItemTag.WRENCH)
                    and not item:isBroken() and item:getCondition() > 0 then
                hasWrench = true
            end
        end)
    end
    plan.hasWrench = hasWrench
    plan.availableParts = availableParts

    local perPart = math.max(1, math.floor(tonumber(VRO_Config.qualityPerPart) or 1))
    if plan.gap > 0 then
        plan.neededParts = math.ceil(plan.gap / perPart)
        plan.usedParts = math.min(plan.availableParts, plan.neededParts)
        plan.gain = math.min(plan.gap, plan.usedParts * perPart)
    end
    plan.newQuality = math.min(100, quality + plan.gain)

    plan.canRestore = (not plan.wreck)
        and plan.installed
        and plan.level >= VRO_Config.qualityRepairLevel
        and plan.hasWrench
        and plan.gap > 0
        and plan.usedParts > 0
    return plan
end
