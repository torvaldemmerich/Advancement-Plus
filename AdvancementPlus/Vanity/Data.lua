-- Vanity data: loads the whole collection once from C_VanityCollection and filters, counts and sorts it here.
-- Filtering in the addon (instead of the game's query flags) makes combined filters exact: different groups
-- narrow each other (Heirloom AND Plate AND Not owned), choices inside one group widen (Plate OR Mail).
-- Everything is bought with Bazaar Tokens (item 975001, a normal bag item).
local _, ns = ...
local VData = {}
ns.VanityData = VData

local band = bit.band
local BAZAAR_TOKEN = 975001
local CANNOT_DELIVER = 0x4         -- Enum.VanityFlags.CannotBeDelivered
local HEIRLOOM_QUALITY = 7         -- the game's "Heirloom" filter is item quality 7 (ITEM_QUALITY7_SHORT)
local PAGE = 200

-- Category tree. Plain categories are one bit; groups have a prefix bit and sub flags (prefix + bit).
local function Cat() return Enum and Enum.VanityCategory or {} end

local SUB_LABEL = {
    Axe1H = "Axe 1H", Axe2H = "Axe 2H", Sword1H = "Sword 1H", Sword2H = "Sword 2H", Mace1H = "Mace 1H",
    Mace2H = "Mace 2H", FishingPole = "Fishing pole", OffHand = "Off-hand",
    Whistle = "Whistles", SummonStone = "Summoning stones", Vellum = "Vellums", Warhorn = "Warhorns",
    Lodestone = "Lodestones", Finger = "Ring",
}
local GROUPS = {
    Weapons = { prefix = 0x100000, order = { "Axe1H", "Axe2H", "Sword1H", "Sword2H", "Mace1H", "Mace2H", "Dagger", "Fist",
        "Polearm", "Staff", "Bow", "Gun", "Crossbow", "Thrown", "Wand", "Shield", "OffHand", "FishingPole" } },
    Armor = { prefix = 0x200000, order = { "Head", "Shoulder", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands", "Back", "Sets" },
        materials = { "Cloth", "Leather", "Mail", "Plate" } },
    Spells = { prefix = 0x400000, order = { "Visual", "Effect", "Incarnation" } },
    Miscellaneous = { prefix = 0x800000, order = { "Shirt", "Tabard", "Backpack", "Illusion" } },
    -- Enum.VanityCategory.TamedPets (further down in SharedXML/Enum.lua): hunter-style pet items
    TamedPets = { prefix = 0x1000000, order = { "Whistle", "SummonStone", "Vellum", "Warhorn", "Lodestone" } },
    -- not a collection category (the collection files these under Convenience): known from the item's equip slot
    Jewelry = { prefix = 0, order = { "Neck", "Finger", "Trinket" } },
}
VData.GROUPS = GROUPS

-- Sidebar order. "-" is a divider.
VData.CATEGORIES = { "All", "Favourites", "-", "Mounts", "Pets", "TamedPets", "Toys", "Convenience", "Consumable", "Seasonal",
    "AzzarFaire", "-", "Weapons", "Armor", "Jewelry", "Spells", "Miscellaneous" }
VData.LABEL = { AzzarFaire = "Azzar Faire", Consumable = "Consumables", Miscellaneous = "Misc", TamedPets = "Tamed pets" }

function VData.SubLabel(key) return SUB_LABEL[key] or key end

function VData.IsAvailable()
    return C_VanityCollection ~= nil and C_VanityCollection.QueryItems ~= nil and Enum ~= nil and Enum.VanityCategory ~= nil
end

local function SubFlag(group, key)
    local t = Cat()[group]
    return type(t) == "table" and t[key] or nil
end

local function HasSub(item, flag)
    return flag ~= nil and band(item.group, flag) == band(flag, -1)
end

-- Item data (armor material and slot) -------------------------------------------------
-- The collection's category bits are not reliable for armor (cloth items tagged Plate), so material and slot come
-- from the item itself (GetItemInfo) once the client has it cached; the category bits are only a fallback.

local EQUIP_SLOT = {
    INVTYPE_HEAD = "Head", INVTYPE_SHOULDER = "Shoulder", INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest",
    INVTYPE_WAIST = "Waist", INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet", INVTYPE_WRIST = "Wrist",
    INVTYPE_HAND = "Hands", INVTYPE_CLOAK = "Back",
    INVTYPE_NECK = "Neck", INVTYPE_FINGER = "Finger", INVTYPE_TRINKET = "Trinket",
}
local JEWELRY = { Neck = true, Finger = true, Trinket = true }
-- Localized subclass names come from the auction categories (same order on every locale); the English names
-- (as seen in the vanity dump) are the fallback.
local ARMOR_KEYS = { [2] = { "Cloth", "Cloth" }, [3] = { "Leather", "Leather" }, [4] = { "Mail", "Mail" },
    [5] = { "Plate", "Plate" }, [6] = { "Shield", "Shields" } }
local WEAPON_KEYS = {
    [1] = { "Axe1H", "One-Handed Axes" }, [2] = { "Axe2H", "Two-Handed Axes" }, [3] = { "Bow", "Bows" },
    [4] = { "Gun", "Guns" }, [5] = { "Mace1H", "One-Handed Maces" }, [6] = { "Mace2H", "Two-Handed Maces" },
    [7] = { "Polearm", "Polearms" }, [8] = { "Sword1H", "One-Handed Swords" }, [9] = { "Sword2H", "Two-Handed Swords" },
    [10] = { "Staff", "Staves" }, [11] = { "Fist", "Fist Weapons" }, [13] = { "Dagger", "Daggers" },
    [14] = { "Thrown", "Thrown" }, [15] = { "Crossbow", "Crossbows" }, [16] = { "Wand", "Wands" },
    [17] = { "FishingPole", "Fishing Poles" },
}
local subclassMaps = {}

local function SubclassMap(auctionClass, keys)
    if subclassMaps[auctionClass] then return subclassMaps[auctionClass] end
    local map = {}
    local list = GetAuctionItemSubClasses and { GetAuctionItemSubClasses(auctionClass) } or {}
    for index, k in pairs(keys) do
        map[k[2]] = k[1]
        if list[index] then map[list[index]] = k[1] end
    end
    subclassMaps[auctionClass] = map
    return map
end

local ComputeCats -- categories are cached per item (defined below); Resolve updates them

local function SetKind(item)
    if item.weapon then
        item.kind = "Weapons"
    elseif item.material and item.slot then
        item.kind = "Armor"
    elseif item.slot and JEWELRY[item.slot] then
        item.kind = "Jewelry"
    else
        item.kind = nil
    end
end

-- Before an item's own data arrives, the client may already know its inventory type (Ascension's
-- GetItemInventoryType): enough to file rings, necks and trinkets under Jewelry at once.
local JEWELRY_INVTYPE = { [2] = "Neck", [11] = "Finger", [12] = "Trinket" }
local function GuessSlot(item)
    if item.slot or type(GetItemInventoryType) ~= "function" then return end
    local ok, invType = pcall(GetItemInventoryType, item.id)
    local slot = ok and JEWELRY_INVTYPE[invType]
    if slot then
        item.slot = slot
        SetKind(item)
    end
end

-- Saved item details ------------------------------------------------------------------
-- CoA Core clears the game's item cache (Cache/WDB) at every start, so each session would ask the server for every
-- item again. What the addon reads from an item (name, quality, material, slot, tooltip text) is kept in the saved
-- variables and used at once next session; it is renewed weekly and with each addon version.
local STORE_DAYS = 7

local function Store()
    local db = ns.db
    if not db then return nil end
    local now = time and time() or 0
    local s = db.vanityItems
    if type(s) ~= "table" or type(s.items) ~= "table" or s.version ~= ns.version or now - (s.at or 0) > STORE_DAYS * 86400 then
        s = { version = ns.version, at = now, items = {} }
        db.vanityItems = s
    end
    return s.items
end

local function SaveItem(item)
    local store = item.resolved and item.ltip and Store()
    if not store then return end
    store[item.id] = { n = item.name, q = item.quality, m = item.material, s = item.slot, w = item.weapon, t = item.ltip }
end

-- Fills an item from the saved details. Returns true when there were any.
local function FromStore(item)
    local store = Store()
    local rec = store and store[item.id]
    if type(rec) ~= "table" then return false end
    if rec.n then item.name, item.lname = rec.n, strlower(rec.n) end
    if rec.q then item.quality = rec.q end
    item.material, item.slot, item.weapon = rec.m, rec.s, rec.w
    SetKind(item)
    item.ltip = rec.t
    item.resolved, item.fromStore = true, true
    return true
end

-- Reads the item's own data when cached. Returns true once resolved. Sets:
--   kind     "Armor" | "Weapons" | nil   (heirlooms are filed under Convenience only, without armor/weapon tags)
--   material Cloth | Leather | Mail | Plate;  slot  Head | Shoulder | ...;  weapon  Axe1H | Bow | Shield | OffHand ...
local function Resolve(item)
    if item.resolved then return true end
    local name, _, quality, _, _, _, subclass, _, equipLoc = GetItemInfo(item.id)
    if not name then return false end
    item.resolved = true
    item.name, item.lname = name, strlower(name)
    if quality then item.quality = quality end -- the query's quality is 0 for a few items
    local armor = subclass and SubclassMap(2, ARMOR_KEYS)[subclass]
    local weapon = subclass and SubclassMap(1, WEAPON_KEYS)[subclass]
    if armor == "Shield" then
        weapon, armor = "Shield", nil
    elseif equipLoc == "INVTYPE_HOLDABLE" then
        weapon = "OffHand"
    end
    item.material = armor
    item.slot = equipLoc and EQUIP_SLOT[equipLoc] or nil
    item.weapon = weapon
    SetKind(item)
    if item.cats and ComputeCats then ComputeCats(item) end -- the kind can move it to Armor / Weapons
    VData.subCountsValid = false -- the type chips' totals can change
    return true
end
VData.Resolve = Resolve

-- Armor slot / material test: the item's own data first, the category bits when it is not known (yet).
local function ArmorHas(item, key, isMaterial)
    if item.resolved and (item.material or item.slot) and key ~= "Sets" then
        if isMaterial then return item.material == key end
        return item.slot == key
    end
    return HasSub(item, SubFlag("Armor", key))
end

local function ItemHas(item, group, key)
    if group == "Armor" then
        return ArmorHas(item, key, key == "Cloth" or key == "Leather" or key == "Mail" or key == "Plate")
    end
    if group == "Weapons" and item.weapon then
        return item.weapon == key
    end
    if group == "Jewelry" then return item.slot == key end
    return HasSub(item, SubFlag(group, key))
end
VData.ItemHas = ItemHas

-- Background jobs run in OnUpdate until done. An error inside one would repeat every frame, so each step is
-- protected: on error the job stops, one chat message explains it, and the window stays usable.
local function Guarded(name, step, onError)
    return function(self, elapsed)
        local ok, err = pcall(step, self, elapsed)
        if not ok then
            self:Hide()
            if ns.Print then ns.Print("Vanity: " .. name .. " stopped after an error: " .. tostring(err)) end
            if onError then onError(err) end
        end
    end
end

-- Asks the client for uncached items. Armor goes first (its material and slot come from the item; the collection's
-- tags are often wrong), the rest follows for the tooltip search. Requests are spaced (about 20 per second, the
-- game's own window throttles too); at most a few are in flight and only those are checked each tick.
-- An item the server does not answer within GIVE_UP seconds waits (10 s, then 20 s) and is asked again, up to
-- MAX_TRIES times; only then does it count as done without data.
local queue = {}       -- items to request, worked from the end (armor is pushed last, so it goes first)
local inflight = {}    -- requested, waiting for the data: { item, since }
local later = {}       -- timed out, to ask again: { item, at }
local priorityLeft = 0 -- armor items still without data (what the window shows as "loading item details")
local onResolved = nil
local MAX_INFLIGHT, GIVE_UP, MAX_TRIES = 8, 10, 3
local cacher = CreateFrame("Frame")
cacher:Hide()
cacher.wait, cacher.clock = 0, 0

local function RequestItem(id)
    if TryCacheItem then
        TryCacheItem(id)
    elseif Item and Item.CreateFromID then
        Item:CreateFromID(id):Query()
    end
end

local QueueTooltip -- defined with the tooltip reader below

local function Done(item)
    if item.priority then priorityLeft = priorityLeft - 1 end
    if item.resolved and QueueTooltip then QueueTooltip(item) end
end

cacher:SetScript("OnUpdate", Guarded("loading item details", function(self, elapsed)
    self.clock = self.clock + elapsed
    self.wait = self.wait - elapsed
    if self.wait > 0 then return end
    self.wait = 0.05
    local any = false
    for i = #inflight, 1, -1 do
        local entry = inflight[i]
        local item = entry[1]
        if Resolve(item) then
            table.remove(inflight, i)
            Done(item)
            any = true
        elseif self.clock - entry[2] > GIVE_UP then
            table.remove(inflight, i)
            item.tries = (item.tries or 0) + 1
            any = true -- the window shows how many are waiting on the server
            if item.tries < MAX_TRIES then
                later[#later + 1] = { item, self.clock + GIVE_UP * 2 ^ (item.tries - 1) }
            else
                Done(item) -- no answer after several tries: counted as done, asked again next session
            end
        end
    end
    for i = #later, 1, -1 do
        if later[i][2] <= self.clock then
            queue[#queue + 1] = table.remove(later, i)[1]
        end
    end
    -- next request (skipping items that became cached meanwhile)
    while #queue > 0 and #inflight < MAX_INFLIGHT do
        local item = table.remove(queue)
        if Resolve(item) then
            Done(item)
            any = true
        else
            RequestItem(item.id)
            inflight[#inflight + 1] = { item, self.clock }
            break
        end
    end
    if any and onResolved then onResolved() end
    if #queue == 0 and #inflight == 0 and #later == 0 then self:Hide() end
end, function() priorityLeft = 0 end))

-- Armor items whose own data has not arrived yet (the rest loads quietly in the background).
function VData.PendingCount() return math.max(0, priorityLeft) end

-- Of those, how many the server has not answered yet (waiting to be asked again).
function VData.SlowCount()
    local n = 0
    for _, entry in ipairs(later) do
        if entry[1].priority then n = n + 1 end
    end
    return n
end

-- All items still without their own data (the tooltip search cannot see their text yet).
function VData.UnresolvedCount() return #queue + #inflight + #later end

-- fn runs (at most every 0.1 s) while item data arrives, so the window can refresh.
function VData.OnItemData(fn) onResolved = fn end

-- Tooltip text (for the search: e.g. "experience" finds the heirlooms with an experience bonus) ------------------
-- Read from a hidden tooltip, a batch per frame after loading, once per item per session.
local tipQueue, scanTip = {}, nil

local function ReadTooltip(item)
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "AdvancementPlusVanityScanTip", nil, "GameTooltipTemplate")
    end
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    scanTip:SetHyperlink("item:" .. item.id)
    local lines = {}
    for i = 2, scanTip:NumLines() do -- line 1 is the name
        for _, side in ipairs({ "Left", "Right" }) do
            local region = _G["AdvancementPlusVanityScanTipText" .. side .. i]
            local text = region and region:GetText()
            if text and text ~= "" then lines[#lines + 1] = text end
        end
    end
    scanTip:Hide()
    if #lines == 0 and not item.resolved then
        -- not cached yet: try again on later passes, give up after a few
        item.tipTries = (item.tipTries or 0) + 1
        if item.tipTries < 5 then return false end
    end
    item.ltip = strlower(table.concat(lines, " "))
    SaveItem(item)
    return true
end

-- Tries up to max queued tooltips (from the end of the queue); returns how many are still waiting.
-- Items that are not ready go back to the front, so the next pass tries others first.
function VData.ReadTooltips(max)
    local retry = {}
    for _ = 1, math.min(max, #tipQueue) do
        local item = table.remove(tipQueue)
        if not (item.ltip or ReadTooltip(item)) then retry[#retry + 1] = item end
    end
    for _, item in ipairs(retry) do table.insert(tipQueue, 1, item) end
    return #tipQueue
end

function VData.TooltipPending() return #tipQueue end

-- Adds an item (with its data cached) to the tooltip reader.
QueueTooltip = function(item)
    if item.ltip or item.tipQueued then return end
    item.tipQueued = true
    tipQueue[#tipQueue + 1] = item
    if VData.StartTooltips then VData.StartTooltips() end
end

local tipper = CreateFrame("Frame")
tipper:Hide()
tipper.wait = 0
tipper:SetScript("OnUpdate", Guarded("reading tooltips", function(self, elapsed)
    local left = VData.ReadTooltips(15) -- small batches: this can run while playing (preload after login)
    -- refresh the window twice a second while reading (searches pick up new matches), and once at the end
    self.wait = self.wait - elapsed
    if (self.wait <= 0 or left == 0) and onResolved then
        self.wait = 0.5
        onResolved()
    end
    if left == 0 then self:Hide() end
end, function() wipe(tipQueue) end))
function VData.StartTooltips() tipper:Show() end

-- Category membership ---------------------------------------------------------------
-- Worked out once per item (when loaded, and again when its own data arrives) and kept in item.cats, so filtering
-- does not re-test every category for every item on each refresh.

local function RawInCategory(item, key)
    local g = GROUPS[key]
    if g then
        -- the item's own data also counts: heirloom armor and weapons are tagged Convenience only
        return band(item.group, g.prefix) ~= 0 or item.kind == key
    end
    -- heirloom armor and weapons are tagged Convenience only; the item itself says what it is
    if key == "Convenience" and item.kind then return false end
    local flag = Cat()[key]
    return type(flag) == "number" and band(item.group, flag) ~= 0
end

local CAT_KEYS = {}
for _, key in ipairs(VData.CATEGORIES) do
    if key ~= "All" and key ~= "Favourites" and key ~= "-" then CAT_KEYS[#CAT_KEYS + 1] = key end
end

ComputeCats = function(item)
    local cats = {}
    for _, key in ipairs(CAT_KEYS) do
        if RawInCategory(item, key) then cats[key] = true end
    end
    item.cats = cats
end

function VData.InCategory(item, key)
    if key == "All" then return true end
    if key == "Favourites" then return VData.IsFavourite(item.id) end
    if not item.cats then ComputeCats(item) end
    return item.cats[key] or false
end

-- Loading -------------------------------------------------------------------
-- The collection is loaded once per session, in slices over several frames (one query page or a few hundred
-- items per frame), so the window opens at once. It can also start quietly after login (Ui/Vanity/Frame.lua).

local items, byId = {}, {}
local loaded, loading = false, false
local loadState, loadedCallbacks, progressFn = nil, {}, nil

local function AllFlags()
    local c = Cat()
    if type(c.All) == "number" then return c.All end
    local flags = 0
    for _, v in pairs(c) do
        if type(v) == "number" then flags = bit.bor(flags, v) end
    end
    for _, g in pairs(GROUPS) do flags = bit.bor(flags, g.prefix) end
    return flags
end

-- One query page. categories: nil = no category restriction. That is what the game's own window sends when no
-- category is picked (it passes Enum.VanityCategory.All, which the client never defines). A mask of every known
-- category is stricter and drops items (e.g. Weathered Ranger's Garments), so it is only the fallback.
local function QueryPage(filterFlags, categories, offset)
    local result = C_VanityCollection.QueryItems("", categories, filterFlags, 1, offset, PAGE) or {}
    return result.items or {}, result.total or 0
end

-- Whole query in one go (diagnostics only).
local function Query(filterFlags, categories)
    local list, offset, total = {}, 0
    repeat
        local page
        page, total = QueryPage(filterFlags, categories, offset)
        for _, it in ipairs(page) do list[#list + 1] = it end
        offset = offset + PAGE
    until #page == 0 or offset >= total
    return list, total
end

local function Normalize(raw)
    local id = raw.itemid or raw.itemID
    if not id then return nil end
    local name = GetItemInfo(id) or raw.name or ("#" .. id)
    local contents = {}
    for _, cid in ipairs(raw.contentsPreview or {}) do contents[#contents + 1] = cid end
    local item = {
        id = id,
        name = name,
        lname = strlower(name),
        ldesc = strlower(raw.description or ""),
        description = raw.description or "",
        icon = raw.icon and raw.icon ~= "" and ("Interface\\Icons\\" .. raw.icon) or "Interface\\Icons\\INV_Misc_QuestionMark",
        quality = raw.quality or 1,
        group = raw.group or 0,
        flags = raw.flags or 0,
        price = raw.btCost or 0,
        creature = (raw.creaturePreview or 0) > 0 and raw.creaturePreview or nil,
        contents = contents,
        ownedHint = raw.owned,
    }
    -- like the game's window: the item's own "owned" field first, then the per-item check
    item.owned = (raw.owned or C_VanityCollection.IsCollectionItemOwned(id)) and true or false
    return item
end

-- One slice of loading. Returns true when the whole collection is loaded.
local PREPARE_SLICE = 600
local function LoadStep(st)
    if st.phase == "query" then
        local ok, page, total = pcall(QueryPage, st.filter, st.categories, st.offset)
        if not ok or (st.offset == 0 and #page == 0) then
            -- fallbacks: a mask of all known categories, then owned + unowned
            if st.categories == nil then
                st.categories = AllFlags()
            elseif st.filter == 0 then
                st.filter = 0x1 + 0x2
            else
                st.phase = "prepare"
            end
            return false
        end
        st.total = total
        for _, r in ipairs(page) do
            local item = Normalize(r)
            if item and not byId[item.id] then
                items[#items + 1] = item
                byId[item.id] = item
            end
        end
        st.offset = st.offset + PAGE
        if #page == 0 or st.offset >= total then
            st.phase, st.index, st.first = "prepare", 1, {}
        end
        return false
    end
    -- prepare: cache categories, and sort items by whether their own data is cached. Missing data is requested:
    -- armor first (and heirlooms, which are filed under Convenience), then the rest. Cached items go straight
    -- to the tooltip reader.
    st.index, st.first = st.index or 1, st.first or {}
    local last = math.min(#items, st.index + PREPARE_SLICE - 1)
    for i = st.index, last do
        local item = items[i]
        if Resolve(item) then
            if not item.ltip then
                local store = Store()
                local rec = store and store[item.id]
                item.ltip = type(rec) == "table" and rec.t or nil
            end
            ComputeCats(item)
            QueueTooltip(item)
        elseif FromStore(item) then
            ComputeCats(item)
        else
            GuessSlot(item)
            ComputeCats(item)
            -- armor, heirlooms and Convenience (where jewelry and heirloom gear are filed) first: their own data
            -- moves them to Armor / Weapons / Jewelry
            if band(item.group, GROUPS.Armor.prefix) ~= 0 or item.quality == HEIRLOOM_QUALITY
                or item.cats.Convenience then
                item.priority = true
                priorityLeft = priorityLeft + 1
                st.first[#st.first + 1] = item
            else
                queue[#queue + 1] = item
            end
        end
    end
    st.index = last + 1
    if st.index <= #items then return false end
    for _, item in ipairs(st.first) do queue[#queue + 1] = item end
    if #queue > 0 then cacher:Show() end
    return true
end

local function Begin()
    wipe(items)
    wipe(byId)
    wipe(queue)
    wipe(inflight)
    wipe(later)
    wipe(tipQueue)
    priorityLeft = 0
    loadState = { phase = "query", offset = 0, filter = 0, categories = nil }
end

local function Finish()
    loaded, loading, loadState = true, false, nil
    VData.subCountsValid = false
    for _, fn in ipairs(loadedCallbacks) do fn() end
end

local loader = CreateFrame("Frame")
loader:Hide()
loader:SetScript("OnUpdate", Guarded("loading the collection", function(self)
    if not loadState then self:Hide() return end
    if LoadStep(loadState) then
        self:Hide()
        Finish()
    elseif progressFn then
        progressFn()
    end
end, function()
    Finish() -- keep what was loaded so far
end))

-- Starts loading in the background (no-op when loaded or already loading).
function VData.StartLoad()
    if loaded or loading or not VData.IsAvailable() then return end
    loading = true
    Begin()
    loader:Show()
end

-- Loads everything at once (tests, diagnostics).
function VData.Load()
    if not VData.IsAvailable() then return items end
    loading = true
    Begin()
    repeat until LoadStep(loadState)
    Finish()
    return items
end

function VData.IsLoaded() return loaded end
function VData.IsLoading() return loading end
-- Items loaded so far and the collection size (while loading).
function VData.LoadProgress()
    return #items, loadState and loadState.total or #items
end
function VData.OnLoaded(fn) loadedCallbacks[#loadedCallbacks + 1] = fn end
function VData.OnLoadProgress(fn) progressFn = fn end

function VData.Items() return items end
function VData.Get(id) return byId[id] end

-- Like the game's window: the item's own "owned" field first, then the per-item check (used when the tab reopens).
function VData.RefreshOwned()
    for _, item in ipairs(items) do
        item.owned = (item.ownedHint or C_VanityCollection.IsCollectionItemOwned(item.id)) and true or false
    end
end

function VData.MarkOwned(id)
    local item = byId[id]
    if item then item.owned = true end
end

-- Per-item facts --------------------------------------------------------------

function VData.Tokens()
    local id = (ItemData and ItemData.BAZAAR_TOKENS) or BAZAAR_TOKEN
    return GetItemCount(id) or 0, id
end

function VData.IsHeirloom(item) return item.quality == HEIRLOOM_QUALITY end
function VData.IsVanity(item) return item.quality == 6 end

-- Name colours in this window. The game draws Vanity quality (6) in the same gold as Heirloom (7); here Vanity
-- gets its own colour. Game tooltips and chat links keep the game's colours.
local VANITY_QUALITY = 6
local VANITY_COLOR = { 0xff / 255, 0x6a / 255, 0xd5 / 255 }  -- vivid pink: no WoW item quality uses it
function VData.QualityColor(quality)
    if quality == VANITY_QUALITY then return VANITY_COLOR end
    local r, g, b = GetItemQualityColor(quality or 1)
    return { r or 1, g or 1, b or 1 }
end

-- Short quality label for the list ("Heirloom" / "Vanity"), with its colour; nil for other qualities.
function VData.QualityTag(item)
    if item.quality == HEIRLOOM_QUALITY then return "Heirloom", VData.QualityColor(HEIRLOOM_QUALITY) end
    if item.quality == VANITY_QUALITY then return "Vanity", VANITY_COLOR end
    return nil
end
function VData.CanDeliver(item) return item.owned and band(item.flags, CANNOT_DELIVER) == 0 end
function VData.IsSold(item) return item.price > 0 end

-- Type line, e.g. "Armor · Shoulder · Plate".
function VData.TypeText(item)
    for _, key in ipairs(VData.CATEGORIES) do
        if key ~= "All" and key ~= "Favourites" and key ~= "-" and VData.InCategory(item, key) then
            local parts = { VData.LABEL[key] or key }
            local g = GROUPS[key]
            if g then
                for _, list in ipairs({ g.order, g.materials or {} }) do
                    for _, sub in ipairs(list) do
                        if ItemHas(item, key, sub) then parts[#parts + 1] = VData.SubLabel(sub) end
                    end
                end
            elseif item.kind then
                -- e.g. seasonal armor, heirlooms: show what the item really is
                if item.weapon then parts[#parts + 1] = VData.SubLabel(item.weapon) end
                if item.slot then parts[#parts + 1] = item.slot end
                if item.material then parts[#parts + 1] = item.material end
            end
            return table.concat(parts, "  ·  ")
        end
    end
    return ""
end

-- Favourites (account-wide: the collection is) --------------------------------

function VData.IsFavourite(id)
    return ns.db and ns.db.vanityFavs and ns.db.vanityFavs[id] or false
end

function VData.SetFavourite(id, on)
    if not ns.db then return end
    ns.db.vanityFavs = ns.db.vanityFavs or {}
    ns.db.vanityFavs[id] = on and true or nil
end

-- Filtering -----------------------------------------------------------------------
-- filter = { category, subs = {key=true}, materials = {key=true}, own = "all"|"owned"|"unowned",
--            heirloom = bool, vanity = bool (quality chips, OR-ed), afford = bool,
--            hideUnsold = bool (not owned and not sold), search = text,
--            sort = "name"|"owned"|"price" }

function VData.NewFilter()
    return { category = "All", subs = {}, materials = {}, own = "all", heirloom = false, vanity = false, afford = false,
        hideUnsold = true,
        search = "", sort = "name" }
end

local function AnyMatch(item, group, set)
    local any = false
    for key in pairs(set) do
        any = true
        if ItemHas(item, group, key) then return true end
    end
    return not any
end

local function MatchesText(item, query)
    return strfind(item.lname, query, 1, true) or strfind(item.ldesc, query, 1, true)
        or (item.ltip and strfind(item.ltip, query, 1, true))
end

-- Everything except the category. textMatch: the item matches the search text (computed once per item).
-- ignoreMaterials: used for the material chip counts (what each chip would show with everything else applied).
-- ignoreUnsold: used to count search matches hidden only by "Hide not sold".
local function PassesOthers(item, f, tokens, textMatch, ignoreMaterials, ignoreUnsold)
    if f.own == "owned" and not item.owned then return false end
    if f.own == "unowned" and item.owned then return false end
    -- quality chips: Heirloom and Vanity widen each other (one group)
    if f.heirloom or f.vanity then
        local quality = (f.heirloom and VData.IsHeirloom(item)) or (f.vanity and VData.IsVanity(item))
        if not quality then return false end
    end
    if f.hideUnsold and not ignoreUnsold and not item.owned and item.price <= 0 then return false end
    if f.afford and (item.owned or item.price <= 0 or item.price > tokens) then return false end
    if not ignoreMaterials and next(f.materials) and not AnyMatch(item, "Armor", f.materials) then return false end
    return textMatch
end

-- Ties are broken by item id, so rows with the same name keep their order between refreshes.
local function ByName(a, b)
    if a.lname ~= b.lname then return a.lname < b.lname end
    return a.id < b.id
end
local SORTS = {
    name = ByName,
    owned = function(a, b)
        if a.owned ~= b.owned then return a.owned end
        return ByName(a, b)
    end,
    price = function(a, b)
        if a.price ~= b.price then return a.price < b.price end
        return ByName(a, b)
    end,
}

-- Returns:
--   result  the matching items, sorted
--   counts  per-category { owned, total } of the whole collection (sidebar, header), whatever the filters
--   chips   { subs = { [key] = n }, materials = { [key] = n } }: how many items each chip would show with every
--           other filter applied (so a chip's number matches what clicking it gives)
--   searchTotal  with a search text: how many items match the text alone, whatever the other filters (else nil)
--   unsoldHidden with a search text: matches in this view hidden only by "Hide not sold"
function VData.Apply(f)
    local tokens = VData.Tokens()
    local query = strtrim(f.search or "") ~= "" and strlower(strtrim(f.search)) or nil
    local result, counts = {}, {}
    local chips = { subs = {}, materials = {} }
    local group = GROUPS[f.category] and f.category or nil
    for _, key in ipairs(VData.CATEGORIES) do
        if key ~= "-" then counts[key] = { owned = 0, total = 0 } end
    end
    local armor = f.category == "Armor" -- material chips only exist there
    if armor then
        for _, key in ipairs(GROUPS.Armor.materials) do chips.materials[key] = 0 end
    end
    if group then
        for _, key in ipairs(GROUPS[group].order) do chips.subs[key] = 0 end
    end
    local searchTotal = query and 0 or nil
    local unsoldHidden = 0
    for _, item in ipairs(items) do
        local textMatch = true
        if query then
            textMatch = MatchesText(item, query) and true or false
            if textMatch then searchTotal = searchTotal + 1 end
        end
        if not item.cats then ComputeCats(item) end
        local add = item.owned and 1 or 0
        counts.All.total, counts.All.owned = counts.All.total + 1, counts.All.owned + add
        if VData.IsFavourite(item.id) then
            counts.Favourites.total, counts.Favourites.owned = counts.Favourites.total + 1, counts.Favourites.owned + add
        end
        for key in pairs(item.cats) do
            local c = counts[key]
            c.total, c.owned = c.total + 1, c.owned + add
        end
        if VData.InCategory(item, f.category) then
            local inSubs = not group or AnyMatch(item, group, f.subs)
            -- material chips: everything except the material filter itself
            if armor and inSubs and PassesOthers(item, f, tokens, textMatch, true) then
                for key, n in pairs(chips.materials) do
                    if ItemHas(item, "Armor", key) then chips.materials[key] = n + 1 end
                end
            end
            if PassesOthers(item, f, tokens, textMatch) then
                -- type chips: everything except the type filter itself
                for key, n in pairs(chips.subs) do
                    if ItemHas(item, group, key) then chips.subs[key] = n + 1 end
                end
                if inSubs then result[#result + 1] = item end
            elseif query and inSubs and f.hideUnsold and textMatch and not item.owned and item.price <= 0
                and PassesOthers(item, f, tokens, textMatch, false, true) then
                unsoldHidden = unsoldHidden + 1
            end
        end
    end
    table.sort(result, SORTS[f.sort] or SORTS.name)
    return result, counts, chips, searchTotal, unsoldHidden
end

-- Number of items per type chip of a group, over the whole collection (decides which chips exist). Cached: it
-- tests every item against every chip, so it is only redone after loading or when item data arrives.
local subCounts = {}
function VData.SubCounts(group, list)
    if not VData.subCountsValid then
        wipe(subCounts)
        VData.subCountsValid = true
    end
    local counts = subCounts[group]
    if counts then return counts end
    counts = {}
    for _, key in ipairs(list) do counts[key] = 0 end
    for _, item in ipairs(items) do
        for _, key in ipairs(list) do
            if ItemHas(item, group, key) then counts[key] = counts[key] + 1 end
        end
    end
    subCounts[group] = counts
    return counts
end

-- Actions ------------------------------------------------------------------------

function VData.Deliver(item)
    if not VData.CanDeliver(item) then return false end
    C_VanityCollection.RequestDelivery(item.id)
    return true
end

function VData.PurchaseInProgress()
    return C_VanityCollection.IsPurchaseInProgress and C_VanityCollection.IsPurchaseInProgress() or false
end

-- Shows the game's own purchase confirmation; onBought runs when the purchase request is sent.
function VData.Buy(item, onSent)
    if item.owned or item.price <= 0 then return false end
    local tokens, tokenId = VData.Tokens()
    local _, link = GetItemInfo(item.id)
    local _, tokenLink = GetItemInfo(tokenId)
    local cost = item.price .. "x" .. (tokenLink or "[Bazaar Tokens]")
    local currency = Enum.VanityCurrency and Enum.VanityCurrency.BazaarTokens
    StaticPopup_Show("VANITY_PURCHASE", link or item.name, cost, {
        hasCurrency = tokens >= item.price,
        purchase = function()
            C_VanityCollection.Purchase(item.id, currency)
            if onSent then onSent(item) end
        end,
    })
    return true
end

-- Diagnostics -----------------------------------------------------------------------
-- /adv vanitydump writes the raw collection data into the saved variables (AdvancementPlusDB.vanityDump), so the
-- real data can be read from WTF\Account\<account>\SavedVariables\AdvancementPlus.lua after a /reload.

local function CopyValue(v, depth)
    if type(v) ~= "table" then
        if type(v) == "function" or type(v) == "userdata" then return tostring(v) end
        return v
    end
    if depth > 3 then return "<table>" end
    local t = {}
    for k, x in pairs(v) do t[k] = CopyValue(x, depth + 1) end
    return t
end

function VData.Dump()
    if not VData.IsAvailable() then return nil, "The Vanity API is not available." end
    local dump = { at = date and date("%Y-%m-%d %H:%M:%S") or "", version = ns.version, fields = {}, totals = {} }

    -- What the filter flags mean: total per flag combination (first page only).
    for _, flags in ipairs({ 0, 1, 2, 3, 4, 8, 16, 32 }) do
        local r = C_VanityCollection.QueryItems("", AllFlags(), flags, 1, 0, 1) or {}
        dump.totals["filter_" .. flags] = r.total or "nil"
    end
    local okNil, rNil = pcall(C_VanityCollection.QueryItems, "", nil, 0, 1, 0, 1)
    dump.totals.noCategory = okNil and rNil and rNil.total or ("error: " .. tostring(rNil))
    dump.allFlags = AllFlags()
    dump.enumCategory = CopyValue(Enum.VanityCategory, 0)
    dump.enumFlags = CopyValue(Enum.VanityFlags, 0)
    dump.enumCurrency = CopyValue(Enum.VanityCurrency, 0)
    dump.armorSubclasses = GetAuctionItemSubClasses and { GetAuctionItemSubClasses(2) } or {}
    dump.tokens = VData.Tokens()

    -- Every item: the raw query fields, plus what the item itself and the owned check say.
    local okAll, raw = pcall(Query, 0, nil)
    dump.queryFilter = "no category"
    if not okAll or #raw == 0 then
        raw = Query(0, AllFlags())
        dump.queryFilter = "mask"
    end
    dump.items = {}
    local fieldSeen = {}
    for _, r in ipairs(raw) do
        local entry = { raw = CopyValue(r, 0) }
        entry.raw.description = r.description and r.description:sub(1, 120) or nil -- keep the file small
        for k in pairs(r) do
            if not fieldSeen[k] then
                fieldSeen[k] = true
                dump.fields[#dump.fields + 1] = k
            end
        end
        local id = r.itemid or r.itemID
        if id then
            local name, _, quality, _, _, class, subclass, _, equipLoc = GetItemInfo(id)
            entry.info = name and { name = name, quality = quality, class = class, subclass = subclass, equipLoc = equipLoc }
                or "not cached"
            entry.ownedCheck = C_VanityCollection.IsCollectionItemOwned(id) and true or false
            local item = byId[id]
            if item then
                entry.addon = { owned = item.owned, material = item.material, slot = item.slot, type = VData.TypeText(item) }
            end
        end
        dump.items[#dump.items + 1] = entry
    end
    table.sort(dump.fields)
    dump.count = #dump.items
    ns.db.vanityDump = dump
    return dump
end
