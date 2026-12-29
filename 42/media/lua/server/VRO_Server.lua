-- Vehicle Repair Overhaul ++
-- Server-authoritative handlers. In singleplayer, client code shares this Lua state,
-- so VRO.HandleServerResult exists and receives results directly. On a dedicated
-- server only this file and shared files load, and results go over sendServerCommand.

VRO = VRO or {}

function VRO.SendResult(player, command, data)
    if not player or not data then return end
    data.playerNum = player:getPlayerNum()
    if VRO.HandleServerResult then
        VRO.HandleServerResult(player, command, data)
    else
        sendServerCommand(player, VRO_Config.module, command, data)
    end
end

function VRO.SendMessage(player, key, bad, ...)
    local message = getText(key, ...)
    VRO.SendResult(player, "message", { message = message, bad = bad and true or false })
end

local function takeItem(player, item)
    if not item then return false end
    local container = item:getContainer()
    if not container then return false end

    local unequipped = false
    if player:getPrimaryHandItem() == item then
        player:setPrimaryHandItem(nil)
        unequipped = true
    end
    if player:getSecondaryHandItem() == item then
        player:setSecondaryHandItem(nil)
        unequipped = true
    end

    container:DoRemoveItem(item)
    sendRemoveItemFromContainer(container, item)
    if unequipped then
        sendEquip(player)
    end
    return true
end

local function giveEmptyPaintBucket(player)
    local inv = player:getInventory()
    local empty = inv:AddItem(VRO_Config.emptyPaintBucket)
    if empty then
        sendAddItemToContainer(inv, empty)
    end
    return empty
end

local function consumeWater(player, amount)
    if VRO.GetWaterAmount(player) + 0.0001 < amount then return false end
    local list = VRO.GetInventoryItems(player, function(item)
        local fc = item:getFluidContainer()
        if not fc or fc:getAmount() <= 0 then return false end
        return fc:contains(Fluid.Water) or fc:contains(Fluid.TaintedWater)
    end)

    local remaining = amount
    for i = 0, list:size() - 1 do
        if remaining <= 0.0001 then break end
        local item = list:get(i)
        local fc = item:getFluidContainer()
        if fc then
            local take = math.min(fc:getAmount(), remaining)
            if take > 0 then
                fc:adjustAmount(fc:getAmount() - take)
                remaining = remaining - take
                sendItemStats(item)
            end
        end
    end
    return remaining <= 0.0001
end

local function removeEngineParts(player, count)
    if count <= 0 then return 0 end
    local list = VRO.GetInventoryItems(player, function(item)
        return item:getType() == "EngineParts"
    end)
    local removed = 0
    for i = 0, list:size() - 1 do
        if removed >= count then break end
        if takeItem(player, list:get(i)) then
            removed = removed + 1
        end
    end
    return removed
end

local function failRepaint(player, args, skin, key, ...)
    VRO.SendResult(player, "repaintResult", {
        requestId = args and args.requestId or nil,
        ok = false,
        skin = skin,
        message = getText(key, ...),
    })
end

local function handleRepaint(player, args)
    args = args or {}
    local vehicle = getVehicleById(args.vehicle)
    if not vehicle then
        failRepaint(player, args, -1, "IGUI_VRO_StaleVehicle")
        return
    end

    local currentSkin = vehicle:getSkinIndex()
    local function fail(key, ...)
        failRepaint(player, args, currentSkin, key, ...)
    end

    if not VRO.IsPlayerNearVehicle(player, vehicle) then
        fail("IGUI_VRO_TooFar")
        return
    end
    if VRO.IsWreck(vehicle) then
        fail("IGUI_VRO_Wreck")
        return
    end

    local index = tonumber(args.index)
    if not VRO.HasAlternateSkins(vehicle) or not VRO.CanRepaintVehicle(vehicle) then
        fail("IGUI_VRO_RepaintUnavailable")
        return
    end
    if not VRO.IsValidSkinIndex(vehicle, index) then
        fail("IGUI_VRO_StaleVehicle")
        return
    end
    if index == currentSkin then
        fail("IGUI_VRO_RepaintSameSkin")
        return
    end

    local bucket = VRO.FindFullPaintBucket(player)
    if not bucket then
        fail("IGUI_VRO_NeedPaint")
        return
    end
    if not takeItem(player, bucket) then
        fail("IGUI_VRO_NeedPaint")
        return
    end
    giveEmptyPaintBucket(player)

    vehicle:setSkinIndex(index)
    vehicle:transmitSkinIndex()

    VRO.SendResult(player, "repaintResult", {
        requestId = args.requestId,
        ok = true,
        vehicle = args.vehicle,
        skin = index,
        message = getText("IGUI_VRO_RepaintSuccess"),
    })
