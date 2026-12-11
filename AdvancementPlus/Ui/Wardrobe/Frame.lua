-- Wardrobe page (the "Wardrobe" tab of the main window), layout A "Dressing room":
--   left: your character (big, turnable) with the slot buttons around it (illusions under the melee weapons);
--   right: section tabs, category chips, visible filters (collected, quality, armor or weapon type), sort, search,
--   and a scrolling grid of small models (7 per row), each wearing one appearance;
--   bottom: staged changes, Save as outfit, Undo, Apply.
-- Click a tile (like the game's own Wardrobe): your character shows it; a collected look is staged at the same time,
-- an uncollected one is a preview only and a note says so on top of the model viewer. Nothing changes until Apply.
local _, ns = ...
local T = ns.Theme
local WData = ns.WardrobeData
local WModels = ns.WardrobeModels
local WUI = {}
ns.WardrobeUI = WUI

local HEADER_H, GAP, LEFT_W = 56, 10, 380
local COLS, TILE_H, TILE_GAP = 7, 112, 6
local ARMOR = { { "FILTER_ARMOR_CLOTH", "Cloth" }, { "FILTER_ARMOR_LEATHER", "Leather" }, { "FILTER_ARMOR_MAIL", "Mail" },
    { "FILTER_ARMOR_PLATE", "Plate" } }
local MELEE = { { "FILTER_WEAPON_AXE", "Axe 1H" }, { "FILTER_WEAPON_AXE2", "Axe 2H" }, { "FILTER_WEAPON_SWORD", "Sword 1H" },
    { "FILTER_WEAPON_SWORD2", "Sword 2H" }, { "FILTER_WEAPON_MACE", "Mace 1H" }, { "FILTER_WEAPON_MACE2", "Mace 2H" },
    { "FILTER_WEAPON_DAGGER", "Dagger" }, { "FILTER_WEAPON_FIST", "Fist" }, { "FILTER_WEAPON_POLEARM", "Polearm" },
    { "FILTER_WEAPON_STAFF", "Staff" }, { "FILTER_WEAPON_SPEAR", "Spear" }, { "FILTER_WEAPON_FISHING_POLE", "Fishing pole" } }
local TYPES = {
    armor = ARMOR,
    main = MELEE,
    off = { { "FILTER_ARMOR_SHIELD", "Shield" }, { "FILTER_INVTYPE_HOLDABLE", "Held in off-hand" }, unpack(MELEE) },
    ranged = { { "FILTER_WEAPON_BOW", "Bow" }, { "FILTER_WEAPON_GUN", "Gun" }, { "FILTER_WEAPON_CROSSBOW", "Crossbow" },
        { "FILTER_WEAPON_WAND", "Wand" }, { "FILTER_WEAPON_THROWN", "Thrown" } },
}
local QUALITY = { { "FILTER_ITEM_QUALITY_UNCOMMON", 2 }, { "FILTER_ITEM_QUALITY_RARE", 3 }, { "FILTER_ITEM_QUALITY_EPIC", 4 },
    { "FILTER_ITEM_QUALITY_LEGENDARY", 5 }, { "FILTER_ITEM_QUALITY_HEIRLOOM", 7 } }
local SORTS = { { "SORT_ALPHABETICAL_ASC", "Name A–Z" }, { "SORT_ALPHABETICAL_DESC", "Name Z–A" },
    { "SORT_RECENTLY_COLLECTED_DESC", "Newest first" }, { "SORT_RECENTLY_COLLECTED_ASC", "Oldest first" } }
-- The outfit list starts with the game's own "New Outfit" entry: clicking it saves the current look.
local NEW_OUTFIT = "New Outfit"
-- Slot buttons around the character (item category ids: 1 head ... 14 off hand; 15 / 16 illusions).
local LEFT_SLOTS, RIGHT_SLOTS, WEAPON_SLOTS = { 1, 2, 3, 4, 6, 5, 7 }, { 8, 9, 10, 11 }, { 13, 14, 12 }
local SLOT = 44 -- slot button size

-- Saved settings (filters per section, last section; the search text too).
local function S()
    local db = ns.db
    db.wardrobe = db.wardrobe or {}
    local s = db.wardrobe
    s.section = s.section or "items"
    s.category = s.category or {}
    s.own = s.own or "all"
    s.src = nil -- the availability filters were removed
    s.qual, s.types = s.qual or {}, s.types or {}
    if not s.sort or s.sort == "SORT_ID_ASC" or s.sort == "SORT_ID_DESC" then
        s.sort = "SORT_ALPHABETICAL_ASC" -- DEFAULT_SORT (the appearance-id sort was removed)
    end
    s.search = s.search or ""
    return s
end

local function SectionInfo(key)
    for _, sec in ipairs(WData.SECTIONS) do if sec.key == key then return sec end end
    return WData.SECTIONS[1]
end

-- Categories shown as chips for a section (items: armor and weapons, then the two illusions).
local function SectionCategories(key)
    local sec = SectionInfo(key)
    local list = {}
    for _, cat in ipairs(WData.Categories(sec.type)) do list[#list + 1] = cat end
    if key == "items" then
        for _, cat in ipairs(WData.Categories("APPEARANCE_TYPE_ILLUSION")) do list[#list + 1] = cat end
    end
    return list
end

local function CurrentCategory()
    local s = S()
    local cats = SectionCategories(s.section)
    local id = s.category[s.section]
    for _, cat in ipairs(cats) do if cat.id == id then return id end end
    return cats[1] and cats[1].id
end

-- Page --------------------------------------------------------------------------------------------------------

function WUI:Create(window)
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", nil, window)
    f:SetAllPoints(window)
    f:Hide()
    self.frame = f
    self.offset, self.tiles, self.slotButtons, self.chips = 0, {}, {}, {}

    self:CreateHeader()
    self:CreateCharacter()
    self:CreateFooter()

    self.main = CreateFrame("Frame", nil, f)
    self.main:SetPoint("TOPLEFT", self.left, "TOPRIGHT", GAP, 0)
    self.main:SetPoint("BOTTOMRIGHT", self.footer, "TOPRIGHT", 0, GAP)
    self:CreateFilterBar()
    self:CreateGrid()

    f:SetScript("OnShow", function() WUI:Requery() end)
    f:SetScript("OnUpdate", function()
        if WUI.dirty then
            WUI.dirty = false
            WUI:Refresh()
        end
    end)
    for _, event in ipairs({ "PENDING_APPEARANCE_CHANGED", "APPLY_PENDING_APPEARANCE_RESULT", "APPEARANCE_COLLECTED",
        "APPEARANCE_UNCOLLECTED", "PLAYER_EQUIPMENT_CHANGED" }) do
        ns.On(event, function() WUI:MarkDirty() end)
        ns.OnCustom(event, function() WUI:MarkDirty() end) -- in case the client sends it as a custom event
    end
    return f
end

function WUI:CreateHeader()
    local f = self.frame
    local header = T.Panel(f, T.c.surface, T.c.border, 1)
    header:SetPoint("TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", -4, -4)
    header:SetHeight(HEADER_H)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() ns.UI:StartDrag() end)
    header:SetScript("OnDragStop", function() ns.UI:StopDrag() end)
    self.header = header

    local title = T.Text(header, 20, T.c.text, T.font.head)
    title:SetPoint("LEFT", 20, 0)
    title:SetText("Wardrobe")

    self.sectionButtons = {}
    local prev
    for _, sec in ipairs(WData.SECTIONS) do
        local b = T.Chip(header, sec.label, 30)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 2, 0) else b:SetPoint("LEFT", title, "RIGHT", 24, 0) end
        b:SetScript("OnClick", function() WUI:SetSection(sec.key) end)
        b.key = sec.key
        self.sectionButtons[#self.sectionButtons + 1] = b
        prev = b
    end

    local close = T.Button(header, 36, 36, "X", "secondary")
    close:SetPoint("RIGHT", -20, 0)
    close:SetScript("OnClick", function() ns.UI.frame:Hide() end)
    local settings = ns.UI:SettingsButton(header, close)

    -- The game's two display switches (shown as check boxes: on = visible).
    self.showSpells = T.Check(header, "Show spell visuals")
    self.showSpells:SetPoint("RIGHT", settings, "LEFT", -16, 0)
    self.showItems = T.Check(header, "Show transmog")
    self.showItems:SetPoint("RIGHT", self.showSpells, "LEFT", -16, 0)
    local function Apply()
        WData.SetCanSee(self.showItems.checked, self.showSpells.checked)
    end
    self.showItems.onChange, self.showSpells.onChange = Apply, Apply
end

-- Left: the character and its slots ------------------------------------------------------------------------------

local function SlotButton(parent, categoryID, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.category = categoryID
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetScript("OnClick", function(btn, mouse)
        if mouse == "RightButton" then
            -- right-click (like the game's Wardrobe): drop the staged change or preview; with none, go back to the
            -- equipped item's own look
            local category = btn.category
            local previewed = WUI.previews and WUI.previews[category]
            if WData.Pending(category) ~= nil or previewed then
                if WData.Pending(category) ~= nil then WData.ClearPending(category) end
                WUI:ClearPreview(category)
            elseif WData.Current(category) ~= nil then
                WData.Reset(category)
            end
            PlaySound("igMainMenuOptionCheckBoxOn")
            WUI:MarkDirty()
        else
            WUI:SetCategory("items", btn.category)
        end
    end)

    -- a small "back to the item's own look" button in the corner while the slot is hovered
    local reset = CreateFrame("Button", nil, b)
    reset:SetSize(18, 18)
    reset:SetPoint("TOPRIGHT", 5, 5)
    reset:SetFrameLevel(b:GetFrameLevel() + 3)
    T.Paint(reset, T.c.deep, T.c.border2, 1)
    reset.icon = reset:CreateTexture(nil, "ARTWORK")
    reset.icon:SetPoint("TOPLEFT", 2, -2)
    reset.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    reset.icon:SetTexture("Interface\\Buttons\\UI-RotationLeft-Button-Up")
    reset.icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
    reset:SetScript("OnClick", function()
        WUI:ClearPreview(b.category)
        WData.Reset(b.category)
        PlaySound("igMainMenuOptionCheckBoxOn")
        WUI:MarkDirty()
    end)
    reset:SetScript("OnEnter", function(r)
        T.SetBorder(r, T.c.accentHi)
        GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
        GameTooltip:SetText("Back to your item's look", 1, 1, 1)
        GameTooltip:AddLine("Show the item you have equipped in this slot as it really looks. Nothing changes until "
            .. "you click Apply.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    reset:SetScript("OnLeave", function(r)
        T.SetBorder(r, T.c.border2)
        GameTooltip:Hide()
        if not b:IsMouseOver() then r:Hide() end
    end)
    reset:Hide()
    b.reset = reset

    b:SetScript("OnEnter", function(btn)
        GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
        GameTooltip:SetText(WData.CategoryName(btn.category), 1, 1, 1)
        local pending = WData.Pending(btn.category)
        local id = pending or WData.Current(btn.category)
        local info = id and WData.Info(id)
        if info and info.name then GameTooltip:AddLine(info.name, T.c.light[1], T.c.light[2], T.c.light[3]) end
        local c = T.c.added
        if pending == WData.RESET then
            GameTooltip:AddLine("Back to your item's own look (not applied yet). Right-click to undo.", c[1], c[2], c[3], true)
        elseif pending then
            GameTooltip:AddLine("Changed (not applied yet). Right-click to undo.", c[1], c[2], c[3], true)
        elseif WData.Current(btn.category) ~= nil then
            GameTooltip:AddLine("Right-click to go back to your item's own look.", T.c.muted[1], T.c.muted[2], T.c.muted[3], true)
        end
        GameTooltip:Show()
        T.Shown(btn.reset, btn.category < 15 and WData.CanReset(btn.category))
    end)
    b:SetScript("OnLeave", function(btn)
        GameTooltip:Hide()
        if not btn.reset:IsMouseOver() then btn.reset:Hide() end
    end)
    return b
end

function WUI:CreateCharacter()
    local left = T.Panel(self.frame, T.c.surface, T.c.border, "round")
    left:SetPoint("TOPLEFT", self.header, "BOTTOMLEFT", 12, -GAP)
    left:SetWidth(LEFT_W)
    self.left = left

    local stage = T.Panel(left, T.c.deep, T.c.border, "round")
    stage:SetPoint("TOPLEFT", 64, -12)
    stage:SetPoint("BOTTOMRIGHT", -64, 96)
    local model = CreateFrame("DressUpModel", nil, stage)
    model:SetPoint("TOPLEFT", 4, -22)
    model:SetPoint("BOTTOMRIGHT", -4, 20)
    model:EnableMouse(true)
    model:EnableMouseWheel(true)
    model.facing, model.zoom = 0, 0
    model:SetScript("OnMouseDown", function(m) m.dragX = GetCursorPosition() end)
    model:SetScript("OnMouseUp", function(m) m.dragX = nil end)
    model:SetScript("OnUpdate", function(m)
        if m.dragX then
            local x = GetCursorPosition()
            m.facing = m.facing + (x - m.dragX) * 0.01
            m.dragX = x
            m:SetFacing(m.facing)
        end
    end)
    model:SetScript("OnMouseWheel", function(m, delta)
        m.zoom = math.max(-1, math.min(3, m.zoom + delta * 0.25))
        m:SetPosition(m.zoom, 0, 0)
    end)
    self.model = model
    self.mode = T.Text(stage, 10, T.c.muted, T.font.bold)
    self.mode:SetPoint("TOPLEFT", 10, -8)
    -- messages about the look shown (e.g. "not collected") sit on top of the model viewer, not across the screen
    local note = CreateFrame("Frame", nil, stage)
    note:SetPoint("TOPLEFT", 6, -24)
    note:SetPoint("TOPRIGHT", -6, -24)
    note:SetHeight(34)
    note:SetFrameLevel(model:GetFrameLevel() + 2)
    T.Paint(note, T.c.dangerBg, T.c.dangerBorder, "round")
    note.text = T.Text(note, 11, T.c.danger, T.font.bold)
    note.text:SetPoint("LEFT", 8, 0)
    note.text:SetPoint("RIGHT", -8, 0)
    note.text:SetJustifyH("CENTER")
    note:Hide()
    self.note = note
    self.lookName = T.Text(stage, 12, T.c.text, T.font.bold)
    self.lookName:SetPoint("BOTTOM", 0, 22)
    self.lookName:SetWidth(LEFT_W - 160)
    self.lookName:SetJustifyH("CENTER")
    local hint = T.Text(stage, 9, T.c.lockedFg, T.font.body)
    hint:SetPoint("BOTTOM", 0, 6)
    hint:SetText("Drag to turn  ·  wheel to zoom")

    local function Column(ids)
        local list = {}
        for _, id in ipairs(ids) do
            local b = SlotButton(left, id, SLOT)
            list[#list + 1] = b
            self.slotButtons[#self.slotButtons + 1] = b
        end
        return list
    end
    self.leftSlots = Column(LEFT_SLOTS)
    self.rightSlots = Column(RIGHT_SLOTS)
    left:SetScript("OnSizeChanged", function() WUI:LayoutSlots() end)
    for i, id in ipairs(WEAPON_SLOTS) do
        local b = SlotButton(left, id, SLOT)
        b:SetPoint("BOTTOM", left, "BOTTOM", (i - 2) * 70, 40)
        self.slotButtons[#self.slotButtons + 1] = b
        local illusion = (id == 13 and 15) or (id == 14 and 16) or nil
        if illusion then
            local ib = SlotButton(left, illusion, 24)
            ib:SetPoint("TOP", b, "BOTTOM", 0, -4)
            self.slotButtons[#self.slotButtons + 1] = ib
        end
    end
end

-- Slot columns spread over the panel's height like the game's Wardrobe: the left column from top to just above
-- the weapons, the right column (4 slots) centred on it, the same pitch for both.
function WUI:LayoutSlots()
    local left = self.left
    local h = left:GetHeight()
    if not h or h < 200 then return end
    local top, bottomArea = 12, 112 -- the weapons row and the illusions under it
    local pitch = math.max(50, math.min(84, (h - top - bottomArea - SLOT) / (#LEFT_SLOTS - 1)))
    for i, b in ipairs(self.leftSlots) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", left, "TOPLEFT", 12, -top - (i - 1) * pitch)
    end
    local rightTop = top + ((#LEFT_SLOTS - 1) - (#RIGHT_SLOTS - 1)) * pitch / 2
    for i, b in ipairs(self.rightSlots) do
        b:ClearAllPoints()
        b:SetPoint("TOPRIGHT", left, "TOPRIGHT", -12, -rightTop - (i - 1) * pitch)
    end
end

-- Right: filters and the grid ------------------------------------------------------------------------------------

function WUI:CreateFilterBar()
    local bar = T.Panel(self.main, T.c.surface, T.c.border, "round")
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    self.bar = bar

    -- Sort: a drop-down with the choices (the game's appearance-id sort is left out)
    self.sortButton = T.Chip(bar, "Sort", 30)
    self.sortButton:SetPoint("TOPRIGHT", -12, -10)
    self.sortArrow = self.sortButton:CreateTexture(nil, "OVERLAY")
    self.sortArrow:SetSize(12, 12)
    self.sortArrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    self.sortArrow:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0) -- points down
    self.sortButton:SetScript("OnClick", function() WUI:ToggleSortMenu() end)

    local menu = T.Popover(self.frame, 170)
    menu.rows = {}
    for i, opt in ipairs(SORTS) do
        local row = CreateFrame("Button", nil, menu)
        row:SetHeight(26)
        row:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 28)
        row:SetPoint("TOPRIGHT", -6, -6 - (i - 1) * 28)
        row.check = T.Rect(row, T.c.accent, "ARTWORK")
        row.check:SetSize(6, 6)
        row.check:SetPoint("LEFT", 8, 0)
        row.text = T.Text(row, 12, T.c.text, T.font.body)
        row.text:SetPoint("LEFT", 22, 0)
        row.text:SetText(opt[2])
        row.key = opt[1]
        row:SetScript("OnEnter", function(r) T.Paint(r, T.c.border2, T.c.border2, "round") end)
        row:SetScript("OnLeave", function(r) WUI:PaintSortRow(r) end)
        row:SetScript("OnClick", function()
            S().sort = opt[1]
            menu:Hide()
            WUI:Requery()
        end)
        menu.rows[i] = row
    end
    menu:SetHeight(12 + #SORTS * 28)
    self.sortMenu = menu
    self.frame:HookScript("OnHide", function() menu:Hide() end)

    local search = T.EditBox(bar, 200, 30, "Search")
    search:SetPoint("TOPLEFT", 12, -10)
    search:SetPoint("RIGHT", self.sortButton, "LEFT", -10, 0)
    search:SetScript("OnTextChanged", function(e)
        e:UpdatePlaceholder()
        S().search = e:GetText()
        WUI.searchAt = GetTime() + 0.3 -- the client query runs once typing pauses
    end)
    search:SetScript("OnEscapePressed", function(e) e:ClearFocus() end)
    search:SetScript("OnUpdate", function()
        if WUI.searchAt and GetTime() >= WUI.searchAt then
            WUI.searchAt = nil
            WUI:Requery()
        end
    end)
    self.search = search

    self.ownButtons = {}
    for i, o in ipairs({ { "all", "All" }, { "yes", "Collected" }, { "no", "Not collected" } }) do
        local b = T.Chip(bar, o[2], 28)
        if i == 1 then b:SetPoint("TOPLEFT", 12, -48) else b:SetPoint("LEFT", self.ownButtons[i - 1], "RIGHT", 2, 0) end
        b:SetScript("OnClick", function() S().own = o[1] WUI:Requery() end)
        b.key = o[1]
        self.ownButtons[i] = b
    end
    local function Toggle(set, key)
        return function()
            set[key] = not set[key] or nil
            WUI:Requery()
        end
    end

    self.qualityChips = {}
    for i, q in ipairs(QUALITY) do
        local r, g, b = GetItemQualityColor(q[2])
        local c = T.Chip(bar, _G["ITEM_QUALITY" .. q[2] .. "_DESC"] or q[1], 26)
        c.fg = { r or 1, g or 1, b or 1 }
        c.key = q[1]
        c:SetScript("OnClick", function() Toggle(S().qual, q[1])() end)
        self.qualityChips[i] = c
    end

    self.typeLabel = T.Text(bar, 11, T.c.muted, T.font.bold)
    self.typeChips = {}
    self.categoryChips = {}
    self.result = T.Text(bar, 12, T.c.muted, T.font.body)
    self.collected = T.Text(bar, 12, T.c.muted, T.font.body)

    -- "Clear all": back to the state of a fresh login (no filters, no search, default sort)
    self.clearAll = CreateFrame("Button", nil, bar)
    self.clearAll:SetSize(64, 18)
    self.clearAll.text = T.Text(self.clearAll, 12, T.c.accentHi, T.font.bold)
    self.clearAll.text:SetPoint("LEFT")
    self.clearAll.text:SetText("Clear all")
    self.clearAll:SetScript("OnClick", function() WUI:ClearAll() end)
    self.clearAll:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Clear all filters", 1, 1, 1)
        GameTooltip:AddLine("Collected, quality, type, search and sort go back to how they are after a login.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    self.clearAll:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function ChipRow(bar, chips, x0, y, maxW)
    local x = x0
    for _, c in ipairs(chips) do
        if x + c:GetWidth() > maxW and x > x0 then x, y = x0, y - 30 end
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", bar, "TOPLEFT", x, y)
        c:Show()
        x = x + c:GetWidth() + 6
    end
    return y - 30
end

function WUI:CreateGrid()
    local grid = T.Panel(self.main, T.c.surface, T.c.border, "round")
    grid:SetPoint("TOPLEFT", self.bar, "BOTTOMLEFT", 0, -GAP)
    grid:SetPoint("BOTTOMRIGHT")
    grid:EnableMouseWheel(true)
    grid:SetScript("OnMouseWheel", function(_, delta) WUI:Scroll(-delta) end)
    self.grid = grid
    self.empty = T.Text(grid, 14, T.c.muted, T.font.body)
    self.empty:SetPoint("TOP", 0, -40)
    self.empty:SetText("Nothing matches these filters.")
    self.pageText = T.Text(grid, 11, T.c.muted, T.font.body)
    self.pageText:SetPoint("BOTTOMRIGHT", -12, 8)
end

local function Tile(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local model = CreateFrame("DressUpModel", nil, b)
    model:SetPoint("TOPLEFT", 2, -2)
    model:SetPoint("BOTTOMRIGHT", -2, 24)
    model:EnableMouse(false)
    model.icon = model:CreateTexture(nil, "ARTWORK")
    model.icon:SetSize(36, 36)
    model.icon:SetPoint("CENTER")
    model.icon:Hide()
    b.model = model
    -- Not collected: a dark veil over the model (model frames draw above their parent's textures, so the veil and
    -- the corner labels live in frames stacked above the model).
    local veil = CreateFrame("Frame", nil, b)
    veil:SetAllPoints(model)
    veil:SetFrameLevel(model:GetFrameLevel() + 1)
    veil.tex = veil:CreateTexture(nil, "OVERLAY")
    veil.tex:SetAllPoints()
    veil.tex:SetTexture(T.c.deep[1], T.c.deep[2], T.c.deep[3], 0.62)
    veil:Hide()
    b.veil = veil
    local labels = CreateFrame("Frame", nil, b)
    labels:SetAllPoints(b)
    labels:SetFrameLevel(model:GetFrameLevel() + 2)
    b.name = T.Text(b, 10, T.c.text, T.font.bold)
    b.name:SetPoint("BOTTOMLEFT", 4, 3)
    b.name:SetPoint("BOTTOMRIGHT", -4, 3)
    b.name:SetHeight(22)
    b.name:SetJustifyH("CENTER")
    b.tag = T.Text(labels, 8, T.c.rune, T.font.bold)
    b.tag:SetPoint("TOPLEFT", 4, -4)
    b.state = T.Text(labels, 8, T.c.added, T.font.bold)
    b.state:SetPoint("TOPRIGHT", -4, -4)
    b:SetScript("OnEnter", function(btn)
        btn.hover = true
        WUI:PaintTile(btn)
        if btn.info then WUI:TileTooltip(btn) end
    end)
    b:SetScript("OnLeave", function(btn)
        btn.hover = false
        WUI:PaintTile(btn)
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(btn, mouse) if btn.info then WUI:Pick(btn.info, mouse) end end)
    return b
end

function WUI.PaintTile(_, b)
    local info = b.info
    if not info then return end
    local border = T.c.border
    if b.staged then border = T.c.added elseif b.current then border = T.c.accent elseif b.hover then border = T.c.accentHi end
    local collected = info.collected or info.outfit
    T.Paint(b, b.staged and T.c.addedBg or (collected and T.c.window or T.c.deep), border, 2)
    -- hovering an uncollected look lifts the veil, so it can be seen clearly before clicking
    T.Shown(b.veil, not collected and not b.hover)
    b:SetAlpha(1)
end

-- Grid geometry: columns fixed, rows from the height.
function WUI:Geometry()
    local w = self.grid:GetWidth() - 24
    local h = self.grid:GetHeight() - 30
    local tileW = math.floor((w - (COLS - 1) * TILE_GAP) / COLS)
    local rows = math.max(1, math.floor((h + TILE_GAP) / (TILE_H + TILE_GAP)))
    return tileW, rows
end

function WUI:Scroll(rows)
    local total = WData.ResultCount()
    local _, visibleRows = self:Geometry()
    local maxOffset = math.max(0, math.ceil(total / COLS) - visibleRows)
    self.offset = math.max(0, math.min(maxOffset, self.offset + rows))
    self:FillGrid()
end

-- The appearance at a 1-based result index (pages are fetched on demand).
local function IdAt(index)
    local page = math.floor((index - 1) / WData.PAGE) + 1
    local ids = WData.Page(page)
    return ids[(index - 1) % WData.PAGE + 1]
end

function WUI:FillGrid()
    -- The first time the tab opens, the panels are not laid out yet (width 0): tiles would get a negative size and
    -- a model frame with a negative size draws the character across the whole screen. Wait for the next frame.
    if self.grid:GetWidth() < 200 or self.grid:GetHeight() < 100 then
        for _, b in ipairs(self.tiles) do b:Hide() end
        self.dirty = true
        return
    end
    local tileW, rows = self:Geometry()
    local category = self.category
    local first = self.offset * COLS + 1
    local shown = 0
    for slot = 1, COLS * rows do
        local b = self.tiles[slot]
        if not b then
            b = Tile(self.grid)
            self.tiles[slot] = b
        end
        local id = IdAt(first + slot - 1)
        if id then
            shown = shown + 1
            local col, row = (slot - 1) % COLS, math.floor((slot - 1) / COLS)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self.grid, "TOPLEFT", 12 + col * (tileW + TILE_GAP), -(12 + row * (TILE_H + TILE_GAP)))
            b:SetSize(tileW, TILE_H)
            local info = WData.Info(id)
            if b.info ~= info or b.shownCategory ~= category then
                b.info, b.shownCategory = info, category
                WModels.Show(b.model, info, category)
            end
            b.name:SetText(info.setName or info.name or "")
            local q = WData.Quality(info)
            if not (info.collected or info.outfit) then
                T.SetTextColor(b.name, T.c.lockedFg) -- greyed out: not collected
            elseif q then
                local r, g, bl = GetItemQualityColor(q)
                b.name:SetTextColor(r or 1, g or 1, bl or 1)
            else
                T.SetTextColor(b.name, T.c.text)
            end
            local tag = ""
            if info.outfit then
                tag = info.id == NEW_OUTFIT and "Save your look" or "Right-click: delete"
            elseif info.setPieces then
                tag = string.format("%d / %d", info.setCollected or 0, info.setPieces)
            elseif not info.collected and not info.outfit then
                tag = info.web and "Web" or (info.bazaar and "Bazaar" or "Not collected")
            end
            b.tag:SetText(tag)
            b.staged = category and WData.Pending(category) == id
            b.current = category and not b.staged and WData.Current(category) == id
            b.state:SetText(b.staged and "Picked" or (b.current and "Wearing" or ""))
            T.SetTextColor(b.state, b.staged and T.c.added or T.c.accentHi)
            self:PaintTile(b)
            b:Show()
        else
            b.info = nil
            b:Hide()
        end
    end
    for i = COLS * rows + 1, #self.tiles do
        self.tiles[i].info = nil
        self.tiles[i]:Hide()
    end
    T.Shown(self.empty, shown == 0)
    local pages = WData.PageCount()
    local page = math.floor(self.offset * COLS / WData.PAGE) + 1
    self.pageText:SetText(pages > 1 and string.format("Page %d of %d  ·  scroll for more", math.min(page, pages), pages) or "")
end

-- Footer -------------------------------------------------------------------------------------------------------

function WUI:CreateFooter()
    local footer = T.Panel(self.frame, T.c.surface, T.c.border, 1)
    footer:SetPoint("BOTTOMLEFT", 4, 4)
    footer:SetPoint("BOTTOMRIGHT", -4, 4)
    footer:SetHeight(108) -- room for 3 rows of change tags
    self.footer = footer
    self.left:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", 8, GAP)

    local label = T.Text(footer, 12, T.c.muted, T.font.head)
    label:SetPoint("TOPLEFT", 20, -16)
    label:SetText("CHANGES")

    self.apply = T.Button(footer, 96, 40, "Apply", "primary")
    self.apply:SetPoint("RIGHT", -20, 0)
    self.apply:SetScript("OnClick", function() WUI:Apply() end)
    self.undo = T.Button(footer, 80, 40, "Undo", "secondary")
    self.undo:SetPoint("RIGHT", self.apply, "LEFT", -8, 0)
    self.undo:SetScript("OnClick", function()
        WData.ClearAllPending()
        WUI:ClearPreview()
        WUI:MarkDirty()
    end)
    self.undo.tooltipTitle = "Undo"
    self.undo.tooltipText = "Drop every staged change."
    self.saveOutfit = T.Button(footer, 130, 40, "Save as outfit", "secondary")
    self.saveOutfit:SetPoint("RIGHT", self.undo, "LEFT", -8, 0)
    self.saveOutfit:SetScript("OnClick", function() StaticPopup_Show("CONFIRM_SAVE_APPEARANCE_OUTFIT") end)
    self.saveOutfit.tooltipTitle = "Save as outfit"
    self.saveOutfit.tooltipText = "Save your look (with the staged changes) as a named outfit."

    self.reason = T.Text(footer, 11, T.c.removed, T.font.body)
    self.reason:SetPoint("BOTTOMRIGHT", self.footer, "BOTTOMRIGHT", -20, 8)
    self.reason:SetJustifyH("RIGHT")

    -- change tags wrap over up to 3 rows (CHANGE_ROWS); what does not fit goes into a "+N more" tag
    self.changeArea = CreateFrame("Frame", nil, footer)
    self.changeArea:SetPoint("TOPLEFT", footer, "TOPLEFT", 110, -10)
    self.changeArea:SetPoint("BOTTOMRIGHT", self.saveOutfit, "BOTTOMLEFT", -16, -24)
    self.noChanges = T.Text(self.changeArea, 13, T.c.muted, T.font.body)
    self.noChanges:SetPoint("TOPLEFT", 0, -6)
    self.noChanges:SetText("Click a look to show it on your character and pick it  ·  nothing changes until Apply")
    self.changeChips = {}
end

local CHANGE_ROWS, CHANGE_ROW_H = 3, 28

function WUI:ChangeChip(i)
    local c = self.changeChips[i]
    if not c then
        c = T.Chip(self.changeArea, "", 24)
        self.changeChips[i] = c
    end
    return c
end

function WUI:RenderFooter()
    local list = WData.PendingList()
    local previews = self:PreviewList()
    -- one entry per tag: staged changes (cyan) first, then previews (grey)
    local entries = {}
    for _, p in ipairs(list) do
        local info = WData.Info(p.id)
        local category = p.category
        entries[#entries + 1] = { text = WData.CategoryName(category) .. ": " .. (info.setName or info.name or "look"),
            color = T.c.added, tip = "Click to drop this change",
            drop = function() WData.ClearPending(category) end }
    end
    for _, p in ipairs(previews) do
        local category = p.category
        entries[#entries + 1] = { text = "Preview  " .. WData.CategoryName(category) .. ": " .. (p.info.setName or p.info.name or "look"),
            color = T.c.muted, accent = T.c.lockedFg, tip = "Preview only (not collected): click to remove",
            drop = function() WUI:ClearPreview(category) end }
    end

    local maxW = math.max(self.changeArea:GetWidth(), 200)
    local x, row, used, hidden = 0, 1, 0, {}
    local MORE_W = 90 -- room kept on the last row for the "+N more" tag
    for i, e in ipairs(entries) do
        local c = self:ChangeChip(used + 1)
        c.accent, c.fg = e.accent or e.color, e.color
        c:SetText2(e.text .. "   x")
        local w = c:GetWidth()
        if x > 0 and x + w > maxW then
            row, x = row + 1, 0
        end
        local lastRow = row == CHANGE_ROWS
        local needMore = lastRow and i < #entries
        if row > CHANGE_ROWS or (needMore and x + w > maxW - MORE_W) then
            hidden[#hidden + 1] = e
        else
            used = used + 1
            c:SetOn(false)
            c.tooltipTitle, c.tooltipText = e.tip, nil
            c:SetScript("OnClick", function() e.drop() WUI:MarkDirty() end)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", self.changeArea, "TOPLEFT", x, -(row - 1) * CHANGE_ROW_H)
            c:Show()
            x = x + w + 6
        end
    end
    if #hidden > 0 then
        used = used + 1
        local c = self:ChangeChip(used)
        c.accent, c.fg = T.c.border2, T.c.light
        c:SetText2("+" .. #hidden .. " more")
        c:SetOn(false)
        local names = {}
        for _, e in ipairs(hidden) do names[#names + 1] = e.text end
        c.tooltipTitle = "More changes"
        c.tooltipText = table.concat(names, "\n") .. "\n\nRight-click a slot to undo it, or Undo for everything."
        c:SetScript("OnClick", nil)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", self.changeArea, "TOPLEFT", math.min(x, maxW - c:GetWidth()), -(CHANGE_ROWS - 1) * CHANGE_ROW_H)
        c:Show()
    end
    for i = used + 1, #self.changeChips do self.changeChips[i]:Hide() end
    T.Shown(self.noChanges, #entries == 0)

    local has = #list > 0
    local ok, reason = WData.CanApply()
    T.SetButtonEnabled(self.apply, has and ok and true or false)
    T.SetButtonEnabled(self.undo, has or #previews > 0)
    self.reason:SetText((has and not ok and reason) and (_G[reason] or reason) or "")
end

-- Rendering ------------------------------------------------------------------------------------------------------

function WUI:RenderFilterBar(collected, total)
    local s = S()
    local bar = self.bar
    local width = bar:GetWidth()
    local maxW = (width > 100 and width or 700) - 12
    local section = s.section
    local listed = section ~= "outfits"

    for _, b in ipairs(self.sectionButtons) do b:SetOn(b.key == section) end
    local canItems, canSpells = WData.CanSee()
    self.showItems:SetChecked(canItems)
    self.showSpells:SetChecked(canSpells)

    for _, b in ipairs(self.ownButtons) do b:SetOn(s.own == b.key) T.Shown(b, listed) end
    for _, opt in ipairs(SORTS) do
        if opt[1] == s.sort then
            self.sortButton:SetText2("Sort: " .. opt[2])
            self.sortButton:SetWidth(self.sortButton:GetWidth() + 16) -- room for the arrow
        end
    end
    T.Shown(self.sortButton, listed)
    self.sortArrow:ClearAllPoints()
    self.sortArrow:SetPoint("RIGHT", self.sortButton, "RIGHT", -8, 0)
    if not listed then self.sortMenu:Hide() end

    local y = -84
    -- category chips (slots, illusions, incarnation and cosmetic categories)
    local cats = SectionCategories(section)
    local current = self.category
    local used = 0
    local chips = {}
    if #cats > 1 then
        for _, cat in ipairs(cats) do
            used = used + 1
            local c = self.categoryChips[used]
            if not c then
                c = T.Chip(bar, "", 26)
                self.categoryChips[used] = c
            end
            c:SetText2(cat.name)
            c:SetOn(cat.id == current)
            local id = cat.id
            c:SetScript("OnClick", function() WUI:SetCategory(section, id) end)
            chips[#chips + 1] = c
        end
        y = ChipRow(bar, chips, 12, y, maxW)
    end
    for i = used + 1, #self.categoryChips do self.categoryChips[i]:Hide() end

    -- quality and type chips (items only)
    local kind = section == "items" and WData.CategoryKind(current) or nil
    chips = {}
    for _, c in ipairs(self.qualityChips) do
        if kind then
            c:SetOn(s.qual[c.key])
            chips[#chips + 1] = c
        else
            c:Hide()
        end
    end
    if #chips > 0 then y = ChipRow(bar, chips, 12, y, maxW) end
    used = 0
    chips = {}
    if kind and TYPES[kind] then
        self.typeLabel:SetText(kind == "armor" and "ARMOR TYPE" or "WEAPON TYPE")
        self.typeLabel:ClearAllPoints()
        self.typeLabel:SetPoint("TOPLEFT", bar, "TOPLEFT", 14, y - 7)
        self.typeLabel:Show()
        for _, opt in ipairs(TYPES[kind]) do
            used = used + 1
            local c = self.typeChips[used]
            if not c then
                c = T.Chip(bar, "", 26)
                self.typeChips[used] = c
            end
            c:SetText2(opt[2])
            c:SetOn(s.types[opt[1]])
            local key = opt[1]
            c:SetScript("OnClick", function()
                s.types[key] = not s.types[key] or nil
                WUI:Requery()
            end)
            chips[#chips + 1] = c
        end
        y = ChipRow(bar, chips, 110, y, maxW)
    else
        self.typeLabel:Hide()
    end
    for i = used + 1, #self.typeChips do self.typeChips[i]:Hide() end

    self.result:ClearAllPoints()
    self.result:SetPoint("TOPLEFT", bar, "TOPLEFT", 14, y - 4)
    local pages = WData.PageCount()
    self.result:SetText(pages == 0 and "No looks" or (pages == 1 and "1 page of looks" or (pages .. " pages of looks")))
    self.clearAll:ClearAllPoints()
    self.clearAll:SetPoint("LEFT", self.result, "RIGHT", 14, 0)
    T.Shown(self.clearAll, listed and WUI:HasFilters())
    self.collected:ClearAllPoints()
    self.collected:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -14, y - 4)
    self.collected:SetText(total and total > 0 and string.format("Collected %d / %d", collected or 0, total) or "")
    bar:SetHeight(-y + 24)
end

function WUI:RenderCharacter()
    for _, b in ipairs(self.slotButtons) do
        local pending, current = WData.Pending(b.category), WData.Current(b.category)
        local info = (pending or current) and WData.Info(pending or current)
        local icon = info and info.displayID and info.displayType == "APPEARANCE_DISPLAY_TYPE_ITEM" and GetItemIcon(info.displayID)
        if info and info.reset then
            local _, slot = WData.EquippedItem(b.category)
            icon = slot and GetInventoryItemTexture("player", slot)
        end
        if not icon then
            local _, catIcon = C_AppearanceCollection.GetCategoryInfo(b.category)
            icon = catIcon
        end
        b.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        b.icon:SetDesaturated(not (pending or current))
        local selected = S().section == "items" and self.category == b.category
        local previewed = self.previews and self.previews[b.category]
        local border = (pending and T.c.added) or (previewed and T.c.lockedFg) or (selected and T.c.accent) or T.c.border2
        T.Paint(b, selected and T.c.selection or T.c.window, border, 2)
    end
    local previews = self:PreviewList()
    local h = previews[#previews] and previews[#previews].info -- the latest preview names the look
    -- same first-frame guard as the grid: no character until its frame has a real size
    if self.model:GetWidth() < 50 or self.model:GetHeight() < 50 then
        self.model:Hide()
        self.dirty = true
        return
    end
    self.model:Show()
    if h then
        self.mode:SetText("PREVIEW")
        T.SetTextColor(self.mode, T.c.added)
        self.lookName:SetText(#previews > 1 and (#previews .. " looks previewed") or (h.setName or h.name or ""))
    elseif WData.HasPending() then
        self.mode:SetText("YOUR NEW LOOK")
        T.SetTextColor(self.mode, T.c.accentHi)
        self.lookName:SetText("Apply to keep it, Undo to drop it")
    else
        self.mode:SetText("YOUR LOOK")
        T.SetTextColor(self.mode, T.c.muted)
        self.lookName:SetText(WData.CurrentOutfit() or "")
    end
    local infos = {}
    for _, p in ipairs(previews) do infos[#infos + 1] = p.info end
    WModels.ShowCharacter(self.model, infos)
    self.model:SetFacing(self.model.facing) -- SetUnit resets the camera: keep the player's turn and zoom
    self.model:SetPosition(self.model.zoom, 0, 0)
    if self.noteText then
        self.note.text:SetText(self.noteText)
        self.note:Show()
    else
        self.note:Hide()
    end
end

-- Runs the client query for the current section, category and filters, then redraws.
function WUI:Requery()
    if not (self.frame and self.frame:IsShown()) then return end
    if not WData.IsAvailable() then return end
    local s = S()
    if self.search:GetText() ~= s.search then self.search:SetText(s.search) end
    local section = s.section
    local category = CurrentCategory()
    self.category = category
    local filter = {}
    if s.own == "yes" then filter.FILTER_COLLECTED = true elseif s.own == "no" then filter.FILTER_UNCOLLECTED = true end
    local kind = section == "items" and WData.CategoryKind(category) or nil
    if kind then
        for k in pairs(s.qual) do filter[k] = true end
        for _, opt in ipairs(TYPES[kind] or {}) do
            if s.types[opt[1]] then filter[opt[1]] = true end
        end
    end
    if section == "outfits" then filter = {} end
    local collected, total = 0, 0
    if category then
        collected, total = WData.Query(category, section == "outfits" and "" or s.search, filter, { [s.sort] = true })
    end
    self.counts = { collected, total }
    self.offset = 0
    for _, b in ipairs(self.tiles) do b.info = nil end
    self:Refresh()
end

function WUI:Refresh()
    if not (self.frame and self.frame:IsShown()) then return end
    local counts = self.counts or {}
    self:RenderFilterBar(counts[1], counts[2])
    self:FillGrid()
    self:RenderCharacter()
    self:RenderFooter()
end

function WUI:MarkDirty()
    if self.frame and self.frame:IsShown() then self.dirty = true end
end

-- Actions --------------------------------------------------------------------------------------------------------

local DEFAULT_SORT = "SORT_ALPHABETICAL_ASC"

-- Anything that differs from a fresh login: collected filter, quality, type, search or sort.
function WUI.HasFilters()
    local s = S()
    return s.own ~= "all" or next(s.qual) ~= nil or next(s.types) ~= nil or s.search ~= "" or s.sort ~= DEFAULT_SORT
end

function WUI.PaintSortRow(_, row)
    local on = S().sort == row.key
    T.Paint(row, on and T.c.selection or T.c.card, on and T.c.selection or T.c.card, "round")
    T.Shown(row.check, on)
    T.SetTextColor(row.text, on and T.c.bright or T.c.text)
end

function WUI:ToggleSortMenu()
    local menu = self.sortMenu
    if menu:IsShown() then
        menu:Hide()
        return
    end
    menu:ClearAllPoints()
    menu:SetPoint("TOPRIGHT", self.sortButton, "BOTTOMRIGHT", 0, -4)
    for _, row in ipairs(menu.rows) do self:PaintSortRow(row) end
    menu:Show()
end

-- Back to the fresh-login state; the section and slot you are looking at stay.
function WUI:ClearAll()
    local s = S()
    s.own, s.sort, s.search = "all", DEFAULT_SORT, ""
    wipe(s.qual)
    wipe(s.types)
    self.search:SetText("")
    self.search:ClearFocus()
    self.searchAt = nil
    self:Requery()
end

-- The window opened with "Remember filters and search" off: no filters, no search, the first section and category.
function WUI:ResetFilters()
    local s = S()
    s.own, s.sort, s.search, s.section = "all", DEFAULT_SORT, "", "items"
    wipe(s.qual)
    wipe(s.types)
    wipe(s.category)
    if self.search then self.search:SetText("") end
    self.searchAt = nil
end

function WUI:SetSection(key)
    S().section = key
    self:Requery()
end

function WUI:SetCategory(section, categoryID)
    local s = S()
    s.section = section
    s.category[section] = categoryID
    wipe(s.types) -- armor and weapon types differ per slot
    self:Requery()
end

-- Previews: looks you clicked but cannot pick (not collected), one per slot, so several slots can be previewed
-- together for a full look. They stay while you switch slots and sections; Undo, Apply and right-clicking a slot
-- clear them. self.previews = { [categoryID] = info }, self.previewOrder = categories in click order.
function WUI:ClearPreview(category)
    self.previews = self.previews or {}
    self.previewOrder = self.previewOrder or {}
    self.previewNotes = self.previewNotes or {}
    if category then
        self.previews[category], self.previewNotes[category] = nil, nil
        for i = #self.previewOrder, 1, -1 do
            if self.previewOrder[i] == category then table.remove(self.previewOrder, i) end
        end
    else
        wipe(self.previews)
        wipe(self.previewOrder)
        wipe(self.previewNotes)
    end
    -- the note on the model viewer belongs to the latest remaining preview
    local last = self.previewOrder[#self.previewOrder]
    self.noteText = last and self.previewNotes[last] or nil
end

function WUI:ShowPreview(category, info, note)
    self:ClearPreview(category)
    self.previews[category], self.previewNotes[category] = info, note
    self.previewOrder[#self.previewOrder + 1] = category
    self.noteText = note
end

-- Previews in click order, for the character model and the Changes bar.
function WUI:PreviewList()
    local list = {}
    for _, category in ipairs(self.previewOrder or {}) do
        if self.previews[category] then list[#list + 1] = { category = category, info = self.previews[category] } end
    end
    return list
end

function WUI.TileTooltip(_, b)
    local info = b.info
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetText(info.setName or info.name or "", 1, 1, 1)
    if info.outfit then
        GameTooltip:AddLine(info.id == NEW_OUTFIT and "Click: save your look as an outfit"
            or "Click: wear this outfit  ·  right-click: delete", T.c.muted[1], T.c.muted[2], T.c.muted[3])
    elseif info.collected then
        GameTooltip:AddLine("Click: show it on your character and pick it", T.c.muted[1], T.c.muted[2], T.c.muted[3])
    else
        GameTooltip:AddLine("Not collected  ·  click to preview it on your character", T.c.muted[1], T.c.muted[2], T.c.muted[3])
    end
    GameTooltip:Show()
end

function WUI:Pick(info, mouse)
    local s = S()
    if s.section == "outfits" then
        if info.id == NEW_OUTFIT then
            StaticPopup_Show("CONFIRM_SAVE_APPEARANCE_OUTFIT")
        elseif mouse == "RightButton" then
            -- the game's own confirmation; it deletes the outfit on accept
            StaticPopup_Show("CONFIRM_DELETE_APPEARANCE_OUTFIT", info.id, nil, info.id)
        else
            WData.WearOutfit(info.id)
        end
        self:MarkDirty()
        return
    end
    local category = self.category
    if not category then return end
    self.previews = self.previews or {}
    self.previewOrder = self.previewOrder or {}
    if WData.Pending(category) == info.id then
        WData.ClearPending(category)
    elseif self.previews[category] == info then
        self:ClearPreview(category) -- clicking a previewed look again removes the preview
    else
        local ok, reason = WData.CanSet(category, info.id)
        if ok then
            WData.SetPending(category, info.id)
            self:ClearPreview(category)
        else
            -- previewed on the character (kept with the other slots' previews); the note says why it can't be picked
            local text = (reason == "APPLY_APPEARANCES_NOT_COLLECTED" or not reason)
                and "Not collected yet  ·  preview only"
                or (_G[reason] or reason)
            if WData.Pending(category) then WData.ClearPending(category) end
            self:ShowPreview(category, info, text)
        end
    end
    self:MarkDirty()
end

function WUI:Apply()
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage("You cannot change your look in combat.", 1, 0.3, 0.3)
        return
    end
    WData.Apply()
    self:ClearPreview()
    self:MarkDirty()
end

function WUI.Show() ns.UI:Show("wardrobe") end
function WUI.Toggle() ns.UI:ToggleTab("wardrobe") end
