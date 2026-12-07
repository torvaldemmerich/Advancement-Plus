-- Offline test: runs State + Share against a fake C_CharacterAdvancement built from the Ranger DBC data.
-- Run from the workspace root:  lua5.1 tests/test_share.lua
local fixture = dofile("tests/fixture_ranger.lua")

local SITE_LINK = "https://coa-core.org/talents/Ranger?spec=55&level=45&build=1387,1389x2,1906,3871,5430,6670,6672x2,"
    .. "6946,7048,7258,7790,7791,7908,8010x2,9275,11167,29328,29331,29337,29416x3,29701,30049,30050,30051,30352,"
    .. "30459,31179,31357,34139,34159,34164,34166,34172,34188"

-- Known ranks = the site build, plus the spec identity passive (Ravager 4029) which the site leaves out.
local known = { [4029] = 1 }
for token in SITE_LINK:match("build=(.*)$"):gmatch("[^,]+") do
    local id, rank = token:match("^(%d+)x?(%d*)$")
    known[tonumber(id)] = tonumber(rank) or 1
end
local pending = {}
local isPending = false

local function plan(id)
    if isPending then return pending[id] or 0 end
    return known[id] or 0
end

local function invest(tab, costKey)
    local total = 0
    for _, e in ipairs(fixture[tab]) do total = total + (e[costKey] or 0) * plan(e.ID) end
    return total
end

-- Fake client --------------------------------------------------------------
C_CharacterAdvancement = {
    GetEntriesByClass = function(class, tab) assert(class == "Ranger") return fixture[tab] end,
    GetTalentRankByID = function(id) return known[id] or 0 end,
    GetPendingRankByEntryID = function(id) return plan(id) end,
    CanAddByEntryID = function() return false end,
    CanRemoveByEntryID = function(id) return plan(id) > 0 end,
    IsPending = function() return isPending end,
    GetPendingTabAEInvestment = function(_, tab) return invest(tab, "AECost") end,
    GetPendingTabTEInvestment = function(_, tab) return invest(tab, "TECost") end,
    GetPendingRemainingAE = function() return 18 - invest("Class", "AECost") end,
    GetPendingRemainingTE = function() return 18 - invest("Dueling", "TECost") end,
    GetActiveChrSpec = function() return 30 end,
    CanApplyPendingBuild = function() return true, nil, nil, nil, nil, 180, 0 end,
}
C_ClassInfo = {
    GetSpecInfoByID = function(id) assert(id == 30) return { ID = 30, Spec = "DUELING", Name = "Brigand", PassiveID = 4029 } end,
    GetAllSpecs = function() return { "DUELING" } end,
    GetSpecInfo = function() return { ID = 30, Spec = "DUELING", Name = "Brigand", SortOrder = 3 } end,
}
CharacterAdvancementUtil = {
    GetClassDBCByFile = function(f) assert(f == "RANGER") return "Ranger" end,
    GetSpecDBCByFile = function(f) assert(f == "DUELING") return "Dueling" end,
}
Const = { CharacterAdvancement = { OnlyClearAllowed = true } }
function UnitClass() return "Ranger", "RANGER" end
function UnitLevel() return 45 end
function GetItemCount() return 200 end
function GetSpellInfo() return nil, nil, "Interface\\Icons\\Test" end
function InCombatLockdown() return false end
strlower, strtrim = string.lower, function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function CreateFrame()
    return { Hide = function() end, Show = function() end, SetScript = function() end }
end

