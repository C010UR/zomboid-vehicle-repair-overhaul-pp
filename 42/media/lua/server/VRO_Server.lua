-- Vehicle Repair Overhaul ++
-- Server-authoritative handlers. Timed actions invoke VRO.Server.execute* directly
-- inside complete() (which B42 executes on the server in MP and locally in SP).
-- The repaint UI uses sendClientCommand("VRO", "repaint", ...) because it has no timed action.

local RestoreRules = require("VRO/RestoreRules")

VRO = VRO or {}
VRO.Server = VRO.Server or {}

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
    local args = { ... }
    VRO.SendResult(player, "message", {
        key = key,
        args = #args > 0 and args or nil,
        bad = bad and true or false,
    })
end

local function notifyMechanicDone(player, success)
    if player and IsoObjectChange and IsoObjectChange.MECHANIC_ACTION_DONE then
        player:sendObjectChange(IsoObjectChange.MECHANIC_ACTION_DONE, { success = success and true or false })
    end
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
    local list = VRO.GetInventoryItems(player, function(item)
        local fc = item:getFluidContainer()
        if not fc or fc:getAmount() < 0.1 then return false end
        return fc:contains(Fluid.Water) or fc:contains(Fluid.TaintedWater)
    end)

    local available = 0
    for i = 0, list:size() - 1 do
        local fc = list:get(i):getFluidContainer()
        if fc then available = available + fc:getAmount() end
    end
    if available + 0.0001 < amount then return false end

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
    local itemsToRemove = player:getInventory():getSomeTypeRecurse("EngineParts", count)
    local removed = 0
    for i = 0, itemsToRemove:size() - 1 do
        if takeItem(player, itemsToRemove:get(i)) then
            removed = removed + 1
        end
    end
    return removed
end

local restoreMaterialTypes = nil

local function isRestoreMaterial(item)
    return restoreMaterialTypes[item:getFullType()] == true
end

