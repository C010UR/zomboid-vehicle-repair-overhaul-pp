-- Vehicle Repair Overhaul ++
-- Client UI hooks, tooltips, and timed-action launchers.

VRO = VRO or {}

local FONT_HGT_SMALL = getTextManager():getFontHeight(UIFont.Small)
local FONT_HGT_MEDIUM = getTextManager():getFontHeight(UIFont.Medium)

local GOOD = "<GHC>"
local BAD = "<BHC>"
local WHITE = "<RGB:1,1,1>"

function VRO.Notify(player, text, bad)
    if not player or not text then return end
    if bad then
        HaloTextHelper.addBadText(player, text)
    else
        HaloTextHelper.addGoodText(player, text)
    end
end

function VRO.ResolveServerText(data, fallbackKey)
    if data then
        if data.key then
            local args = data.args
            if type(args) == "table" and #args > 0 then
                return getText(data.key, unpack(args))
            end
            return getText(data.key)
        end
        if data.message then
            return data.message
        end
    end
    return fallbackKey and getText(fallbackKey) or nil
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
        VRO.Notify(player, VRO.ResolveServerText(data), data.bad)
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
-- Mechanics screen vehicle service options: repaint, deep clean, restore
-- ---------------------------------------------------------------------------

local function buildRepaintTooltip(vehicle, hasPaint)
    local desc = getText("Tooltip_VRO_RepaintDesc")
    if VRO.IsWreck(vehicle) then
        return desc .. " <LINE> <LINE> " .. BAD .. getText("IGUI_VRO_Wreck")
    end
    if not VRO.CanRepaintVehicle(vehicle) then
        return desc .. " <LINE> <LINE> " .. BAD .. getText("IGUI_VRO_RepaintUnavailable")
    end
    local color = hasPaint and GOOD or BAD
    return desc .. " <LINE> <LINE> " .. color
        .. getText("Tooltip_VRO_RepaintNeedPaintFmt", hasPaint and "1/1" or "0/1")
end

local function buildCleanTooltip(tool, water)
    local hasTool = tool ~= nil
    local hasWater = water + 0.0001 >= VRO_Config.waterUnits
    return getText("Tooltip_VRO_CleanDesc") .. " <LINE> <LINE> "
        .. (hasWater and GOOD or BAD)
        .. getText("Tooltip_VRO_CleanWaterFmt", string.format("%.1f", water), string.format("%.1f", VRO_Config.waterUnits))
        .. " <LINE> "
        .. (hasTool and GOOD or BAD)
        .. getText("Tooltip_VRO_CleanNeedToolFmt", hasTool and "1" or "0")
end

local displayNameCache = {}

local function itemDisplayName(fullType, fallback)
    local cached = displayNameCache[fullType]
    if cached then return cached end
    local name = getItemDisplayName(fullType)
    if type(name) ~= "string" or name == "" then
        name = fallback or fullType
    end
    displayNameCache[fullType] = name
    return name
end

local function restoreSkillLine(labelKey, have, need)
    return (have >= need and GOOD or BAD)
        .. getText("Tooltip_VRO_RestoreSkillFmt", getText(labelKey), have, need)
end

local function restoreToolLine(label, have)
    return (have and GOOD or BAD)
        .. getText("Tooltip_VRO_RestoreToolFmt", label, have and "1" or "0")
end

local RESTORE_TOOL_LABELS = {
    blowtorch = { "Base.BlowTorch", "Blow Torch" },
    weldingMask = { "Base.WeldingMask", "Welding Mask" },
    wrench = { "Base.Wrench", "Wrench" },
    screwdriver = { "Base.Screwdriver", "Screwdriver" },
    sewingNeedle = { "Base.Needle", "Sewing Needle" },
}

local function restoreMaterialLine(label, have, need)
    return (have >= need and GOOD or BAD)
        .. getText("Tooltip_VRO_RestoreHaveNeedFmt", label, have, need)