local messages = {}
local ns = { Print = function(m) messages[#messages + 1] = m end }
-- Search reads tooltip text through GetSpellDescription when the client has it.
strfind = string.find
function GetSpellDescription(spellID) return spellID == 919060 and "Grants stealth and a bleed on your next attack." or "Some other effect." end
-- Slots: 4 slot spells, the first two known, slot 2 active.
SPEC_SWAP_SPELLS = { 979993, 979994, 979995, 979996 }
function IsSpellKnown(id) return id == 979994 end
C_CharacterAdvancement.GetActiveSpecID = function() return 2 end
function UnitName() return "Tester" end
function GetRealmName() return "Rexxar" end
local speed = 0
function GetUnitSpeed() return speed end

for _, file in ipairs({ "AdvancementPlus/Data/TabIds.lua", "AdvancementPlus/Api.lua", "AdvancementPlus/State.lua", "AdvancementPlus/Share.lua",
    "AdvancementPlus/Search.lua", "AdvancementPlus/Slots.lua" }) do
    assert(loadfile(file))("AdvancementPlus", ns)
end

-- Tests --------------------------------------------------------------------
local failures = 0
local function check(name, cond, detail)
    if cond then
        print("ok   " .. name)
    else
        failures = failures + 1
        print("FAIL " .. name .. (detail and ("\n     " .. tostring(detail)) or ""))
    end
end

local model = ns.State.Build()
check("model builds", model.ok, model.error)
check("class tree spent 18/18", model.class.spent == 18 and model.class.total == 18, model.class.spent .. "/" .. model.class.total)
check("spec tree spent 18/18", model.specTree.spent == 18 and model.specTree.total == 18,
    model.specTree.spent .. "/" .. model.specTree.total)
check("passives go to the rail", model.specTree.hasRail)
local choiceCells = 0
for _, cell in ipairs(model.class.cells) do if #cell.nodes == 2 then choiceCells = choiceCells + 1 end end
check("class tree has 4 choice cells", choiceCells == 4, choiceCells)
check("class gates at 9 and 24", #model.class.gates == 2 and model.class.gates[1].value == 9 and model.class.gates[2].value == 24)

local url = ns.Share.BuildUrl(model)
check("share link equals the site link", url == SITE_LINK, "got  " .. tostring(url) .. "\n     want " .. SITE_LINK)

local parsed = ns.Share.Parse(SITE_LINK)
check("parse class/spec/level", parsed.class == "Ranger" and parsed.spec == 55 and parsed.level == 45)
check("parse entries", #parsed.entries == 34 and parsed.entries[2].id == 1389 and parsed.entries[2].rank == 2, #parsed.entries)
local oldSite = ns.Share.Parse((SITE_LINK:gsub("coa%-core%.org", "coa-core.cc")))
check("parse links from the old coa-core.cc domain", oldSite and #oldSite.entries == 34)

-- Staging: remove Snatch (34188), lower Grace (29416) 3 -> 2.
isPending = true
for id, r in pairs(known) do pending[id] = r end
pending[34188] = nil
pending[29416] = 2
model = ns.State.Build()
local names = {}
for _, n in ipairs(model.changes) do names[#names + 1] = n.name .. ":" .. n.known .. "->" .. n.plan end
check("pending changes listed", #model.changes == 2, table.concat(names, ", "))
check("cost read from the game", model.apply and model.apply.marks == 180)
check("share link follows staged ranks", ns.Share.BuildUrl(model):find("29416x2", 1, true) and not ns.Share.BuildUrl(model):find("34188", 1, true))

check("import rejects other class", not ns.Share.Import("https://coa-core.org/talents/Tinker?spec=1&level=1&build=1", model))
check("import rejects other spec", not ns.Share.Import("https://coa-core.org/talents/Ranger?spec=2&level=45&build=31133", model))
check("import rejects junk", not ns.Share.Import("hello", model))

-- Search
local S = ns.Search
check("search ignores 1 letter", S.Normalize(" a ") == nil and S.Normalize("Rush") == "rush")
local function count(q)
    local n = 0
    for _, tree in ipairs({ model.class, model.specTree }) do
        for _, node in ipairs(tree.nodes) do if S.Match(node, q) then n = n + 1 end end
    end
    return n
end
check("search matches names", count("survival") >= 2, count("survival"))
check("search matches tooltip text", count("bleed") == 1, count("bleed"))
check("search finds nothing for junk", count("zzqq") == 0)

-- Slots
local Sl = ns.Slots
ns.db = {}
local rows, total = Sl.List()
check("slots: 2 unlocked + 2 locked listed of 4", #rows == 4 and total == 4 and rows[2].unlocked and not rows[3].unlocked, #rows)
check("slots: active slot marked", rows[2].active and not rows[1].active)
check("slots: default name", rows[1].name == "Specialization I")
Sl.Rename(1, "  Leveling  ")
check("slots: rename saved", Sl.Name(1) == "Leveling" and ns.db.slotNames["Tester-Rexxar"][1] == "Leveling")
Sl.Rename(1, "")
check("slots: empty name restores default", Sl.Name(1) == "Specialization I")
Sl.Rename(1, "Ünïcödé name")
check("slots: rename keeps multi-byte letters whole", Sl.Name(1) == "Ünïcödé name")
Sl.Rename(1, "")
check("slots: locked slot blocked", Sl.BlockReason(3) ~= nil)
check("slots: active slot blocked", Sl.BlockReason(2) ~= nil)
check("slots: other unlocked slot allowed", Sl.BlockReason(1) == nil)
speed = 7
check("slots: blocked while moving", Sl.BlockReason(1) ~= nil)
speed = 0

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
