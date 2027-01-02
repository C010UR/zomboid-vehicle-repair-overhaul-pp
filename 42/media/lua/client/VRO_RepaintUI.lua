-- Vehicle Repair Overhaul ++
-- Repaint window: cycles alternate vehicle skins as a local-only live preview,
-- then asks the server to consume one full paint bucket and commit the skin.

require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISLabel"

VRO = VRO or {}
VRO.RepaintUI = VRO.RepaintUI or {}

local UI_W = 360
local UI_H = 190
local PAD = 14
local FONT_HGT_SMALL = getTextManager():getFontHeight(UIFont.Small)
local requestSeq = 0

local function nextRequestId(playerObj)
    requestSeq = requestSeq + 1
    return tostring(playerObj:getPlayerNum()) .. ":" .. tostring(requestSeq)
end

local function getVehicleName(vehicle)
    if not vehicle then return "" end
    local name = ISVehicleMenu.getVehicleDisplayName(vehicle)
    if type(name) == "string" and name ~= "" then return name end
    local script = vehicle:getScript()
    if script then
        return script:getCarModelName() or script:getName() or ""
    end
    return ""
end

VRO_RepaintUI = ISCollapsableWindow:derive("VRO_RepaintUI")

function VRO_RepaintUI:createChildren()
    ISCollapsableWindow.createChildren(self)

    local top = self:titleBarHeight() + 10

    self.vehicleLabel = ISLabel:new(PAD, top, FONT_HGT_SMALL, "", 1, 1, 1, 1, UIFont.Small, true)
    self.vehicleLabel:initialise()
    self:addChild(self.vehicleLabel)

    self.previewHintLabel = ISLabel:new(PAD, top + 20, FONT_HGT_SMALL, getText("UI_VRO_LivePreview"), 0.8, 0.8, 0.8, 1, UIFont.Small, true)
    self.previewHintLabel:initialise()
    self:addChild(self.previewHintLabel)

    local navY = top + 44
    self.prevButton = ISButton:new(PAD, navY, 38, 24, getText("UI_VRO_Prev"), self, self.onPrev)
    self.prevButton:initialise()
    self.prevButton:instantiate()
    self.prevButton.borderColor = { r = 1, g = 1, b = 1, a = 0.15 }
    self:addChild(self.prevButton)

    self.skinLabel = ISLabel:new(PAD + 48, navY + 4, FONT_HGT_SMALL, "", 1, 1, 1, 1, UIFont.Small, true)
    self.skinLabel:initialise()
    self:addChild(self.skinLabel)

    self.nextButton = ISButton:new(UI_W - PAD - 38, navY, 38, 24, getText("UI_VRO_Next"), self, self.onNext)
    self.nextButton:initialise()
    self.nextButton:instantiate()
    self.nextButton.borderColor = { r = 1, g = 1, b = 1, a = 0.15 }
    self:addChild(self.nextButton)

    local actionY = top + 78
    self.applyButton = ISButton:new(PAD, actionY, 176, 26, getText("UI_VRO_ApplyPaint"), self, self.onApply)
    self.applyButton:initialise()
    self.applyButton:instantiate()
    self.applyButton.borderColor = { r = 1, g = 1, b = 1, a = 0.15 }
    self:addChild(self.applyButton)

    self.cancelButton = ISButton:new(UI_W - PAD - 100, actionY, 100, 26, getText("UI_VRO_Cancel"), self, self.onCancel)
    self.cancelButton:initialise()
    self.cancelButton:instantiate()
    self.cancelButton.borderColor = { r = 1, g = 1, b = 1, a = 0.15 }
    self:addChild(self.cancelButton)

    self.paintLabel = ISLabel:new(PAD, actionY + 36, FONT_HGT_SMALL, "", 1, 1, 1, 1, UIFont.Small, true)
    self.paintLabel:initialise()
    self:addChild(self.paintLabel)
end

function VRO_RepaintUI:applyPreview(index)
    if self.closed or self.finished or self.pendingRequestId then return end
    local vehicle = self.vehicle
    if not vehicle or not VRO.IsValidSkinIndex(vehicle, index) then return end
    self.previewIndex = index
    vehicle:setSkinIndex(index)
    vehicle:updateSkin()
    self.hasPaint = VRO.FindFullPaintBucket(self.character) ~= nil
    self:updateLabels()
    self:updateControls()
end