end

local function restoreAltUnitsLine(fmtKey, primaryName, altName, haveUnits, needUnits)
    return (haveUnits >= needUnits and GOOD or BAD)
        .. getText(fmtKey, primaryName, altName, haveUnits, needUnits)
end

local function buildRestoreTooltip(plan)
    local lines = { getText("Tooltip_VRO_RestoreDesc") }
    if plan.wreck then
        lines[#lines + 1] = BAD .. getText("IGUI_VRO_Wreck")
        return table.concat(lines, " <LINE> ")
    end

    lines[#lines + 1] = WHITE .. getText("Tooltip_VRO_RestoreDamagedCount", plan.requirements.damagedParts or 0)
    if not plan.hasDamaged then
        lines[#lines + 1] = GOOD .. getText("Tooltip_VRO_RestoreNoDamage")
        return table.concat(lines, " <LINE> ")
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = restoreSkillLine("IGUI_perks_Mechanics", plan.levels.mechanics, plan.skillNeeds.mechanics)
    lines[#lines + 1] = restoreSkillLine("IGUI_perks_MetalWelding", plan.levels.welding, plan.skillNeeds.welding)
    lines[#lines + 1] = restoreSkillLine("IGUI_perks_Electricity", plan.levels.electricity, plan.skillNeeds.electricity)
    lines[#lines + 1] = restoreSkillLine("IGUI_perks_Tailoring", plan.levels.tailoring, plan.skillNeeds.tailoring)

    local neededTools = (plan.vehiclePlan and plan.vehiclePlan.tools) or {}
    local haveTools = (plan.resources and plan.resources.tools) or {}
    local anyTool = false
    for _, key in ipairs(VRO.RESTORE_TOOL_KEYS) do
        if neededTools[key] then
            if not anyTool then
                lines[#lines + 1] = ""
                anyTool = true
            end
            local info = RESTORE_TOOL_LABELS[key]
            lines[#lines + 1] = restoreToolLine(itemDisplayName(info[1], info[2]), haveTools[key] == true)
        end
    end

    local sheetName = itemDisplayName("Base.SheetMetal", "Steel Sheet")
    local smallSheetName = itemDisplayName("Base.SmallSheetMetal", "Small Steel Sheet")
    local leatherName = itemDisplayName("Base.LeatherStrips", "Leather Strips")
    local hideName = itemDisplayName("Base.Leather_Crude_Medium", "Medium Hide (Crude)")
    local woodGlueName = itemDisplayName("Base.Woodglue", "Wood Glue")
    local glueName = itemDisplayName("Base.Glue", "Glue")
    local labels = {
        sheetUnits = { alt1 = sheetName, alt2 = smallSheetName, fmtKey = "Tooltip_VRO_RestoreSheetFmt" },
        glassPanes = { itemDisplayName("Base.GlassPanel", "Glass Pane") },
        screws = { itemDisplayName("Base.Screws", "Screws") },
        leatherUnits = { alt1 = leatherName, alt2 = hideName, fmtKey = "Tooltip_VRO_RestoreLeatherFmt" },
        woodUnits = { alt1 = woodGlueName, alt2 = glueName, fmtKey = "Tooltip_VRO_RestoreWoodFmt" },
        scrapElectronics = { itemDisplayName("Base.ElectronicsScrap", "Scrap Electronics") },
        engineParts = { itemDisplayName("Base.EngineParts", "Spare Engine Parts") },
        tirePieces = { itemDisplayName("Base.TirePiece", "Tire Piece") },
    }
    local anyMaterial = false
    for i = 1, #plan.materialChecks do
        local check = plan.materialChecks[i]
        if check.need > 0 then
            if not anyMaterial then
                lines[#lines + 1] = ""
                anyMaterial = true
            end
            local info = labels[check.key]
            if info and info.alt1 then
                lines[#lines + 1] = restoreAltUnitsLine(info.fmtKey, info.alt1, info.alt2, check.have, check.need)
            else
                lines[#lines + 1] = restoreMaterialLine(info and info[1] or check.key, check.have, check.need)
            end
        end
    end
    return table.concat(lines, " <LINE> ")
end

function VRO.onRestoreVehicleMenu(playerObj, vehicle)
    if not playerObj or not vehicle then return end
    local plan = VRO.GetRestorePlan(playerObj, vehicle)
    local failureKey, failureBad = VRO.GetRestoreFailure(plan)
    if failureKey then
        VRO.Notify(playerObj, getText(failureKey), failureBad)
        return
    end

    if playerObj:getVehicle() then
        ISVehicleMenu.onExit(playerObj)
    end
    if not vehicle:getSquare() then
        VRO.Notify(playerObj, getText("IGUI_VRO_StaleVehicle"), true)
        return
    end
    ISTimedActionQueue.add(ISPathFindAction:pathToVehicleAdjacent(playerObj, vehicle))
    ISTimedActionQueue.add(VRO_RestoreVehicle:new(playerObj, vehicle))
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
    if not VRO.IsPlayerNearVehicle(playerObj, vehicle) then
        VRO.Notify(playerObj, getText("IGUI_VRO_TooFar"), true)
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
    local tool, water = VRO.GetCleanResources(playerObj)
    if not tool then
        VRO.Notify(playerObj, getText("IGUI_VRO_CleanNeedTool"), true)
        return
    end
    if water + 0.0001 < VRO_Config.waterUnits then
        VRO.Notify(playerObj, getText("IGUI_VRO_CleanNeedWater"), true)
        return
    end

    if playerObj:getVehicle() then
        ISVehicleMenu.onExit(playerObj)
    end
    if not vehicle:getSquare() then
        VRO.Notify(playerObj, getText("IGUI_VRO_StaleVehicle"), true)
        return
    end
    ISTimedActionQueue.add(ISPathFindAction:pathToVehicleAdjacent(playerObj, vehicle))
    ISTimedActionQueue.add(VRO_DeepCleanVehicle:new(playerObj, vehicle))
end

local function addVehicleOutsideMenuOptions(playerObj, context, vehicle)
    if not playerObj or not context or not vehicle then return false end
    local wreck = VRO.IsWreck(vehicle)
    local added = false

    -- Repaint is only listed for scripts that actually define alternate skins.
    if VRO.HasAlternateSkins(vehicle) then
        local hasPaint = VRO.FindFullPaintBucket(playerObj) ~= nil
        local canOpen = (not wreck) and VRO.CanRepaintVehicle(vehicle) and hasPaint
        local option
        if canOpen then
            option = context:addOption(getText("ContextMenu_VRO_Repaint"), playerObj, VRO.onRepaintMenu, vehicle)
        else
            option = context:addOption(getText("ContextMenu_VRO_Repaint"), nil, nil)
            option.notAvailable = true
        end
        attachTooltip(option, getText("ContextMenu_VRO_Repaint"), buildRepaintTooltip(vehicle, hasPaint))
        added = true
    end

    if (not wreck) and VRO.HasRustOrBlood(vehicle) then
        local tool, water = VRO.GetCleanResources(playerObj)
        local canClean = tool ~= nil and water + 0.0001 >= VRO_Config.waterUnits
        local option
        if canClean then
            option = context:addOption(getText("ContextMenu_VRO_DeepClean"), playerObj, VRO.onDeepCleanMenu, vehicle)
        else
            option = context:addOption(getText("ContextMenu_VRO_DeepClean"), nil, nil)
            option.notAvailable = true
        end
        attachTooltip(option, getText("ContextMenu_VRO_DeepClean"), buildCleanTooltip(tool, water))
        added = true
    end

    return added
end

local function addVehicleRadialOptions(playerObj, menu, vehicle)
    if not playerObj or not menu or not vehicle then return end
    if VRO.IsWreck(vehicle) then return end

    if VRO.HasAlternateSkins(vehicle) and VRO.CanRepaintVehicle(vehicle) then
        local paintTex = getTexture("Item_Paint_Blue") or getTexture("media/ui/vehicles/vehicle_repair.png")
        menu:addSlice(getText("ContextMenu_VRO_Repaint"), paintTex, VRO.onRepaintMenu, playerObj, vehicle)
    end

    if VRO.HasRustOrBlood(vehicle) then
        local cleanTex = getTexture("Item_Sponge") or getTexture("Item_WaterDrop")
        menu:addSlice(getText("ContextMenu_VRO_DeepClean"), cleanTex, VRO.onDeepCleanMenu, playerObj, vehicle)
    end
end

local function addMechanicsServiceOptions(playerObj, context, vehicle)
    if not playerObj or not context or not vehicle then return false end
    if VRO.IsWreck(vehicle) then return false end

    local plan = VRO.GetRestorePlan(playerObj, vehicle)
    local label = getText("ContextMenu_VRO_RestoreVehicle")
    local option
    if plan.canRestore then
        option = context:addOption(label, playerObj, VRO.onRestoreVehicleMenu, vehicle)
    else
        option = context:addOption(label, nil, nil)
        option.notAvailable = true
    end
    attachTooltip(option, label, buildRestoreTooltip(plan))
    return true
end

-- ---------------------------------------------------------------------------
-- Engine Quality tooltip and Mechanics menu entry
-- ---------------------------------------------------------------------------

local function buildEngineTooltip(plan)
    local wrenchName = itemDisplayName("Base.Wrench", "Wrench")
    local partsName = itemDisplayName("Base.EngineParts", "Spare Engine Parts")
    local lines = {}
    local function add(line) lines[#lines + 1] = line end

    add(WHITE .. getText("Tooltip_VRO_EngineCurrent", plan.quality))
    if plan.wreck then
        add(BAD .. getText("IGUI_VRO_Wreck"))
        return table.concat(lines, " <LINE> ")
    end
    if not plan.installed then
        add(BAD .. getText("Tooltip_VRO_EngineNoEngine"))
    end

    local mechOk = plan.level >= VRO_Config.qualityRepairLevel
    add((mechOk and GOOD or BAD) .. getText("Tooltip_VRO_EngineMechanics", plan.level, VRO_Config.qualityRepairLevel))

    if plan.gap <= 0 then
        add(GOOD .. getText("Tooltip_VRO_EngineAtMax"))
        return table.concat(lines, " <LINE> ")
    end

    local wrenchOk = plan.hasWrench
    add((wrenchOk and GOOD or BAD) .. getText("Tooltip_VRO_EngineWrenchReq", wrenchName, wrenchOk and "1" or "0"))

    local partsOk = plan.availableParts >= plan.neededParts and plan.neededParts > 0
    add((partsOk and GOOD or BAD) .. getText("Tooltip_VRO_EnginePartsReq", partsName, plan.availableParts, plan.neededParts))
    add(WHITE .. getText("Tooltip_VRO_EnginePerPart", VRO_Config.qualityPerPart))

    if plan.availableParts <= 0 then
        add(BAD .. getText("Tooltip_VRO_EngineNoParts"))
    elseif plan.usedParts > 0 then
        add((plan.canRestore and GOOD or WHITE) .. getText("Tooltip_VRO_EngineWillRestore", plan.usedParts, plan.gain, plan.newQuality))
    end

    if not mechOk then
        add(BAD .. getText("Tooltip_VRO_EngineRequiresSkill", VRO_Config.qualityRepairLevel))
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
    if not mechUI or not mechUI.context or not part or part:getId() ~= "Engine" then return false end
    local playerObj = mechUI.chr or getSpecificPlayer(mechUI.playerNum or 0)
    local vehicle = part:getVehicle() or mechUI.vehicle
    if not playerObj or not vehicle then return false end

    -- Below the reveal level the action and its tooltip would leak the hidden value.
    local level = VRO.GetMechanicsLevel(playerObj)
    if level < VRO_Config.qualityRevealLevel then return false end
    local plan = VRO.GetEngineRestorePlan(playerObj, vehicle)

    local label = getText("ContextMenu_VRO_RestoreEngineQuality")
    local option
    if plan.canRestore then
        option = mechUI.context:addOption(label, playerObj, VRO.onRestoreEngineQuality, part)
    else
        option = mechUI.context:addOption(label, nil, nil)
        option.notAvailable = true
    end
    attachTooltip(option, label, buildEngineTooltip(plan))
    return true
end

-- ---------------------------------------------------------------------------
-- Mechanics window: level-gated Engine Quality readout
--
-- Overrides ISVehicleMechanics:renderPartDetail only for the Engine part so
-- all other parts continue to use the game's own renderer unchanged.
-- ---------------------------------------------------------------------------

local vanillaRenderPartDetail = nil

function VRO.RenderPartDetail(self, part)
    if not part or part:getId() ~= "Engine" then
        if type(vanillaRenderPartDetail) == "function" then
            return vanillaRenderPartDetail(self, part)
        end
        return
    end

    local core = getCore()
    local bad = core:getBadHighlitedColor()
    local br, bg, bb = bad:getR(), bad:getG(), bad:getB()
    local y = self.rectY + FONT_HGT_MEDIUM + 5
    if core:getDebug() or getSandboxOptions():isUnstableScriptNameSpam() then
        y = y + FONT_HGT_SMALL
    end
    local x = self.xCarTexOffset + (self.width - 10 - self.xCarTexOffset) / 2
    local lineHgt = FONT_HGT_SMALL
    local inventoryItem = part:getInventoryItem()
    local hasInstallTable = part:getTable("install") ~= nil
    if inventoryItem and hasInstallTable then
        self:drawText(getText("IGUI_Item") .. ": " .. inventoryItem:getDisplayName(), x, y, 1, 1, 1, 1)
        y = y + lineHgt
        self:drawText(getText("IGUI_char_Weight") .. ": " .. round(inventoryItem:getWeight(), 0), x, y, 1, 1, 1, 1)
        y = y + lineHgt
    elseif part:getItemType() and hasInstallTable then
        self:drawText(getText("IGUI_Item") .. ": " .. getText("IGUI_Missing"), x, y, br, bg, bb, 1)
        y = y + lineHgt
    end

    local vehicle = part:getVehicle() or self.vehicle
    if vehicle then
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

    if core:getDebug() and inventoryItem and self.chr then
        local text = "true"
        if self.chr:getMechanicsItem(inventoryItem:getID() .. self.vehicle:getMechanicalID() .. "1") then
            text = "false"
        end
        self:drawText("DBG: Gain XP: " .. text, x, y, 1, 1, 1, 0.5)
    end
end

-- ---------------------------------------------------------------------------
-- Hook installation
-- ---------------------------------------------------------------------------

local function canOpenMechanicsMenu(self)
    if not self or self.playerNum == nil then return nil end
    local speed = UIManager.getSpeedControls() and UIManager.getSpeedControls():getCurrentGameSpeed() or 0
    if speed == 0 then return nil end
    local playerObj = getSpecificPlayer(self.playerNum)
    if not playerObj or playerObj:getVehicle() ~= nil then return nil end
    return playerObj
end

function VRO.InstallClientHooks()
    if ISVehicleMechanics and not VRO._mechanicsHooksInstalled then
        VRO._mechanicsHooksInstalled = true

        GOOD = ISVehicleMechanics.ghs or "<GHC>"
        BAD = ISVehicleMechanics.bhs or "<BHC>"

        local originalDoPartContextMenu = ISVehicleMechanics.doPartContextMenu
        if type(originalDoPartContextMenu) == "function" then
            ISVehicleMechanics.doPartContextMenu = function(self, part, x, y)
                local result = originalDoPartContextMenu(self, part, x, y)
                local playerObj = canOpenMechanicsMenu(self)
                if playerObj and self.context then
                    local addedEngine = addEngineQualityMenu(self, part)
                    local addedServices = addMechanicsServiceOptions(playerObj, self.context, self.vehicle)
                    if (addedEngine or addedServices) and self.context.numOptions > 1 then
                        self.context:setVisible(true)
                        if JoypadState.players[self.playerNum + 1] then
                            self.context.mouseOver = 1
                            self.context.origin = self
                            JoypadState.players[self.playerNum + 1].focus = self.context
                            updateJoypadFocus(JoypadState.players[self.playerNum + 1])
                        end
                    end
                end
                return result
            end
        end

        local originalOnRightMouseUp = ISVehicleMechanics.onRightMouseUp
        if type(originalOnRightMouseUp) == "function" then
            ISVehicleMechanics.onRightMouseUp = function(self, x, y)
                local part = self:getMouseOverPart(self:getMouseX(), self:getMouseY())
                local result = originalOnRightMouseUp(self, x, y)
                -- When right-clicking a part, doPartContextMenu already added the options.
                if not part then
                    local playerObj = canOpenMechanicsMenu(self)
                    if playerObj and self.vehicle then
                        if not self.context then
                            self.context = ISContextMenu.get(self.playerNum, x + self:getAbsoluteX(), y + self:getAbsoluteY())
                        end
                        addMechanicsServiceOptions(playerObj, self.context, self.vehicle)
                        if self.context.numOptions == 1 then
                            self.context:setVisible(false)
                        else
                            self.context:setVisible(true)
                            if JoypadState.players[self.playerNum + 1] then
                                self.context.mouseOver = 1
                                self.context.origin = self
                                JoypadState.players[self.playerNum + 1].focus = self.context
                                updateJoypadFocus(JoypadState.players[self.playerNum + 1])
                            end
                        end
                    end
                end
                return result
            end
        end

        vanillaRenderPartDetail = ISVehicleMechanics.renderPartDetail
        ISVehicleMechanics.renderPartDetail = VRO.RenderPartDetail
    end

    if ISVehicleMenu and not VRO._vehicleMenuHooksInstalled then
        VRO._vehicleMenuHooksInstalled = true

        local originalFillMenuOutside = ISVehicleMenu.FillMenuOutsideVehicle
        if type(originalFillMenuOutside) == "function" then
            ISVehicleMenu.FillMenuOutsideVehicle = function(player, context, vehicle, test)
                local result = originalFillMenuOutside(player, context, vehicle, test)
                if not test then
                    local playerObj = getSpecificPlayer(player)
                    if playerObj and context and vehicle then
                        addVehicleOutsideMenuOptions(playerObj, context, vehicle)
                    end
                end
                return result
            end
        end

        local originalShowRadialMenuOutside = ISVehicleMenu.showRadialMenuOutside
        if type(originalShowRadialMenuOutside) == "function" then
            ISVehicleMenu.showRadialMenuOutside = function(playerObj)
                originalShowRadialMenuOutside(playerObj)
                if not playerObj or playerObj:getVehicle() then return end
                local playerIndex = playerObj:getPlayerNum()
                local menu = getPlayerRadialMenu(playerIndex)
                if not menu or not menu:isReallyVisible() then return end
                local vehicle = ISVehicleMenu.getVehicleToInteractWith(playerObj)
                if vehicle then
                    addVehicleRadialOptions(playerObj, menu, vehicle)
                end
            end
        end
    end
end

VRO.InstallClientHooks()
Events.OnGameBoot.Add(function()
    VRO.InstallClientHooks()
end)
Events.OnGameStart.Add(function()
    VRO.InstallClientHooks()
end)
