-- Vehicle Repair Overhaul ++
-- Timed vehicle overhaul that restores every installed part to 100% on completion.

require "TimedActions/ISBaseTimedAction"

VRO_RestoreVehicle = ISBaseTimedAction:derive("VRO_RestoreVehicle")

function VRO_RestoreVehicle:isValid()
    if not self.vehicle then return false end
    if not VRO.IsPlayerNearVehicle(self.character, self.vehicle) then return false end
    local now = VRO.NowMs()
    if now > 0 and self.validUntil and now < self.validUntil then
        return self.validResult
    end
    local plan = VRO.GetRestorePlan(self.character, self.vehicle)
    local valid = plan.canRestore
    self.validResult = valid
    self.validUntil = now > 0 and (now + 200) or nil
    return valid
end

function VRO_RestoreVehicle:waitToStart()
    self.character:faceThisObject(self.vehicle)
    return self.character:shouldBeTurning()
end

function VRO_RestoreVehicle:update()
    self.character:faceThisObject(self.vehicle)
    self.character:setMetabolicTarget(Metabolics.MediumWork)
end

function VRO_RestoreVehicle:start()
    self:setActionAnim("VehicleWorkOnMid")
end

function VRO_RestoreVehicle:stop()
    ISBaseTimedAction.stop(self)
end

function VRO_RestoreVehicle:perform()
    ISBaseTimedAction.perform(self)
end

function VRO_RestoreVehicle:complete()
    if isClient() then return true end
    if not (VRO and VRO.Server and VRO.Server.executeRestoreVehicle) then return false end
    return VRO.Server.executeRestoreVehicle(self.character, self.vehicle)
end

function VRO_RestoreVehicle:getDuration()
    if self.character:isTimedActionInstant() then
        return 1
    end
    return VRO_Config.restoreActionTicks
end

function VRO_RestoreVehicle:new(character, vehicle)
    local o = ISBaseTimedAction.new(self, character)
    o.vehicle = vehicle
    o.jobType = getText("ContextMenu_VRO_RestoreVehicle")
    o.maxTime = o:getDuration()
    o.stopOnWalk = true
    o.stopOnRun = true
    return o
end
