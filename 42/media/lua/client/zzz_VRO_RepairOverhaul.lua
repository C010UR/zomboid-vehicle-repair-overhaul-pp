-- Vehicle Repair Overhaul ++
-- Strict repair material policy + complete KI5 repair coverage for the
-- original Vehicle Repair Overhaul mod.  Runs after VRO's client scripts
-- because this mod is loaded after it; event hooks make it safe if the mod
-- load order is changed or Lua is hot-reloaded.

local RepairRules = require("VRO/RepairRules")
local KI5RepairData = require("VRO/KI5RepairData")

local function itemExists(fullType)
    local scriptManager = ScriptManager and ScriptManager.instance
    if not (scriptManager and fullType) then return true end
    return scriptManager:FindItem(fullType) ~= nil
end

local function hideVroScriptFixings(VRO)
    local api = VRO and VRO.HideVanillaFixings
    if not (api and api.hideByName) then return end
    local scriptManager = ScriptManager and ScriptManager.instance
    if not scriptManager then return end
    local list = ArrayList.new()
    scriptManager:getAllFixing(list)
    for i = 0, list:size() - 1 do
        local fixing = list:get(i)
        local name = fixing and fixing:getName() or nil
        if name and string.sub(name, 1, 8) == "VRO Fix " then
            api.hideByName(name)
        end
    end
end

local function applyRepairOverhaul()
    local VRO = rawget(_G, "VRO")
    if not VRO then return false end
    if not (type(VRO.Recipes) == "table" and type(VRO.PartLists) == "table") then
        return false
    end

    local addedLists, touchedLists = RepairRules.mergePartLists(VRO.PartLists, KI5RepairData)
    local report = RepairRules.apply(VRO.Recipes, { itemExists = itemExists })

    -- Strict rules are implemented in the Lua recipes.  Make sure VRO does
    -- not swap back to its permissive script fixings if the sandbox option
    -- "Use Vanilla Fixing Recipes" is enabled.
    if type(VRO.UseVanillaFixingRecipes) == "function" then
        VRO.UseVanillaFixingRecipes = function() return false end
    end
    hideVroScriptFixings(VRO)

    VRO.RepairOverhaul = VRO.RepairOverhaul or {}
    VRO.RepairOverhaul.applied = true
    VRO.RepairOverhaul.kept = report.kept
    VRO.RepairOverhaul.removed = report.removed
    VRO.RepairOverhaul.ki5ListsAdded = addedLists

    if report.unknown and report.unknown[1] then
        print("[VRO++] Unclassified repair recipes left unchanged: " .. table.concat(report.unknown, ", "))
    end
    if not VRO.RepairOverhaul.announced then
        VRO.RepairOverhaul.announced = true
        print(string.format(
            "[VRO++] Strict repair materials applied: %d recipes kept, %d removed; "
            .. "merged %d KI5 item entries into %d part lists.",
            report.kept, report.removed, addedLists, touchedLists
        ))
    end
    return true
end

-- Immediate pass (normal mod order: VRO's client scripts already ran).
applyRepairOverhaul()

for _, eventName in ipairs({ "OnGameBoot", "OnInitWorld", "OnGameStart" }) do
    local event = Events[eventName]
    if event and event.Add then
        event.Add(applyRepairOverhaul)
    end
end
