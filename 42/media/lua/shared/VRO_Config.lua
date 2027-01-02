-- Vehicle Repair Overhaul ++
-- Tunable constants shared by client and server.
VRO_Config = {
    module = "VRO",

    -- Repainting: any full vanilla paint bucket (10/10 uses) pays for one repaint.
    paintUsesRequired = 10,
    emptyPaintBucket = "Base.PaintbucketEmpty",

    -- Deep clean: consumes this much water from carried containers.
    waterUnits = 1.0,
    cleanActionTicks = 300,

    -- Hidden Engine Quality.
    qualityRevealLevel = 9,
    qualityRepairLevel = 10,
    qualityPerPart = 1,
    engineActionTicks = 300,
    -- VehicleEngine.setFeatures() divides its loudness argument by this value.
    -- Used so restoring quality leaves the stored loudness unchanged.
    engineLoudnessScale = 0.37037036,

    -- Restore Vehicle: restores every installed part to 100% condition.
    restoreLevelMechanics = 10,
    restoreLevelWelding = 8,
    restoreLevelElectricity = 4,
    restoreLevelTailoring = 4,
    restoreActionTicks = 600,
    sheetMetalUnits = 4,
    restoreTirePiecesPerWheel = 4,

    -- Server-side reach check for all features.
    interactDistance = 4.0,
}
