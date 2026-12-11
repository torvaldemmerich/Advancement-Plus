-- Vanity page (the "Vanity" tab of the main window): header (collected, Bazaar Tokens), category sidebar, filter bar (search, ownership,
-- Heirloom, I can afford, sort, view, type and material chips, active-filter pills), item list and preview.
local _, ns = ...
local T = ns.Theme
local VData = ns.VanityData
local VUI = {}
ns.VanityUI = VUI

local HEADER_H, SIDEBAR_W, GAP = 56, 190, 10
local SORTS = { { "name", "Name" }, { "owned", "Owned first" }, { "price", "Price" } }
local OWN = { { "all", "All" }, { "owned", "Owned" }, { "unowned", "Not owned" } }

local function Number(n)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

-- Saved filter (remembered between sessions, the search text too: db.vanitySearch).
local function Filter()
    local db = ns.db
    if not db.vanityFilter then db.vanityFilter = VData.NewFilter() end
    local f = db.vanityFilter
    local fresh = VData.NewFilter()
    for k, v in pairs(fresh) do
        if f[k] == nil then f[k] = v end
    end
    return f
end

-- Builds the page inside the main window and returns it (hidden; the tabs show it).
function VUI:Create(window)
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", nil, window)
    f:SetAllPoints(window)
    f:Hide()
    self.frame = f

    self:CreateHeader()
    self:CreateSidebar()

    self.main = CreateFrame("Frame", nil, f)
    self.main:SetPoint("TOPLEFT", self.sidebar, "TOPRIGHT", GAP, 0)
    self.preview = ns.VanityPreview.Create(f, self)
    self.preview.frame:SetPoint("TOPRIGHT", self.header, "BOTTOMRIGHT", -12, -GAP)
    self.preview.frame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 40)
    self.main:SetPoint("BOTTOMRIGHT", self.preview.frame, "BOTTOMLEFT", -GAP, 0)

    self:CreateFilterBar()
    self.list = ns.VanityList.Create(self.main, self)
    self.list.frame:SetPoint("TOPLEFT", self.filterBar, "BOTTOMLEFT", 0, -GAP)
    self.list.frame:SetPoint("BOTTOMRIGHT", self.main, "BOTTOMRIGHT")

    self.toast = T.Text(f, 12, T.c.muted, T.font.body)
    self.toast:SetPoint("BOTTOMLEFT", 20, 14)
    self:Toast(nil)

    -- The collection loads once per session, in slices (VData.StartLoad), so the tab opens at once.
    f:SetScript("OnShow", function()
        if VData.IsLoaded() then
            VData.RefreshOwned()
        else
            VData.StartLoad()
        end
        VUI:Refresh()
        VUI.dirty = true -- again next frame, once sizes are known
    end)
    f:SetScript("OnUpdate", function(_, elapsed)
        if VUI.dirty or (VUI.soonAt and GetTime() >= VUI.soonAt) then
            VUI.dirty, VUI.soonAt = false, nil
            VUI:Refresh()
        end
        if VUI.toastLeft then
            VUI.toastLeft = VUI.toastLeft - elapsed
            if VUI.toastLeft <= 0 then
                VUI.toastLeft = nil
                VUI:Toast(nil)
            end
        end
    end)

    ns.On("BAG_UPDATE", function() VUI:MarkDirtySoon(0.2) end)
    VData.OnLoaded(function() VUI:MarkDirty() end)
    VData.OnLoadProgress(function() VUI:MarkDirtySoon(0.25) end)
    ns.OnCustom("ASCENSION_STORE_COLLECTION_ITEM_LEARNED", function(_, itemID) VUI:OnLearned(itemID) end)
    -- armor material / slot arrive from the client cache: refresh at most once a second meanwhile
    VData.OnItemData(function() VUI:MarkDirtySoon(1) end)
    return f
end

