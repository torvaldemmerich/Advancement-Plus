-- Frame: the main window. Owns the view (talents / specs), refresh scheduling and user actions.
local _, ns = ...
local T = ns.Theme
local Api = ns.Api
local UI = {}
ns.UI = UI

local HEADER_H, GAP, MIN_W = 60, 20, 1180

local REFRESH_EVENTS = {
    "CHARACTER_ADVANCEMENT_PENDING_BUILD_UPDATED",
    "CHARACTER_ADVANCEMENT_ENTRY_PATCHED",
    "ASCENSION_KNOWN_ENTRIES_UPDATED",
    "ASCENSION_KNOWN_ENTRY_UPDATED",
    "ASCENSION_KNOWN_ENTRY_REMOVED",
    "ASCENSION_CA_SPECIALIZATION_ACTIVE_ID_CHANGED",
    "LEARNED_SPELL_IN_TAB",
    "PLAYER_LEVEL_UP",
    "BAG_UPDATE",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
}

local function Chip(parent, label, tooltip)
    local f = T.Panel(parent, T.c.window, T.c.border2, "round")
    f:SetSize(150, 32)
    f.label = T.Text(f, 12, T.c.muted, T.font.body)
    f.label:SetPoint("LEFT", 12, 0)
    f.label:SetText(label)
    f.value = T.Text(f, 15, T.c.text, T.font.bold)
    f.value:SetPoint("LEFT", f.label, "RIGHT", 8, 0)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(label, 1, 1, 1)
        GameTooltip:AddLine(tooltip, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
end

function UI:Create()
    if self.frame then return end
    local f = CreateFrame("Frame", "AdvancementPlusFrame", UIParent)
    T.Paint(f, T.c.window, T.c.border2, "round")
    f:SetSize(1140, 760)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:Hide()
    tinsert(UISpecialFrames, "AdvancementPlusFrame") -- ESC closes it
    self.frame = f

    -- Arcane frame: a second, fainter accent outline a few pixels outside the window
    local outline = CreateFrame("Frame", nil, f)
    outline:SetPoint("TOPLEFT", -4, 4)
    outline:SetPoint("BOTTOMRIGHT", 4, -4)
    outline:SetBackdrop({ edgeFile = T.WHITE, edgeSize = 1 })
    outline:SetBackdropBorderColor(T.c.accent[1], T.c.accent[2], T.c.accent[3], 0.18)
    outline:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))

    -- One window, two pages (Talents, Vanity) switched by the tabs under the window, like the game's window.
    local page = CreateFrame("Frame", nil, f)
    page:SetAllPoints(f)
    self.talentPage = page

    -- Header
    local header = T.Panel(page, T.c.surface, T.c.border, 1)
    header:SetPoint("TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", -4, -4)
    header:SetHeight(HEADER_H)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() UI:StartDrag() end)
    header:SetScript("OnDragStop", function() UI:StopDrag() end)
    self.header = header

    local iconFrame = T.Panel(header, T.c.selection, T.c.accent, 1)
    iconFrame:SetSize(36, 36)
    iconFrame:SetPoint("LEFT", 20, 0)
    self.icon = iconFrame:CreateTexture(nil, "ARTWORK")
    self.icon:SetPoint("TOPLEFT", 2, -2)
    self.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    self.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    self.className = T.Text(header, 20, T.c.text, T.font.head)
    self.className:SetPoint("LEFT", iconFrame, "RIGHT", 12, 0)

    -- Specialization slots (the game's "Specialization I-XX"): each keeps its own build.
    self.slotButton = T.Button(header, 190, 36, "", "accent")
    self.slotButton:SetPoint("LEFT", self.className, "RIGHT", 14, 0)
    T.AddArrow(self.slotButton)
    self.slotButton:SetScript("OnClick", function(b) UI.slotsMenu:Toggle(b) end)
    self.slotButton.tooltipTitle = "Specialization slots"
    self.slotButton.tooltipText = "Each slot keeps its own build. Click to switch slots or rename them."

    self.specButton = T.Button(header, 180, 36, "", "secondary")
    self.specButton:SetPoint("LEFT", self.slotButton, "RIGHT", 8, 0)
    T.AddArrow(self.specButton)
    self.specButton:SetScript("OnClick", function() UI:ToggleSpecs() end)
    self.specButton.tooltipTitle = "Specializations"
    self.specButton.tooltipText = "View or switch your specialization."

    self.levelText = T.Text(header, 13, T.c.muted, T.font.body)
    self.levelText:SetPoint("LEFT", self.specButton, "RIGHT", 14, 0)

    self.close = T.Button(header, 36, 36, "X", "secondary")
    self.close:SetPoint("RIGHT", -20, 0)
    self.close:SetScript("OnClick", function() f:Hide() end)
    self.close.tooltipTitle = "Close"

    local settings = self:SettingsButton(header, self.close)
    self.classicButton = T.Button(header, 76, 36, "Classic", "secondary")
    self.classicButton:SetPoint("RIGHT", settings, "LEFT", -8, 0)
    self.classicButton:SetScript("OnClick", function() UI:OpenClassic() end)
    self.classicButton.tooltipTitle = "Default window"
    self.classicButton.tooltipText = "Open the default Character Advancement window."

    self.importButton = T.Button(header, 76, 36, "Import", "secondary")
    self.importButton:SetPoint("RIGHT", self.classicButton, "LEFT", -8, 0)
    self.importButton:SetScript("OnClick", function() StaticPopup_Show("COAPLANNER_IMPORT") end)
    self.importButton.tooltipTitle = "Import a coa-core.org link"

    self.shareButton = T.Button(header, 84, 36, "Share", "accent")
    self.shareButton:SetPoint("RIGHT", self.importButton, "LEFT", -8, 0)
    self.shareButton:SetScript("OnClick", function() UI:Share() end)
    self.shareButton:SetScript("OnUpdate", function(b, elapsed)
        if b.resetIn then
            b.resetIn = b.resetIn - elapsed
            if b.resetIn <= 0 then
                b.resetIn = nil
                b.label:SetText("Share")
                b.style = "accent"
                b:Repaint()
            end
        end
    end)
    self.shareButton.tooltipTitle = "Share to coa-core.org"
    self.shareButton.tooltipText = "Copy a coa-core.org calculator link of the build shown (staged changes included) to the clipboard."


    -- Toolbar (search), share strip, body, footer
    self.toolbar = ns.Toolbar.Create(page)
    self.toolbar.frame:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    self.toolbar.frame:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -4)
    self.slotsMenu = ns.SlotsMenu.Create(page)

    -- Point chips sit on the right of the toolbar row.
    local bar = self.toolbar.frame
    self.specChip = Chip(bar, "Spec points",
        "Talent points for your specialization tree (the game calls them Talent Essence). Spent / available at your level.")
    self.specChip:SetPoint("RIGHT", bar, "RIGHT", -20, 0)
    self.classChip = Chip(bar, "Class points",
        "Talent points for your class tree (the game calls them Ability Essence). Spent / available at your level.")
    self.classChip:SetPoint("RIGHT", self.specChip, "LEFT", -8, 0)

    self.share = ns.SharePopup.Create(page)
    self.share.frame:SetPoint("TOPLEFT", self.toolbar.frame, "BOTTOMLEFT")
    self.share.frame:SetPoint("TOPRIGHT", self.toolbar.frame, "BOTTOMRIGHT")

    self.body = CreateFrame("Frame", nil, page)
    self.classTree = ns.Tree.Create(self.body)
    self.specTree = ns.Tree.Create(self.body)
    self.specView = ns.SpecView.Create(self.body)
    self.specView.frame:SetAllPoints(self.body)

    self.footer = ns.Footer.Create(page)
    self.footer.frame:SetPoint("BOTTOMLEFT", 4, 4)
    self.footer.frame:SetPoint("BOTTOMRIGHT", -4, 4)

    self.message = T.Text(self.body, 16, T.c.muted, T.font.body)
    self.message:SetPoint("CENTER")

    -- Vanity page and the tabs
    self.vanityPage = ns.VanityUI:Create(f)
    self.wardrobePage = ns.WardrobeUI:Create(f)
    self:CreateTabs()

    f:SetScript("OnShow", function()
        UI.view = Api.IsAvailable() and Api.ActiveSpecID() and "talents" or "specs"
        UI.flashPoints = true -- the next talent render flashes the trees with points left
        if ns.db and not ns.db.rememberFilters then UI:ResetFilters() end
        UI:SetTab(UI.tab or (ns.db and ns.db.tab) or "talents")
        PlaySound("igCharacterInfoOpen")
    end)
    f:SetScript("OnHide", function()
        if UI.settings then UI.settings:Hide() end
        UI.share:Close()
        UI.slotsMenu:Hide()
        PlaySound("igCharacterInfoClose")
        if not UI.suppressUnsaved and Api.IsAvailable() and Api.IsPending() then
            StaticPopup_Show("COAPLANNER_UNSAVED")
        end
        UI.suppressUnsaved = nil
    end)
    f:SetScript("OnUpdate", function()
        if UI.dirty and UI.tab == "talents" then
            UI.dirty = false
            UI:Render()
        end
    end)

    for _, event in ipairs(REFRESH_EVENTS) do
        ns.On(event, function() UI:MarkDirty() end)
    end
    ns.On("CHARACTER_ADVANCEMENT_UPDATE_ENTRIES_RESULT", function(_, success, reason)
        if success then
            ns.Print("Talent changes applied.")
        elseif reason then
            ns.Print("The server refused the changes: " .. tostring(_G[reason] or reason))
        end
        UI:MarkDirty()
    end)

    self:ApplyScale()
    self:RestorePosition()
