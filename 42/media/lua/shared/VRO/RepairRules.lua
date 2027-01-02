-- Vehicle Repair Overhaul ++
-- Strict material policy for the original Vehicle Repair Overhaul recipes.
-- Kept as a pure Lua module (no game API calls) so it can be tested offline.

local M = {}

local function recipeName(recipe)
    local n = recipe and recipe.name
    if type(n) == "table" then return n[1] end
    return n
end

local function setOf(list)
    local out = {}
    for i = 1, #list do out[list[i]] = true end
    return out
end

local function copyFixer(f)
    local out = {}
    for k, v in pairs(f) do out[k] = v end
    return out
end

local function luaCopy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = luaCopy(v) end
    return out
end

-- Recipes that exist only as adhesive/tape/soft patches on hard parts.
-- Their kept metal/glass/rubber counterparts already cover the part.
local REMOVED = setOf({
    "Fix Gas Tank",
    "Fix Gas Tank Small",
    "Fix Trailer 1",
    "Fix Trailer Lids 1",
    "Fix Small Trunk 1",
    "Fix Trunk 1",
    "Fix Door 1",
    "Fix Glove Box 1",
    "Fix Small Muffler 1",
    "Fix Muffler 1",
    "Fix Window Welding",
    "Fix Window 1",
    "Fix Military Windows Welding",
    "Fix Roof Rack 1",
    "Fix Bullbar 1",
    "Fix Panels 1",
})

-- All remaining metal/body/mechanical parts use only sheet metal.
local METAL = setOf({
    "Fix Gas Tank Welding",
    "Fix Gas Tank Small Welding",
    "Fix Trailer Welding",
    "Fix Trailer",
    "Fix Trailer Lids Welding",
    "Fix Trailer Lids",
    "Fix Hood Welding",
    "Fix Hood",
    "Fix Military Hood Welding",
    "Fix Military Hood",
    "Fix Small Trunk Welding",
    "Fix Small Trunk",
    "Fix Trunk Welding",
    "Fix Trunk",
    "Fix Trunk Welding Military",
    "Fix Trunk Military",
    "Fix Trunk Door Welding",
    "Fix Trunk Door",
    "Fix Trunk Door Welding Military",
    "Fix Trunk Door Military",
    "Fix Door Welding",
    "Fix Door",
    "Fix Door Welding Military",
    "Fix Door Military",
    "Fix Glove Box",
    "Fix Glove Box Welding",
    "Fix Car seat 3",
    "Fix Small Brake",
    "Fix Small Brake Welding",
    "Fix Brake",
    "Fix Brake Welding",
    "Fix Military Brake Welding",
    "Fix Small Suspension Welding",
    "Fix Small Suspension 1",
    "Fix Suspension Welding",
    "Fix Suspension 1",
    "Fix Military Suspension Welding",
    "Fix Military Suspension 1",
    "Fix Small Muffler Welding",
    "Fix Small Muffler",
    "Fix Muffler Welding",
    "Fix Muffler",
    "Fix Roof Rack Welding",
    "Fix Roof Rack",
    "Fix Bullbar Welding",
    "Fix Bullbar",
    "Fix Saddlebags Hard 1",
    "Fix Panels Welding",
    "Fix Panels",
    "Fix Hubcaps Welding",
    "Fix Tank Containers",
    "Fix Vehicle Shovel",
})

local FABRIC_QUICK = {
    ["Fix Car seat"] = {
        { item = "Base.DuctTape", uses = 4, skills = { Tailoring = 1, Mechanics = 1 }, successSound = "FixWithTape" },
        { item = "Base.Glue", uses = 3, skills = { Tailoring = 1, Mechanics = 1 } },
    },
    ["Fix SoftTops 2"] = {
        { item = "Base.DuctTape", uses = 4, skills = { Tailoring = 1, Mechanics = 1 }, successSound = "FixWithTape" },
        { item = "Base.Glue", uses = 2, skills = { Tailoring = 1, Mechanics = 1 } },
    },
    ["Fix Saddlebags Hard"] = {
        { item = "Base.DuctTape", uses = 4, skills = { Mechanics = 2 }, successSound = "FixWithTape" },
        { item = "Base.Glue", uses = 2, skills = { Mechanics = 2 } },
    },
    ["Fix KI5 Wood Parts"] = {
        { item = "Base.Woodglue", uses = 2, skills = { Mechanics = 4 } },
        { item = "Base.Glue", uses = 4, skills = { Mechanics = 4 } },
    },
}

