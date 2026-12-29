-- Vehicle Repair Overhaul ++
-- Client UI hooks, tooltips, and timed-action launchers.

VRO = VRO or {}

local FONT_HGT_SMALL = getTextManager():getFontHeight(UIFont.Small)
local FONT_HGT_MEDIUM = getTextManager():getFontHeight(UIFont.Medium)

local GREEN = "<RGB:0.55,1,0.55>"
local RED = "<RGB:1,0.4,0.4>"
local WHITE = "<RGB:1,1,1>"

function VRO.Notify(player, text, bad)
    if not player or not text then return end
    if bad then
        HaloTextHelper.addBadText(player, text)
    else
        HaloTextHelper.addGoodText(player, text)
    end
end

local function attachTooltip(option, title, description)
    local tooltip = ISToolTip:new()
    tooltip:initialise()
    tooltip:setVisible(false)
    tooltip:setName(title)
    tooltip.description = description
    option.toolTip = tooltip
end

-- ---------------------------------------------------------------------------
-- Server result handling (multiplayer client)
-- ---------------------------------------------------------------------------

function VRO.HandleServerResult(player, command, data)
    if not data then return end
    if command == "message" then
        VRO.Notify(player, data.message, data.bad)
    elseif command == "repaintResult" then
        if VRO.RepaintUI and VRO.RepaintUI.onServerResult then
            VRO.RepaintUI.onServerResult(player, data)
        end
    end
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= VRO_Config.module then return end
    local playerNum = args and args.playerNum or 0
    local player = getSpecificPlayer(playerNum) or getSpecificPlayer(0)
    if player then
        VRO.HandleServerResult(player, command, args)
    end
end)

-- ---------------------------------------------------------------------------
-- Vehicle context menu: repaint and deep clean
-- ---------------------------------------------------------------------------

local function buildRepaintTooltip(playerObj, vehicle)
    local desc = getText("Tooltip_VRO_RepaintDesc")
    if VRO.IsWreck(vehicle) then
        return desc .. " <LINE> <LINE> " .. RED .. getText("IGUI_VRO_Wreck")
    end
    if not VRO.CanRepaintVehicle(vehicle) then
        return desc .. " <LINE> <LINE> " .. RED .. getText("IGUI_VRO_RepaintUnavailable")
    end
    local hasPaint = VRO.FindFullPaintBucket(playerObj) ~= nil
    local color = hasPaint and GREEN or RED
    return desc .. " <LINE> <LINE> " .. color
        .. getText("Tooltip_VRO_RepaintNeedPaintFmt", hasPaint and "1/1" or "0/1")
end

local function buildCleanTooltip(playerObj)
    local hasTool = VRO.HasCleaningTool(playerObj)
    local water = VRO.GetWaterAmount(playerObj)
    local hasWater = water + 0.0001 >= VRO_Config.waterUnits
    return getText("Tooltip_VRO_CleanDesc") .. " <LINE> <LINE> "
        .. (hasWater and GREEN or RED)
        .. getText("Tooltip_VRO_CleanWaterFmt", string.format("%.1f", water), string.format("%.1f", VRO_Config.waterUnits))
        .. " <LINE> "
        .. (hasTool and GREEN or RED)
        .. getText("Tooltip_VRO_CleanNeedToolFmt", hasTool and "1" or "0")
end

function VRO.onRepaintMenu(playerObj, vehicle)
    if not playerObj or not vehicle then return end
    if VRO.IsWreck(vehicle) then
        VRO.Notify(playerObj, getText("IGUI_VRO_Wreck"), true)
        return
    end
    if not VRO.CanRepaintVehicle(vehicle) then
        VRO.Notify(playerObj, getText("IGUI_VRO_RepaintUnavailable"), true)
        return
    end
    if not VRO.FindFullPaintBucket(playerObj) then
        VRO.Notify(playerObj, getText("IGUI_VRO_NeedPaint"), true)
        return
    end
    VRO.OpenRepaintUI(playerObj, vehicle)
end

