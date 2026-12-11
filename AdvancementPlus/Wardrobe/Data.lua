-- Wardrobe data. For now: the diagnostic dump (/adv wardrobedump), so the Wardrobe tab is built on the real data.
--
-- Client API (from Descension_AppearanceUI):
--   C_AppearanceCollection: GetAppearanceTypes(), GetCategoriesForType(type), GetCategoryInfo(id) -> name, icon, type,
--     ApplyCategoryFilter(categoryID, search, filter, sorting), GetCollectedCount(categoryID) -> collected, total,
--     GetCategoryMaxPages(), GetCategoryAppearances(page) -> ids of that page, IsAppearanceCollected(id)
--   C_Appearance: GetAppearanceDisplayInfo(id) -> displayType, displayID, uiCamera, name, entry, spellVisualID,
--     CanSetAppearance(categoryID, id) -> ok, reason, Get/Set/ClearPendingAppearance, GetAppearanceForCategory,
--     HasPendingAppearances, CanApplyPendingAppearances -> ok, reason, ApplyPendingAppearances(bool),
--     IsEtherealBazaarAppearance(id), GetAppearanceWebURL(id), GetAppearanceItemSet(id), CanSeeAppearances()
--   C_AppearanceOutfit: GetOutfitInfo(name) -> ids, GetCurrentOutfitName(), SetPendingOutfit, SaveOutfit, DeleteOutfit
local _, ns = ...
local WData = {}
ns.WardrobeData = WData

-- Mounts, companions and toys stay in the Vanity tab.
local SKIP_TYPES = { APPEARANCE_TYPE_NONE = true, APPEARANCE_TYPE_MOUNT = true, APPEARANCE_TYPE_COMPANION = true,
    APPEARANCE_TYPE_TOY = true }
local MAX_PER_CATEGORY = 3000

function WData.IsAvailable()
    return C_AppearanceCollection ~= nil and C_Appearance ~= nil and C_AppearanceCollection.GetAppearanceTypes ~= nil
end

-- Calls fn safely; returns all of its results, or nil and the error as a string. The results are counted with
-- select("#") because some can be nil in the middle (e.g. GetAppearanceDisplayInfo without a camera or name), and a
-- table with nil holes has no defined length: unpack() could then drop the values after the gap.
local function Pass(ok, ...)
    if not ok then return nil, tostring((...)) end
    return ...
end
local function Try(fn, ...)
    if type(fn) ~= "function" then return nil, "missing" end
    return Pass(pcall(fn, ...))
end

local function Copy(v, depth)
    if type(v) ~= "table" then
        if type(v) == "function" or type(v) == "userdata" then return tostring(v) end
        return v
    end
    if depth > 3 then return "<table>" end
    local t = {}
    for k, x in pairs(v) do t[k] = Copy(x, depth + 1) end
    return t
end

local C, A = function() return C_AppearanceCollection end, function() return C_Appearance end