function VUI:CreateHeader()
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
    title:SetText("Vanity")

    self.collected = T.Text(header, 12, T.c.muted, T.font.body)
    self.collected:SetPoint("TOPLEFT", title, "TOPRIGHT", 24, 4)
    local track = T.Rect(header, T.c.card, "ARTWORK")
    track:SetSize(220, 6)
    track:SetPoint("TOPLEFT", self.collected, "BOTTOMLEFT", 0, -5)
    self.progress = T.Rect(header, T.c.accent, "OVERLAY")
    self.progress:SetHeight(6)
    self.progress:SetPoint("TOPLEFT", track, "TOPLEFT")
    self.progressTrack = track

    self.close = T.Button(header, 36, 36, "X", "secondary")
    self.close:SetPoint("RIGHT", -20, 0)
    self.close:SetScript("OnClick", function() ns.UI.frame:Hide() end)

    local settings = ns.UI:SettingsButton(header, self.close)
    local tokens = T.Panel(header, T.c.window, T.c.border2, "round")
    tokens:SetSize(170, 36)
    tokens:SetPoint("RIGHT", settings, "LEFT", -14, 0)
    tokens:EnableMouse(true)
    tokens:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:SetHyperlink("item:" .. select(2, VData.Tokens()))
        GameTooltip:AddLine("Bazaar Tokens in your bags.", T.c.muted[1], T.c.muted[2], T.c.muted[3])
        GameTooltip:Show()
    end)
    tokens:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local icon = tokens:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", 10, 0)
    icon:SetTexture("Interface\\Icons\\Spell_Shadow_Teleport")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local label = T.Text(tokens, 12, T.c.muted, T.font.body)
    label:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    label:SetText("Bazaar Tokens")
    self.tokensLabel = label
    self.tokens = T.Text(tokens, 14, T.c.text, T.font.bold)
    self.tokens:SetPoint("LEFT", label, "RIGHT", 8, 0)
    self.tokensPanel = tokens
end

-- Panel width from its contents: 10 icon 18 | 8 label 8 | number | 14 (the right padding matches the left).
function VUI:FitTokens()
    self.tokensPanel:SetWidth(10 + 18 + 8 + self.tokensLabel:GetStringWidth() + 8 + self.tokens:GetStringWidth() + 14)
end