end

function UI:RestorePosition()
    local f = self.frame
    f:ClearAllPoints()
    local p = ns.db and ns.db.point
    if p then
        f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    end
end

function UI:ApplyScale()
    if self.slotsMenu then self.slotsMenu:Hide() end
    if self.frame then
        local f, scale = self.frame, ns.db and ns.db.scale or 0.9
        local old, cx, cy = f:GetScale(), f:GetCenter()
        f:SetScale(scale)
        if cx and f:IsShown() and math.abs(old - scale) > 0.001 then
            -- keep the window's centre where it was (offsets are in the window's own, scaled units)
            local x, y = cx * old / scale, cy * old / scale
            f:ClearAllPoints()
            f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
            if ns.db then ns.db.point = { "CENTER", "BOTTOMLEFT", x, y } end
        end
        self:UpdateSettings()
    end
end

function UI:MarkDirty()
    if self.frame and self.frame:IsShown() then
        self.dirty = true
    end
end

function UI:Refresh()
    self.dirty = false
    self:Render()
end

function UI:Render()
    local model = ns.State.Build()
    self.model = model
    local f = self.frame

    if not model.ok then
        self.message:SetText(model.error or "Talent data is not available yet.")
        self.message:Show()
        self.classTree.frame:Hide()
        self.specTree.frame:Hide()
        self.specView.frame:Hide()
        return
    end
    self.message:Hide()
    if not model.specTree then
        self.view = "specs"
    end

    -- Header
    local spec = model.spec
    self.icon:SetTexture("Interface\\Icons\\" .. (spec and spec.SpecFilename or "INV_Misc_QuestionMark"))
    local first = model.class.nodes[1]
    self.className:SetText((first and first.entry.Class) or model.classToken)
    local Slots = ns.Slots
    if Slots.IsAvailable() then
        self.slotButton.label:SetText(Slots.Name(Slots.Active() or 1))
        self.slotButton:SetWidth(math.min(math.max(self.slotButton.label:GetStringWidth() + 48, 150), 260))
        self.slotButton:Show()
        self.specButton:SetPoint("LEFT", self.slotButton, "RIGHT", 8, 0)
        if self.slotsMenu:IsShown() then self.slotsMenu:Render() end
    else
        self.slotButton:Hide()
        self.specButton:SetPoint("LEFT", self.className, "RIGHT", 14, 0)
    end
    self.specButton.label:SetText(self.view == "specs" and "Back to talents" or (spec and spec.Name or "Choose a spec"))
    T.Shown(self.specButton.arrow, self.view ~= "specs")
    self.specButton:Repaint()
    self.levelText:SetText("Level " .. (model.level or "?"))
    self:SetChip(self.classChip, model.class)
    self:SetChip(self.specChip, model.specTree)
    self:UpdateTalentsTab()

    local url = ns.Share.BuildUrl(model)
    self.share:Update(url)
    T.SetButtonEnabled(self.shareButton, url ~= nil)
    T.SetButtonEnabled(self.importButton, model.specTree ~= nil)

    -- Body layout
    local talents = self.view ~= "specs"
    local query = talents and ns.Search.Normalize(self.search) or nil
    local cw, ch = self.classTree:Render(model.class, "CLASS  ·  " .. string.upper(self.className:GetText() or ""), query)
    local hits = self.classTree.hits
    local sw, sh = 0, 0
    if model.specTree then
        sw, sh = self.specTree:Render(model.specTree, "SPEC  ·  " .. string.upper(spec and spec.Name or ""), query)
        hits = hits + self.specTree.hits
    end
    self.toolbar:Render(talents, query, hits)
    if self.flashPoints and talents and self.tab == "talents" then
        self.flashPoints = nil
        for _, tree in ipairs({ self.classTree, model.specTree and self.specTree }) do
            if tree and (tree.left or 0) > 0 then tree:Flash() end
        end
    end
    local bodyW = cw + (sw > 0 and (GAP + sw) or 0)
    local bodyH = math.max(ch, sh, 520)
    local top = 4 + HEADER_H + 4 + ns.Toolbar.HEIGHT + (self.share:IsOpen() and self.share.frame:GetHeight() or 0) + GAP

    self.body:ClearAllPoints()
    self.body:SetPoint("TOPLEFT", f, "TOPLEFT", GAP, -top)
    self.body:SetSize(math.max(bodyW, MIN_W), bodyH)
    self.talentSize = { math.max(bodyW, MIN_W) + GAP * 2, top + bodyH + GAP + self.footer.frame:GetHeight() + 4 }
    self:ApplySize()

    self.classTree.frame:ClearAllPoints()
    self.classTree.frame:SetPoint("TOPLEFT", self.body, "TOPLEFT", math.max(0, (math.max(bodyW, MIN_W) - bodyW) / 2), 0)
    self.specTree.frame:ClearAllPoints()
    self.specTree.frame:SetPoint("TOPLEFT", self.classTree.frame, "TOPRIGHT", GAP, 0)

    T.Shown(self.classTree.frame, talents)
    T.Shown(self.specTree.frame, talents and model.specTree ~= nil)
    T.Shown(self.specView.frame, not talents)
    if not talents then
        -- pass the size: on the first show the frame's own size is not laid out yet
        self.specView:Render(model, math.max(bodyW, MIN_W), bodyH)
    end

    self.footer:Render(model)
    T.Shown(self.footer.frame, talents)
