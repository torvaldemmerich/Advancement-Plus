-- Vanity list: the item area. Two views: a compact two-column list (default) and a dense icon grid.
-- Rows are pooled; the mouse wheel and a thin scroll bar move by whole lines.
local _, ns = ...
local T = ns.Theme
local VData = ns.VanityData
local VList = {}
ns.VanityList = VList

local TOKEN_ICON = "Interface\\Icons\\Spell_Shadow_Teleport"   -- the icon the game's window uses for Bazaar Tokens
local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
local LIST_H, LIST_GAP, COLS_LIST = 38, 4, 2
local TILE_W, TILE_H, TILE_GAP = 58, 62, 6
local PAD = 10

local ListMixin = {}

local QualityColor = VData.QualityColor

local function OnEnter(btn)
    btn.hover = true
    ListMixin.PaintButton(btn)
    if btn.item then
        GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("item:" .. btn.item.id)
        GameTooltip:AddLine(btn.item.owned and "Double-click: deliver to bags" or "Click to preview",
            T.c.muted[1], T.c.muted[2], T.c.muted[3])
        GameTooltip:AddLine("Right-click: favourite", T.c.muted[1], T.c.muted[2], T.c.muted[3])
        GameTooltip:Show()
    end
end

local function OnLeave(btn)
    btn.hover = false
    ListMixin.PaintButton(btn)
    GameTooltip:Hide()
end

function VList.Create(parent, owner)
    local self = setmetatable({ owner = owner, buttons = {}, offset = 0, view = "list", items = {} }, { __index = ListMixin })
    local f = T.Panel(parent, T.c.surface, T.c.border, "round")
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) self:Scroll(-delta) end)
    f:SetScript("OnSizeChanged", function() self:Layout() end)
    self.frame = f

    self.empty = T.Text(f, 14, T.c.muted, T.font.body)
    self.empty:SetPoint("TOP", 0, -40)
    self.empty:SetText("Nothing matches these filters.")

    local bar = CreateFrame("Slider", nil, f)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(6)
    bar:SetPoint("TOPRIGHT", -4, -PAD)
    bar:SetPoint("BOTTOMRIGHT", -4, PAD)
    bar:SetThumbTexture(T.WHITE)
    local thumb = bar:GetThumbTexture()
    thumb:SetVertexColor(T.c.border2[1], T.c.border2[2], T.c.border2[3], 1)
    thumb:SetSize(6, 40)
    local track = T.Rect(bar, T.c.window, "BACKGROUND")
    track:SetAllPoints()
    bar:SetValueStep(1)
    bar:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        if value ~= self.offset then
            self.offset = value
            self:Fill()
        end
    end)
    self.bar = bar
    return self
end

-- One button style for both views; the view decides which parts show.
function ListMixin:Acquire(i)
    local b = self.buttons[i]
    if b then return b end
    local list = self
    b = CreateFrame("Button", nil, self.frame)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.iconFrame = T.Panel(b, T.c.card, T.c.border2, 1)
    b.icon = b.iconFrame:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.star = b:CreateTexture(nil, "OVERLAY")
    b.star:SetSize(12, 12)
    b.star:SetTexture(STAR)
    b.name = T.Text(b, 12, T.c.text, T.font.bold)
    b.name:SetJustifyH("LEFT")
    b.name:SetHeight(14) -- one line; longer names end in "..."
    b.type = T.Text(b, 10, T.c.muted, T.font.body)
    b.type:SetJustifyH("LEFT")
    b.type:SetHeight(12)
    b.tag = T.Text(b, 11, T.c.text, T.font.bold)
    b.tag:SetJustifyH("RIGHT")
    b.qtag = T.Text(b, 10, T.c.text, T.font.bold) -- "Heirloom" / "Vanity" (list view)
    b.qtag:SetJustifyH("RIGHT")
    b.token = b:CreateTexture(nil, "OVERLAY")
    b.token:SetSize(12, 12)
    b.token:SetTexture(TOKEN_ICON)
    b.token:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", OnLeave)
    b:SetScript("OnClick", function(btn, mouse)
        if not btn.item then return end
        if mouse == "RightButton" then
            list.owner:ToggleFavourite(btn.item)
        else
            list.owner:Select(btn.item)
        end
    end)
    b:SetScript("OnDoubleClick", function(btn)
        if btn.item then list.owner:Deliver(btn.item) end
    end)
    self.buttons[i] = b
    return b
end

function ListMixin.PaintButton(b)
    local item = b.item
    if not item then return end
    local selected = b.selected
    local bg = selected and T.c.learnedBg or T.c.window
    local border = selected and T.c.accent or (b.hover and T.c.accentHi or T.c.border)
    T.Paint(b, bg, border, 1)
end

function ListMixin:SetView(view)
    self.view = view
    self.offset = 0
    self:Layout()
end

function ListMixin:Geometry()
    local w = self.frame:GetWidth() - PAD * 2 - 12
    local h = self.frame:GetHeight() - PAD * 2
    if self.view == "grid" then
        local cols = math.max(1, math.floor((w + TILE_GAP) / (TILE_W + TILE_GAP)))
        local lines = math.max(1, math.floor((h + TILE_GAP) / (TILE_H + TILE_GAP)))
        local tileW = math.floor((w - (cols - 1) * TILE_GAP) / cols)
        return cols, lines, tileW, TILE_H, TILE_GAP
    end
    local lines = math.max(1, math.floor((h + LIST_GAP) / (LIST_H + LIST_GAP)))
    local colW = math.floor((w - (COLS_LIST - 1) * 8) / COLS_LIST)
    return COLS_LIST, lines, colW, LIST_H, LIST_GAP
end

function ListMixin:SetItems(items, selected)
    self.items = items
    self.selected = selected
    self:Layout()
