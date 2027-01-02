-- Vehicle Repair Overhaul ++
-- Read-only helpers shared by client UI and server validation.

require "Vehicles/TimedActions/ISWashVehicle"

VRO = VRO or {}

-- Matches ISWashVehicle's internal AREAS list for clearing blood on all sides.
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

local function predicateToolUsable(item)
    if not item or item:isBroken() then return false end
    return item:getConditionMax() <= 0 or item:getCondition() > 0
end

local function predicateBlowTorchUsable(item)
    return item ~= nil and not item:isBroken() and item:getCurrentUses() > 0
end

local function predicateNotBroken(item)
    return item ~= nil and not item:isBroken()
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

function VRO.GetPerkLevel(player, perk)
    if not player or not perk then return 0 end
    return player:getPerkLevel(perk) or 0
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

local paintScratchList = nil

-- Prefers a bucket that is not currently held; still returns a held bucket as fallback.
function VRO.FindFullPaintBucket(player)
    if not player then return nil end
    local primary = player:getPrimaryHandItem()
    local secondary = player:getSecondaryHandItem()
    local fallback = nil
    local found = nil
    if not paintScratchList then
        paintScratchList = ArrayList.new()
    else
        paintScratchList:clear()
    end
    local list = player:getInventory():getAllTagEvalRecurse(ItemTag.PAINT, VRO.IsFullPaintBucket, paintScratchList)
    for i = 0, list:size() - 1 do
        local item = list:get(i)
        if item ~= primary and item ~= secondary then
            found = item
            break
        elseif not fallback then
            fallback = item
        end
    end
    return found or fallback
end

function VRO.GetCleaningTool(player)
    if not player then return nil end
    return player:getInventory():getFirstTagEvalRecurse(ItemTag.CLEAN_STAINS, predicateNotBroken)
end

function VRO.HasCleaningTool(player)
    return VRO.GetCleaningTool(player) ~= nil
end

function VRO.GetWaterAmount(player)
    if not player then return 0 end
    return ISWashVehicle.getWaterAmountForPlayer(player) or 0
end

function VRO.GetCleanResources(player)
    if not player then return nil, 0 end
    return VRO.GetCleaningTool(player), VRO.GetWaterAmount(player)
end

function VRO.FindWrench(player)
    if not player then return nil end
    return player:getInventory():getFirstTagEvalRecurse(ItemTag.WRENCH, predicateToolUsable)
end

function VRO.HasRustOrBlood(vehicle)
    if not vehicle then return false end
    if vehicle:getRust() > 0.005 then return true end
    return ISWashVehicle.hasBlood(vehicle)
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
    if dist == nil then return false end
    local radius = 0
    local script = vehicle:getScript()
    local extents = script and script:getExtents() or nil
    if extents then
        local ex = extents:x() or 0
        local ez = extents:z() or 0
        radius = math.sqrt(ex * ex + ez * ez) * 0.5
    end
    return dist <= radius + VRO_Config.interactDistance
end

-- ---------------------------------------------------------------------------
-- Restore Vehicle helpers
-- ---------------------------------------------------------------------------

VRO.RESTORE_TOOL_KEYS = {
    "blowtorch",
    "weldingMask",
    "wrench",
    "screwdriver",
    "sewingNeedle",
}

VRO.RESTORE_MATERIAL_TYPES = {
    "Base.SheetMetal",
    "Base.SmallSheetMetal",
    "Base.GlassPanel",
    "Base.Screws",
    "Base.LeatherStrips",
    "Base.Leather_Crude_Medium",
    "Base.Woodglue",
    "Base.Glue",
    "Base.ElectronicsScrap",
    "Base.EngineParts",
    "Base.TirePiece",
}

local DRAINABLE_MATERIAL_TYPES = {
    ["Base.Woodglue"] = true,
    ["Base.Glue"] = true,
}

local RestoreRules = nil

local function getRestoreRules()
    if not RestoreRules then
        RestoreRules = require("VRO/RestoreRules")
    end
    return RestoreRules
end

local function newRestoreMaterialCounts()
    local counts = {}
    for i = 1, #VRO.RESTORE_MATERIAL_TYPES do
        counts[VRO.RESTORE_MATERIAL_TYPES[i]] = 0
    end
    return counts
end

function VRO.GetRestoreResources(player)
    local counts = newRestoreMaterialCounts()
    local tools = {
        blowtorch = false,
        weldingMask = false,
        wrench = false,
        screwdriver = false,
        sewingNeedle = false,
    }
    if not player then return { counts = counts, tools = tools } end

    local inv = player:getInventory()
    tools.blowtorch = inv:getFirstTagEvalRecurse(ItemTag.BLOW_TORCH, predicateBlowTorchUsable) ~= nil
    tools.weldingMask = inv:getFirstTagEvalRecurse(ItemTag.WELDING_MASK, predicateToolUsable) ~= nil
    tools.wrench = inv:getFirstTagEvalRecurse(ItemTag.WRENCH, predicateToolUsable) ~= nil
    tools.screwdriver = inv:getFirstTagEvalRecurse(ItemTag.SCREWDRIVER, predicateToolUsable) ~= nil
    tools.sewingNeedle = inv:getFirstTagEvalRecurse(ItemTag.SEWING_NEEDLE, predicateToolUsable) ~= nil

    visitInventory(player, function(item)
        local fullType = item:getFullType()
        local count = counts[fullType]
        if count ~= nil then
            if DRAINABLE_MATERIAL_TYPES[fullType] then
                local uses = item.getCurrentUses and item:getCurrentUses() or 1
                counts[fullType] = count + math.max(0, uses)
            else
                counts[fullType] = count + 1
            end
        end
    end)

    return { counts = counts, tools = tools }
