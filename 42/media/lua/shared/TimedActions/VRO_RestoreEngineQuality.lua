-- Vehicle Repair Overhaul ++
-- Timed engine-bay work that spends spare engine parts on Engine Quality.

require "TimedActions/ISBaseTimedAction"

VRO_RestoreEngineQuality = ISBaseTimedAction:derive("VRO_RestoreEngineQuality")

function VRO_RestoreEngineQuality:isValid()
    if not self.vehicle or not self.part then return false end
    if self.part:getVehicle() ~= self.vehicle then return false end
    if not VRO.IsPlayerNearVehicle(self.character, self.vehicle) then return false end
    local now = VRO.NowMs()
    if now > 0 and self.validUntil and now < self.validUntil then
        return self.validResult
    end
    local plan = VRO.GetEngineRestorePlan(self.character, self.vehicle)
    local valid = plan.canRestore
    self.validResult = valid
    self.validUntil = now > 0 and (now + 200) or nil
    return valid
end

function VRO_RestoreEngineQuality:waitToStart()
    self.character:faceThisObject(self.vehicle)
    return self.character:shouldBeTurning()
end

function VRO_RestoreEngineQuality:update()
    self.character:faceThisObject(self.vehicle)
    if self.item then
        self.item:setJobDelta(self:getJobDelta())
    end
    self.character:setMetabolicTarget(Metabolics.MediumWork)
end

function VRO_RestoreEngineQuality:start()
    if self.item then
        self.item:setJobType(self.jobType)
    end
    self:setActionAnim("VehicleWorkOnMid")
end

function VRO_RestoreEngineQuality:stop()
    if self.item then
        self.item:setJobDelta(0)
    end
    ISBaseTimedAction.stop(self)
end

function VRO_RestoreEngineQuality:perform()
    if self.item then
        self.item:setJobDelta(0)
    end
    ISBaseTimedAction.perform(self)
end

function VRO_RestoreEngineQuality:complete()
    if isClient() then return true end
    if not (VRO and VRO.Server and VRO.Server.executeRestoreEngineQuality) then return false end
    return VRO.Server.executeRestoreEngineQuality(self.character, self.vehicle)
end

function VRO_RestoreEngineQuality:getDuration()
    if self.character:isTimedActionInstant() then
        return 1
    end
    return VRO_Config.engineActionTicks
end

function VRO_RestoreEngineQuality:new(character, part)
    local o = ISBaseTimedAction.new(self, character)
    o.part = part
    o.vehicle = part and part:getVehicle() or nil
    o.item = VRO.FindWrench and VRO.FindWrench(character) or nil
    o.jobType = getText("ContextMenu_VRO_RestoreEngineQuality")
    o.maxTime = o:getDuration()
    o.stopOnWalk = true
    o.stopOnRun = true
    return o
end
