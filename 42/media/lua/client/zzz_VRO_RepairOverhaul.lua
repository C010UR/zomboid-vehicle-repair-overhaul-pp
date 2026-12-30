-- Vehicle Repair Overhaul ++
-- Strict repair material policy + complete KI5 repair coverage for the
-- original Vehicle Repair Overhaul mod.  Runs after VRO's client scripts
-- because this mod is loaded after it; event hooks make it safe if the mod
-- load order is changed or Lua is hot-reloaded.

local okRules, RepairRules = pcall(require, "VRO/RepairRules")
local okData, KI5RepairData = pcall(require, "VRO/KI5RepairData")

local function itemExists(fullType)
    local sm = ScriptManager and ScriptManager.instance
    if not sm or not fullType then return true end
    if sm.FindItem then
        local ok, item = pcall(function() return sm:FindItem(fullType) end)
        if ok then return item ~= nil end
    end
    if sm.getItem then
        local ok, item = pcall(function() return sm:getItem(fullType) end)
        if ok then return item ~= nil end
    end
    return true
end

local function hideVroScriptFixings(VRO)
    local api = VRO and VRO.HideVanillaFixings
    if not (api and api.hideByName) then return end
    local sm = ScriptManager and ScriptManager.instance
    if not (sm and sm.getAllFixing and ArrayList) then return end
    local list = ArrayList.new()
    local ok = pcall(function() sm:getAllFixing(list) end)
    if not ok or not list then return end
    for i = 0, list:size() - 1 do
        local fixing = list:get(i)
        local name = fixing and fixing.getName and fixing:getName() or nil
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
    if not okRules or not RepairRules then
        print("[VRO++] RepairRules module failed to load; repair changes skipped")
        return false
    end
    if not okData or not KI5RepairData then
        print("[VRO++] KI5RepairData module failed to load; KI5 repair support skipped")
        KI5RepairData = nil
    end

    local addedLists, touchedLists = 0, 0
    if KI5RepairData then
        addedLists, touchedLists = RepairRules.mergePartLists(VRO.PartLists, KI5RepairData)
    end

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
        event.Add(function()
            local ok, err = pcall(applyRepairOverhaul)
            if not ok then
                print("[VRO++] Repair overhaul hook error: " .. tostring(err))
            end
        end)
    end
end