end

-- Full client/server Restore Vehicle plan.
function VRO.GetRestorePlan(player, vehicle)
    local plan = {
        canRestore = false,
        wreck = false,
        hasDamaged = false,
        skillsOk = false,
        toolsOk = false,
        materialsOk = false,
        levels = { mechanics = 0, welding = 0, electricity = 0, tailoring = 0 },
        skillNeeds = {
            mechanics = VRO_Config.restoreLevelMechanics,
            welding = VRO_Config.restoreLevelWelding,
            electricity = VRO_Config.restoreLevelElectricity,
            tailoring = VRO_Config.restoreLevelTailoring,
        },
        materialChecks = {},
        available = {},
        resources = { counts = {}, tools = {} },
        vehiclePlan = nil,
        requirements = {
            damagedParts = 0, sheetUnits = 0, glassPanes = 0, screws = 0,
            leatherUnits = 0, woodUnits = 0, scrapElectronics = 0,
            engineParts = 0, tirePieces = 0,
        },
    }
    if not vehicle then return plan end

    plan.wreck = VRO.IsWreck(vehicle)
    if plan.wreck then return plan end

    local vehiclePlan = getRestoreRules().BuildVehiclePlan(vehicle)
    plan.vehiclePlan = vehiclePlan
    plan.requirements = vehiclePlan.requirements
    local req = plan.requirements
    plan.hasDamaged = (req.damagedParts or 0) > 0
    if not plan.hasDamaged then return plan end

    plan.levels = {
        mechanics = VRO.GetMechanicsLevel(player),
        welding = VRO.GetPerkLevel(player, Perks.MetalWelding),
        electricity = VRO.GetPerkLevel(player, Perks.Electricity),
        tailoring = VRO.GetPerkLevel(player, Perks.Tailoring),
    }
    plan.skillsOk = plan.levels.mechanics >= plan.skillNeeds.mechanics
        and plan.levels.welding >= plan.skillNeeds.welding
        and plan.levels.electricity >= plan.skillNeeds.electricity
        and plan.levels.tailoring >= plan.skillNeeds.tailoring

    local resources = VRO.GetRestoreResources(player)
    plan.resources = resources
    local counts = resources.counts
    local haveTools = resources.tools
    local neededTools = vehiclePlan.tools
    plan.toolsOk = true
    for i = 1, #VRO.RESTORE_TOOL_KEYS do
        local key = VRO.RESTORE_TOOL_KEYS[i]
        if neededTools[key] and not haveTools[key] then
            plan.toolsOk = false
            break
        end
    end

    local sheetWeight = VRO_Config.sheetMetalUnits or 4
    plan.available = {
        sheetUnits = counts["Base.SheetMetal"] * sheetWeight + counts["Base.SmallSheetMetal"],
        glassPanes = counts["Base.GlassPanel"],
        screws = counts["Base.Screws"],
        leatherUnits = counts["Base.LeatherStrips"] + counts["Base.Leather_Crude_Medium"] * 2,
        woodUnits = counts["Base.Woodglue"] * 2 + counts["Base.Glue"],
        scrapElectronics = counts["Base.ElectronicsScrap"],
        engineParts = counts["Base.EngineParts"],
        tirePieces = counts["Base.TirePiece"],
    }

    local checks = {
        { key = "sheetUnits", have = plan.available.sheetUnits, need = req.sheetUnits or 0 },
        { key = "glassPanes", have = plan.available.glassPanes, need = req.glassPanes or 0 },
        { key = "screws", have = plan.available.screws, need = req.screws or 0 },
        { key = "leatherUnits", have = plan.available.leatherUnits, need = req.leatherUnits or 0 },
        { key = "woodUnits", have = plan.available.woodUnits, need = req.woodUnits or 0 },
        { key = "scrapElectronics", have = plan.available.scrapElectronics, need = req.scrapElectronics or 0 },
        { key = "engineParts", have = plan.available.engineParts, need = req.engineParts or 0 },
        { key = "tirePieces", have = plan.available.tirePieces, need = req.tirePieces or 0 },
    }
    plan.materialChecks = checks
    plan.materialsOk = true
    for i = 1, #checks do
        local check = checks[i]
        if check.have < check.need then
            plan.materialsOk = false
            break
        end
    end

    plan.canRestore = plan.skillsOk and plan.toolsOk and plan.materialsOk
    return plan
end

-- Shared blocking reason used by the client notification and server validation.
function VRO.GetRestoreFailure(plan)
    if not plan then return "IGUI_VRO_RestoreNothing", true end
    if plan.wreck then return "IGUI_VRO_Wreck", true end
    if not plan.hasDamaged then return "IGUI_VRO_RestoreNothing", false end
    if not plan.skillsOk then return "IGUI_VRO_RestoreNeedSkills", true end
    if not plan.toolsOk then return "IGUI_VRO_RestoreNeedTools", true end
    if not plan.materialsOk then return "IGUI_VRO_RestoreNeedMaterials", true end
    if not plan.canRestore then return "IGUI_VRO_RestoreNothing", true end
    return nil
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

    if player then
        plan.hasWrench = VRO.FindWrench(player) ~= nil
        plan.availableParts = player:getInventory():getNumberOfItem("EngineParts", false, true)
    end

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