local RADIO_FIXERS = {
    { item = "Base.RadioTransmitter", uses = 1, skills = { Electricity = 2, Mechanics = 1 } },
    { item = "Base.RadioReceiver", uses = 1, skills = { Electricity = 2, Mechanics = 1 } },
    { item = "Base.Amplifier", uses = 1, skills = { Electricity = 2, Mechanics = 1 } },
    { item = "Base.Wire", uses = 2, skills = { Electricity = 2, Mechanics = 1 } },
    { item = "Base.ElectricWire", uses = 1, skills = { Electricity = 2, Mechanics = 1 } },
}

local LIGHT_FIXERS = {
    { item = "Base.BrokenGlass", uses = 2, skills = { Electricity = 2, Mechanics = 1 } },
    { item = "Base.ElectronicsScrap", uses = 2, skills = { Electricity = 2, Mechanics = 1 } },
    { item = "Base.LightBulb", uses = 1, skills = { Electricity = 2, Mechanics = 1 } },
    { item = "Base.Wire", uses = 2, skills = { Electricity = 2, Mechanics = 1 } },
    { item = "Base.ElectricWire", uses = 1, skills = { Electricity = 2, Mechanics = 1 } },
}

local MISC_ELECTRONICS_FIXERS = {
    { item = "Base.ElectronicsScrap", uses = 2, skills = { Electricity = 2, Mechanics = 1 } },
    { item = "Base.Wire", uses = 2, skills = { Electricity = 2, Mechanics = 1 } },
    { item = "Base.ElectricWire", uses = 1, skills = { Electricity = 2, Mechanics = 1 } },
}