end

function UI.SetChip(_, chip, tree)
    if not tree then
        chip.value:SetText("-")
        return
    end
    local left = (tree.total or 0) - (tree.spent or 0)
    if left > 0 then -- unspent points: a filled mint pill
        chip.value:SetText(string.format("%d to spend", left))
        T.Paint(chip, T.c.accent, T.c.accentHi, "round")
        T.SetTextColor(chip.label, T.c.onAccent)
        T.SetTextColor(chip.value, T.c.onAccent)
    else
        chip.value:SetText(string.format("%d / %d", tree.spent or 0, tree.total or 0))
        T.Paint(chip, T.c.window, T.c.border2, "round")
        T.SetTextColor(chip.label, T.c.muted)
        T.SetTextColor(chip.value, T.c.text)
    end
    chip:SetWidth(chip.label:GetStringWidth() + chip.value:GetStringWidth() + 34)
end

-- Window, tabs ----------------------------------------------------------------

local VANITY_MIN_H = 760
local WARDROBE_MIN_H = 820 -- 3 rows of looks above the 3-row Changes bar

-- Both pages share the window: its width follows the talent trees; the Vanity page needs a minimum height.
function UI:ApplySize()
    local size = self.talentSize
    if not size then return end
    local h = size[2]
    if self.tab == "vanity" then h = math.max(h, VANITY_MIN_H) end
    if self.tab == "wardrobe" then h = math.max(h, WARDROBE_MIN_H) end
    self.frame:SetSize(size[1], h)
