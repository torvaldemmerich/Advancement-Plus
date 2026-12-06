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

-- Calls fn safely; returns the results, or nil and the error as a string.
local function Try(fn, ...)
    if type(fn) ~= "function" then return nil, "missing" end
    local results = { pcall(fn, ...) }
    if not results[1] then return nil, tostring(results[2]) end
    table.remove(results, 1)
    return unpack(results)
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
