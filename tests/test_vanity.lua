-- Offline tests for AdvancementPlus/Vanity/Data.lua with a fake C_VanityCollection.
-- Run from the workspace root: lua5.1 tests/test_vanity.lua
package.path = package.path
local bitlib = {}
-- Lua 5.1 has no bit library; a small 32-bit and/or is enough for these flags.
local function tobits(x)
    x = x % 4294967296
    local t = {}
    for i = 1, 32 do t[i] = x % 2; x = math.floor(x / 2) end
    return t
end
local function frombits(t)
    local x = 0
    for i = 32, 1, -1 do x = x * 2 + t[i] end
    if x >= 2147483648 then x = x - 4294967296 end -- signed, like LuaBitOp
    return x
end
function bitlib.band(a, b)
    local x, y, r = tobits(a), tobits(b), {}
    for i = 1, 32 do r[i] = (x[i] == 1 and y[i] == 1) and 1 or 0 end
    return frombits(r)
end
function bitlib.bor(a, b)
    local x, y, r = tobits(a), tobits(b), {}
    for i = 1, 32 do r[i] = (x[i] == 1 or y[i] == 1) and 1 or 0 end
    return frombits(r)
end
bit = bitlib

Enum = {
    VanityCategory = {
        Convenience = 0x2000000, Mounts = 0x4000000, Pets = 0x8000000, Toys = 0x10000000, Seasonal = 0x20000000,
        Consumable = 0x40000000, AzzarFaire = 0x80000000,
        Weapons = { All = 0x1FFFFF, Axe2H = 0x100002, Bow = 0x100400 },
        Armor = { Head = 0x200001, Shoulder = 0x200002, Chest = 0x200004, Cloth = 0x200200, Leather = 0x200400,
            Mail = 0x200800, Plate = 0x201000 },
        Spells = { Visual = 0x400001 },
        Miscellaneous = { Tabard = 0x800002 },
        TamedPets = { Whistle = 0x1000001 },
    },
    VanityCurrency = { SeasonalPoints = 1, DonationPoints = 2, BazaarTokens = 3 },
}
local A = Enum.VanityCategory.Armor
local function bor(...)
    local r = 0
    for _, v in ipairs({ ... }) do r = bitlib.bor(r, v) end
    return r
end