function VRO.onDeepCleanMenu(playerObj, vehicle)
    if not playerObj or not vehicle then return end
    if not VRO.HasRustOrBlood(vehicle) then
        VRO.Notify(playerObj, getText("IGUI_VRO_CleanNothing"), false)
        return
    end
    if not VRO.HasCleaningTool(playerObj) then
        VRO.Notify(playerObj, getText("IGUI_VRO_CleanNeedTool"), true)
        return
    end
    if not VRO.HasWater(playerObj) then
        VRO.Notify(playerObj, getText("IGUI_VRO_CleanNeedWater"), true)
        return
    end

    if playerObj:getVehicle() then
        ISVehicleMenu.onExit(playerObj)
    end
    local square = vehicle:getSquare()
    if not square then
        VRO.Notify(playerObj, getText("IGUI_VRO_StaleVehicle"), true)
        return
    end
    if luautils.walkAdj(playerObj, square) then
        ISTimedActionQueue.add(VRO_DeepCleanVehicle:new(playerObj, vehicle))
    end
end

local function addVehicleMenuOptions(playerIndex, context, vehicle)
    if not context or not vehicle then return end
    local playerObj = getSpecificPlayer(playerIndex)
    if not playerObj then return end

    -- Repaint is only listed for scripts that actually define alternate skins.
    if VRO.HasAlternateSkins(vehicle) then
        local canOpen = (not VRO.IsWreck(vehicle))
            and VRO.CanRepaintVehicle(vehicle)
            and VRO.FindFullPaintBucket(playerObj) ~= nil
        local option
        if canOpen then
            option = context:addOption(getText("ContextMenu_VRO_Repaint"), playerObj, VRO.onRepaintMenu, vehicle)
        else
            option = context:addOption(getText("ContextMenu_VRO_Repaint"), nil, nil)
            option.notAvailable = true
        end
        attachTooltip(option, getText("ContextMenu_VRO_Repaint"), buildRepaintTooltip(playerObj, vehicle))
    end

    if (not VRO.IsWreck(vehicle)) and VRO.HasRustOrBlood(vehicle) then
        local canClean = VRO.HasCleaningTool(playerObj) and VRO.HasWater(playerObj)
        local option
        if canClean then
            option = context:addOption(getText("ContextMenu_VRO_DeepClean"), playerObj, VRO.onDeepCleanMenu, vehicle)
        else
            option = context:addOption(getText("ContextMenu_VRO_DeepClean"), nil, nil)
            option.notAvailable = true
        end
        attachTooltip(option, getText("ContextMenu_VRO_DeepClean"), buildCleanTooltip(playerObj))
    end
end

-- ---------------------------------------------------------------------------
-- Engine Quality tooltip and Mechanics menu entry
-- ---------------------------------------------------------------------------