end

function UI:StartDrag()
    self.slotsMenu:Hide() -- its secure buttons are placed by coordinates and would not follow the window
    self.frame:StartMoving()
end

function UI:StopDrag()
    local f = self.frame
    f:StopMovingOrSizing()
    local point, _, relativePoint, x, y = f:GetPoint()
    ns.db.point = { point, relativePoint, x, y }
end

local TABS = { { "talents", "Talents" }, { "vanity", "Vanity" }, { "wardrobe", "Wardrobe" } }

function UI:CreateTabs()
    self.tabs = {}
    for i, t in ipairs(TABS) do
        local b = T.Button(self.frame, 110, 32, t[2], "secondary")
        b.font = "head" -- tabs in Cinzel, like bookmarks
        if i == 1 then
            b:SetPoint("TOPLEFT", self.frame, "BOTTOMLEFT", 16, 2)
        else
            b:SetPoint("LEFT", self.tabs[i - 1], "RIGHT", 4, 0)
        end
        b.key = t[1]
        b:SetScript("OnClick", function() UI:SetTab(t[1]) end)
        self.tabs[i] = b
    end

end

-- From the other tabs, the Talents tab shows how many talent points are left to spend.
function UI:UpdateTalentsTab()
    local tab = self.tabs and self.tabs[1]
    if not tab then return end
    local left = 0
    if self.tab ~= "talents" and Api.IsAvailable() then
        local ae, te = Api.Remaining()
        left = ae + te
    end
    tab.label:SetText(left > 0 and string.format("Talents  |cff35eebb%d|r", left) or "Talents")
