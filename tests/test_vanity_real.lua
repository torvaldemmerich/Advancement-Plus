-- Vanity filters against the real CoA collection (tests/fixture_vanity.lua, from an /adv vanitydump).
-- Run from the workspace root: lua5.1 tests/test_vanity_real.lua
-- The fixture is built from a player's dump and is not in the repository (see .gitignore).
local fixtureFile = io.open("tests/fixture_vanity.lua", "r")
if not fixtureFile then
    print("SKIPPED: tests/fixture_vanity.lua is missing (/adv vanitydump, then tools/gen_vanity_fixture.lua)")
    os.exit(0)
end
fixtureFile:close()
local fixture = dofile("tests/fixture_vanity.lua")

-- Lua 5.1 has no bit library: a 32-bit and/or that returns signed values like LuaBitOp.
local function tobits(x)
    x = x % 4294967296
    local t = {}
    for i = 1, 32 do t[i] = x % 2; x = math.floor(x / 2) end
    return t
end
local function frombits(t)
    local x = 0
    for i = 32, 1, -1 do x = x * 2 + t[i] end
    if x >= 2147483648 then x = x - 4294967296 end
    return x
end
bit = {
    band = function(a, b)
        local x, y, r = tobits(a), tobits(b), {}
        for i = 1, 32 do r[i] = (x[i] == 1 and y[i] == 1) and 1 or 0 end
        return frombits(r)
    end,
    bor = function(a, b)
        local x, y, r = tobits(a), tobits(b), {}
        for i = 1, 32 do r[i] = (x[i] == 1 or y[i] == 1) and 1 or 0 end
        return frombits(r)
    end,
}

Enum = {
    VanityCategory = {
        Convenience = 0x2000000, Mounts = 0x4000000, Pets = 0x8000000, Toys = 0x10000000, Seasonal = 0x20000000,
        Consumable = 0x40000000, AzzarFaire = 0x80000000,
        Weapons = { All = 0x1FFFFF, Axe1H = 0x100001, Axe2H = 0x100002, Sword1H = 0x100004, Sword2H = 0x100008,
            Mace1H = 0x100010, Mace2H = 0x100020, Dagger = 0x100040, Fist = 0x100080, Shield = 0x100100,
            Polearm = 0x100200, Bow = 0x100400, Gun = 0x100800, Crossbow = 0x101000, Thrown = 0x102000,
            Wand = 0x104000, Staff = 0x108000, FishingPole = 0x110000, OffHand = 0x120000 },
        Armor = { Head = 0x200001, Shoulder = 0x200002, Chest = 0x200004, Waist = 0x200008, Legs = 0x200010,
            Feet = 0x200020, Wrist = 0x200040, Hands = 0x200080, Back = 0x200100, Cloth = 0x200200,
            Leather = 0x200400, Mail = 0x200800, Plate = 0x201000, Sets = 0x202000 },
        Spells = { Visual = 0x400001, Effect = 0x400002, Incarnation = 0x400004 },
        Miscellaneous = { Shirt = 0x800001, Tabard = 0x800002, Backpack = 0x800004, Illusion = 0x800008 },
        TamedPets = { Whistle = 0x1000001, SummonStone = 0x1000002, Vellum = 0x1000004, Warhorn = 0x1000008,
            Lodestone = 0x1000010 },
    },
    VanityCurrency = { SeasonalPoints = 1, DonationPoints = 2, BazaarTokens = 3 },
}

