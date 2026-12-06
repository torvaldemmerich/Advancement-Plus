-- SlotsMenu: drop-down under the header's slot button. Lists specialization slots; click switches, pencil renames.
--
-- Switching casts the slot spell, which only secure buttons may do. Each switchable row gets a secure
-- action button laid over it. Those buttons are parented to UIParent and placed by coordinates, never
-- anchored to our frames: anchoring would make the main window protected, and it could no longer be
-- hidden in combat. The menu never opens in combat and closes when combat starts (PLAYER_REGEN_DISABLED
-- runs before the lockdown), so the secure buttons are only shown, moved and changed out of combat.
local _, ns = ...
local T = ns.Theme
local Slots = ns.Slots
local SlotsMenu = {}
ns.SlotsMenu = SlotsMenu

local WIDTH, ROW_H, PAD, RENAME_W = 340, 40, 8, 36
local MenuMixin = {}

function SlotsMenu.Create(parent)
    local self = setmetatable({}, { __index = MenuMixin })
    local p = T.Popover(parent, WIDTH)
    self.frame = p

    local title = T.Text(p, 11, T.c.light, T.font.bold)
    title:SetPoint("TOPLEFT", PAD + 6, -PAD - 4)
    title:SetText("SPECIALIZATION SLOTS")
    local hint = T.Text(p, 11, T.c.muted, T.font.body)
    hint:SetPoint("TOPRIGHT", -PAD - 6, -PAD - 4)
    hint:SetJustifyH("RIGHT")
    hint:SetText("each slot keeps its own build")

    self.note = T.Text(p, 11, T.c.muted, T.font.body)
    self.note:SetWidth(WIDTH - PAD * 2 - 12)
    self.note:SetJustifyH("LEFT")
    self.rows = {}

    p:SetScript("OnHide", function() self:HideSwitchers() end)
    ns.On("PLAYER_REGEN_DISABLED", function() self:Hide() end)
    return self
end

local function PaintRow(row, hover)
    local data = row.data
    if data.active then
        T.Paint(row, T.c.selection, T.c.accent, "round")
    elseif hover and data.unlocked then
        T.Paint(row, T.c.border2, T.c.border2, "round")
    else
        T.Paint(row, T.c.card, T.c.card, "round")
    end
end

-- Secure button that casts the slot spell. PreClick runs first (insecure, out of combat only):
-- when the switch cannot start it clears the action, else it discards the staged changes.
local function CreateSwitcher(row)
    local s = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    s:SetFrameStrata("TOOLTIP")
    s:RegisterForClicks("LeftButtonUp")
    s:Hide()
    s:SetScript("PreClick", function(btn)
        local reason = Slots.BlockReason(row.data.index)
        if reason then
            btn:SetAttribute("type", nil)
            UIErrorsFrame:AddMessage(reason, 1, 0.3, 0.3)
            return
        end
        btn:SetAttribute("type", "spell")
        if ns.Api.IsPending() then ns.Api.Undo() end
    end)
    s:SetScript("PostClick", function(btn)
        if btn:GetAttribute("type") then
            ns.UI.slotsMenu:Hide()
            ns.UI:MarkDirty()
        end
    end)
    s:SetScript("OnEnter", function() PaintRow(row, true) end)
    s:SetScript("OnLeave", function() PaintRow(row, false) end)
    return s
end

function MenuMixin:AcquireRow(i)
    local row = self.rows[i]
    if row then return row end
    local menu = self
    row = CreateFrame("Frame", nil, self.frame)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", PAD, -(PAD + 22 + (i - 1) * (ROW_H + 2)))
    row:SetPoint("TOPRIGHT", -PAD, -(PAD + 22 + (i - 1) * (ROW_H + 2)))

    row.badge = T.Panel(row, T.c.surface, T.c.border2, 1)
    row.badge:SetSize(28, 28)
    row.badge:SetPoint("LEFT", 6, 0)
    row.roman = T.Text(row.badge, 11, T.c.light, T.font.head)
    row.roman:SetPoint("CENTER", 0, 0)

    row.name = T.Text(row, 13, T.c.text, T.font.bold)
    row.name:SetPoint("TOPLEFT", row.badge, "TOPRIGHT", 10, 0)
    row.name:SetPoint("RIGHT", -40, 0)
    row.sub = T.Text(row, 11, T.c.muted, T.font.body)
    row.sub:SetPoint("BOTTOMLEFT", row.badge, "BOTTOMRIGHT", 10, 0)

    row.rename = T.SmallButton(row, 26, "", "secondary")
    row.rename:SetPoint("RIGHT", -6, 0)
    local pencil = row.rename:CreateTexture(nil, "OVERLAY")
    pencil:SetSize(14, 14)
    pencil:SetPoint("CENTER")
    pencil:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
    row.rename.tooltipTitle = "Rename"
    row.rename.tooltipText = "Names are saved by this addon for this character."
    row.rename:SetScript("OnClick", function() menu:StartRename(row) end)

    -- Enter saves (through focus loss), Escape or closing the menu cancels.
    row.edit = T.EditBox(row, WIDTH - PAD * 2 - 60, 26, "")
    row.edit:SetPoint("LEFT", row.badge, "RIGHT", 8, 0)
    row.edit:SetMaxLetters(36)
    row.edit:Hide()
    row.edit:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
    row.edit:SetScript("OnEscapePressed", function(e)
        e.cancelled = true
        e:ClearFocus()
    end)
    row.edit:HookScript("OnEditFocusLost", function(e)
        if not e.cancelled then Slots.Rename(row.data.index, e:GetText()) end
        e.cancelled = nil
        e:Hide()
        if menu.frame:IsShown() then menu:Render() end
        ns.UI:MarkDirty()
    end)

    row.switcher = CreateSwitcher(row)
    self.rows[i] = row
    return row