end

-- One place for every way of switching (settings, welcome screen, /adv replace).
function UI:SetReplaceDefault(on)
    ns.db.replaceDefault = on and true or false
    ns.db.replaceAsked = true
    UI:UpdateReplaceDefault()
    self:UpdateSettings()
end

-- With "Remember filters and search" off, Vanity and Wardrobe start clean each time the window opens.
function UI.ResetFilters(_)
    if ns.VanityUI.ResetFilters then ns.VanityUI:ResetFilters() end
    if ns.WardrobeUI.ResetFilters then ns.WardrobeUI:ResetFilters() end
end

-- Settings ---------------------------------------------------------------------
-- A "Settings" button in each page's header opens one small panel under it.

function UI.SettingsButton(_, header, rightOf)
    local b = T.Button(header, 88, 36, "Settings", "secondary")
    b:SetPoint("RIGHT", rightOf, "LEFT", -8, 0)
    b:SetScript("OnClick", function(btn) UI:ToggleSettings(btn) end)
    b.tooltipTitle = "Settings"
    b.tooltipText = "Talents key, remembered filters, window scale and the welcome screen."
    return b
end

local function Tip(region, title, text)
    region:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        GameTooltip:AddLine(text, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    region:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function UI:CreateSettings()
    local p = T.Panel(self.frame, T.c.surface, T.c.border2, "round")
    p:SetFrameStrata("DIALOG")
    p:SetSize(360, 214)
    p:EnableMouse(true)
    p:Hide()
    self.settings = p

    local title = T.Text(p, 14, T.c.text, T.font.head)
    title:SetPoint("TOPLEFT", 18, -16)
    title:SetText("Settings")

    local replace = T.Check(p, "Open Advancement Plus with the Talents key (N)")
    replace:SetPoint("TOPLEFT", 18, -48)
    replace.onChange = function(on) UI:SetReplaceDefault(on) end
    Tip(replace, "Talents key", "Ticked: N opens this window. Unticked: N opens the default Character Advancement "
        .. "window. /adv replace on|off does the same.")
    self.replaceCheck = replace

    local remember = T.Check(p, "Remember filters and search when reopening")
    remember:SetPoint("TOPLEFT", replace, "BOTTOMLEFT", 0, -12)
    remember.onChange = function(on) ns.db.rememberFilters = on end
    Tip(remember, "Remember filters and search", "Unticked: Vanity and Wardrobe open with no filters and an empty "
        .. "search every time. Favourites, the list or grid view and Hide not sold are always kept.")
    self.rememberCheck = remember

    local scaleLabel = T.Text(p, 11, T.c.light, T.font.body)
    scaleLabel:SetPoint("TOPLEFT", remember, "BOTTOMLEFT", 0, -20)
    scaleLabel:SetText("Window scale")
    -- the window scales only when a drag ends: scaling mid-drag would move the slider under the cursor
    local slider = T.Slider(p, 160, 50, 150, 5)
    slider:SetPoint("LEFT", scaleLabel, "RIGHT", 12, 0)
    local scaleValue = T.Text(p, 11, T.c.light, T.font.bold)
    scaleValue:SetPoint("LEFT", slider, "RIGHT", 10, 0)
    slider.onChange = function(v) scaleValue:SetText(v .. "%") end
    slider.onRelease = function(v)
        if ns.db then ns.db.scale = v / 100 end
        UI:ApplyScale()
    end
    Tip(slider, "Window scale", "Drag or use the mouse wheel. /adv scale 0.9 does the same.")
    self.scaleSlider = slider

    local welcome = T.Button(p, 210, 30, "Show the welcome screen", "secondary")
    welcome.labelSize, welcome.styleFont = 12, nil
    welcome:Repaint()
    welcome:SetPoint("BOTTOMLEFT", 18, 18)
    welcome:SetScript("OnClick", function()
        p:Hide()
        UI:ShowWelcome()
    end)
end

function UI:ToggleSettings(anchor)
    if not self.settings then self:CreateSettings() end
    local p = self.settings
    if p:IsShown() and p.anchor == anchor then
        p:Hide()
        return
    end
    p.anchor = anchor
    p:ClearAllPoints()
    p:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
    self:UpdateSettings()
    p:Show()
end

function UI:UpdateSettings()
    if not (self.settings and ns.db) then return end
    self.replaceCheck:SetChecked(ns.db.replaceDefault)
    self.rememberCheck:SetChecked(ns.db.rememberFilters)
    self.scaleSlider:SetValue(math.floor((ns.db.scale or 0.9) * 100 + 0.5))
end

function UI:SetTab(tab)
    if self.settings then self.settings:Hide() end
    if tab == "vanity" and not ns.VanityData.IsAvailable() then tab = "talents" end
    if tab == "wardrobe" and not ns.WardrobeData.IsAvailable() then tab = "talents" end
    if tab ~= "vanity" and tab ~= "wardrobe" then tab = "talents" end
    self.tab = tab
    if ns.db then ns.db.tab = tab end
    for _, b in ipairs(self.tabs) do
        b.style = (b.key == tab) and "accent" or "secondary"
        b:Repaint()
    end
    self:UpdateTalentsTab()
    if tab == "talents" then
        self.vanityPage:Hide()
        self.wardrobePage:Hide()
        self.talentPage:Show()
        self:Refresh()
    else
        self.slotsMenu:Hide()
        self.talentPage:Hide()
        if not self.talentSize then self:Render() end -- the window size comes from the talent layout
        self:ApplySize()
        T.Shown(self.vanityPage, tab == "vanity")
        T.Shown(self.wardrobePage, tab == "wardrobe")
    end
end

-- Actions ------------------------------------------------------------------

local function CombatBlocked()
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage("You cannot change talents in combat.", 1, 0.3, 0.3)
        return true
    end
    return false
end

function UI:OnNodeClick(node, button)
    if CombatBlocked() then return end
    if IsModifiedClick("CHATLINK") and node.spells[1] then
        local link = GetSpellLink(node.spells[math.max(node.plan, 1)] or node.spells[1])
        if link and ChatEdit_InsertLink(link) then return end
    end
    if button == "RightButton" then
        if Api.Remove(node.id) then PlaySound("igMainMenuOptionCheckBoxOff") end
    else
        if Api.Add(node.id) then PlaySound("igMainMenuOptionCheckBoxOn") end
    end
    self:MarkDirty()
end

function UI:Reset(which)
    if CombatBlocked() then return end
    local model = self.model
    if not (model and model.ok) then return end
    if which == "class" then
        Api.ResetTab(model.classToken, Api.CLASS_TAB)
    elseif which == "spec" and model.specToken then
        Api.ResetTab(model.classToken, model.specToken)
    else
        Api.ResetAll()
    end
    self:MarkDirty()
end

function UI:Undo()
    Api.Undo()
    self:MarkDirty()
end

function UI:Apply()
    if CombatBlocked() then return end
    Api.Apply()
    self:MarkDirty()
end

function UI:SwitchSpec(specID)
    if CombatBlocked() then return end
    if Api.IsPending() then
        Api.Undo()
    end
    Api.SwitchSpec(specID)
    self.view = "talents"
    self:MarkDirty()
end

function UI:SetSearch(text)
    self.search = text
    self:MarkDirty()
end

function UI:Import(text)
    if self.model and self.model.ok then
        ns.Share.Import(text, self.model)
    end
end

-- Copy the link; the button says "Copied!" for two seconds. Without a clipboard API, show the link strip.
function UI:Share()
    local url = ns.Share.BuildUrl(self.model)
    if not url then return end
    if ns.Share.Copy(url) then
        local b = self.shareButton
        b.label:SetText("Copied!")
        b.style = "primary"
        b.resetIn = 2
        b:Repaint()
        PlaySound("igMainMenuOptionCheckBoxOn")
    else
        if self.share:IsOpen() then
            self.share:Close()
        else
            self.share:Open(url)
        end
        self:Refresh()
    end
end

function UI:ShowTalents()
    self.view = "talents"
    self:Refresh()
end

function UI:ToggleSpecs()
    self.slotsMenu:Hide()
    self.view = (self.view == "specs") and "talents" or "specs"
    self:Refresh()
end

function UI:Show(tab)
    self:Create()
    if tab then self.tab = tab end
    if self.frame:IsShown() then
        if tab then self:SetTab(tab) end
    else
        self.frame:Show()
    end
end

-- Toggle one tab: open on that tab, switch to it, or close when it is already showing.
function UI:ToggleTab(tab)
    self:Create()
    if self.frame:IsShown() and self.tab == tab then
        self.frame:Hide()
    else
        self:Show(tab)
    end
end

function UI:Toggle()
    self:Create()
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self.frame:Show()
    end
end

-- Default window ---------------------------------------------------------------

local originalToggleCollections

function UI:OpenClassic()
    if self.frame and self.frame:IsShown() then
        self.suppressUnsaved = true -- staged changes carry over to the default window
        self.frame:Hide()
    end
    local toggle = originalToggleCollections or ToggleCollections
    if Collections and Collections.GoToTab and Collections.Tabs then
        Collections:GoToTab(Collections.Tabs.CharacterAdvancement)
    elseif toggle then
        toggle()
    end
end

-- Optional: the Talents key / micro button open this window instead of the default one.
function UI.UpdateReplaceDefault()
    if not ToggleCollections then return end
    originalToggleCollections = originalToggleCollections or ToggleCollections
    if ns.db.replaceDefault then
        ToggleCollections = function(...)
            local blocked = (IsCustomClass and IsCustomClass() and UnitLevel("player") < 10)
                or (C_GameMode and Enum.GameMode and C_GameMode:IsGameModeActive(Enum.GameMode.BuildDraft))
            if blocked or (Collections and Collections:IsShown()) then
                return originalToggleCollections(...)
            end
            UI:Toggle()
        end
    else
        ToggleCollections = originalToggleCollections
    end
end

-- First login with the addon: while "replace" is off, offer it once. It counts as asked as soon as it shows, so
-- "Keep the default" (or the dialog being pushed away) never brings it back; the check box under the window stays.
-- Welcome screen ---------------------------------------------------------------
-- Shown once (first login with the addon), and from Settings. Explains how to open it, what it does better than
-- the default window, and where heirlooms come from.

local WELCOME_W = 600
local WELCOME_POINTS = {
    { "Talents", "Talents you can learn glow blue and unspent points are hard to miss. "
        .. "Search by name or tooltip text, see the respec cost before you apply, and share or import coa-core.org builds." },
    { "Vanity", "The whole collection on one screen, with filters you can combine (type, material, Jewelry, Heirloom, "
        .. "I can afford) and a search that reads tooltips (try \"experience\"). Your Bazaar Tokens are always in view." },
    { "Wardrobe", "Your character with every slot around it and a grid of looks to try on. Right-click a slot to "
        .. "undo a change or go back to your item's own look. Nothing changes until you click Apply." },
}

function UI:CreateWelcome()
    local f = CreateFrame("Frame", "AdvancementPlusWelcome", UIParent)
    T.Paint(f, T.c.window, T.c.border2, "round")
    f:SetFrameStrata("DIALOG")
    f:SetWidth(WELCOME_W)
    f:SetPoint("CENTER", 0, 40)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "AdvancementPlusWelcome") -- ESC closes it
    self.welcome = f
    local textW = WELCOME_W - 64
    local blocks = {} -- { region, gap above }

    local title = T.Text(f, 22, T.c.text, T.font.head)
    title:SetText("Welcome to |cff35eebbAdvancement Plus|r")
    blocks[#blocks + 1] = { title, 0 }
    local sub = T.Text(f, 13, T.c.light, T.font.body)
    sub:SetWidth(textW)
    sub:SetText("A cleaner, faster Character Advancement window for Conquest of Azeroth, with Talents, Vanity and "
        .. "Wardrobe in one place.")
    blocks[#blocks + 1] = { sub, 8 }

    local function Heading(text, color)
        local h = T.Text(f, 12, color or T.c.accentHi, T.font.head)
        h:SetText(text)
        blocks[#blocks + 1] = { h, 22 }
    end
    local function Para(text)
        local t = T.Text(f, 12, T.c.light, T.font.body)
        t:SetWidth(textW)
        t:SetText(text)
        blocks[#blocks + 1] = { t, 6 }
    end

    Heading("HOW TO OPEN IT")
    Para("Type |cfff3f4f5/adv|r, or tick the box below so your Talents key (N) opens it. The tabs under the "
        .. "window switch between Talents, Vanity and Wardrobe, and the Settings button at the top holds the options.")

    Heading("WHAT'S BETTER THAN THE DEFAULT WINDOW")
    for _, point in ipairs(WELCOME_POINTS) do
        local row = CreateFrame("Frame", nil, f)
        row:SetWidth(textW)
        local label = T.Text(row, 12, T.c.text, T.font.bold)
        label:SetPoint("TOPLEFT", 0, 0)
        label:SetText(point[1])
        local text = T.Text(row, 12, T.c.light, T.font.body)
        text:SetPoint("TOPLEFT", 84, 0)
        text:SetWidth(textW - 84)
        text:SetText(point[2])
        row.text = text
        blocks[#blocks + 1] = { row, 8 }
    end

    Heading("LOOKING FOR HEIRLOOMS?", T.c.added)
    Para("Most heirlooms are bought from vendors in the major cities rather than from the Vanity tab, so look there "
        .. "first. Some also come in Bazaar Tokens caches, such as Tiraxis's Experience Heirloom Cache. The Vanity tab "
        .. "shows which heirlooms exist and which you already own.")

    -- lay the blocks out top to bottom (wrapped text knows its height once it has a width)
    local y = -28
    for _, b in ipairs(blocks) do
        local region, gap = b[1], b[2]
        y = y - gap
        region:SetPoint("TOPLEFT", f, "TOPLEFT", 32, y)
        local fs = region.text or region
        local h = math.max(fs:GetHeight() or 0, fs.GetStringHeight and fs:GetStringHeight() or 0)
        if region.text then region:SetHeight(h) end
        y = y - h
    end

    local check = T.Check(f, "Open Advancement Plus with the Talents key (N)")
    check:SetPoint("TOPLEFT", f, "TOPLEFT", 32, y - 26)
    check.onChange = function(on) UI:SetReplaceDefault(on) end
    f.check = check

    local go = T.Button(f, 150, 40, "Get started", "primary")
    go:SetPoint("TOPRIGHT", f, "TOPRIGHT", -32, y - 16)
    go:SetScript("OnClick", function() f:Hide() end)
    f:SetHeight(-(y - 16 - 40 - 28))
end

function UI:ShowWelcome()
    if not self.welcome then self:CreateWelcome() end
    ns.db.welcomeShown, ns.db.replaceAsked = true, true
    self.welcome.check:SetChecked(ns.db.replaceDefault)
    self.welcome:Show()
end

local function OfferWelcome()
    if ns.db.welcomeShown then return end
    local wait, delay = CreateFrame("Frame"), 4 -- let the login screens and chat settle first
    wait:SetScript("OnUpdate", function(self, elapsed)
        delay = delay - elapsed
        if delay > 0 then return end
        self:SetScript("OnUpdate", nil)
        if not ns.db.welcomeShown and not InCombatLockdown() then UI:ShowWelcome() end
    end)
end

ns.On("PLAYER_LOGIN", function()
    if not ns.db then return end
    if ns.db.replaceDefault then UI:UpdateReplaceDefault() end
    OfferWelcome()
end)
