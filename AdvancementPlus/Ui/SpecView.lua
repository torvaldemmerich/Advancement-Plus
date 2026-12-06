-- SpecView: list of the class's specializations with switch + confirm.
local _, ns = ...
local T = ns.Theme
local Api = ns.Api
local SpecView = {}
ns.SpecView = SpecView

local ROLE_FLAGS = {
    { "Tank", "Tank" }, { "Healer", "Healer" }, { "MeleeDPS", "Melee" }, { "RangedDPS", "Ranged" },
    { "CasterDPS", "Caster" }, { "Support", "Support" },
}

local View = {}

local function SpellIconButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(36, 36)
    T.Paint(b, T.c.card, T.c.border2, 2)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetScript("OnEnter", function(self)
        if not self.spellID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetSpellByID then
            GameTooltip:SetSpellByID(self.spellID)
        else
            GameTooltip:SetHyperlink("spell:" .. self.spellID)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function CreateRow(parent)
    local row = T.Panel(parent, T.c.surface, T.c.border2, "round")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(72, 72)
    row.icon:SetPoint("TOPLEFT", 18, -18)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.name = T.Text(row, 22, T.c.text, T.font.head)
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 18, -2)
    row.badge = T.Text(row, 11, { 0.016, 0.07, 0.05 }, T.font.bold) -- dark on the mint badge
    row.badgeBg = T.Rect(row, T.c.gold, "ARTWORK")
    row.badge:SetPoint("LEFT", row.name, "RIGHT", 14, 0)
    row.badge:SetText(" ACTIVE ")
    row.badgeBg:SetPoint("TOPLEFT", row.badge, "TOPLEFT", -4, 3)
    row.badgeBg:SetPoint("BOTTOMRIGHT", row.badge, "BOTTOMRIGHT", 4, -3)

    row.tags = T.Text(row, 13, T.c.text, T.font.body)
    row.tags:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -8)
    row.desc = T.Text(row, 13, T.c.light, T.font.body)
    row.desc:SetPoint("TOPLEFT", row.tags, "BOTTOMLEFT", 0, -8)
    row.desc:SetWidth(560)
    row.desc:SetJustifyV("TOP")

    row.sampleLabel = T.Text(row, 11, T.c.muted, T.font.head)
    row.sampleLabel:SetText("SAMPLE SPELLS")
    row.sampleLabel:SetPoint("TOPRIGHT", row, "TOPRIGHT", -170, -18)
    row.samples = {}
    for i = 1, 4 do
        local b = SpellIconButton(row)
        b:SetPoint("TOPLEFT", row.sampleLabel, "BOTTOMLEFT", (i - 1) * 42, -6)
        row.samples[i] = b
    end

    row.primary = T.Button(row, 170, 40, "", "primary")
    row.primary:SetPoint("BOTTOMRIGHT", -18, 16)
    row.cancel = T.Button(row, 80, 40, "Cancel", "secondary")
    row.cancel:SetPoint("RIGHT", row.primary, "LEFT", -6, 0)
    return row
end

function SpecView.Create(parent)
    local self = setmetatable({}, { __index = View })
    self.frame = CreateFrame("Frame", nil, parent)
    self.rows = {}
    self.confirming = nil
    return self
end

function View:Render(model, width, height)
    local specs = model.specs or {}
    width = width or self.frame:GetWidth()
    height = height or self.frame:GetHeight()
    local gap = 14
    local rowH = math.floor((height - gap * (math.max(#specs, 1) - 1)) / math.max(#specs, 1))
    for i, spec in ipairs(specs) do
        local row = self.rows[i]
        if not row then
            row = CreateRow(self.frame)
            self.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, -(i - 1) * (rowH + gap))
        row:SetSize(width, rowH)

        local active = spec.ID == model.specID
        T.Paint(row, active and T.c.learnedBg or T.c.surface, active and T.c.accent or T.c.border2, "round")
        row.icon:SetTexture("Interface\\Icons\\" .. (spec.SpecFilename or "INV_Misc_QuestionMark"))
        row.name:SetText(spec.Name or spec.Spec)
        T.Shown(row.badge, active)
        T.Shown(row.badgeBg, active)

        local tags = {}
        for _, flag in ipairs(ROLE_FLAGS) do
            if spec[flag[1]] then tags[#tags + 1] = flag[2] end
        end
        for _, stat in ipairs(spec.PrimaryStats or {}) do
            tags[#tags + 1] = "|cff35eebb" .. stat .. "|r"
        end
        if spec.DifficultyRating then
            tags[#tags + 1] = "|cffc7cacdComplexity: " .. spec.DifficultyRating .. "|r"
        end
        row.tags:SetText(table.concat(tags, "   ·   "))
        row.desc:SetText(spec.Description or "")
        row.desc:SetHeight(rowH - 90)

        local spells = {}
        for _, id in ipairs(spec.ExampleSpells or {}) do spells[#spells + 1] = id end
        if spec.PassiveSpell then spells[#spells + 1] = spec.PassiveSpell end
        for s, b in ipairs(row.samples) do
            local id = spells[s]
            b.spellID = id
            if id then
                b.icon:SetTexture(Api.SpellIcon(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
                b:Show()
            else
                b:Hide()
            end
        end

        local specID = spec.ID
        if active then
            row.primary.style = "primary"
            row.primary.label:SetText("View talents")
            row.primary:SetScript("OnClick", function() ns.UI:ShowTalents() end)
            T.SetButtonEnabled(row.primary, true)
            row.primary.tooltipTitle = nil
            row.cancel:Hide()
        elseif self.confirming == specID then
            row.primary.style = "primary"
            row.primary.label:SetText("Confirm switch")
            row.primary:SetScript("OnClick", function()
                self.confirming = nil
                ns.UI:SwitchSpec(specID)
            end)
            T.SetButtonEnabled(row.primary, true)
            row.primary.tooltipTitle = "Switch to " .. (spec.Name or "")
            row.primary.tooltipText = model.pending and "Your staged talent changes will be discarded." or nil
            row.cancel:SetScript("OnClick", function()
                self.confirming = nil
                ns.UI:Refresh()
            end)
            row.cancel:Show()
        else
            row.primary.style = "accent"
            row.primary.label:SetText("Switch to " .. (spec.Name or ""))
            row.primary:SetScript("OnClick", function()
                self.confirming = specID
                ns.UI:Refresh()
            end)
            local canSwitch, reason = Api.CanSwitchSpec(specID)
            T.SetButtonEnabled(row.primary, canSwitch and true or false)
            row.primary.tooltipTitle = (not canSwitch) and "Cannot switch now" or nil
            row.primary.tooltipText = (not canSwitch) and (reason and (_G[reason] or tostring(reason))) or nil
            row.cancel:Hide()
        end
        row.primary:Repaint()
        row:Show()
    end
    for i = #specs + 1, #self.rows do
        self.rows[i]:Hide()
    end
end
