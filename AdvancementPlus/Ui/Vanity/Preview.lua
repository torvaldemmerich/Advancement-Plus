-- Vanity preview: our own model frame (drag to turn, wheel to zoom), item info and the Buy / Deliver actions.
-- Mounts and pets show their creature display; wearables are tried on the player; other items show their icon.
local _, ns = ...
local T = ns.Theme
local VData = ns.VanityData
local VPreview = {}
ns.VanityPreview = VPreview

local WIDTH, MODEL_H = 300, 300
local TOKEN_ICON = "Interface\\Icons\\Spell_Shadow_Teleport"
local PreviewMixin = {}

local function Number(n)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

function VPreview.Create(parent, owner)
    local self = setmetatable({ owner = owner }, { __index = PreviewMixin })
    local f = T.Panel(parent, T.c.surface, T.c.border, "round")
    f:SetWidth(WIDTH)
    self.frame = f

    -- Model stage
    local stage = T.Panel(f, T.c.deep, T.c.border, "round")
    stage:SetPoint("TOPLEFT", 12, -12)
    stage:SetPoint("TOPRIGHT", -12, -12)
    stage:SetHeight(MODEL_H)
    self.stage = stage

    local model = CreateFrame("DressUpModel", nil, stage)
    model:SetPoint("TOPLEFT", 4, -4)
    model:SetPoint("BOTTOMRIGHT", -4, 34)
    model:EnableMouse(true)
    model:EnableMouseWheel(true)
    model.facing, model.zoom = 0, 0
    model:SetScript("OnMouseDown", function(m, button)
        if button == "LeftButton" then
            m.dragX = GetCursorPosition()
        end
    end)
    model:SetScript("OnMouseUp", function(m) m.dragX = nil end)
    model:SetScript("OnHide", function(m) m.dragX = nil end)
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

    local hint = T.Text(stage, 10, T.c.lockedFg, T.font.body)
    hint:SetPoint("BOTTOMLEFT", 10, 12)
    hint:SetText("Drag to turn  ·  wheel to zoom")
    self.hint = hint
    self.reset = T.SmallButton(stage, 54, "Reset", "secondary")
    self.reset:SetPoint("BOTTOMRIGHT", -6, 6)
    self.reset:SetScript("OnClick", function() self:ResetView() end)

    -- Items without a model: their icon in the middle of the stage
    self.bigIconFrame = T.Panel(stage, T.c.card, T.c.border2, 2)
    self.bigIconFrame:SetSize(68, 68)
    self.bigIconFrame:SetPoint("CENTER", 0, 14)
    self.bigIcon = self.bigIconFrame:CreateTexture(nil, "ARTWORK")
    self.bigIcon:SetPoint("TOPLEFT", 2, -2)
    self.bigIcon:SetPoint("BOTTOMRIGHT", -2, 2)
    self.bigIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    self.bigIconFrame:EnableMouse(true)
    self.bigIconFrame:SetScript("OnEnter", function(b)
        if self.item then
            GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:" .. self.item.id)
            GameTooltip:Show()
        end
    end)
    self.bigIconFrame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.noModel = T.Text(stage, 11, T.c.lockedFg, T.font.body)
    self.noModel:SetPoint("TOP", self.bigIconFrame, "BOTTOM", 0, -10)
    self.noModel:SetText("No 3D preview  ·  hover the icon for details")

    -- Info
    self.name = T.Text(f, 15, T.c.text, T.font.bold)
    self.name:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 2, -12)
    self.name:SetPoint("RIGHT", f, "RIGHT", -52, 0)
    self.name:SetHeight(36)
    self.name:SetJustifyV("TOP")

    self.fav = T.SmallButton(f, 30, "", "secondary")
    self.fav:SetHeight(30)
    self.fav:SetPoint("TOPRIGHT", stage, "BOTTOMRIGHT", 0, -10)
    self.favStar = self.fav:CreateTexture(nil, "OVERLAY")
    self.favStar:SetSize(16, 16)
    self.favStar:SetPoint("CENTER")
    self.favStar:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
    self.fav:SetScript("OnClick", function() if self.item then owner:ToggleFavourite(self.item) end end)

    self.type = T.Text(f, 12, T.c.muted, T.font.body)
    self.type:SetPoint("TOPLEFT", self.name, "BOTTOMLEFT", 0, -2)
    self.type:SetPoint("RIGHT", f, "RIGHT", -12, 0)

    self.status = T.Panel(f, T.c.surface, T.c.border2, "round")
    self.status:SetHeight(22)
    self.status:SetPoint("TOPLEFT", self.type, "BOTTOMLEFT", 0, -8)
    self.statusText = T.Text(self.status, 11, T.c.text, T.font.bold)
    self.statusText:SetPoint("CENTER")

    self.desc = T.Text(f, 12, T.c.light, T.font.body)
    self.desc:SetPoint("TOPLEFT", self.status, "BOTTOMLEFT", 0, -10)
    self.desc:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    self.desc:SetJustifyV("TOP")

    -- Actions (bottom)
    self.autoDeliver = T.Check(f, "Deliver to bags right after buying")
    self.autoDeliver:SetPoint("BOTTOMLEFT", 14, 14)
    self.autoDeliver.onChange = function(on) ns.db.vanityAutoDeliver = on end

    -- only a width: the note grows upwards to as many lines as its text needs (a fixed height cuts it with "...")
    self.note = T.Text(f, 11, T.c.muted, T.font.body)
    self.note:SetPoint("BOTTOMLEFT", self.autoDeliver, "TOPLEFT", 0, 6)
    self.note:SetWidth(WIDTH - 28)
    self.note:SetJustifyH("CENTER")

    self.action = T.Button(f, WIDTH - 28, 40, "", "primary")
    self.action:SetPoint("BOTTOMLEFT", self.note, "TOPLEFT", 0, 8)
    self.tokenIcon = self.action:CreateTexture(nil, "OVERLAY")
    self.tokenIcon:SetSize(16, 16)
    self.tokenIcon:SetTexture(TOKEN_ICON)
    self.tokenIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    self.action:SetScript("OnClick", function() self:DoAction() end)

    self.desc:SetPoint("BOTTOM", self.action, "TOP", 0, 10)
    return self