end

local function handleDeepClean(player, args)
    args = args or {}
    local vehicle = getVehicleById(args.vehicle)
    if not vehicle then
        VRO.SendMessage(player, "IGUI_VRO_StaleVehicle", true)
        return
    end
    if not VRO.IsPlayerNearVehicle(player, vehicle) then
        VRO.SendMessage(player, "IGUI_VRO_TooFar", true)
        return
    end
    if VRO.IsWreck(vehicle) then
        VRO.SendMessage(player, "IGUI_VRO_Wreck", true)
        return
    end
    if not VRO.HasRustOrBlood(vehicle) then
        VRO.SendMessage(player, "IGUI_VRO_CleanNothing", false)
        return
    end
    if not VRO.HasCleaningTool(player) then
        VRO.SendMessage(player, "IGUI_VRO_CleanNeedTool", true)
        return
    end
    if not VRO.HasWater(player) then
        VRO.SendMessage(player, "IGUI_VRO_CleanNeedWater", true)
        return
    end
    if not consumeWater(player, VRO_Config.waterUnits) then
        VRO.SendMessage(player, "IGUI_VRO_CleanNeedWater", true)
        return
    end

    vehicle:setRust(0.0)
    for _, area in ipairs(VRO.BLOOD_AREAS) do
        vehicle:setBloodIntensity(area.id, 0.0)
    end
    vehicle:transmitRust()
    vehicle:transmitBlood()

    VRO.SendMessage(player, "IGUI_VRO_CleanSuccess", false)
end

local function handleRestoreEngineQuality(player, args)
    args = args or {}
    local vehicle = getVehicleById(args.vehicle)
    if not vehicle then
        VRO.SendMessage(player, "IGUI_VRO_StaleVehicle", true)
        return
    end
    if not VRO.IsPlayerNearVehicle(player, vehicle) then
        VRO.SendMessage(player, "IGUI_VRO_TooFar", true)
        return
    end

    local plan = VRO.GetEngineRestorePlan(player, vehicle)
    if not plan.canRestore then
        if plan.wreck then
            VRO.SendMessage(player, "IGUI_VRO_Wreck", true)
        elseif not plan.installed then
            VRO.SendMessage(player, "IGUI_VRO_QualityNoEngine", true)
        elseif plan.level < VRO_Config.qualityRepairLevel then
            VRO.SendMessage(player, "IGUI_VRO_QualityNeedSkill", true, VRO_Config.qualityRepairLevel)
        elseif not plan.hasWrench then
            VRO.SendMessage(player, "IGUI_VRO_QualityNeedWrench", true)
        elseif plan.gap <= 0 then
            VRO.SendMessage(player, "IGUI_VRO_QualityAtMax", false)
        else
            VRO.SendMessage(player, "IGUI_VRO_QualityNoParts", true)
        end
        return
    end

    local removed = removeEngineParts(player, plan.usedParts)
    if removed <= 0 then
        VRO.SendMessage(player, "IGUI_VRO_QualityNoParts", true)
        return
    end

    local perPart = math.max(1, math.floor(tonumber(VRO_Config.qualityPerPart) or 1))
    local newQuality = math.min(100, plan.quality + removed * perPart)

    -- setEngineFeature() scales its loudness argument before storing it. Feed it the
    -- inverse of the already-stored loudness so the engine's loudness is unchanged.
    local storedLoudness = tonumber(vehicle:getEngineLoudness()) or 0
    local scale = VRO_Config.engineLoudnessScale
    local loudnessInput = 0
    if storedLoudness > 0 and scale and scale > 0 then
        loudnessInput = math.ceil(storedLoudness / scale)
    end
    vehicle:setEngineFeature(newQuality, loudnessInput, tonumber(vehicle:getEnginePower()) or 0)
    vehicle:transmitEngine()

    VRO.SendMessage(player, "IGUI_VRO_QualityRestored", false, newQuality)
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= VRO_Config.module or not player then return end
    if command == "repaint" then
        handleRepaint(player, args)
    elseif command == "deepClean" then
        handleDeepClean(player, args)
    elseif command == "restoreEngineQuality" then
        handleRestoreEngineQuality(player, args)
    end
end)
