-- Offline smoke test for AdvancementPlus/Wardrobe/Data.lua (the /adv wardrobedump) with faked client APIs.
-- Run from the workspace root: lua5.1 tests/test_wardrobe.lua
local cats = { [1] = { "Head", "icon1", "APPEARANCE_TYPE_ITEM", 40 }, [13] = { "Main Hand", "icon13", "APPEARANCE_TYPE_ITEM", 20 },
    [30] = { "Outfits", "icon30", "APPEARANCE_TYPE_OUTFIT", 2 }, [40] = { "Mounts", "icon40", "APPEARANCE_TYPE_MOUNT", 5 } }
local current
C_AppearanceCollection = {
    GetAppearanceTypes = function() return { "APPEARANCE_TYPE_NONE", "APPEARANCE_TYPE_ITEM", "APPEARANCE_TYPE_OUTFIT", "APPEARANCE_TYPE_MOUNT" } end,
    GetCategoriesForType = function(t)
        if t == "APPEARANCE_TYPE_ITEM" then return { 1, 13 } elseif t == "APPEARANCE_TYPE_OUTFIT" then return { 30 } else return { 40 } end
    end,
    GetCategoryInfo = function(id) local c = cats[id] return c[1], c[2], c[3] end,
    ApplyCategoryFilter = function(id, search, filter) current = { id = id, n = cats[id][4], collected = filter.FILTER_COLLECTED } end,
    GetCollectedCount = function(id) return 3, cats[id][4] end,
    GetCategoryMaxPages = function() return math.ceil(current.n / 18) end,
    GetCategoryAppearances = function(page)
        local t = {}
        for i = (page - 1) * 18 + 1, math.min(page * 18, current.n) do
            t[#t + 1] = current.id == 30 and ("Outfit " .. i) or (current.id * 1000 + i)
        end
        return t
    end,
    IsAppearanceCollected = function(id) return id % 7 == 0 end,
}
C_Appearance = {
    GetAppearanceDisplayInfo = function(id) return "APPEARANCE_DISPLAY_TYPE_ITEM", id + 5, 1, "Look " .. id, 50000 + id, nil end,
    CanSetAppearance = function() return true end,
    IsEtherealBazaarAppearance = function(id) return id % 3 == 0 end,
    GetAppearanceWebURL = function() return nil end,
    GetAppearanceItemSet = function() return nil end,
    CanSeeAppearances = function() return true, true end,
    HasPendingAppearances = function() return false end,
    CanApplyPendingAppearances = function() return false, "NO_PENDING" end,
    GetAppearanceForCategory = function(id) return id * 1000 + 1 end,
    GetPendingAppearance = function() return nil end,
}
C_AppearanceOutfit = { GetCurrentOutfitName = function() return nil end, GetOutfitInfo = function(name) return { 1001, 13002 } end }
AppearanceUtil = { GetCategorySlotID = function(id) return id end, GetCategoryIllusionCategoryID = function(id) return id == 13 and 15 or nil end }
function GetItemInfo() return nil end

local ns = { db = {}, version = "test" }
assert(loadfile("AdvancementPlus/Wardrobe/Data.lua"))("AdvancementPlus", ns)
local d, err = ns.WardrobeData.Dump()
local failures = 0
local function check(name, cond, detail)
    if cond then print("ok   " .. name) else failures = failures + 1 print("FAIL " .. name .. (detail and ("\n     " .. tostring(detail)) or "")) end
end
check("dump runs", d ~= nil, err)
check("mounts are skipped", #d.categories == 3, #d.categories)
check("every appearance of a category is listed (all pages)", #d.categories[1].items == 40, #d.categories[1].items)
check("appearance details recorded", d.categories[1].items[1].name == "Look 1001" and d.categories[1].items[2].bazaar == true)
check("current look and illusion category recorded", d.categories[2].current == 13001 and d.categories[2].illusion == 15)
check("outfits listed by name with their pieces", d.categories[3].items[1].id == "Outfit 1" and d.categories[3].items[1].outfit[1] == 1001)
check("filter tests recorded", d.tests.none and d.tests.FILTER_COLLECTED_map and d.tests.SORT_ID_DESC_list)
check("stored in saved variables", ns.db.wardrobeDump == d)
print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