function VRO_RepaintUI:restorePreview()
    local vehicle = self.vehicle
    if not vehicle or not self.originalIndex then return end
    if not VRO.IsValidSkinIndex(vehicle, self.originalIndex) then return end
    if self.previewIndex ~= self.originalIndex or vehicle:getSkinIndex() ~= self.originalIndex then
        vehicle:setSkinIndex(self.originalIndex)
        vehicle:updateSkin()
    end
    self.previewIndex = self.originalIndex
end

function VRO_RepaintUI:updateLabels()
    if not self.vehicleLabel then return end
    self.vehicleLabel:setName(getVehicleName(self.vehicle))
    local shown = math.max(0, math.min((self.skinCount or 1) - 1, self.previewIndex or 0)) + 1
    self.skinLabel:setName(getText("UI_VRO_SkinCounter", shown, self.skinCount or 1))

    local hasPaint = self.hasPaint
    local key = hasPaint and "UI_VRO_PaintAvailable" or "UI_VRO_PaintMissing"
    if hasPaint then
        self.paintLabel.r, self.paintLabel.g, self.paintLabel.b = 0.65, 1.0, 0.65
    else
        self.paintLabel.r, self.paintLabel.g, self.paintLabel.b = 1.0, 0.45, 0.45
    end
    self.paintLabel:setName(getText(key))
end

function VRO_RepaintUI:updateControls()
    if not self.applyButton or self.closed then return end
    local busy = self.pendingRequestId ~= nil
    local canBrowse = (not busy) and (not self.finished) and (self.skinCount or 0) > 1
    self.prevButton:setEnable(canBrowse)
    self.nextButton:setEnable(canBrowse)

    local canApply = (not busy) and (not self.finished) and self.hasPaint
        and VRO.CanRepaintVehicle(self.vehicle)
        and self.previewIndex ~= self.originalIndex
    self.applyButton:setEnable(canApply)
    self.applyButton:setTitle(busy and getText("UI_VRO_Applying") or getText("UI_VRO_ApplyPaint"))
    self.cancelButton:setEnable(not busy)
end

function VRO_RepaintUI:refreshPaint()
    local hasPaint = VRO.FindFullPaintBucket(self.character) ~= nil
    if hasPaint ~= self.hasPaint then
        self.hasPaint = hasPaint
        self:updateLabels()
        self:updateControls()
    end
end

function VRO_RepaintUI:onPrev()
    if self.pendingRequestId or self.finished then return end
    local count = self.vehicle and self.vehicle:getSkinCount() or 0
    if count <= 1 then return end
    local index = self.previewIndex - 1
    if index < 0 then index = count - 1 end
    self:applyPreview(index)
end

function VRO_RepaintUI:onNext()
    if self.pendingRequestId or self.finished then return end
    local count = self.vehicle and self.vehicle:getSkinCount() or 0
    if count <= 1 then return end
    local index = self.previewIndex + 1
    if index >= count then index = 0 end
    self:applyPreview(index)
end

function VRO_RepaintUI:onApply()
    if self.closed or self.finished or self.pendingRequestId then return end
    local vehicle = self.vehicle
    if not vehicle or not VRO.CanRepaintVehicle(vehicle) then
        VRO.Notify(self.character, getText("IGUI_VRO_RepaintUnavailable"), true)
        return
    end
    if self.previewIndex == self.originalIndex then return end
    if not VRO.FindFullPaintBucket(self.character) then
        self.hasPaint = false
        self:updateLabels()
        self:updateControls()
        VRO.Notify(self.character, getText("IGUI_VRO_NeedPaint"), true)
        return
    end

    self.pendingRequestId = nextRequestId(self.character)
    self.requestVehicleId = vehicle:getId()
    self.requestIndex = self.previewIndex

    -- Critical in singleplayer: client and server share the same vehicle object, so
    -- put the world model back to the original skin before the server compares the
    -- requested skin against the vehicle's current skin. The server then applies the
    -- target skin and syncs it (and on failure the original is already restored).
    if VRO.IsValidSkinIndex(vehicle, self.originalIndex) then
        vehicle:setSkinIndex(self.originalIndex)
        vehicle:updateSkin()
    end

    self:updateLabels()
    self:updateControls()

    -- In singleplayer the server handler runs synchronously and may close this window.
    sendClientCommand(self.character, VRO_Config.module, "repaint", {
        vehicle = self.requestVehicleId,
        index = self.requestIndex,
        requestId = self.pendingRequestId,
    })