-- id, name, quality, group, price, owned, flags
local DATA = {
    { 1, "Swift Frostsaber", 4, Enum.VanityCategory.Mounts, 0, true, 0 },
    { 2, "Bronze Drake", 4, Enum.VanityCategory.Mounts, 4000, false, 0 },
    { 3, "Ringmaster Hat", 3, Enum.VanityCategory.AzzarFaire, 250, false, 0 },
    { 4, "Polished Breastplate of Valor", 7, bor(A.Chest, A.Plate), 1800, false, 0 },
    { 5, "Polished Spaulders of Valor", 7, bor(A.Shoulder, A.Plate), 0, true, 0 },
    { 6, "Tattered Dreadmist Mantle", 7, bor(A.Shoulder, A.Cloth), 1500, false, 0 },
    { 7, "Champion Herod Shoulder", 7, bor(A.Shoulder, A.Mail), 1500, false, 0 },
    { 8, "Plated Greaves", 3, bor(A.Head, A.Plate), 0, true, 0x4 },
    { 9, "Moonlit Longbow", 4, Enum.VanityCategory.Weapons.Bow, 2500, false, 0 },
    { 10, "Bloodied Arcanite Reaper", 7, Enum.VanityCategory.Weapons.Axe2H, 2000, false, 0 },
    { 11, "Beastmaster Whistle", 3, Enum.VanityCategory.Convenience, 1500, true, 0 },
    { 12, "Acolyte Mantle", 6, bor(Enum.VanityCategory.Seasonal, A.Shoulder, A.Plate), 1000, false, 0 },
    { 13, "Draconic Warhorse", 4, Enum.VanityCategory.Mounts, 0, false, 0 },
    { 14, "Dark Ranger General's Kit", 6, Enum.VanityCategory.TamedPets.Whistle, 2000, false, 0 },
    { 15, "Weathered Ranger's Garments", 6, 0x4, 3200, false, 0 }, -- a bit no known category covers
}
local purchases, deliveries, popup = {}, {}, nil
local queries = 0
C_VanityCollection = {
    -- Like the client seems to: with a category mask, items with bits outside it are left out; nil = everything.
    QueryItems = function(_, categories, _, _, offset, count)
        queries = queries + 1
        local list = {}
        for _, d in ipairs(DATA) do
            if categories == nil or bitlib.band(d[4], categories) == bitlib.band(d[4], -1) then list[#list + 1] = d end
        end
        local items = {}
        for i = offset + 1, math.min(offset + count, #list) do
            local d = list[i]
            items[#items + 1] = { itemid = d[1], name = d[2], quality = d[3], group = d[4], btCost = d[5], flags = d[7],
                owned = d[1] == 11 or nil, icon = "x", description = d[2] == "Beastmaster Whistle" and "Calls your pet" or "" }
        end
        return { total = #list, items = items }
    end,
    IsCollectionItemOwned = function(id) return id ~= 11 and DATA[id][6] end, -- item 11: owned only via its field
    RequestDelivery = function(id) deliveries[#deliveries + 1] = id end,
    Purchase = function(id, currency) purchases[#purchases + 1] = { id, currency } end,
    IsPurchaseInProgress = function() return false end,
}
local tokens = 2000
function GetItemCount() return tokens end
-- Item 12 is tagged Plate by the collection but is really a cloth shoulder (seen in game).
local itemInfo = { [12] = { "Acolyte Mantle", "Cloth", "INVTYPE_SHOULDER" },
    [5] = { "Polished Spaulders of Valor", "Plate", "INVTYPE_SHOULDER" } }
function GetItemInfo(id)
    local i = itemInfo[id]
    if not i then return nil end
    return i[1], nil, DATA[id][3], nil, nil, "Armor", i[2], nil, i[3]
end
function GetAuctionItemSubClasses(class)
    if class == 2 then return "Miscellaneous", "Cloth", "Leather", "Mail", "Plate" end
    return "One-Handed Axes", "Two-Handed Axes", "Bows"
end
local tipLines = { [5] = { "Binds to account", "Equip: Experience gained is increased by 10%." } }
local shownTip
local frames = {}
function CreateFrame(kind, name)
    local f = { scripts = {}, shown = false }
    f.Hide = function(self) self.shown = false end
    f.Show = function(self) self.shown = true end
    f.SetScript = function(self, event, fn) self.scripts[event] = fn end
    frames[#frames + 1] = f
    if kind == "GameTooltip" then
        f.SetOwner = function() end
        f.ClearLines = function() shownTip = {} end
        f.SetHyperlink = function(_, link)
            local id = tonumber(link:match("item:(%d+)"))
            shownTip = { "name" }
            for _, l in ipairs(tipLines[id] or {}) do shownTip[#shownTip + 1] = l end
            for i = 1, 10 do _G[name .. "TextLeft" .. i] = { GetText = function() return shownTip[i] end } end
        end
        f.NumLines = function() return #shownTip end
    end
    return f
end
WorldFrame = {}
function StaticPopup_Show(name, a, b, data) popup = { name = name, a = a, b = b, data = data } end
strlower, strfind = string.lower, string.find
function GetItemQualityColor(q) if q == 7 or q == 6 then return 0.9, 0.8, 0.5 end return 1, 1, 1 end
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
local function names(list)
    local t = {}
    for _, it in ipairs(list) do t[#t + 1] = it.id end
    table.sort(t)
    return table.concat(t, ",")
end
local function run(changes)
    local f = V.NewFilter()
    f.hideUnsold = false -- most checks below look at every item
    for k, v in pairs(changes or {}) do f[k] = v end
    return V.Apply(f)
end

V.Load()
check("loads every item (no category restriction, like the game's window)", #V.Items() == #DATA, #V.Items())
check("item outside every known category is loaded", V.Get(15) ~= nil)
check("owned status read", V.Get(1).owned and not V.Get(2).owned)
check("owned field from the query counts", V.Get(11).owned)

local all, counts = run()
check("no filter lists all", #all == #DATA, #all)
check("counts: armor 2 owned of 6", counts.Armor.owned == 2 and counts.Armor.total == 6,
    counts.Armor.owned .. "/" .. counts.Armor.total)
check("counts: high-bit category (Azzar Faire)", counts.AzzarFaire.total == 1, counts.AzzarFaire.total)
check("counts: weapons group", counts.Weapons.total == 2)

check("heirloom AND plate", names(run({ heirloom = true, materials = { Plate = true } })) == "4,5")
check("item data beats a wrong Plate tag", names(run({ materials = { Plate = true } })) == "4,5,8")
check("mislabeled item found as cloth", names(run({ materials = { Cloth = true } })) == "6,12")
check("seasonal armor type text uses item data", V.TypeText(V.Get(12)) == "Seasonal  ·  Shoulder  ·  Cloth", V.TypeText(V.Get(12)))
check("vanity quality is not heirloom", not V.IsHeirloom(V.Get(12)))
check("quality tags", V.QualityTag(V.Get(12)) == "Vanity" and V.QualityTag(V.Get(4)) == "Heirloom" and V.QualityTag(V.Get(1)) == nil)
check("vanity gets its own colour (pink)", V.QualityColor(6)[1] > 0.9 and V.QualityColor(6)[2] < 0.5)
check("plate OR mail", names(run({ materials = { Plate = true, Mail = true } })) == "4,5,7,8")
check("shoulder AND plate", names(run({ category = "Armor", subs = { Shoulder = true }, materials = { Plate = true } })) == "5")
check("heirloom AND not owned", names(run({ heirloom = true, own = "unowned" })) == "4,6,7,10")
check("counts ignore every filter", select(2, run({ heirloom = true, materials = { Plate = true } })).All.total == 15)
check("I can afford (2000 tokens)", names(run({ afford = true })) == "3,4,6,7,10,12,14")
check("search matches description", names(run({ search = "pet" })) == "11")
check("category + sub", names(run({ category = "Weapons", subs = { Bow = true } })) == "9")
check("counts ignore the ownership filter", select(2, run({ own = "owned" })).Mounts.total == 3)

local byPrice = run({ sort = "price" })
check("hide not sold: unowned unsold item hidden", names(run({ hideUnsold = true, category = "Mounts" })) == "1,2",
    names(run({ hideUnsold = true, category = "Mounts" })))
check("hide not sold off: it shows", names(run({ category = "Mounts" })) == "1,13,2" or names(run({ category = "Mounts" })) == "1,2,13")
check("hide not sold keeps owned unsold items", names(run({ hideUnsold = true, category = "Armor" })) == "4,5,6,7,8,12",
    names(run({ hideUnsold = true, category = "Armor" })))
local _, _, chips = run({ hideUnsold = true, own = "unowned", category = "Armor" })
check("material chip counts follow the other filters", chips.materials.Plate == 1 and chips.materials.Cloth == 2,
    chips.materials.Plate .. " plate, " .. chips.materials.Cloth .. " cloth")
local _, _, chips2 = run({ category = "Armor", subs = { Shoulder = true } })
check("slot chip counts ignore their own row", chips2.subs.Chest == 1 and chips2.subs.Shoulder == 4,
    chips2.subs.Chest .. " chest, " .. chips2.subs.Shoulder .. " shoulder")
check("material chips respect the slot filter", chips2.materials.Plate == 1, chips2.materials.Plate)
check("hide not sold is on by default", V.NewFilter().hideUnsold == true)
check("sort by price", byPrice[1].price == 0 and byPrice[#byPrice].price == 4000)
local ownedFirst = run({ sort = "owned" })
check("sort owned first", ownedFirst[1].owned and not ownedFirst[#ownedFirst].owned)

check("heirloom = quality 7", V.IsHeirloom(V.Get(4)) and not V.IsHeirloom(V.Get(9)))
check("deliver owned item", V.Deliver(V.Get(1)) and deliveries[1] == 1)
check("no delivery for unowned", not V.Deliver(V.Get(2)))
check("no delivery when flagged", not V.CanDeliver(V.Get(8)))

local sent
check("buy shows the game's popup", V.Buy(V.Get(4), function(item) sent = item.id end) and popup.name == "VANITY_PURCHASE")
check("popup: 1800 of 2000 tokens is affordable", popup.data.hasCurrency == true)
tokens = 3000
V.Buy(V.Get(2))
check("popup disables buy when short of tokens", popup.data.hasCurrency == false)
tokens = 5000
V.Buy(V.Get(2), function(item) sent = item.id end)
check("popup enables buy with enough tokens", popup.data.hasCurrency == true)
popup.data.purchase()
check("purchase uses Bazaar Tokens", purchases[1][1] == 2 and purchases[1][2] == 3 and sent == 2)
check("no buying owned items", not V.Buy(V.Get(1)))

V.SetFavourite(9, true)
check("favourites category", names(run({ category = "Favourites" })) == "9")
check("type text", V.TypeText(V.Get(5)) == "Armor  ·  Shoulder  ·  Plate", V.TypeText(V.Get(5)))

-- Tamed pets (a category the first version missed)
check("tamed pets category", names(run({ category = "TamedPets" })) == "14")
check("tamed pets type chip", names(run({ category = "TamedPets", subs = { Whistle = true } })) == "14")
check("the kit is found by search", names(run({ search = "dark ranger general" })) == "14")

-- tooltip search
check("tooltips queued for items with cached data (2)", V.TooltipPending() == 2, V.TooltipPending())
check("armor without data counts as loading", V.PendingCount() == 6, V.PendingCount()) -- 4, 6, 7, 8 armor + 10 heirloom + 11 Convenience
V.ReadTooltips(1000)
check("all queued tooltips read", V.TooltipPending() == 0, V.TooltipPending())
check("search finds tooltip text (experience)", names(run({ search = "experience" })) == "5", names(run({ search = "experience" })))
check("tooltip search combines with filters", names(run({ search = "experience", heirloom = true, materials = { Plate = true } })) == "5")

local dump = V.Dump()
check("dump: every item with raw fields", dump and dump.count == #DATA and dump.items[1].raw.itemid == 1)
check("dump: field list and owned check", #dump.fields > 5 and dump.items[11].ownedCheck == false and dump.items[11].raw.owned == true)
check("dump: item info and addon view", dump.items[12].info.subclass == "Cloth" and dump.items[12].addon.material == "Cloth")
check("dump: stored in saved variables", ns.db.vanityDump == dump)

-- Saved item details: a new session with an empty item cache (CoA Core wipes Cache/WDB) uses them at once
local saved = ns.db.vanityItems and ns.db.vanityItems.items
check("item details saved with their tooltip text", saved and saved[5] and saved[5].m == "Plate" and saved[5].t:find("experience"))
local function NewSession(version)
    for k in pairs(itemInfo) do itemInfo[k] = nil end -- the game's item cache is empty again
    for i = #frames, 1, -1 do frames[i] = nil end
    local ns2 = { db = ns.db, version = version }
    assert(loadfile("AdvancementPlus/Vanity/Data.lua"))("AdvancementPlus", ns2)
    ns2.VanityData.Load()
    return ns2.VanityData
end
local V2 = NewSession()
local function run2(changes)
    local f = V2.NewFilter()
    f.hideUnsold = false
    for k, v in pairs(changes or {}) do f[k] = v end
    return (V2.Apply(f))
end
check("next session: tooltip search works before any item data arrives", names(run2({ search = "experience" })) == "5",
    names(run2({ search = "experience" })))
check("next session: saved material used (5 is Plate)", names(run2({ category = "Armor", materials = { Plate = true } })):find("5", 1, true))
check("next session: saved items are not counted as loading", V2.PendingCount() == 6, V2.PendingCount()) -- 12 and 5 saved
check("saved details are dropped with a new addon version", (function()
    local V3 = NewSession("next")
    return V3.Get(5) and not V3.Get(5).resolved
end)())

-- Slow server: items that time out are asked again, and are not counted as done until the last try
local V4 = NewSession()
local function RunFor(seconds)
    for _ = 1, math.floor(seconds / 0.05 + 0.5) do
        for _, f in ipairs(frames) do
            if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.05) end
        end
    end
end
local before = V4.PendingCount()
RunFor(11)
check("timed-out items still count as loading", V4.PendingCount() == before, V4.PendingCount() .. " of " .. before)
check("...and show as waiting on the server", V4.SlowCount() > 0, V4.SlowCount())
itemInfo[4] = { "Polished Breastplate of Valor", "Plate", "INVTYPE_CHEST" } -- the server answers at last
RunFor(15)
check("a retried item resolves", V4.Get(4).resolved and V4.PendingCount() < before, V4.PendingCount())
RunFor(120)
check("after the last try the rest count as done", V4.PendingCount() == 0 and V4.UnresolvedCount() == 0,
    V4.PendingCount() .. " / " .. V4.UnresolvedCount())

-- Jewelry: rings, necks and trinkets are filed under Convenience; their equip slot moves them to Jewelry
local ring = { id = 9001, group = Enum.VanityCategory.Convenience, quality = 7, price = 0 }
itemInfo[9001] = { "Band of the Test", "Miscellaneous", "INVTYPE_FINGER" }
DATA[9001] = { 9001, "Band of the Test", 7 }
check("a ring resolves to Jewelry", V.Resolve(ring) and ring.kind == "Jewelry" and ring.slot == "Finger")
check("...listed under Jewelry, not Convenience", V.InCategory(ring, "Jewelry") and not V.InCategory(ring, "Convenience"))
check("...with the Ring type", V.ItemHas(ring, "Jewelry", "Finger") and V.TypeText(ring) == "Jewelry  ·  Ring", V.TypeText(ring))

-- Before its data arrives, a ring the client knows the inventory type of (11) is already under Jewelry
GetItemInventoryType = function(id) if id == 11 then return 11 end return 0 end
local V5 = NewSession("guess")
local whistle = V5.Get(11)
check("inventory type files an uncached ring under Jewelry", whistle and not whistle.resolved and V5.InCategory(whistle, "Jewelry")
    and not V5.InCategory(whistle, "Convenience"))
GetItemInventoryType = nil

-- "Hide not sold" hiding search matches is reported on its own
local _, _, _, total, unsold = V.Apply((function()
    local f = V.NewFilter() f.search = "draconic" return f
end)())
check("matches hidden only by Hide not sold are counted", total == 1 and unsold == 1, tostring(total) .. "/" .. tostring(unsold))

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