end

function PreviewMixin:ResetView()
    local m = self.model
    m.facing, m.zoom = 0, 0
    m:SetFacing(0)
    m:SetPosition(0, 0, 0)
end

-- Wearables need the item in the client cache before TryOn works. The data can arrive after another item was
-- picked: then the piece is skipped, so it never lands on the wrong model.
local function TryOnWhenLoaded(preview, forItem, itemID)
    local model = preview.model
    if Item and Item.CreateFromID then
        Item:CreateFromID(itemID):ContinueOnLoad(function()
            if preview.item == forItem then model:TryOn(itemID) end
        end)
    else
        model:TryOn(itemID)
    end
end

function PreviewMixin:ShowModel(item)
    local m = self.model
    local hasModel = item.creature or #item.contents > 0
    T.Shown(m, hasModel)
    T.Shown(self.hint, hasModel)
    T.Shown(self.reset, hasModel)
    T.Shown(self.bigIconFrame, not hasModel)
    T.Shown(self.noModel, not hasModel)
    self.bigIcon:SetTexture(item.icon)
    if not hasModel then return end
    m:ClearModel()
    if #item.contents > 0 then
        m:SetUnit("player")
        for _, id in ipairs(item.contents) do TryOnWhenLoaded(self, item, id) end
    else
        m:SetDisplayInfo(item.creature)
    end
    self:ResetView()
end