end

function VRO_RepaintUI:onCancel()
    if self.pendingRequestId then return end
    self:close()
end

function VRO_RepaintUI:onRequestResult(args)
    if self.closed then
        if not args.ok then
            local msg = VRO.ResolveServerText(args)
            if msg then VRO.Notify(self.character, msg, true) end
        end
        return
    end
    self.pendingRequestId = nil

    if args.ok then
        self.finished = true
        self.originalIndex = args.skin or self.previewIndex
        self.previewIndex = self.originalIndex
        if self.vehicle and VRO.IsValidSkinIndex(self.vehicle, self.previewIndex) then
            self.vehicle:setSkinIndex(self.previewIndex)
            self.vehicle:updateSkin()
        end
        VRO.Notify(self.character, VRO.ResolveServerText(args, "IGUI_VRO_RepaintSuccess"), false)
        self:close()
        return
    end

    if type(args.skin) == "number" and args.skin >= 0 and self.vehicle
        and self.vehicle:getId() == self.vehicleId
        and VRO.IsValidSkinIndex(self.vehicle, args.skin) then
        self.originalIndex = args.skin
        self.previewIndex = args.skin
        self.vehicle:setSkinIndex(args.skin)
        self.vehicle:updateSkin()
    end
    VRO.Notify(self.character, VRO.ResolveServerText(args, "IGUI_VRO_RepaintFailed"), true)
    self:updateLabels()
    self:updateControls()
end

function VRO_RepaintUI:update()
    if self.closed or self.finished then return end
    local now = getTimestampMs()
    if self.lastCheck and now - self.lastCheck < 250 then return end
    self.lastCheck = now

    if not self.character or self.character:isDead() then
        self:close()
        return
    end
    if self.pendingRequestId then return end

    local vehicle = self.vehicle
    if not vehicle or vehicle:getId() ~= self.vehicleId
        or not VRO.CanRepaintVehicle(vehicle)
        or not VRO.IsPlayerNearVehicle(self.character, vehicle) then
        self:close()
        return
    end
    self.skinCount = vehicle:getSkinCount()
    self:refreshPaint()
end

function VRO_RepaintUI:close()
    if self.closed then return end
    self.closed = true
    if not self.finished then
        self:restorePreview()
    end
    self:setVisible(false)
    self:removeFromUIManager()
    if VRO.RepaintUI.active == self then
        VRO.RepaintUI.active = nil
    end
end

function VRO_RepaintUI:new(character, vehicle)
    local x = (getCore():getScreenWidth() / 2) - (UI_W / 2)
    local y = (getCore():getScreenHeight() / 2) - (UI_H / 2)
    local o = ISCollapsableWindow:new(x, y, UI_W, UI_H)
    setmetatable(o, self)
    self.__index = self
    o.title = getText("UI_VRO_RepaintTitle")
    o.resizable = false
    o.character = character
    o.playerNum = character:getPlayerNum()
    o.vehicle = vehicle
    o.vehicleId = vehicle:getId()
    o.skinCount = vehicle:getSkinCount()
    o.originalIndex = vehicle:getSkinIndex()
    o.previewIndex = o.originalIndex
    o.hasPaint = VRO.FindFullPaintBucket(character) ~= nil
    o.pendingRequestId = nil
    o.finished = false
    o.closed = false
    return o
end

function VRO.OpenRepaintUI(playerObj, vehicle)
    if not playerObj or not vehicle or not VRO.CanRepaintVehicle(vehicle) then return nil end
    if VRO.RepaintUI.active then
        VRO.RepaintUI.active:close()
    end

    local ui = VRO_RepaintUI:new(playerObj, vehicle)
    VRO.RepaintUI.active = ui
    ui:initialise()
    ui:addToUIManager()
    ui:setVisible(true)
    ui:updateLabels()
    ui:updateControls()
    return ui
end

function VRO.RepaintUI.onServerResult(player, args)
    if not args then return end
    local ui = VRO.RepaintUI.active
    if not ui then
        if not args.ok then
            local msg = VRO.ResolveServerText(args)
            if msg then VRO.Notify(player, msg, true) end
        end
        return
    end
    if args.requestId and args.requestId ~= ui.pendingRequestId then
        if not args.ok then
            local msg = VRO.ResolveServerText(args)
            if msg then VRO.Notify(player, msg, true) end
        end
        return
    end
    ui:onRequestResult(args)
end