local function buildEngineTooltip(plan)
    local wrenchName = getItemDisplayName("Base.Wrench")
    local partsName = getItemDisplayName("Base.EngineParts")
    local lines = {}
    local function add(line) lines[#lines + 1] = line end

    add(WHITE .. getText("Tooltip_VRO_EngineCurrent", plan.quality))
    if plan.wreck then
        add(RED .. getText("IGUI_VRO_Wreck"))
        return table.concat(lines, " <LINE> ")
    end
    if not plan.installed then
        add(RED .. getText("Tooltip_VRO_EngineNoEngine"))
    end

    local mechOk = plan.level >= VRO_Config.qualityRepairLevel
    add((mechOk and GREEN or RED) .. getText("Tooltip_VRO_EngineMechanics", plan.level, VRO_Config.qualityRepairLevel))

    if plan.gap <= 0 then
        add(GREEN .. getText("Tooltip_VRO_EngineAtMax"))
        return table.concat(lines, " <LINE> ")
    end

    local wrenchOk = plan.hasWrench
    add((wrenchOk and GREEN or RED) .. getText("Tooltip_VRO_EngineWrenchReq", wrenchName, wrenchOk and "1" or "0"))

    local partsOk = plan.availableParts >= plan.neededParts and plan.neededParts > 0
    add((partsOk and GREEN or RED) .. getText("Tooltip_VRO_EnginePartsReq", partsName, plan.availableParts, plan.neededParts))
    add(WHITE .. getText("Tooltip_VRO_EnginePerPart", VRO_Config.qualityPerPart))

    if plan.availableParts <= 0 then
        add(RED .. getText("Tooltip_VRO_EngineNoParts"))
    elseif plan.usedParts > 0 then
        add((plan.canRestore and GREEN or WHITE) .. getText("Tooltip_VRO_EngineWillRestore", plan.usedParts, plan.gain, plan.newQuality))
    end

    if not mechOk then
        add(RED .. getText("Tooltip_VRO_EngineRequiresSkill", VRO_Config.qualityRepairLevel))
    end
    return table.concat(lines, " <LINE> ")
end

local function notifyEngineBlockReason(playerObj, plan)
    if plan.wreck then
        VRO.Notify(playerObj, getText("IGUI_VRO_Wreck"), true)
    elseif not plan.installed then
        VRO.Notify(playerObj, getText("IGUI_VRO_QualityNoEngine"), true)
    elseif plan.level < VRO_Config.qualityRepairLevel then
        VRO.Notify(playerObj, getText("IGUI_VRO_QualityNeedSkill", VRO_Config.qualityRepairLevel), true)
    elseif not plan.hasWrench then
        VRO.Notify(playerObj, getText("IGUI_VRO_QualityNeedWrench"), true)
    elseif plan.gap <= 0 then
        VRO.Notify(playerObj, getText("IGUI_VRO_QualityAtMax"), false)
    else
        VRO.Notify(playerObj, getText("IGUI_VRO_QualityNoParts"), true)
    end
end

function VRO.onRestoreEngineQuality(playerObj, part)
    if not playerObj or not part then return end
    local vehicle = part:getVehicle()
    local plan = VRO.GetEngineRestorePlan(playerObj, vehicle)
    if not plan.canRestore then
        notifyEngineBlockReason(playerObj, plan)
        return
    end

    if playerObj:getVehicle() then
        ISVehicleMenu.onExit(playerObj)
    end

    ISTimedActionQueue.add(ISPathFindAction:pathToVehicleArea(playerObj, vehicle, part:getArea()))

    local engineCover = nil
    local doorPart = vehicle:getPartById("EngineDoor")
    if doorPart and doorPart:getDoor() and doorPart:getInventoryItem() and not doorPart:getDoor():isOpen() then
        engineCover = doorPart
    end

    if engineCover then
        if engineCover:getDoor():isLocked() and VehicleUtils.RequiredKeyNotFound(engineCover, playerObj) then
            ISTimedActionQueue.add(ISUnlockVehicleDoor:new(playerObj, engineCover))
        end
        ISTimedActionQueue.add(ISOpenVehicleDoor:new(playerObj, vehicle, engineCover))
        ISTimedActionQueue.add(VRO_RestoreEngineQuality:new(playerObj, part))
        ISTimedActionQueue.add(ISCloseVehicleDoor:new(playerObj, vehicle, engineCover))
    else
        ISTimedActionQueue.add(VRO_RestoreEngineQuality:new(playerObj, part))
    end
end

local function addEngineQualityMenu(mechUI, part)
    if not mechUI or not mechUI.context or not part or part:getId() ~= "Engine" then return end
    local playerObj = mechUI.chr or getSpecificPlayer(mechUI.playerNum or 0)
    local vehicle = part:getVehicle() or mechUI.vehicle
    if not playerObj or not vehicle then return end

    local plan = VRO.GetEngineRestorePlan(playerObj, vehicle)
    -- Below the reveal level the action and its tooltip would leak the hidden value.
    if plan.level < VRO_Config.qualityRevealLevel then return end

    local label = getText("ContextMenu_VRO_RestoreEngineQuality")
    local option
    if plan.canRestore then
        option = mechUI.context:addOption(label, playerObj, VRO.onRestoreEngineQuality, part)
    else
        option = mechUI.context:addOption(label, nil, nil)
        option.notAvailable = true
    end
    attachTooltip(option, label, buildEngineTooltip(plan))
end

-- ---------------------------------------------------------------------------
-- Mechanics window: level-gated Engine Quality readout
--
-- Based on ISVehicleMechanics:renderPartDetail from Build 42.23.0. The vanilla
-- Engine Quality line is replaced with a Mechanics 9 gate and 10-restoration hint.
-- ---------------------------------------------------------------------------

function VRO.RenderPartDetail(self, part)
    local y = self.rectY + FONT_HGT_MEDIUM + 5
    if getCore():getDebug() or getSandboxOptions():isUnstableScriptNameSpam() then
        y = y + FONT_HGT_SMALL
    end
    local x = self.xCarTexOffset + (self.width - 10 - self.xCarTexOffset) / 2
    local lineHgt = FONT_HGT_SMALL
    local inventoryItem = part:getInventoryItem()
    if inventoryItem and part:getTable("install") then
        self:drawText(getText("IGUI_Item") .. ": " .. inventoryItem:getDisplayName(), x, y, 1, 1, 1, 1)
        y = y + lineHgt
        self:drawText(getText("IGUI_char_Weight") .. ": " .. round(part:getInventoryItem():getWeight(), 0), x, y, 1, 1, 1, 1)
        y = y + lineHgt
        if instanceof(inventoryItem, "DrainableComboItem") then
            if round(inventoryItem:getCurrentUsesFloat() * 100, 2) < 5 then
                self:drawText(getText("IGUI_invpanel_Remaining") .. ": " .. round(inventoryItem:getCurrentUsesFloat() * 100, 2) .. "%", x, y, getCore():getBadHighlitedColor():getR(), getCore():getBadHighlitedColor():getG(), getCore():getBadHighlitedColor():getB(), 1)
            else
                self:drawText(getText("IGUI_invpanel_Remaining") .. ": " .. round(inventoryItem:getCurrentUsesFloat() * 100, 2) .. "%", x, y, getCore():getGoodHighlitedColor():getR(), getCore():getGoodHighlitedColor():getG(), getCore():getGoodHighlitedColor():getB(), 1)
            end
            y = y + lineHgt
        end
    elseif part:getItemType() and part:getTable("install") then
        self:drawText(getText("IGUI_Item") .. ": " .. getText("IGUI_Missing"), x, y, getCore():getBadHighlitedColor():getR(), getCore():getBadHighlitedColor():getG(), getCore():getBadHighlitedColor():getB(), 1)
        y = y + lineHgt
    end
    local capacity = self:roundContainerContentAmount(part) .. " / " .. part:getContainerCapacity()
    if part:getItemContainer() then
        capacity = round(part:getItemContainer():getCapacityWeight(), 2) .. " / " .. part:getContainerCapacity(self.chr)
    end
    if part:getItemType() and part:getInventoryItem() then
        if part:getId() == "GasTank" and round(part:getContainerContentAmount(), 3) <= 0.1 then
            capacity = getText("Tooltip_outoffuel") .. " (0 / " .. part:getContainerCapacity() .. ")"
            self:drawText(capacity, x, y, getCore():getBadHighlitedColor():getR(), getCore():getBadHighlitedColor():getG(), getCore():getBadHighlitedColor():getB(), 1)
            y = y + lineHgt
        elseif part:getContainerContentType() then
            local label = getTextOrNull("IGUI_Vehicle_ContainerCapacity_" .. part:getContainerContentType(), capacity)
            if not label then
                label = getText("IGUI_Vehicle_ContainerCapacity_Other", part:getContainerContentType(), capacity)
            end
            if round(part:getContainerContentAmount(), 2) < 5 then
                self:drawText(label, x, y, getCore():getBadHighlitedColor():getR(), getCore():getBadHighlitedColor():getG(), getCore():getBadHighlitedColor():getB(), 1)
            else
                self:drawText(label, x, y, getCore():getGoodHighlitedColor():getR(), getCore():getGoodHighlitedColor():getG(), getCore():getGoodHighlitedColor():getB(), 1)
            end
            y = y + lineHgt
        elseif part:isContainer() then
            if part:getContainerSeatNumber() > -1 and self.vehicle:isSeatOccupied(part:getContainerSeatNumber()) then
                self:drawText(getText("IGUI_Vehicle_SeatOccupied"), x, y, 1, 1, 1, 1)
            else
                self:drawText(getText("Tooltip_container_Capacity") .. ": " .. capacity, x, y, 1, 1, 1, 1)
            end
            y = y + lineHgt
        end
        if part:getInventoryItem():getBrakeForce() > 0 then
            self:drawText(getText("IGUI_TotalBreakingForce") .. ": " .. round(self.vehicle:getBrakingForce(), 1), x, y, 1, 1, 1, 1)
            y = y + lineHgt
        end
        if part:getInventoryItem():getEngineLoudness() > 0 then
            self:drawText(getText("Tooltip_Vehicle_EngineLoudnessMultiplier", round((1 + (100 - part:getEngineLoudness()) / 100), 2)), x, y, 1, 1, 1, 1)
            y = y + lineHgt
        end
    end

    local door = part:getDoor()
    if door then
        local txt = getText("UI_Yes")
        if not door:isOpen() then txt = getText("UI_No") end
        self:drawText(getText("IGUI_Open") .. ": " .. txt, x, y, 1, 1, 1, 1)
        y = y + lineHgt
        txt = getText("UI_Yes")
        if not door:isLocked() then txt = getText("UI_No") end
        self:drawText(getText("IGUI_XP_Locked") .. ": " .. txt, x, y, 1, 1, 1, 1)
        y = y + lineHgt
        txt = getText("UI_Yes")
        if not door:isLockBroken() then txt = getText("UI_No") end
        self:drawText(getText("IGUI_LockBroken") .. ": " .. txt, x, y, 1, 1, 1, 1)
        y = y + lineHgt
    end
    local window = part:getWindow()
    if window and window:isOpenable() then
        local txt = getText("UI_Yes")
        if not window:isOpen() then txt = getText("UI_No") end
        self:drawText(getText("IGUI_Open") .. ": " .. txt, x, y, 1, 1, 1, 1)
        y = y + lineHgt
    end
    if part:getModData().temperature then
        self:drawText(getText("IGUI_Temperature") .. ": " .. round(part:getModData().temperature, 2), x, y, 1, 1, 1, 1)
        y = y + lineHgt
    end
    if part:getId() == "Engine" then
        local vehicle = part:getVehicle()
        self:drawText(getText("IGUI_Vehicle_EngineLoudness") .. vehicle:getEngineLoudness(), x, y, 1, 1, 1, 1)
        y = y + lineHgt
        local level = self.chr and self.chr:getPerkLevel(Perks.Mechanics) or 0
        if level >= VRO_Config.qualityRevealLevel then
            self:drawText(getText("IGUI_VRO_EngineQualityKnown", vehicle:getEngineQuality()), x, y, 1, 1, 1, 1)
            y = y + lineHgt
            if level < VRO_Config.qualityRepairLevel then
                self:drawText(getText("IGUI_VRO_EngineQualityLockedHint", VRO_Config.qualityRepairLevel), x, y, 0.85, 0.7, 0.35, 1)
                y = y + lineHgt
            end
        else
            self:drawText(getText("IGUI_VRO_EngineQualityUnknown", VRO_Config.qualityRevealLevel), x, y, 0.8, 0.8, 0.8, 1)
            y = y + lineHgt
        end
    end
    if part:getWheelFriction() > 0 and part:getInventoryItem() then
        self:drawText(getText("IGUI_WheelFriction") .. ": " .. round(part:getWheelFriction(), 2), x, y, 1, 1, 1, 1)
        y = y + lineHgt
    end
    if getCore():getDebug() and part:getInventoryItem() then
        local text = "true"
        if self.chr:getMechanicsItem(part:getInventoryItem():getID() .. self.vehicle:getMechanicalID() .. "1") then
            text = "false"
        end
        self:drawText("DBG: Gain XP: " .. text, x, y, 1, 1, 1, 0.5)
        y = y + lineHgt
    end
end

-- ---------------------------------------------------------------------------
-- Hook installation
-- ---------------------------------------------------------------------------

function VRO.InstallClientHooks()
    if VRO._hooksInstalled then return end
    if not (ISVehicleMenu and ISVehicleMechanics) then return end
    VRO._hooksInstalled = true

    local originalFillMenu = ISVehicleMenu.FillMenuOutsideVehicle
    if type(originalFillMenu) == "function" then
        ISVehicleMenu.FillMenuOutsideVehicle = function(player, context, vehicle, test)
            local result = originalFillMenu(player, context, vehicle, test)
            addVehicleMenuOptions(player, context, vehicle)
            return result
        end
    end

    local originalDoPartContextMenu = ISVehicleMechanics.doPartContextMenu
    if type(originalDoPartContextMenu) == "function" then
        ISVehicleMechanics.doPartContextMenu = function(self, part, x, y)
            local result = originalDoPartContextMenu(self, part, x, y)
            -- Mirror the vanilla early-outs so we never attach to a stale context menu.
            local playerObj = self and self.playerNum ~= nil and getSpecificPlayer(self.playerNum) or nil
            local speed = UIManager.getSpeedControls() and UIManager.getSpeedControls():getCurrentGameSpeed() or 0
            if playerObj and playerObj:getVehicle() == nil and speed ~= 0 then
                addEngineQualityMenu(self, part)
            end
            return result
        end
    end

    ISVehicleMechanics.renderPartDetail = VRO.RenderPartDetail
end

VRO.InstallClientHooks()
Events.OnGameBoot.Add(function()
    VRO.InstallClientHooks()
end)
Events.OnGameStart.Add(function()
    VRO.InstallClientHooks()
end)