-- Every appearance id of a category under a filter (pages of the client's own query).
local function Ids(categoryID, search, filter, sorting, cap)
    Try(C().ApplyCategoryFilter, categoryID, search or "", filter or {}, sorting or {})
    local pages = Try(C().GetCategoryMaxPages) or 0
    local ids = {}
    for page = 1, pages do
        local list = Try(C().GetCategoryAppearances, page) or {}
        for _, id in ipairs(list) do
            ids[#ids + 1] = id
            if cap and #ids >= cap then return ids, pages end
        end
    end
    return ids, pages
end

local function Count(categoryID, filter, sorting)
    Try(C().ApplyCategoryFilter, categoryID, "", filter or {}, sorting or {})
    local collected, total = Try(C().GetCollectedCount, categoryID)
    local pages = Try(C().GetCategoryMaxPages)
    local first = Try(C().GetCategoryAppearances, 1) or {}
    return { collected = collected, total = total, pages = pages, first = { first[1], first[2], first[3], first[4], first[5] } }
end

local function Appearance(categoryID, id)
    local e = { id = id }
    if type(id) ~= "number" then return e end -- outfits are listed by name
    local dType, displayID, camera, name, entry, visual = Try(A().GetAppearanceDisplayInfo, id)
    e.displayType, e.displayID, e.camera, e.name, e.entry, e.visual = dType, displayID, camera, name, entry, visual
    e.collected = Try(C().IsAppearanceCollected, id) and true or false
    local ok, reason = Try(A().CanSetAppearance, categoryID, id)
    e.canSet, e.reason = ok and true or false, reason
    e.bazaar = Try(A().IsEtherealBazaarAppearance, id) and true or nil
    e.web = Try(A().GetAppearanceWebURL, id)
    e.set = Try(A().GetAppearanceItemSet, id)
    if entry and GetItemInfo then
        local iname, _, quality, _, _, class, subclass, _, equipLoc = GetItemInfo(entry)
        if iname then e.item = { iname, quality, class, subclass, equipLoc } end
    end
    return e
end

function WData.Dump()
    if not WData.IsAvailable() then return nil, "The Wardrobe API is not available." end
    local d = { at = date and date("%Y-%m-%d %H:%M:%S") or "", version = ns.version, types = {}, categories = {}, tests = {} }
    d.canSee = { Try(A().CanSeeAppearances) }
    d.hasPending = Try(A().HasPendingAppearances)
    d.canApply = { Try(A().CanApplyPendingAppearances) }
    d.currentOutfit = Try(C_AppearanceOutfit and C_AppearanceOutfit.GetCurrentOutfitName)

    local firstItemCategory
    for _, t in ipairs(Try(C().GetAppearanceTypes) or {}) do
        d.types[#d.types + 1] = t
        if not SKIP_TYPES[t] then
            for _, categoryID in ipairs(Try(C().GetCategoriesForType, t) or {}) do
                local name, icon, ctype = Try(C().GetCategoryInfo, categoryID)
                local cat = { id = categoryID, type = t, name = name, icon = icon, infoType = ctype }
                if t == "APPEARANCE_TYPE_ITEM" then
                    firstItemCategory = firstItemCategory or categoryID
                    cat.current = Try(A().GetAppearanceForCategory, categoryID)
                    cat.pending = Try(A().GetPendingAppearance, categoryID)
                    if AppearanceUtil then
                        cat.slot = Try(AppearanceUtil.GetCategorySlotID, categoryID)
                        cat.illusion = Try(AppearanceUtil.GetCategoryIllusionCategoryID, categoryID)
                    end
                end
                local ids, pages = Ids(categoryID, "", {}, {}, MAX_PER_CATEGORY)
                local collected, total = Try(C().GetCollectedCount, categoryID)
                cat.pages, cat.collected, cat.total = pages, collected, total
                cat.items = {}
                for _, id in ipairs(ids) do cat.items[#cat.items + 1] = Appearance(categoryID, id) end
                if t == "APPEARANCE_TYPE_OUTFIT" and C_AppearanceOutfit then
                    for _, e in ipairs(cat.items) do e.outfit = Copy(Try(C_AppearanceOutfit.GetOutfitInfo, e.id), 0) end
                end
                d.categories[#d.categories + 1] = cat
            end
        end
    end

    -- What the filter and sort tables look like: the same category under each variant (key = true, or a list of keys).
    if firstItemCategory then
        local tests = d.tests
        tests.none = Count(firstItemCategory)
        for _, key in ipairs({ "FILTER_COLLECTED", "FILTER_UNCOLLECTED", "FILTER_ARMOR_CLOTH", "FILTER_ARMOR_PLATE",
            "FILTER_AVAILABLE_ON_THE_ETHEREAL_BAZAAR", "FILTER_AVAILABLE_ON_THE_WEB_STORE", "FILTER_ITEM_QUALITY_EPIC" }) do
            tests[key .. "_map"] = Count(firstItemCategory, { [key] = true })
            tests[key .. "_list"] = Count(firstItemCategory, { key })
        end
        tests.QUALITY_sub = Count(firstItemCategory, { QUALITY = { FILTER_ITEM_QUALITY_EPIC = true } })
        for _, key in ipairs({ "SORT_ALPHABETICAL_ASC", "SORT_ALPHABETICAL_DESC", "SORT_ID_DESC", "SORT_RECENTLY_COLLECTED_DESC" }) do
            tests[key .. "_map"] = Count(firstItemCategory, nil, { [key] = true })
            tests[key .. "_list"] = Count(firstItemCategory, nil, { key })
        end
        -- search is applied by the client too
        Try(C().ApplyCategoryFilter, firstItemCategory, "hat", {}, {})
        tests.search_hat = { pages = Try(C().GetCategoryMaxPages), first = Try(C().GetCategoryAppearances, 1) }
        -- leave the client's query as the game's own window expects it (no filter)
        Try(C().ApplyCategoryFilter, firstItemCategory, "", {}, {})
    end

    local n = 0
    for _, cat in ipairs(d.categories) do n = n + #cat.items end
    d.count = n
    ns.db.wardrobeDump = d
    return d
end

-- Runtime -------------------------------------------------------------------------------------------------------
-- Unlike Vanity, the Wardrobe uses the client's own query engine: it filters, sorts and searches server-side data
-- and returns pages of 18 appearance ids (34,000+ appearances; loading them all into the addon is not needed).
-- Filter tables are { KEY = true } (the dump showed the list form behaves the same); sorting is { SORT_KEY = true }.

WData.PAGE = 18

-- Sections of the tab and the client appearance types behind them (Mounts / Companions / Toys stay in Vanity).
WData.SECTIONS = {
    { key = "items", label = "Items", type = "APPEARANCE_TYPE_ITEM" },
    { key = "incarnations", label = "Incarnations", type = "APPEARANCE_TYPE_INCARNATION" },
    { key = "cosmetics", label = "Cosmetics", type = "APPEARANCE_TYPE_COSMETIC" },
    { key = "sets", label = "Sets", type = "APPEARANCE_TYPE_ITEM_SET" },
    { key = "outfits", label = "Outfits", type = "APPEARANCE_TYPE_OUTFIT" },
}

-- Category ids of a type, with name / icon; item categories also carry their inventory slot and illusion category.
local categoryCache = {}
function WData.Categories(appearanceType)
    if categoryCache[appearanceType] then return categoryCache[appearanceType] end
    local list = {}
    for _, id in ipairs(Try(C().GetCategoriesForType, appearanceType) or {}) do
        local name, icon = Try(C().GetCategoryInfo, id)
        local cat = { id = id, name = name or ("#" .. id), icon = icon }
        if AppearanceUtil then
            cat.slot = Try(AppearanceUtil.GetCategorySlotID, id)
            cat.illusion = Try(AppearanceUtil.GetCategoryIllusionCategoryID, id)
            cat.illusionSlot = Try(AppearanceUtil.GetIllusionCategorySlotID, id)
        end
        list[#list + 1] = cat
    end
    categoryCache[appearanceType] = list
    return list
end

function WData.CategoryName(id)
    return (Try(C().GetCategoryInfo, id)) or ("#" .. tostring(id))
end

-- Item category kinds, as the game's window decides them (ids 1-11 armor, 12 ranged, 13 main hand, 14 off hand).
function WData.CategoryKind(id)
    if id == 13 then return "main" elseif id == 14 then return "off" elseif id == 12 then return "ranged"
    elseif id and id >= 1 and id <= 11 then return "armor" end
    return nil
end

-- One query: sets the client's current query and returns collected, total and the number of pages.
local query = { pages = 0, cache = {} }
function WData.Query(categoryID, search, filter, sorting)
    Try(C().ApplyCategoryFilter, categoryID, search or "", filter or {}, sorting or {})
    local collected, total = Try(C().GetCollectedCount, categoryID)
    query.category, query.pages, query.cache = categoryID, Try(C().GetCategoryMaxPages) or 0, {}
    return collected or 0, total or 0, query.pages
end

-- The ids of one result page of the last query (cached until the next query).
function WData.Page(page)
    if page < 1 or page > query.pages then return {} end
    local ids = query.cache[page]
    if not ids then
        ids = Try(C().GetCategoryAppearances, page) or {}
        query.cache[page] = ids
    end
    return ids
end

function WData.PageCount() return query.pages end

-- Number of results of the last query (the last page may hold fewer than 18).
function WData.ResultCount()
    if query.pages == 0 then return 0 end
    return (query.pages - 1) * WData.PAGE + #WData.Page(query.pages)
end

-- Facts about one appearance (cached per id; collected state is read live). Outfits are listed by name; they are
-- cached too, so the grid sees the same entry on every refresh and does not re-dress the outfit models each time.
local infoCache, outfitCache = {}, {}
-- Appearance 0 staged on a slot: back to the equipped item's own look (the game's Wardrobe does the same).
WData.RESET = 0
local RESET_INFO = { id = 0, reset = true, name = "Your item's own look", collected = true }
function WData.Info(id)
    if id == WData.RESET then return RESET_INFO end
    if type(id) ~= "number" then
        local outfit = outfitCache[id]
        if not outfit then
            outfit = { id = id, outfit = true, name = tostring(id) }
            outfitCache[id] = outfit
        end
        return outfit
    end
    local info = infoCache[id]
    if not info then
        local dType, displayID, camera, name, entry, visual = Try(A().GetAppearanceDisplayInfo, id)
        info = { id = id, displayType = dType, displayID = displayID, camera = camera, name = name, entry = entry,
            visual = visual, bazaar = Try(A().IsEtherealBazaarAppearance, id) and true or false,
            web = Try(A().GetAppearanceWebURL, id), set = Try(A().GetAppearanceItemSet, id) }
        if dType == "APPEARANCE_DISPLAY_TYPE_ITEM_SET" and C_ItemSet then
            info.setCollected, info.setPieces = Try(C_ItemSet.GetItemSetNumCollected, displayID)
            info.setName = Try(C_ItemSet.GetItemSetName, displayID)
        end
        infoCache[id] = info
    end
    info.collected = Try(C().IsAppearanceCollected, id) and true or false
    return info
end

-- Item quality (from the item, when the client has it cached).
function WData.Quality(info)
    if not (info.entry or info.displayID) or info.displayType ~= "APPEARANCE_DISPLAY_TYPE_ITEM" then return nil end
    local _, _, quality = GetItemInfo(info.displayID or info.entry)
    return quality
end

-- Transmog -----------------------------------------------------------------------------------------------------

function WData.Current(categoryID) return (Try(A().GetAppearanceForCategory, categoryID)) end
function WData.Pending(categoryID) return (Try(A().GetPendingAppearance, categoryID)) end
function WData.CanSet(categoryID, id) return Try(A().CanSetAppearance, categoryID, id) end
function WData.HasPending() return Try(A().HasPendingAppearances) and true or false end
function WData.CanApply() return Try(A().CanApplyPendingAppearances) end

function WData.SetPending(categoryID, id) return Try(A().SetPendingAppearance, categoryID, id) end
function WData.ClearPending(categoryID) return Try(A().ClearPendingAppearance, categoryID) end
function WData.Apply() return Try(A().ApplyPendingAppearances, false) end

-- Every category with a staged change: { { category, id } } (item categories and their illusions).
function WData.PendingList()
    local list = {}
    for _, t in ipairs({ "APPEARANCE_TYPE_ITEM", "APPEARANCE_TYPE_ILLUSION", "APPEARANCE_TYPE_INCARNATION",
        "APPEARANCE_TYPE_COSMETIC", "APPEARANCE_TYPE_ITEM_SET" }) do
        for _, cat in ipairs(WData.Categories(t)) do
            local id = WData.Pending(cat.id)
            if id then list[#list + 1] = { category = cat.id, id = id } end
        end
    end
    return list
end

-- The slot can go back to the item's own look: it has a look on it, or a different one staged.
function WData.CanReset(categoryID)
    local pending = WData.Pending(categoryID)
    if pending == WData.RESET then return false end
    return WData.Current(categoryID) ~= nil or pending ~= nil
end

-- Stages "the item's own look" (or just drops the staged change when there is no look on the slot).
function WData.Reset(categoryID)
    if WData.Current(categoryID) ~= nil then
        WData.SetPending(categoryID, WData.RESET)
    else
        WData.ClearPending(categoryID)
    end
end

-- The item equipped in an appearance category's slot (nil for illusions and slots without an item).
function WData.EquippedItem(categoryID)
    local slot = AppearanceUtil and AppearanceUtil.GetCategorySlotID and AppearanceUtil.GetCategorySlotID(categoryID)
    return slot and GetInventoryItemID("player", slot) or nil, slot
end

function WData.ClearAllPending()
    for _, p in ipairs(WData.PendingList()) do WData.ClearPending(p.category) end
end

function WData.CanSee() return Try(A().CanSeeAppearances) end
function WData.SetCanSee(items, spells) return Try(A().SetCanSeeAppearances, items, spells) end

-- Outfits ------------------------------------------------------------------------------------------------------

function WData.CurrentOutfit() return Try(C_AppearanceOutfit and C_AppearanceOutfit.GetCurrentOutfitName) end
function WData.OutfitPieces(name) return Try(C_AppearanceOutfit and C_AppearanceOutfit.GetOutfitInfo, name) or {} end
function WData.WearOutfit(name) return Try(C_AppearanceOutfit and C_AppearanceOutfit.SetPendingOutfit, name) end