local byId = {}
for _, it in ipairs(fixture.items) do byId[it[1]] = it end
C_VanityCollection = {
    QueryItems = function(_, _, _, _, offset, count)
        local items = {}
        for i = offset + 1, math.min(offset + count, #fixture.items) do
            local it = fixture.items[i]
            items[#items + 1] = { itemid = it[1], name = it[2], quality = it[3], group = it[4], btCost = it[5],
                flags = it[6], owned = it[7], icon = "x", description = "",
                contentsPreview = it[8] > 0 and { it[1] } or {}, creaturePreview = it[9] }
        end
        return { total = #fixture.items, items = items }
    end,
    IsCollectionItemOwned = function(id) return byId[id][7] end,
}
function GetItemInfo(id)
    local it = byId[id]
    local info = it and it[10]
    if not info then return nil end
    return it[2], nil, info[1], nil, nil, info[2], info[3], nil, info[4]
end
function GetAuctionItemSubClasses(class)
    if class == 2 then return unpack(fixture.armorSubclasses) end
    return "One-Handed Axes", "Two-Handed Axes", "Bows", "Guns", "One-Handed Maces", "Two-Handed Maces", "Polearms",
        "One-Handed Swords", "Two-Handed Swords", "Staves", "Fist Weapons", "Miscellaneous", "Daggers", "Thrown",
        "Crossbows", "Wands", "Fishing Poles"
end
function GetItemCount() return 10499 end
-- Frames remember their OnUpdate script and shown state, so tests can drive them frame by frame.
local frames = {}
function CreateFrame()
    local f = { scripts = {}, shown = false }
    f.Hide = function(self) self.shown = false end
    f.Show = function(self) self.shown = true end
    f.SetScript = function(self, name, fn) self.scripts[name] = fn end
    -- enough of a GameTooltip for the tooltip reader (no lines)
    f.SetOwner, f.ClearLines, f.SetHyperlink = function() end, function() end, function() end
    f.NumLines = function() return 0 end
    frames[#frames + 1] = f
    return f
end
local function RunFrames()
    for _, f in ipairs(frames) do
        if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.016) end
    end
end
strlower, strfind = string.lower, string.find
WorldFrame = {}
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end

local ns = { db = {} }
assert(loadfile("AdvancementPlus/Vanity/Data.lua"))("AdvancementPlus", ns)
local V = ns.VanityData

local failures = 0
local function check(name, cond, detail)
    if cond then print("ok   " .. name) else
        failures = failures + 1
        print("FAIL " .. name .. (detail and ("\n     " .. tostring(detail)) or ""))
    end
end
local function run(changes)
    local f = V.NewFilter()
    f.hideUnsold = false
    for k, v in pairs(changes or {}) do f[k] = v end
    return V.Apply(f)
end
local function byName(name)
    for _, item in ipairs(V.Items()) do if item.name == name then return item end end
end
local function contains(list, item)
    for _, x in ipairs(list) do if x == item then return true end end
    return false
end

V.Load()
local all, counts = run()
local ownedN, soldN, soldOrOwned = 0, 0, 0
for _, it in ipairs(fixture.items) do
    if it[7] then ownedN = ownedN + 1 end
    if it[5] > 0 then soldN = soldN + 1 end
    if it[5] > 0 or it[7] then soldOrOwned = soldOrOwned + 1 end
end
check("whole collection loads (" .. #fixture.items .. ")", #V.Items() == #fixture.items and #all == #fixture.items, #V.Items())
check("owned count matches the data (" .. ownedN .. ")", counts.All.owned == ownedN, counts.All.owned)
check("Hide not sold keeps sold or owned items (" .. soldOrOwned .. ")", #run({ hideUnsold = true }) == soldOrOwned,
    #run({ hideUnsold = true }))
check("I can afford never lists owned or unsold items", (function()
    for _, item in ipairs(run({ afford = true })) do if item.owned or item.price <= 0 then return false end end
    return true
end)())
check("the old method's blind spot is covered: weapons, sets and tamed pets load",
    counts.Weapons.total > 3000 and counts.TamedPets.total > 2000, counts.Weapons.total .. " weapons, " .. counts.TamedPets.total .. " tamed")

-- Jewelry: every ring, neck and trinket (by its own equip slot) is listed under Jewelry, none under Convenience
local jewelryN = 0
for _, it in ipairs(fixture.items) do
    local slot = it[10] and it[10][4]
    if slot == "INVTYPE_FINGER" or slot == "INVTYPE_NECK" or slot == "INVTYPE_TRINKET" then jewelryN = jewelryN + 1 end
end
local jewelry = run({ category = "Jewelry" })
check("Jewelry lists every ring, neck and trinket (" .. jewelryN .. ")", #jewelry == jewelryN, #jewelry)
check("...and none of them stay under Convenience", (function()
    for _, item in ipairs(jewelry) do if V.InCategory(item, "Convenience") then return false end end
    return true
end)())
check("Trinket chip", #run({ category = "Jewelry", subs = { Trinket = true } }) == 11, #run({ category = "Jewelry", subs = { Trinket = true } }))

-- Armor material and slot come from the item, not the collection's tags
local acolyte = byName("Acolyte's Ruddy Mantle")
check("Acolyte's Ruddy Mantle is cloth, not plate", acolyte and acolyte.material == "Cloth")
check("...and is not listed under Plate", not contains(run({ materials = { Plate = true } }), acolyte))
check("...and is listed under Cloth + Shoulder", contains(run({ category = "Armor", subs = { Shoulder = true }, materials = { Cloth = true } }), acolyte))

-- Every armor piece lands in exactly its own material. Items whose own data says nothing about armor (outfit
-- boxes of item type Junk, or items not cached when the dump was made) keep the collection's material tag.
local real = { Cloth = 0, Leather = 0, Mail = 0, Plate = 0 }
local MAT_BIT = { Cloth = 0x200200, Leather = 0x200400, Mail = 0x200800, Plate = 0x201000 }
for _, it in ipairs(fixture.items) do
    local info = it[10]
    if info and info[2] == "Armor" and real[info[3]] and info[4] ~= "" then
        -- shirts and tabards (cloth) belong to Misc, not Armor
        if info[4] ~= "INVTYPE_BODY" and info[4] ~= "INVTYPE_TABARD" then real[info[3]] = real[info[3]] + 1 end
    elseif not (info and (info[2] == "Armor" or info[2] == "Weapon")) or (info and info[2] == "Armor" and info[4] == "") then
        for m, b in pairs(MAT_BIT) do
            if bit.band(it[4], b) == b then real[m] = real[m] + 1 end
        end
    end
end
local _, _, chips = run({ category = "Armor" }) -- material chips only exist under Armor
check("no material counting outside Armor", next(select(3, run()).materials) == nil)
for _, m in ipairs({ "Cloth", "Leather", "Mail", "Plate" }) do
    check(m .. " chip count equals the real " .. m .. " pieces", chips.materials[m] == real[m], chips.materials[m] .. " vs " .. real[m])
end

-- Heirlooms (114, filed under Convenience only)
local heir = run({ heirloom = true })
check("114 heirlooms", #heir == 114, #heir)
local reaper = byName("Bloodied Arcanite Reaper")
check("heirloom weapon is a two-handed axe", reaper and reaper.weapon == "Axe2H" and reaper.kind == "Weapons")
check("...listed under Weapons > Axe 2H", contains(run({ category = "Weapons", subs = { Axe2H = true } }), reaper))
check("heirloom armor counts under Armor", counts.Armor.total > 130, counts.Armor.total)
local heirMail = run({ heirloom = true, materials = { Mail = true } })
check("Heirloom + Mail finds the mail heirlooms", #heirMail > 10, #heirMail)
local heirCloth = run({ heirloom = true, materials = { Cloth = true } })
check("Heirloom + Cloth finds cloth heirlooms", #heirCloth > 0, #heirCloth)
for _, item in ipairs(heirMail) do
    if item.material ~= "Mail" then check("heirloom mail result is mail: " .. item.name, false) end
end
local heirSold = run({ heirloom = true, hideUnsold = true })
local sold = 0
for _, item in ipairs(heir) do if item.price > 0 then sold = sold + 1 end end
check("Hide not sold keeps only the heirlooms for sale", #heirSold == sold, #heirSold .. " vs " .. sold)

-- Search is not case sensitive; matches hidden by other filters are counted
for _, q in ipairs({ "ranger g", "Ranger G", "RANGER G" }) do
    local r = run({ search = q })
    check("search '" .. q .. "' finds the Dark Ranger General's saddle and kit",
        contains(r, byName("Dark Ranger General's Dreadwing Saddle")) and contains(r, byName("Dark Ranger General's Kit")), #r)
end
local weathered = run({ search = "weath" })
check("search 'weath' finds the Weathered Ranger's Garments (the game's window shows it)",
    contains(weathered, byName("Weathered Ranger's Garments")), #weathered)
local r, _, _, total = run({ search = "ranger g", category = "Mounts" })
check("search matches hidden by the category are counted", total > #r and #r >= 1, #r .. " shown, " .. tostring(total) .. " total")

-- Type line shows what the item really is
check("type text of an heirloom weapon", V.TypeText(reaper) == "Weapons  ·  Axe 2H", V.TypeText(reaper))
check("heirloom weapon not under Convenience", not V.InCategory(reaper, "Convenience"))
local herod = byName("Champion Herod's Shoulder")
check("heirloom armor under Armor, not Convenience", V.InCategory(herod, "Armor") and not V.InCategory(herod, "Convenience"))
check("plain convenience items stay (Portable Party Platter)", V.InCategory(byName("Portable Party Platter"), "Convenience"))
local vanityShoulders = run({ category = "Armor", subs = { Shoulder = true }, vanity = true })
check("Vanity chip: only vanity-quality shoulders", #vanityShoulders > 14 and (function()
    for _, item in ipairs(vanityShoulders) do if item.quality ~= 6 then return false end end
    return true
end)(), #vanityShoulders)
local onlyV = run({ category = "Armor", subs = { Shoulder = true }, vanity = true })
local onlyH = run({ category = "Armor", subs = { Shoulder = true }, heirloom = true })
local both = run({ category = "Armor", subs = { Shoulder = true }, vanity = true, heirloom = true })
check("Vanity + Heirloom widen each other", #both == #onlyV + #onlyH and #onlyH == 14, #both .. " = " .. #onlyV .. " + " .. #onlyH)

-- Filtering the whole collection is cheap enough to do on every click
local t0 = os.clock()
for _ = 1, 10 do run({ category = "Armor", heirloom = true, search = "a" }) end
local ms = (os.clock() - t0) * 100
print(string.format("     (one filter pass over %d items: %.1f ms)", #V.Items(), ms))
check("one filter pass stays under 50 ms (plain Lua 5.1)", ms < 50, ms)

-- Sliced loading (what the window uses): many small steps, same result as loading at once
local ns2 = { db = {} }
assert(loadfile("AdvancementPlus/Vanity/Data.lua"))("AdvancementPlus", ns2)
local V2 = ns2.VanityData
V2.StartLoad()
local steps = 0
while not V2.IsLoaded() and steps < 1000 do
    RunFrames()
    steps = steps + 1
end
check("sliced load finishes", V2.IsLoaded(), steps)
check("sliced load takes many small steps (" .. steps .. " frames)", steps > 20)
check("sliced load gives the same collection", #V2.Items() == #V.Items(), #V2.Items())
local _, c2 = V2.Apply(V2.NewFilter())
local _, c1 = run()
check("sliced load gives the same category counts", c2.Armor.total == c1.Armor.total and c2.TamedPets.total == c1.TamedPets.total
    and c2.Convenience.total == c1.Convenience.total, c2.Armor.total .. "/" .. c1.Armor.total)
V2.StartLoad()
check("a second StartLoad does not reload", V2.IsLoaded() and not V2.IsLoading())

-- Rows with the same name keep a stable order (item id breaks ties)
local sigils = run({ search = "sigil of ranger lord hawkspear" })
check("duplicate names are ordered by item id", #sigils == 2 and sigils[1].id < sigils[2].id, #sigils)

-- Type chip totals are cached and redone when item data changes
local w1 = V.SubCounts("Weapons", V.GROUPS.Weapons.order)
check("type chip totals are cached", V.SubCounts("Weapons", V.GROUPS.Weapons.order) == w1)
V.subCountsValid = false
check("...and recomputed after item data changes", V.SubCounts("Weapons", V.GROUPS.Weapons.order) ~= w1)

-- An error inside the background loader stops it once (no error every frame) and keeps what was loaded
local ns3, printed = { db = {} }, {}
ns3.Print = function(m) printed[#printed + 1] = m end
assert(loadfile("AdvancementPlus/Vanity/Data.lua"))("AdvancementPlus", ns3)
local V3 = ns3.VanityData
local realQuery = C_VanityCollection.QueryItems
C_VanityCollection.QueryItems = function(search, cats, flags, sort, offset, count)
    local r = realQuery(search, cats, flags, sort, offset, count)
    if offset >= 400 then r.items[1].description = {} end -- a malformed entry: strlower fails on it
    return r
end
V3.StartLoad()
for _ = 1, 50 do RunFrames() end
C_VanityCollection.QueryItems = realQuery
check("a loader error is reported once", #printed == 1, #printed .. " messages: " .. tostring(printed[1]))
check("...the loader stops and keeps the items loaded so far", V3.IsLoaded() and not V3.IsLoading()
    and #V3.Items() == 400, #V3.Items())

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
