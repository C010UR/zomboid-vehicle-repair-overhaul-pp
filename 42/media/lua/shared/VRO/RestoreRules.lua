-- Vehicle Repair Overhaul ++
-- Restore Vehicle planning rules.  Pure data/planning logic: no inventory or
-- UI calls, so it runs on client and dedicated server and can be tested offline.

local PartData = require("VRO/RestorePartData")

local M = {}

M.SHEET_METAL_UNITS = 4
M.DEFAULT_METAL_SHEET_UNITS = 4
M.HEATER_SHEET_UNITS = 3
M.GLASS_SCREWS = 8
M.GLASS_PANES = 1
M.SEAT_LEATHER_UNITS = 4
M.WOOD_UNITS = 4
M.ELECTRONICS_SCRAP = 2
M.ENGINE_PARTS_PER_LEVEL = 5
M.TIRE_PIECES_PER_WHEEL = 4
-- VehiclePart:setCondition clamps all vehicle parts to 0..100.
M.MAX_CONDITION = 100

local function str(v)
    if v == nil then return "" end
    return tostring(v)
end

local function isDamage(condition, maxCondition)
    return (tonumber(condition) or 0) < (tonumber(maxCondition) or M.MAX_CONDITION)
end

local function addFullType(fullTypes, seen, fullType)
    if type(fullType) == "string" and fullType ~= "" and not seen[fullType] then
        seen[fullType] = true
        fullTypes[#fullTypes + 1] = fullType
    end
end

local function hasItemTypes(itemTypes)
    if type(itemTypes) == "string" then return itemTypes ~= "" end
    if not itemTypes then return false end
    return itemTypes:size() > 0
end

local function buildDescriptor(part, inv, itemTypes)
    local desc = {
        id = str(part:getId()),
        category = str(part:getCategory()),
        condition = tonumber(part:getCondition()) or 0,
        maxCondition = M.MAX_CONDITION,
        installed = not (hasItemTypes(itemTypes) and not inv),
        hasWindow = part:getWindow() ~= nil,
        fullTypes = {},
    }

    local seen = {}
    if inv then
        addFullType(desc.fullTypes, seen, inv:getFullType())
    end
    if type(itemTypes) == "string" then
        addFullType(desc.fullTypes, seen, itemTypes)
    elseif itemTypes then
        local size = itemTypes:size()
        for i = 0, size - 1 do
            addFullType(desc.fullTypes, seen, itemTypes:get(i))
        end
    end

    return desc
end

-- Build a plain descriptor from a game VehiclePart.  Safe to call on server.
function M.DescribePart(part)
    if not part then
        return {
            id = "",
            category = "",
            condition = 0,
            maxCondition = M.MAX_CONDITION,
            installed = true,
            hasWindow = false,
            fullTypes = {},
        }
    end
    return buildDescriptor(part, part:getInventoryItem(), part:getItemType())
end

local function contains(value, needle)
    return string.find(str(value), needle, 1, true) ~= nil
end

-- Classify one part descriptor into a restoration material category.
function M.Classify(desc)
    if not desc then return "unknown", {} end
    local id = str(desc.id)

    if id == "Engine" then
        return "engine", {}
    end
    if id == "Heater" then
        return "heater", {}
    end

    local fullTypes = desc.fullTypes or {}
    for i = 1, #fullTypes do
        local info = PartData.items[fullTypes[i]]
        if info then
            return info.kind, info
        end
    end

    local category = string.lower(str(desc.category))
    if category == "tire" or contains(id, "Tire") then
        return "tire", {}
    end
    if desc.hasWindow or contains(id, "Window") or contains(id, "Windshield") then
        return "glass", {}
    end
    if category == "seat" or contains(id, "Seat") then
        return "fabric", {}
    end
    if category == "lights" or contains(id, "Radio") or contains(id, "Light")
            or contains(id, "Battery") then
        local scrap = M.ELECTRONICS_SCRAP
        if contains(id, "LargeBattery") then scrap = 6
        elseif contains(id, "Battery") then scrap = 3 end
        return "electronics", { scrap = scrap }
    end
    if id == "TruckBed" then
        return "metal", { sheetUnits = 8 }
    end
    if contains(id, "Door") or contains(id, "Trunk") or contains(id, "Hood")
            or contains(id, "Panel") or contains(id, "Suspension")
            or contains(id, "Brake") or contains(id, "Muffler")
            or contains(id, "GasTank") or contains(id, "GloveBox")
            or contains(id, "RoofRack") or contains(id, "Bullbar")
            or contains(id, "Hubcap") or contains(id, "Shovel") then
        return "metal", { sheetUnits = M.DEFAULT_METAL_SHEET_UNITS }
    end
    return "unknown", {}
end

function M.BuildPlan(descriptors, engineRepairLevel)
    local sheetUnits = 0
    local glassPanes = 0
    local screws = 0
    local leatherUnits = 0
    local woodUnits = 0
    local scrapElectronics = 0
    local engineParts = 0
    local damagedTires = 0

    local tools = {
        blowtorch = false,
        weldingMask = false,
        wrench = false,
        screwdriver = false,
        sewingNeedle = false,
    }
    local counts = {
        metal = 0, glass = 0, fabric = 0, electronics = 0,
        engine = 0, heater = 0, tire = 0, wood = 0, unknown = 0,
    }
    local damagedParts = 0

    local engineLevel = tonumber(engineRepairLevel) or 1
    if engineLevel < 1 then engineLevel = 1 end

    for i = 1, #descriptors do
        local desc = descriptors[i]
        if desc and desc.installed and isDamage(desc.condition, desc.maxCondition) then
            damagedParts = damagedParts + 1
            local kind, info = M.Classify(desc)
            counts[kind] = (counts[kind] or 0) + 1

            if kind == "metal" then
                sheetUnits = sheetUnits + (tonumber(info.sheetUnits) or M.DEFAULT_METAL_SHEET_UNITS)
                tools.blowtorch = true
                tools.weldingMask = true
            elseif kind == "heater" then
                sheetUnits = sheetUnits + M.HEATER_SHEET_UNITS
                tools.blowtorch = true
                tools.weldingMask = true
            elseif kind == "glass" then
                glassPanes = glassPanes + M.GLASS_PANES
                screws = screws + M.GLASS_SCREWS
                tools.screwdriver = true
            elseif kind == "fabric" then
                leatherUnits = leatherUnits + M.SEAT_LEATHER_UNITS
                tools.sewingNeedle = true
            elseif kind == "electronics" then
                scrapElectronics = scrapElectronics + (tonumber(info.scrap) or M.ELECTRONICS_SCRAP)
                tools.screwdriver = true
            elseif kind == "engine" then
                engineParts = engineParts + M.ENGINE_PARTS_PER_LEVEL * engineLevel
                tools.wrench = true
            elseif kind == "tire" then
                damagedTires = damagedTires + 1
            elseif kind == "wood" then
                woodUnits = woodUnits + M.WOOD_UNITS
            end
        end
    end

    local tirePieces = 0
    if damagedTires > 0 then
        local cfg = rawget(_G, "VRO_Config")
        local perWheel = tonumber(cfg and (cfg.restoreTirePiecesPerWheel or cfg.restoreTirePieces))
            or M.TIRE_PIECES_PER_WHEEL
        tirePieces = damagedTires * perWheel
    end

    return {
        requirements = {
            damagedParts = damagedParts,
            sheetUnits = sheetUnits,
            glassPanes = glassPanes,
            screws = screws,
            leatherUnits = leatherUnits,
            woodUnits = woodUnits,
            scrapElectronics = scrapElectronics,
            engineParts = engineParts,
            tirePieces = tirePieces,
        },
        tools = tools,
        counts = counts,
        engineRepairLevel = engineLevel,
    }
end

function M.GetEngineRepairLevel(vehicle)
    local script = vehicle and vehicle:getScript() or nil
    local level = script and tonumber(script:getEngineRepairLevel()) or 1
    if level < 1 then level = 1 end
    return level
end

function M.BuildVehiclePlan(vehicle)
    local descriptors = {}
    if vehicle then
        local count = vehicle:getPartCount()
        for i = 1, count do
            local part = vehicle:getPartByIndex(i - 1)
            if part then
                local inv = part:getInventoryItem()
                local itemTypes = part:getItemType()
                if (inv or not hasItemTypes(itemTypes))
                        and isDamage(part:getCondition(), M.MAX_CONDITION) then
                    descriptors[#descriptors + 1] = buildDescriptor(part, inv, itemTypes)
                end
            end
        end
    end
    return M.BuildPlan(descriptors, M.GetEngineRepairLevel(vehicle))
end

-- True when this installed part should be set to 100% by Restore Vehicle.
function M.IsInstalledPart(part)
    if not part then return false end
    return part:getInventoryItem() ~= nil or not hasItemTypes(part:getItemType())
end

return M