local function filterExisting(list, itemExists)
    local out = {}
    for i = 1, #list do
        local f = list[i]
        if not itemExists or itemExists(f.item) then out[#out + 1] = copyFixer(f) end
    end
    return out
end

local SHEET_METAL_UNITS = 4

local function metalFixers(recipe, name)
    if name == "Fix Car seat 3" then
        return {
            { item = "Base.SheetMetal", uses = 1, skills = { Mechanics = 1 } },
            { item = "Base.SmallSheetMetal", uses = SHEET_METAL_UNITS, skills = { Mechanics = 1 } },
        }
    end
    local sheet, small, skills = nil, nil, nil
    local fixers = recipe.fixers or {}
    for i = 1, #fixers do
        local f = fixers[i]
        if f.item == "Base.SheetMetal" then
            sheet = copyFixer(f)
            skills = skills or f.skills
        elseif f.item == "Base.SmallSheetMetal" then
            small = copyFixer(f)
            skills = skills or f.skills
        end
    end
    if not skills and fixers[1] then skills = fixers[1].skills end
    if sheet then
        -- 1 Base.SheetMetal = 4 Base.SmallSheetMetal in vanilla B42.
        small = {
            item = "Base.SmallSheetMetal",
            uses = math.max(1, math.floor((tonumber(sheet.uses) or 1) * SHEET_METAL_UNITS + 0.5)),
            skills = luaCopy(sheet.skills or skills),
        }
    elseif small then
        sheet = {
            item = "Base.SheetMetal",
            uses = math.max(1, math.ceil((tonumber(small.uses) or SHEET_METAL_UNITS) / SHEET_METAL_UNITS)),
            skills = luaCopy(small.skills or skills),
        }
    else
        sheet = { item = "Base.SheetMetal", uses = 1, skills = luaCopy(skills) }
        small = { item = "Base.SmallSheetMetal", uses = SHEET_METAL_UNITS, skills = luaCopy(skills) }
    end
    return { sheet, small }
end

local function tireFixers(name, itemExists)
    local military = name == "Fix Military Tire"
    local skills = military and { Mechanics = 3 } or { Mechanics = 2 }
    local list = {
        { item = "Base.Glue", uses = military and 5 or 3, skills = luaCopy(skills) },
        { item = "damnCraft.TireRepairRubberSolution", uses = military and 2 or 1, skills = luaCopy(skills) },
        { item = "damnCraft.TireRepairStrips", uses = military and 2 or 1, skills = luaCopy(skills) },
        { item = "Base.TirePiece", uses = military and 2 or 1, skills = luaCopy(skills) },
    }
    return filterExisting(list, itemExists)
end

-- Apply the strict material rules to VRO.Recipes.  Returns a small report table.
function M.apply(recipes, opts)
    opts = opts or {}
    local itemExists = opts.itemExists
    local report = { kept = 0, removed = 0, recipes = {} }
    if type(recipes) ~= "table" then return report end

    local rebuilt = {}
    for i = 1, #recipes do
        local src = recipes[i]
        local name = recipeName(src)
        if not name or REMOVED[name] then
            report.removed = report.removed + 1
        else
            local recipe = {}
            for k, v in pairs(src) do recipe[k] = v end

            if name == "Fix Window" then
                recipe.require = {
                    "@Window_All",
                    "@MilitaryWindow_All",
                    "USMIL.LargeViewportPack0",
                    "USMIL.SmallViewportPack0",
                }
                recipe.requireLists = nil
                recipe.fixers = {
                    { item = "Base.GlassPanel", uses = 1, skills = { Mechanics = 2 } },
                }
            elseif METAL[name] then
                recipe.fixers = metalFixers(src, name)
            elseif name == "Fix Tire" or name == "Fix Military Tire" then
                recipe.fixers = tireFixers(name, itemExists)
            elseif name == "Fix Tire FixAFlat" then
                recipe.fixers = {
                    { item = "VRO.FixAFlat", uses = 1 },
                }
            elseif name == "Fix Radio" then
                recipe.fixers = filterExisting(RADIO_FIXERS, itemExists)
            elseif name == "Fix Light" then
                recipe.fixers = filterExisting(LIGHT_FIXERS, itemExists)
            elseif name == "Fix Misc Electronics" then
                recipe.fixers = filterExisting(MISC_ELECTRONICS_FIXERS, itemExists)
            elseif FABRIC_QUICK[name] then
                recipe.fixers = filterExisting(FABRIC_QUICK[name], itemExists)
            elseif name == "Fix Car seat 1" or name == "Fix Car seat 2"
                    or name == "Fix SoftTops" or name == "Fix SoftTops 1" then
                -- Already fabric/leather/tarp-only; keep its original fixers.
                recipe.fixers = luaCopy(src.fixers or {})
            elseif name == "Fix Battery" or name == "Fix Large Battery" then
                recipe.fixers = luaCopy(src.fixers or {})
            else
                report.unknown = report.unknown or {}
                report.unknown[#report.unknown + 1] = name
            end

            rebuilt[#rebuilt + 1] = recipe
            report.kept = report.kept + 1
            report.recipes[name] = recipe
        end
    end

    for i = #recipes, 1, -1 do recipes[i] = nil end
    for i = 1, #rebuilt do recipes[i] = rebuilt[i] end
    return report
end

-- Merge the generated KI5 part lists into VRO.PartLists without duplicates.
function M.mergePartLists(partLists, data)
    local added, touched = 0, 0
    if type(partLists) ~= "table" or type(data) ~= "table" then return added, touched end
    local lists = data.lists or {}
    for name, items in pairs(lists) do
        local list = partLists[name]
        if type(list) ~= "table" then
            list = {}
            partLists[name] = list
        end
        local seen = {}
        for i = 1, #list do seen[list[i]] = true end
        local changed = false
        for i = 1, #items do
            local item = items[i]
            if not seen[item] then
                list[#list + 1] = item
                seen[item] = true
                added = added + 1
                changed = true
            end
        end
        if changed then touched = touched + 1 end
    end
    return added, touched
end

M.REMOVED = REMOVED
M.METAL = METAL

return M