local function collectRestoreMaterials(player)
    if not restoreMaterialTypes then
        restoreMaterialTypes = {}
        for i = 1, #VRO.RESTORE_MATERIAL_TYPES do
            restoreMaterialTypes[VRO.RESTORE_MATERIAL_TYPES[i]] = true
        end
    end
    local buckets = {}
    local list = VRO.GetInventoryItems(player, isRestoreMaterial)
    for i = 0, list:size() - 1 do
        local item = list:get(i)
        local fullType = item:getFullType()
        local bucket = buckets[fullType]
        if not bucket then
            bucket = {}
            buckets[fullType] = bucket
        end
        bucket[#bucket + 1] = item
    end
    return buckets
end

local function consumeListItemCount(player, list, count)
    local need = math.floor(tonumber(count) or 0)
    if need <= 0 or not list then return end
    for i = 1, #list do
        if need <= 0 then break end
        if takeItem(player, list[i]) then
            need = need - 1
        end
    end
end

local function consumeSheetUnits(player, large, small, need)
    need = math.floor(tonumber(need) or 0)
    if need <= 0 then return end
    local sheetWeight = VRO_Config.sheetMetalUnits or 4
    large = large or {}
    small = small or {}
    local li, si = 1, 1
    while need > 0 do
        if need >= sheetWeight and li <= #large then
            if takeItem(player, large[li]) then need = need - sheetWeight end
            li = li + 1
        elseif si <= #small then
            if takeItem(player, small[si]) then need = need - 1 end
            si = si + 1
        elseif li <= #large then
            if takeItem(player, large[li]) then need = 0 end
            li = li + 1
        else
            break
        end
    end
end

local function consumeLeatherUnits(player, strips, hides, need)
    need = math.floor(tonumber(need) or 0)
    if need <= 0 then return end
    strips = strips or {}
    hides = hides or {}
    local si, hi = 1, 1
    while need > 0 do
        if si <= #strips then
            if takeItem(player, strips[si]) then need = need - 1 end
            si = si + 1
        elseif hi <= #hides then
            if takeItem(player, hides[hi]) then need = math.max(0, need - 2) end
            hi = hi + 1
        else
            break
        end
    end
end

local function consumeDrainableUses(list, unitPerUse, need)
    if need <= 0 or not list then return need end
    for i = 1, #list do
        if need <= 0 then break end
        local item = list[i]
        local uses = item and item.getCurrentUses and item:getCurrentUses() or 0
        while need > 0 and uses > 0 do
            item:Use(false, false, true)
            uses = uses - 1
            need = math.max(0, need - unitPerUse)
        end
        if item and uses > 0 then
            sendItemStats(item)
        end
    end
    return need
end

local function consumeWoodUnits(glue, woodglue, need)
    need = math.floor(tonumber(need) or 0)
    if need <= 0 then return end
    need = consumeDrainableUses(glue, 1, need)
    if need > 0 then
        consumeDrainableUses(woodglue, 2, need)
    end
end

local function consumeRestoreMaterials(player, req)
    if not req then return end
    local buckets = collectRestoreMaterials(player)
    consumeSheetUnits(player, buckets["Base.SheetMetal"], buckets["Base.SmallSheetMetal"], req.sheetUnits)
    consumeLeatherUnits(player, buckets["Base.LeatherStrips"], buckets["Base.Leather_Crude_Medium"], req.leatherUnits)
    consumeWoodUnits(buckets["Base.Glue"], buckets["Base.Woodglue"], req.woodUnits)
    consumeListItemCount(player, buckets["Base.GlassPanel"], req.glassPanes)
    consumeListItemCount(player, buckets["Base.Screws"], req.screws)
    consumeListItemCount(player, buckets["Base.ElectronicsScrap"], req.scrapElectronics)
    consumeListItemCount(player, buckets["Base.EngineParts"], req.engineParts)
    consumeListItemCount(player, buckets["Base.TirePiece"], req.tirePieces)
end

local function restoreInstalledParts(vehicle)
    local restored = {}
    local count = vehicle:getPartCount()
    for i = 1, count do
        local part = vehicle:getPartByIndex(i - 1)
        if part and RestoreRules.IsInstalledPart(part) and part:getCondition() < 100 then
            local inv = part:getInventoryItem()
            -- doInventoryItemStats resets container content (fuel) to the item capacity.
            local contentAmount = nil
            if part:isContainer() then
                contentAmount = part:getContainerContentAmount()
            end

            -- Avoid part:repair(): it also resets hidden Engine Quality and drainables.
            part:setCondition(100)
            if inv then
                part:doInventoryItemStats(inv, part:getMechanicSkillInstaller())
                inv:syncItemFields()
            end
            if contentAmount then
                part:setContainerContentAmount(contentAmount)
            end
            restored[#restored + 1] = part
        end
    end

    if #restored > 0 then
        vehicle:updatePartStats()
        vehicle:updateBulletStats()
        for i = 1, #restored do
            local part = restored[i]
            vehicle:transmitPartCondition(part)
            if part:getInventoryItem() then
                vehicle:transmitPartItem(part)
            end
        end
    end
    return #restored
end

function VRO.Server.executeRestoreVehicle(player, vehicle)
    if not player or not vehicle then
        VRO.SendMessage(player, "IGUI_VRO_StaleVehicle", true)
        notifyMechanicDone(player, false)
        return false
    end
    if not VRO.IsPlayerNearVehicle(player, vehicle) then
        VRO.SendMessage(player, "IGUI_VRO_TooFar", true)
        notifyMechanicDone(player, false)
        return false
    end

    local plan = VRO.GetRestorePlan(player, vehicle)
    local failureKey, failureBad = VRO.GetRestoreFailure(plan)
    if failureKey then
        VRO.SendMessage(player, failureKey, failureBad)
        notifyMechanicDone(player, false)
        return false
    end

    consumeRestoreMaterials(player, plan.requirements)
    restoreInstalledParts(vehicle)
    notifyMechanicDone(player, true)
    VRO.SendMessage(player, "IGUI_VRO_RestoreSuccess", false)
    return true
end

function VRO.Server.executeDeepClean(player, vehicle)
    if not player or not vehicle then
        VRO.SendMessage(player, "IGUI_VRO_StaleVehicle", true)
        notifyMechanicDone(player, false)
        return false
    end
    if not VRO.IsPlayerNearVehicle(player, vehicle) then
        VRO.SendMessage(player, "IGUI_VRO_TooFar", true)
        notifyMechanicDone(player, false)
        return false
    end
    if VRO.IsWreck(vehicle) then
        VRO.SendMessage(player, "IGUI_VRO_Wreck", true)
        notifyMechanicDone(player, false)
        return false
    end
    if not VRO.HasRustOrBlood(vehicle) then
        VRO.SendMessage(player, "IGUI_VRO_CleanNothing", false)
        notifyMechanicDone(player, false)
        return false
    end
    if not VRO.HasCleaningTool(player) then
        VRO.SendMessage(player, "IGUI_VRO_CleanNeedTool", true)
        notifyMechanicDone(player, false)
        return false
    end
    if not consumeWater(player, VRO_Config.waterUnits) then
        VRO.SendMessage(player, "IGUI_VRO_CleanNeedWater", true)
        notifyMechanicDone(player, false)
        return false
    end

    vehicle:setRust(0.0)
    for _, area in ipairs(VRO.BLOOD_AREAS) do
        vehicle:setBloodIntensity(area.id, 0.0)
    end
    vehicle:transmitRust()
    vehicle:transmitBlood()

    notifyMechanicDone(player, true)
    VRO.SendMessage(player, "IGUI_VRO_CleanSuccess", false)
    return true
end

function VRO.Server.executeRestoreEngineQuality(player, vehicle)
    if not player or not vehicle then
        VRO.SendMessage(player, "IGUI_VRO_StaleVehicle", true)
        notifyMechanicDone(player, false)
        return false
    end
    if not VRO.IsPlayerNearVehicle(player, vehicle) then
        VRO.SendMessage(player, "IGUI_VRO_TooFar", true)
        notifyMechanicDone(player, false)
        return false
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
        notifyMechanicDone(player, false)
        return false
    end

    local removed = removeEngineParts(player, plan.usedParts)
    if removed <= 0 then
        VRO.SendMessage(player, "IGUI_VRO_QualityNoParts", true)
        notifyMechanicDone(player, false)
        return false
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

    notifyMechanicDone(player, true)
    VRO.SendMessage(player, "IGUI_VRO_QualityRestored", false, newQuality)
    return true
end

local function failRepaint(player, args, skin, key, ...)
    local keyArgs = { ... }
    VRO.SendResult(player, "repaintResult", {
        requestId = args and args.requestId or nil,
        ok = false,
        skin = skin,
        key = key,
        args = #keyArgs > 0 and keyArgs or nil,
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
        key = "IGUI_VRO_RepaintSuccess",
    })
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= VRO_Config.module or not player then return end
    if command == "repaint" then
        handleRepaint(player, args)
    elseif command == "deepClean" then
        VRO.Server.executeDeepClean(player, getVehicleById(args and args.vehicle))
    elseif command == "restoreEngineQuality" then
        VRO.Server.executeRestoreEngineQuality(player, getVehicleById(args and args.vehicle))
    elseif command == "restoreVehicle" then
        VRO.Server.executeRestoreVehicle(player, getVehicleById(args and args.vehicle))
    end
end)