function PreviewMixin:Render(item)
    local changed = item ~= self.item
    self.item = item
    local shown = item ~= nil
    for _, region in ipairs({ self.name, self.fav, self.type, self.status, self.desc, self.action, self.note }) do
        T.Shown(region, shown)
    end
    self.autoDeliver:SetChecked(ns.db.vanityAutoDeliver ~= false)
    if not item then
        T.Shown(self.model, false)
        T.Shown(self.hint, false)
        T.Shown(self.reset, false)
        T.Shown(self.bigIconFrame, false)
        self.noModel:SetText("Pick an item to preview it")
        self.noModel:Show()
        return
    end
    self.noModel:SetText("No 3D preview  ·  hover the icon for details")
    if changed then self:ShowModel(item) end

    local q = VData.QualityColor(item.quality)
    self.name:SetText(item.name)
    self.name:SetTextColor(q[1], q[2], q[3])
    self.type:SetText(VData.TypeText(item))
    self.favStar:SetDesaturated(not VData.IsFavourite(item.id))
    self.favStar:SetAlpha(VData.IsFavourite(item.id) and 1 or 0.35)
    self.fav.tooltipTitle = VData.IsFavourite(item.id) and "Remove from favourites" or "Add to favourites"

    local status, statusColor
    if item.owned then
        status, statusColor = "Owned", T.c.available
    elseif item.price > 0 then
        status, statusColor = "Not owned", T.c.light
    else
        status, statusColor = "Not owned  ·  not sold", T.c.muted
    end
    if VData.IsHeirloom(item) then status = status .. "  ·  Heirloom" end
    if item.quality == 6 then status = status .. "  ·  Vanity" end
    self.statusText:SetText(status)
    T.SetTextColor(self.statusText, statusColor)
    self.status:SetBackdropBorderColor(statusColor[1], statusColor[2], statusColor[3], 0.8)
    self.status:SetWidth(self.statusText:GetStringWidth() + 20)
    self.desc:SetText(item.description)

    self:RenderAction(item)
end

function PreviewMixin:RenderAction(item)
    local a = self.action
    local tokens = VData.Tokens()
    a.mode = nil
    self.tokenIcon:Hide()
    a:Show()
    self.autoDeliver:Hide()
    if item.owned then
        a.style = "primary"
        a.label:SetText("Deliver to bags")
        a.mode = "deliver"
        local can = VData.CanDeliver(item)
        T.SetButtonEnabled(a, can)
        self.note:SetText(can and "Tip: double-click an owned item in the list to deliver it"
            or "This item cannot be delivered from the collection")
        T.SetTextColor(self.note, T.c.muted)
    elseif item.price > 0 then
        a.style = "accent"
        a.label:SetText("Buy for " .. Number(item.price))
        a.mode = "buy"
        self.tokenIcon:ClearAllPoints()
        self.tokenIcon:SetPoint("LEFT", a.label, "RIGHT", 6, 0)
        self.tokenIcon:Show()
        local busy = VData.PurchaseInProgress()
        T.SetButtonEnabled(a, tokens >= item.price and not busy)
        if busy then
            self.note:SetText("A purchase is in progress...")
            T.SetTextColor(self.note, T.c.muted)
        elseif tokens < item.price then
            self.note:SetText("You need " .. Number(item.price - tokens) .. " more Bazaar Tokens")
            T.SetTextColor(self.note, T.c.removed)
        else
            self.note:SetText("The game asks you to confirm first")
            T.SetTextColor(self.note, T.c.muted)
        end
        self.autoDeliver:Show()
    else
        a:Hide()
        if VData.IsHeirloom(item) then
            -- heirlooms also come in Bazaar caches (e.g. Tiraxis's Experience Heirloom Cache); the collection
            -- data does not list cache contents
            self.note:SetText("Not sold on its own. May come in a Bazaar Tokens cache (such as Tiraxis's heirloom "
                .. "caches), or as a drop or reward.")
        else
            self.note:SetText("Not sold for Bazaar Tokens. Found in the world (drop or reward).")
        end
        T.SetTextColor(self.note, T.c.muted)
    end
    a:Repaint()
end

function PreviewMixin:DoAction()
    local item = self.item
    if not item then return end
    if self.action.mode == "deliver" then
        self.owner:Deliver(item)
    elseif self.action.mode == "buy" then
        self.owner:Buy(item)
    end
end