end

function MenuMixin.StartRename(_, row)
    row.switcher:Hide()
    row.name:Hide()
    row.sub:Hide()
    row.rename:Hide()
    row.edit:SetText(row.data.name)
    row.edit:Show()
    row.edit:SetFocus()
    row.edit:HighlightText()
end

-- Lay the secure button over the row (minus the rename button), in UIParent coordinates.
local function PlaceSwitcher(row)
    local s = row.switcher
    if InCombatLockdown() then return end
    local data = row.data
    if not (data.unlocked and not data.active and not row.edit:IsShown()) then
        s:Hide()
        return
    end
    local left, bottom = row:GetLeft(), row:GetBottom()
    if not left then
        s:Hide()
        return
    end
    s:SetScale(row:GetEffectiveScale() / UIParent:GetEffectiveScale())
    s:ClearAllPoints()
    s:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
    s:SetSize(row:GetWidth() - RENAME_W, row:GetHeight())
    s:SetAttribute("type", "spell")
    s:SetAttribute("spell", Slots.SpellName(data.index))
    s:Show()
end

function MenuMixin:Render()
    local rows, total = Slots.List()
    local specName = ns.UI.model and ns.UI.model.spec and ns.UI.model.spec.Name
    local unlocked = 0
    for i, data in ipairs(rows) do
        local row = self:AcquireRow(i)
        row.data = data
        if data.unlocked then unlocked = unlocked + 1 end
        row.roman:SetText(Slots.ROMAN[data.index] or data.index)
        local ring = data.active and T.c.accent or (data.unlocked and T.c.border2 or T.c.border)
        row.badge:SetBackdropBorderColor(ring[1], ring[2], ring[3], 1)
        T.SetTextColor(row.roman, data.active and T.c.accentHi or (data.unlocked and T.c.light or T.c.lockedFg))
        row.name:SetText(data.name)
        if data.active then
            row.sub:SetText("Active" .. (specName and ("  ·  " .. specName) or ""))
            T.SetTextColor(row.sub, T.c.available)
        elseif data.unlocked then
            row.sub:SetText("Click to switch to this slot")
            T.SetTextColor(row.sub, T.c.muted)
        else
            row.sub:SetText("Not unlocked yet")
            T.SetTextColor(row.sub, T.c.lockedFg)
        end
        local editing = row.edit:IsShown()
        T.Shown(row.name, not editing)
        T.Shown(row.sub, not editing)
        T.Shown(row.rename, data.unlocked and not editing)
        row:SetAlpha(data.unlocked and 1 or 0.55)
        PaintRow(row, false)
        row:Show()
    end
    for i = #rows + 1, #self.rows do
        self.rows[i]:Hide()
        self.rows[i].switcher:Hide()
    end

    local listBottom = PAD + 22 + #rows * (ROW_H + 2)
    self.note:ClearAllPoints()
    self.note:SetPoint("TOPLEFT", PAD + 6, -(listBottom + 6))
    local more = total - unlocked
    self.note:SetText("Switching casts the slot's spell, so stand still. Staged changes are discarded."
        .. (more > 0 and string.format(" %d more slot%s can be unlocked in game.", more, more == 1 and "" or "s") or ""))
    self.frame:SetHeight(listBottom + 12 + self.note:GetStringHeight() + PAD)

    -- Positions are only known once the frame is laid out: place the secure buttons after this frame.
    self.frame:SetScript("OnUpdate", function(f)
        f:SetScript("OnUpdate", nil)
        for i = 1, #rows do PlaceSwitcher(self.rows[i]) end
    end)
end

function MenuMixin:Toggle(anchor)
    if self.frame:IsShown() then
        self:Hide()
        return
    end
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage("You cannot switch specializations in combat.", 1, 0.3, 0.3)
        return
    end
    self.frame:ClearAllPoints()
    self.frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -6)
    self.frame:Show()
    self:Render()
end

function MenuMixin:HideSwitchers()
    if InCombatLockdown() then return end -- shown only out of combat; PLAYER_REGEN_DISABLED hid them already
    for _, row in ipairs(self.rows) do
        row.switcher:Hide()
    end
end

function MenuMixin:Hide()
    for _, row in ipairs(self.rows) do
        if row.edit:IsShown() then
            row.edit.cancelled = true
            row.edit:ClearFocus()
            row.edit:Hide()
        end
    end
    self:HideSwitchers()
    self.frame:Hide()
end

function MenuMixin:IsShown()
    return self.frame:IsShown()
end