end

function ListMixin:Layout()
    local cols, lines = self:Geometry()
    local totalLines = math.ceil(#self.items / cols)
    local maxOffset = math.max(0, totalLines - lines)
    self.offset = math.min(self.offset, maxOffset)
    self.bar:SetMinMaxValues(0, maxOffset)
    self.bar:SetValue(self.offset)
    T.Shown(self.bar, maxOffset > 0)
    self:Fill()
end

function ListMixin:Scroll(lines)
    local _, maxOffset = self.bar:GetMinMaxValues()
    self.offset = math.max(0, math.min(maxOffset, self.offset + lines))
    self.bar:SetValue(self.offset)
    self:Fill()
end

-- Scroll so that an item is visible (after a selection from elsewhere).
function ListMixin:Reveal(item)
    local cols, lines = self:Geometry()
    for i, it in ipairs(self.items) do
        if it == item then
            local line = math.floor((i - 1) / cols)
            if line < self.offset or line >= self.offset + lines then
                self.offset = math.max(0, line - math.floor(lines / 2))
                self:Layout()
            end
            return
        end
    end
end

function ListMixin:Fill()
    local cols, lines, cellW, cellH, gap = self:Geometry()
    local grid = self.view == "grid"
    local tokens = VData.Tokens()
    local first = self.offset * cols + 1
    local shown = 0
    for slot = 1, cols * lines do
        local item = self.items[first + slot - 1]
        local b = self:Acquire(slot)
        if item then
            shown = shown + 1
            local col, line = (slot - 1) % cols, math.floor((slot - 1) / cols)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self.frame, "TOPLEFT", PAD + col * (cellW + (grid and gap or 8)), -(PAD + line * (cellH + gap)))
            b:SetSize(cellW, cellH)
            b.item = item
            b.selected = item == self.selected
            self:FillButton(b, item, grid, tokens)
            self.PaintButton(b)
            b:Show()
        else
            b.item = nil
            b:Hide()
        end
    end
    for i = cols * lines + 1, #self.buttons do
        self.buttons[i].item = nil
        self.buttons[i]:Hide()
    end
    T.Shown(self.empty, #self.items == 0)
end

function ListMixin.FillButton(_, b, item, grid, tokens)
    local q = QualityColor(item.quality)
    b.icon:SetTexture(item.icon)
    b.icon:SetDesaturated(not item.owned)
    b.icon:SetAlpha(item.owned and 1 or 0.75)
    b.iconFrame:SetBackdropBorderColor(q[1], q[2], q[3], 1)
    T.Shown(b.star, VData.IsFavourite(item.id))

    -- tag: Owned / price (red when short of tokens) / Not sold
    local tagText, tagColor, showToken
    if item.owned then
        tagText, tagColor = "Owned", T.c.available
    elseif item.price > 0 then
        tagText, tagColor, showToken = BreakUpLargeNumbers and BreakUpLargeNumbers(item.price) or tostring(item.price),
            item.price <= tokens and T.c.text or T.c.removed, true
    else
        tagText, tagColor = "Not sold", T.c.muted
    end
    b.tag:SetText(tagText)
    T.SetTextColor(b.tag, tagColor)
    T.Shown(b.token, showToken)

    b.iconFrame:ClearAllPoints()
    b.tag:ClearAllPoints()
    b.token:ClearAllPoints()
    b.star:ClearAllPoints()
    if grid then
        b.iconFrame:SetSize(36, 36)
        b.iconFrame:SetPoint("TOP", 0, -5)
        b.tag:SetPoint("BOTTOM", showToken and 6 or 0, 5)
        b.tag:SetJustifyH("CENTER")
        T.SetFont(b.tag, T.font.bold, 10)
        b.token:SetSize(10, 10)
        b.token:SetPoint("RIGHT", b.tag, "LEFT", -2, 0)
        b.star:SetPoint("TOPLEFT", 3, -3)
        b.name:Hide()
        b.type:Hide()
        b.qtag:Hide()
    else
        b.iconFrame:SetSize(28, 28)
        b.iconFrame:SetPoint("LEFT", 20, 0)
        b.star:SetPoint("LEFT", 4, 0)
        b.tag:SetPoint("RIGHT", -10, 0)
        b.tag:SetJustifyH("RIGHT")
        T.SetFont(b.tag, T.font.bold, 11)
        b.token:SetSize(12, 12)
        b.token:SetPoint("RIGHT", b.tag, "LEFT", -4, 0)
        -- quality tag left of the price (or of "Owned" / "Not sold")
        local qtag, qcol = VData.QualityTag(item)
        b.qtag:ClearAllPoints()
        b.qtag:SetPoint("RIGHT", showToken and b.token or b.tag, "LEFT", -10, 0)
        b.qtag:SetText(qtag or "")
        if qcol then b.qtag:SetTextColor(qcol[1], qcol[2], qcol[3]) end
        T.Shown(b.qtag, qtag ~= nil)
        local nameRight = qtag and b.qtag or b.tag
        b.name:ClearAllPoints()
        b.name:SetPoint("TOPLEFT", b.iconFrame, "TOPRIGHT", 8, 0)
        b.name:SetPoint("RIGHT", nameRight, "LEFT", qtag and -10 or -24, 0)
        b.name:SetText(item.name)
        b.name:SetTextColor(q[1], q[2], q[3])
        b.name:SetAlpha(item.owned and 1 or 0.8)
        b.type:ClearAllPoints()
        b.type:SetPoint("BOTTOMLEFT", b.iconFrame, "BOTTOMRIGHT", 8, 0)
        b.type:SetPoint("RIGHT", nameRight, "LEFT", qtag and -10 or -24, 0)
        b.type:SetText(VData.TypeText(item))
        b.name:Show()
        b.type:Show()
    end
end