function VUI:CreateSidebar()
    local side = T.Panel(self.frame, T.c.surface, T.c.border, "round")
    side:SetPoint("TOPLEFT", self.header, "BOTTOMLEFT", 12, -GAP)
    side:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", 16, 40)
    side:SetWidth(SIDEBAR_W)
    self.sidebar = side
    self.catButtons = {}
    local y = -10
    for _, key in ipairs(VData.CATEGORIES) do
        if key == "-" then
            local line = T.Rect(side, T.c.border, "ARTWORK")
            line:SetHeight(1)
            line:SetPoint("TOPLEFT", 14, y - 5)
            line:SetPoint("TOPRIGHT", -14, y - 5)
            y = y - 11
        else
            local b = CreateFrame("Button", nil, side)
            b:SetHeight(30)
            b:SetPoint("TOPLEFT", 8, y)
            b:SetPoint("TOPRIGHT", -8, y)
            b.key = key
            b.label = T.Text(b, 13, T.c.light, T.font.body)
            b.label:SetPoint("LEFT", 10, 0)
            b.label:SetText(VData.LABEL[key] or key)
            b.count = T.Text(b, 11, T.c.muted, T.font.body)
            b.count:SetPoint("RIGHT", -10, 0)
            b:SetScript("OnClick", function() VUI:SetCategory(key) end)
            b:SetScript("OnEnter", function(btn) btn.hover = true VUI:PaintCategory(btn) end)
            b:SetScript("OnLeave", function(btn) btn.hover = false VUI:PaintCategory(btn) end)
            self.catButtons[#self.catButtons + 1] = b
            y = y - 32
        end
    end
end

function VUI.PaintCategory(_, b)
    local on = Filter().category == b.key
    if on then
        T.Paint(b, T.c.selection, T.c.accent, "round")
    elseif b.hover then
        T.Paint(b, T.c.card, T.c.card, "round")
    else
        T.Paint(b, T.c.surface, T.c.surface, "round")
    end
    T.SetTextColor(b.label, on and T.c.bright or T.c.light)
    T.SetFont(b.label, on and T.font.bold or T.font.body, 13)
end

function VUI:CreateFilterBar()
    local bar = T.Panel(self.main, T.c.surface, T.c.border, "round")
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", 0, 0)
    self.filterBar = bar

    -- Row 1: search (fills the space), sort, view
    self.viewGrid = T.Chip(bar, "Icons", 30)
    self.viewGrid:SetPoint("TOPRIGHT", -12, -10)
    self.viewGrid:SetScript("OnClick", function() VUI:SetView("grid") end)
    self.viewList = T.Chip(bar, "List", 30)
    self.viewList:SetPoint("RIGHT", self.viewGrid, "LEFT", -2, 0)
    self.viewList:SetScript("OnClick", function() VUI:SetView("list") end)
    self.sortButton = T.Chip(bar, "Sort: Owned first", 30)
    self.sortButton:SetPoint("RIGHT", self.viewList, "LEFT", -8, 0)
    self.sortButton:SetScript("OnClick", function()
        local f = Filter()
        for i, s in ipairs(SORTS) do
            if s[1] == f.sort then
                f.sort = SORTS[i % #SORTS + 1][1]
                break
            end
        end
        VUI:Refresh()
    end)

    local search = T.EditBox(bar, 200, 30, "Search names, descriptions and tooltips (e.g. experience)")
    search:SetPoint("TOPLEFT", 12, -10)
    search:SetPoint("RIGHT", self.sortButton, "LEFT", -10, 0)
    search:SetScript("OnTextChanged", function(e)
        e:UpdatePlaceholder()
        VUI.search = e:GetText()
        ns.db.vanitySearch = VUI.search -- kept when the window closes and between sessions
        VUI:MarkDirty()
    end)
    -- Esc only leaves the box (a second Esc closes the window); the search pill's x clears the text.
    search:SetScript("OnEscapePressed", function(e) e:ClearFocus() end)
    self.searchBox = search
    if ns.db.vanitySearch and ns.db.vanitySearch ~= "" then
        search:SetText(ns.db.vanitySearch)
        search:UpdatePlaceholder()
    end

    -- Row 2: ownership (three joined chips), Heirloom, I can afford
    self.ownButtons = {}
    for i, o in ipairs(OWN) do
        local key = o[1]
        local b = T.Chip(bar, o[2], 28)
        if i == 1 then
            b:SetPoint("TOPLEFT", 12, -48)
        else
            b:SetPoint("LEFT", self.ownButtons[i - 1], "RIGHT", 2, 0)
        end
        b:SetScript("OnClick", function() Filter().own = key VUI:Refresh() end)
        b.key = key
        self.ownButtons[i] = b
    end
    self.heirloom = T.Chip(bar, "Heirloom", 28)
    self.heirloom.fg = { GetItemQualityColor(7) }
    self.heirloom:SetPoint("LEFT", self.ownButtons[#OWN], "RIGHT", 12, 0)
    self.heirloom:SetScript("OnClick", function() local f = Filter() f.heirloom = not f.heirloom VUI:Refresh() end)
    self.heirloom.tooltipTitle = "Heirloom items only"
    self.heirloom.tooltipText = "Heirloom-quality items (gold names). With Vanity also on, both are shown."
    self.vanity = T.Chip(bar, "Vanity", 28)
    self.vanity.fg = VData.QualityColor(6)
    self.vanity.accent = VData.QualityColor(6)
    self.vanity:SetPoint("LEFT", self.heirloom, "RIGHT", 6, 0)
    self.vanity:SetScript("OnClick", function() local f = Filter() f.vanity = not f.vanity VUI:Refresh() end)
    self.vanity.tooltipTitle = "Vanity items only"
    self.vanity.tooltipText = "Vanity-quality items (pink names here; the game draws them gold like heirlooms). "
        .. "With Heirloom also on, both are shown."
    self.heirloom.accent = { GetItemQualityColor(7) }
    self.afford = T.Chip(bar, "I can afford", 28)
    self.afford:SetPoint("LEFT", self.vanity, "RIGHT", 12, 0)
    self.afford:SetScript("OnClick", function() local f = Filter() f.afford = not f.afford VUI:Refresh() end)
    self.hideUnsold = T.Check(bar, "Hide not sold")
    self.hideUnsold:SetPoint("LEFT", self.afford, "RIGHT", 14, 0)
    self.hideUnsold.onChange = function(on) Filter().hideUnsold = on VUI:Refresh() end
    self.hideUnsold:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Hide not sold", 1, 1, 1)
        GameTooltip:AddLine("Hides items you do not own that cannot be bought with Bazaar Tokens (drops and rewards). "
            .. "Items you own always show.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    self.hideUnsold:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Chip rows (types, armor material) and the pills row are laid out in RenderFilterBar.
    self.subLabel = T.Text(bar, 11, T.c.muted, T.font.bold)
    self.matLabel = T.Text(bar, 11, T.c.muted, T.font.bold)
    self.matLabel:SetText("ARMOR MATERIAL")
    self.subChips, self.matChips, self.pills = {}, {}, {}
    self.resultText = T.Text(bar, 12, T.c.muted, T.font.body)
    self.clearAll = CreateFrame("Button", nil, bar)
    self.clearAll:SetSize(64, 22)
    self.clearAll.text = T.Text(self.clearAll, 12, T.c.accentHi, T.font.bold)
    self.clearAll.text:SetPoint("LEFT")
    self.clearAll.text:SetText("Clear all")
    self.clearAll:SetScript("OnClick", function() VUI:ClearAll() end)

    -- "N more matches outside your filters · Search everywhere" (search text kept, filters cleared)
    self.elsewhere = CreateFrame("Button", nil, bar)
    self.elsewhere:SetHeight(22)
    self.elsewhere.text = T.Text(self.elsewhere, 12, T.c.muted, T.font.body)
    self.elsewhere.text:SetPoint("LEFT")
    self.elsewhere.link = T.Text(self.elsewhere, 12, T.c.accentHi, T.font.bold)
    self.elsewhere.link:SetPoint("LEFT", self.elsewhere.text, "RIGHT", 8, 0)
    self.elsewhere.link:SetText("Search everywhere")
    self.elsewhere:SetScript("OnClick", function(b)
        if b.onlyUnsold then
            Filter().hideUnsold = false
            VUI:Refresh()
        else
            VUI:ClearAll(true)
        end
    end)
end

local function ChipPool(pool, parent, i, height)
    local c = pool[i]
    if not c then
        c = T.Chip(parent, "", height or 26)
        pool[i] = c
    end
    return c
end

-- Lays out one wrapping row of chips starting at (x0, y); returns the y below it.
local function FlowChips(bar, chips, x0, y, maxW)
    local x = x0
    for _, c in ipairs(chips) do
        if x + c:GetWidth() > maxW and x > x0 then
            x = x0
            y = y - 30
        end
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", bar, "TOPLEFT", x, y)
        c:Show()
        x = x + c:GetWidth() + 6
    end
    return y - 30
end

function VUI:RenderFilterBar(f, resultCount, chipCounts)
    local bar = self.filterBar
    -- on the very first show the bar is not laid out yet (width 0); OnShow refreshes again next frame
    local width = bar:GetWidth()
    local maxW = (width > 100 and width or 650) - 12
    local y = -84

    -- Ownership / toggles / sort / view states
    for _, b in ipairs(self.ownButtons) do b:SetOn(f.own == b.key) end
    self.heirloom:SetOn(f.heirloom)
    self.vanity:SetOn(f.vanity)
    self.afford:SetOn(f.afford)
    self.hideUnsold:SetChecked(f.hideUnsold)
    for _, s in ipairs(SORTS) do
        if s[1] == f.sort then self.sortButton:SetText2("Sort: " .. s[2]) end
    end
    local view = ns.db.vanityView or "list"
    self.viewList:SetOn(view == "list")
    self.viewGrid:SetOn(view == "grid")

    -- Type chips for the selected group
    local group = VData.GROUPS[f.category]
    local used = 0
    if group then
        self.subLabel:SetText((f.category == "Armor" or f.category == "Jewelry") and "SLOT" or "TYPE")
        self.subLabel:ClearAllPoints()
        self.subLabel:SetPoint("TOPLEFT", bar, "TOPLEFT", 14, y - 7)
        self.subLabel:Show()
        local exists = VData.SubCounts(f.category, group.order)
        local chips = {}
        for _, key in ipairs(group.order) do
            if exists[key] > 0 then
                used = used + 1
                local c = ChipPool(self.subChips, bar, used)
                local n = chipCounts.subs[key] or 0
                c:SetText2(VData.SubLabel(key), tostring(n))
                c:SetOn(f.subs[key])
                c:SetAlpha((n > 0 or f.subs[key]) and 1 or 0.45)
                c:SetScript("OnClick", function()
                    f.subs[key] = not f.subs[key] or nil
                    VUI:Refresh()
                end)
                chips[#chips + 1] = c
            end
        end
        y = FlowChips(bar, chips, 70, y, maxW)
    else
        self.subLabel:Hide()
    end
    for i = used + 1, #self.subChips do self.subChips[i]:Hide() end

    -- Armor material chips (Armor only)
    local showMats = f.category == "Armor"
    used = 0
    if showMats then
        self.matLabel:ClearAllPoints()
        self.matLabel:SetPoint("TOPLEFT", bar, "TOPLEFT", 14, y - 7)
        self.matLabel:Show()
        local chips = {}
        for _, key in ipairs(VData.GROUPS.Armor.materials) do
            used = used + 1
            local c = ChipPool(self.matChips, bar, used)
            local n = chipCounts.materials[key] or 0
            c:SetText2(key, tostring(n))
            c:SetOn(f.materials[key])
            c:SetAlpha((n > 0 or f.materials[key]) and 1 or 0.45)
            c:SetScript("OnClick", function()
                f.materials[key] = not f.materials[key] or nil
                VUI:Refresh()
            end)
            chips[#chips + 1] = c
        end
        y = FlowChips(bar, chips, 130, y, maxW)
    else
        self.matLabel:Hide()
    end
    for i = used + 1, #self.matChips do self.matChips[i]:Hide() end

    -- Result count + active filter pills + Clear all
    local loading = VData.PendingCount()
    local searching = strtrim(self.search or "") ~= ""
    local status = ""
    if loading > 0 then
        local slow = VData.SlowCount()
        status = "  ·  loading item details (" .. Number(loading)
            .. (slow > 0 and (", " .. Number(slow) .. " waiting on the server") or "") .. ")"
    elseif searching then
        -- items without their tooltip text yet cannot match a search on it
        local left = VData.UnresolvedCount() + VData.TooltipPending()
        if left > 0 then status = "  ·  still reading " .. Number(left) .. " items, more matches may appear" end
    end
    self.resultText:SetText((resultCount == 1 and "1 item" or (Number(resultCount) .. " items")) .. status)
    self.resultText:ClearAllPoints()
    self.resultText:SetPoint("TOPLEFT", bar, "TOPLEFT", 14, y - 5)
    local pills = {}
    local function Pill(label, remove)
        local c = ChipPool(self.pills, bar, #pills + 1, 22)
        c:SetText2(label .. "   x")
        c:SetOn(true)
        c:SetScript("OnClick", function() remove() VUI:Refresh() end)
        pills[#pills + 1] = c
    end
    if f.category ~= "All" then
        Pill(VData.LABEL[f.category] or f.category, function()
            f.category = "All"
            wipe(f.subs)
        end)
    end
    if group then
        for _, key in ipairs(group.order) do
            if f.subs[key] then Pill(VData.SubLabel(key), function() f.subs[key] = nil end) end
        end
    end
    for _, key in ipairs(VData.GROUPS.Armor.materials) do
        if f.materials[key] then Pill(key, function() f.materials[key] = nil end) end
    end
    if f.own ~= "all" then Pill(f.own == "owned" and "Owned" or "Not owned", function() f.own = "all" end) end
    if f.heirloom then Pill("Heirloom", function() f.heirloom = false end) end
    if f.vanity then Pill("Vanity", function() f.vanity = false end) end
    if f.afford then Pill("I can afford", function() f.afford = false end) end
    local query = strtrim(self.search or "")
    if query ~= "" then Pill("\"" .. query .. "\"", function() self.searchBox:SetText("") end) end
    for i = #pills + 1, #self.pills do self.pills[i]:Hide() end

    local x0 = 14 + self.resultText:GetStringWidth() + 12
    local x, py = x0, y
    for _, c in ipairs(pills) do
        if x + c:GetWidth() > maxW and x > x0 then
            x = x0
            py = py - 26
        end
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", bar, "TOPLEFT", x, py)
        c:Show()
        x = x + c:GetWidth() + 6
    end
    self.clearAll:ClearAllPoints()
    self.clearAll:SetPoint("TOPLEFT", bar, "TOPLEFT", x + 4, py)
    T.Shown(self.clearAll, #pills > 0)
    y = py - 30

    local hidden = self.hiddenMatches or 0
    local unsold = self.unsoldHidden or 0
    if hidden > 0 then
        local text
        if unsold > 0 and unsold == hidden then
            -- only "Hide not sold" hides them: say so, and offer to untick it
            text = (unsold == 1 and "1 match is" or (Number(unsold) .. " matches are")) .. " hidden by Hide not sold"
            self.elsewhere.link:SetText("Show them")
            self.elsewhere.onlyUnsold = true
        else
            text = hidden == 1 and "1 more match outside your filters"
                or (Number(hidden) .. " more matches outside your filters")
            if unsold > 0 then text = text .. " (" .. Number(unsold) .. " hidden by Hide not sold)" end
            self.elsewhere.link:SetText("Search everywhere")
            self.elsewhere.onlyUnsold = nil
        end
        self.elsewhere.text:SetText(text)
        self.elsewhere:SetWidth(self.elsewhere.text:GetStringWidth() + self.elsewhere.link:GetStringWidth() + 12)
        self.elsewhere:ClearAllPoints()
        self.elsewhere:SetPoint("TOPLEFT", bar, "TOPLEFT", 14, y + 2)
        self.elsewhere:Show()
        y = y - 24
    else
        self.elsewhere:Hide()
    end

    bar:SetHeight(-y + 4)
end

function VUI:Refresh()
    if not (self.frame and self.frame:IsShown()) then return end
    if not VData.IsAvailable() then
        self:Toast("The Vanity collection is not available on this client.", T.c.removed, 0)
        return
    end
    local f = Filter()
    f.search = self.search or ""
    if f.category ~= "Armor" then wipe(f.materials) end -- material chips only exist under Armor (older saved filters)
    if not VData.IsLoaded() then
        self:RenderLoading(f)
        return
    end
    self.list.empty:SetText("Nothing matches these filters.")
    local items, counts, chips, searchTotal, unsoldHidden = VData.Apply(f)
    self.items = items

    -- header
    local all = counts.All
    self.collected:SetText(string.format("|cfff3f4f5%s|r of %s collected", Number(all.owned), Number(all.total)))
    self.progress:SetWidth(math.max(1, 220 * (all.total > 0 and all.owned / all.total or 0)))
    self.tokens:SetText(Number((VData.Tokens())))
    self:FitTokens()

    -- sidebar
    for _, b in ipairs(self.catButtons) do
        local c = counts[b.key]
        b.count:SetText(b.key == "Favourites" and tostring(c.total) or (c.owned .. "/" .. c.total))
        self:PaintCategory(b)
    end

    self.hiddenMatches = searchTotal and (searchTotal - #items) or 0
    self.unsoldHidden = unsoldHidden or 0
    self:RenderFilterBar(f, #items, chips)

    -- keep the selection if it is still listed, else pick the first item
    local selected = self.selected
    local still = false
    for _, it in ipairs(items) do
        if it == selected then still = true break end
    end
    if not still then selected = items[1] end
    self.selected = selected
    self.list.view = ns.db.vanityView or "list"
    self.list:SetItems(items, selected)
    self.preview:Render(selected)
end

function VUI:MarkDirty()
    if self.frame and self.frame:IsShown() then self.dirty = true end
end

-- Refresh within `seconds` (several requests in that time cause one refresh). Only while the tab is open.
function VUI:MarkDirtySoon(seconds)
    if not (self.frame and self.frame:IsShown()) then return end
    local at = GetTime() + (seconds or 1)
    if not self.soonAt or at < self.soonAt then self.soonAt = at end
end

-- While the collection is still loading: an empty list with a progress line.
function VUI:RenderLoading(f)
    local done, total = VData.LoadProgress()
    local text = total > 0 and string.format("Loading the collection...  %s of %s", Number(done), Number(total))
        or "Loading the collection..."
    self.collected:SetText(text)
    self.progress:SetWidth(math.max(1, 220 * (total > 0 and done / total or 0)))
    self.tokens:SetText(Number((VData.Tokens())))
    self:FitTokens()
    for _, b in ipairs(self.catButtons) do
        b.count:SetText("")
        self:PaintCategory(b)
    end
    self.hiddenMatches, self.unsoldHidden = 0, 0
    self:RenderFilterBar(f, 0, { subs = {}, materials = {} })
    self.list.empty:SetText(text)
    self.list:SetItems({}, nil)
    self.preview:Render(nil)
end

function VUI:Toast(text, color, seconds)
    if not text then
        self.toast:SetText("Click an item to preview it  ·  double-click an owned item to deliver it  ·  right-click: favourite")
        T.SetTextColor(self.toast, T.c.muted)
        return
    end
    self.toast:SetText(text)
    T.SetTextColor(self.toast, color or T.c.good)
    self.toastLeft = (seconds ~= 0) and (seconds or 5) or nil
end

-- Actions -----------------------------------------------------------------------

function VUI:SetCategory(key)
    local f = Filter()
    if f.category ~= key then
        f.category = key
        wipe(f.subs)
        if key ~= "Armor" then wipe(f.materials) end
    end
    self.list.offset = 0
    self:Refresh()
end

function VUI:SetView(view)
    ns.db.vanityView = view
    self.list:SetView(view)
    self:Refresh()
end

-- The window opened with "Remember filters and search" off: no filters, no search, default sort. Settings stay
-- (Hide not sold, list or grid view, favourites).
function VUI:ResetFilters()
    local f = Filter()
    f.category, f.own, f.heirloom, f.vanity, f.afford, f.sort = "All", "all", false, false, false, "name"
    wipe(f.subs)
    wipe(f.materials)
    self.search = ""
    ns.db.vanitySearch = ""
    if self.searchBox then
        self.searchBox:SetText("")
        self.searchBox:UpdatePlaceholder()
    end
end

-- keepSearch: clear the filters but keep the search text ("Search everywhere").
function VUI:ClearAll(keepSearch)
    local f = Filter()
    f.category, f.own, f.heirloom, f.vanity, f.afford = "All", "all", false, false, false -- "Hide not sold" is a setting, kept
    wipe(f.subs)
    wipe(f.materials)
    if keepSearch then
        f.hideUnsold = false -- everywhere means everything the text matches
    else
        self.searchBox:SetText("")
    end
    self:Refresh()
end

function VUI:Select(item)
    self.selected = item
    self.list.selected = item
    self.list:Fill()
    self.preview:Render(item)
end

function VUI:ToggleFavourite(item)
    VData.SetFavourite(item.id, not VData.IsFavourite(item.id))
    self:Refresh()
end

function VUI:Deliver(item)
    if not item.owned then return end
    if VData.Deliver(item) then
        self:Toast(item.name .. " is on its way to your bags.")
    else
        self:Toast(item.name .. " cannot be delivered from the collection.", T.c.removed)
    end
end

-- After a purchase is sent, the item's ownership is checked twice a second (for up to 30 s) until the game reports
-- it owned. The "item learned" event alone was not enough: in game it did not reach the addon, so the item looked
-- unowned (no Deliver, no auto-delivery) until the window was reopened. The watch runs even if the window closes.
local WATCH_EVERY, WATCH_FOR = 0.5, 30
local watcher = CreateFrame("Frame")
watcher:Hide()
watcher:SetScript("OnUpdate", function(self, elapsed)
    self.wait = (self.wait or 0) - elapsed
    if self.wait > 0 then return end
    self.wait = WATCH_EVERY
    local w = VUI.watch
    if not w then self:Hide() return end
    if C_VanityCollection.IsCollectionItemOwned(w.id) then
        VUI:OnLearned(w.id)
    elseif GetTime() > w.giveUpAt then
        VUI.watch = nil
        self:Hide()
        VUI:Toast("The purchase has not shown up yet. If it went through, reopen the window to deliver it.", T.c.gate)
    end
end)

function VUI:Buy(item)
    VData.Buy(item, function(bought)
        self.watch = { id = bought.id, autoDeliver = ns.db.vanityAutoDeliver ~= false, giveUpAt = GetTime() + WATCH_FOR }
        watcher.wait = WATCH_EVERY
        watcher:Show()
        self:Toast("Buying " .. bought.name .. "...", T.c.light)
        self:MarkDirty()
    end)
end

-- An item became owned: after our purchase (found by the watch or the game's event, whichever comes first) or from
-- anywhere else (a drop, a reward). Safe to call twice for the same item.
function VUI:OnLearned(itemID)
    local item = VData.Get(itemID)
    local wasOwned = item and item.owned
    VData.MarkOwned(itemID)
    local w = self.watch
    if w and w.id == itemID then
        self.watch = nil
        watcher:Hide()
        if item and w.autoDeliver and VData.Deliver(item) then
            self:Toast("Bought " .. item.name .. " and sent it to your bags.")
        elseif item then
            self:Toast("Bought " .. item.name .. ". Click Deliver to bags to get it.")
        end
    elseif item and not wasOwned then
        self:Toast(item.name .. " was added to your collection.")
    end
    self:MarkDirty()
end

-- Preload: start loading the collection quietly a few seconds after entering the world, in slices, so it is
-- usually ready before the tab is first opened.
local preload = CreateFrame("Frame")
preload:Hide()
preload:SetScript("OnUpdate", function(self, elapsed)
    self.wait = self.wait - elapsed
    if self.wait <= 0 then
        self:Hide()
        if VData.IsAvailable() then VData.StartLoad() end
    end
end)
ns.On("PLAYER_ENTERING_WORLD", function()
    if not VData.IsLoaded() and not VData.IsLoading() then
        preload.wait = 5
        preload:Show()
    end
end)

-- Opening goes through the main window's tabs.
function VUI.Show() ns.UI:Show("vanity") end
function VUI.Toggle() ns.UI:ToggleTab("vanity") end
