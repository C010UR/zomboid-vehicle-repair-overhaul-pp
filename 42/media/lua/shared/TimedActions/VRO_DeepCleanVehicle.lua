-- Vehicle Repair Overhaul ++
-- Timed scrub that clears rust and blood on server-authoritative completion.

require "TimedActions/ISBaseTimedAction"

VRO_DeepCleanVehicle = ISBaseTimedAction:derive("VRO_DeepCleanVehicle")

function VRO_DeepCleanVehicle:isValid()
    if not self.vehicle then return false end
    if not VRO.IsPlayerNearVehicle(self.character, self.vehicle) then return false end
    local now = VRO.NowMs()
    if now > 0 and self.validUntil and now < self.validUntil then
        return self.validResult
    end
    local valid = VRO.HasRustOrBlood(self.vehicle)
    if valid then
        local tool, water = VRO.GetCleanResources(self.character)
        valid = tool ~= nil and water + 0.0001 >= VRO_Config.waterUnits
    end
    self.validResult = valid
    self.validUntil = now > 0 and (now + 200) or nil
    return valid
end

function VRO_DeepCleanVehicle:waitToStart()
    self.character:faceThisObject(self.vehicle)
    return self.character:shouldBeTurning()
end

function VRO_DeepCleanVehicle:update()
    self.character:faceThisObject(self.vehicle)
    self.character:setMetabolicTarget(Metabolics.MediumWork)
end

function VRO_DeepCleanVehicle:start()
    self:setActionAnim("VehicleWash")
    self:setOverrideHandModels(nil, self.tool)
    self.sound = self.character:playSound("CleanBloodVehicle")
end

function VRO_DeepCleanVehicle:stop()
    if self.sound then
        self.character:stopOrTriggerSound(self.sound)
        self.sound = nil
    end
    ISBaseTimedAction.stop(self)
end

function VRO_DeepCleanVehicle:perform()
    if self.sound then
        self.character:stopOrTriggerSound(self.sound)
        self.sound = nil
    end
    ISBaseTimedAction.perform(self)
end

function VRO_DeepCleanVehicle:complete()
    if isClient() then return true end
    if not (VRO and VRO.Server and VRO.Server.executeDeepClean) then return false end
    return VRO.Server.executeDeepClean(self.character, self.vehicle)
end

function VRO_DeepCleanVehicle:getDuration()
    if self.character:isTimedActionInstant() then
        return 1
    end
    return VRO_Config.cleanActionTicks
end

function VRO_DeepCleanVehicle:new(character, vehicle)
    local o = ISBaseTimedAction.new(self, character)
    o.vehicle = vehicle
    o.tool = VRO.GetCleaningTool and VRO.GetCleaningTool(character) or nil
    o.jobType = getText("ContextMenu_VRO_DeepClean")
    o.maxTime = o:getDuration()
    o.stopOnWalk = true
    o.stopOnRun = true
    return o
end
