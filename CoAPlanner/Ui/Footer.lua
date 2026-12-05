-- Footer: reset buttons, pending-change chips, respec cost, Undo / Apply.
local _, ns = ...
local T = ns.Theme
local Footer = {}
ns.Footer = Footer

local HEIGHT = 72
local FooterMixin = {}

function Footer.Create(parent)
    local self = setmetatable({}, { __index = FooterMixin })
    local f = T.Panel(parent, T.c.surface, T.c.border, 1)
    f:SetHeight(HEIGHT)
    self.frame = f

    local label = T.Text(f, 12, T.c.muted, T.font.head)
    label:SetPoint("LEFT", 20, 0)
    label:SetText("RESET")

    self.resetClass = T.Button(f, 64, 34, "Class", "secondary")
    self.resetClass:SetPoint("LEFT", label, "RIGHT", 12, 0)
    self.resetClass:SetScript("OnClick", function() ns.UI:Reset("class") end)
    self.resetSpec = T.Button(f, 64, 34, "Spec", "secondary")
    self.resetSpec:SetPoint("LEFT", self.resetClass, "RIGHT", 4, 0)
    self.resetSpec:SetScript("OnClick", function() ns.UI:Reset("spec") end)
    self.resetAll = T.Button(f, 56, 34, "All", "danger")
    self.resetAll:SetPoint("LEFT", self.resetSpec, "RIGHT", 4, 0)
    self.resetAll:SetScript("OnClick", function() ns.UI:Reset("all") end)
    self.resetClass.tooltipTitle = "Reset class tree"
    self.resetClass.tooltipText = "Stage the removal of every class talent that can be removed."
    self.resetSpec.tooltipTitle = "Reset spec tree"
    self.resetSpec.tooltipText = "Stage the removal of every talent in the active spec tree that can be removed."
    self.resetAll.tooltipTitle = "Reset both trees"
    self.resetAll.tooltipText = "Nothing is removed until you click Apply."

    self.apply = T.Button(f, 96, 40, "Apply", "primary")
    self.apply:SetPoint("RIGHT", -20, 0)
    self.apply:SetScript("OnClick", function() ns.UI:Apply() end)
    self.undo = T.Button(f, 80, 40, "Undo", "secondary")
    self.undo:SetPoint("RIGHT", self.apply, "LEFT", -8, 0)
    self.undo:SetScript("OnClick", function() ns.UI:Undo() end)
    self.undo.tooltipTitle = "Undo"
    self.undo.tooltipText = "Discard all staged changes."

    -- Cost block: three right-aligned lines in a fixed box left of Undo.
    self.cost = CreateFrame("Frame", nil, f)
    self.cost:SetSize(220, 48)
    self.cost:SetPoint("RIGHT", self.undo, "LEFT", -20, 0)
    self.costTitle = T.Text(self.cost, 12, T.c.muted, T.font.body)
    self.costTitle:SetPoint("TOPRIGHT", self.cost, "TOPRIGHT", 0, 0)
    self.costTitle:SetJustifyH("RIGHT")
    self.costValue = T.Text(self.cost, 15, T.c.rune, T.font.bold)
    self.costValue:SetPoint("RIGHT", self.cost, "RIGHT", 0, 0)
    self.costValue:SetJustifyH("RIGHT")
    self.costSub = T.Text(self.cost, 11, T.c.muted, T.font.body)
    self.costSub:SetPoint("BOTTOMRIGHT", self.cost, "BOTTOMRIGHT", 0, 0)
    self.costSub:SetJustifyH("RIGHT")

    self.chipsArea = CreateFrame("Frame", nil, f)
    self.chipsArea:SetPoint("LEFT", self.resetAll, "RIGHT", 18, 0)
    self.chipsArea:SetPoint("RIGHT", self.cost, "LEFT", -16, 0)
    self.chipsArea:SetHeight(26)
    self.empty = T.Text(self.chipsArea, 13, T.c.muted, T.font.body)
    self.empty:SetPoint("LEFT")
    self.empty:SetText("No pending changes  ·  left-click adds a rank, right-click removes one")
    self.chips = {}
    return self
end

function FooterMixin:Chip(i)
    local chip = self.chips[i]
    if not chip then
        chip = CreateFrame("Frame", nil, self.chipsArea)
        chip:SetHeight(24)
        chip.text = T.Text(chip, 12, T.c.text, T.font.bold)
        chip.text:SetPoint("CENTER")
        chip:EnableMouse(true)
        chip:SetScript("OnEnter", function(c)
            if c.tip then
                GameTooltip:SetOwner(c, "ANCHOR_TOP")
                GameTooltip:SetText(c.tip, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        chip:SetScript("OnLeave", function() GameTooltip:Hide() end)
        self.chips[i] = chip
    end
    return chip
end

function FooterMixin:Render(model)
    local pending = model.pending
    local changes = model.changes or {}

    -- Chips, left to right, until the area is full.
    local areaWidth = math.max(self.chipsArea:GetWidth(), 120)
    local x, shown = 0, 0
    for i, node in ipairs(changes) do
        local chip = self:Chip(i)
        local adding = node.plan > node.known
        local col = adding and T.c.added or T.c.removed
        chip.text:SetText((adding and "+ " or "- ") .. node.name)
        T.SetTextColor(chip.text, col)
        T.Paint(chip, T.c.surface, col)
        chip.tip = string.format("%s: rank %d -> %d", node.name, node.known, node.plan)
        local w = chip.text:GetStringWidth() + 16
        chip:SetWidth(w)
        if x + w <= areaWidth - 70 or i == #changes and x + w <= areaWidth then
            chip:ClearAllPoints()
            chip:SetPoint("LEFT", self.chipsArea, "LEFT", x, 0)
            chip:Show()
            x = x + w + 6
            shown = i
        else
            chip:Hide()
        end
    end
    for i = #changes + 1, #self.chips do
        self.chips[i]:Hide()
    end
    if shown < #changes then
        local more = self:Chip(#changes + 1)
        more.text:SetText("+" .. (#changes - shown) .. " more")
        T.SetTextColor(more.text, T.c.muted)
        T.Paint(more, T.c.surface, T.c.border2)
        local names = {}
        for i = shown + 1, #changes do
            names[#names + 1] = changes[i].name
        end
        more.tip = table.concat(names, "\n")
        more:SetWidth(more.text:GetStringWidth() + 16)
        more:ClearAllPoints()
        more:SetPoint("LEFT", self.chipsArea, "LEFT", x, 0)
        more:Show()
    end
    T.Shown(self.empty, #changes == 0)

    -- Cost, as the game reports it for the staged build.
    self.costTitle:SetText("Respec cost")
    local apply = model.apply
    if pending and apply then
        local parts = {}
        if apply.marks > 0 then
            parts[#parts + 1] = apply.marks .. " Runes of Ascension"
        end
        if apply.gold > 0 then
            parts[#parts + 1] = GetCoinTextureString and GetCoinTextureString(apply.gold) or (math.floor(apply.gold / 10000) .. "g")
        end
        if #parts == 0 then
            self.costValue:SetText("None")
            T.SetTextColor(self.costValue, T.c.green)
        else
            self.costValue:SetText(table.concat(parts, " + "))
            T.SetTextColor(self.costValue, apply.marks > model.runes and T.c.removed or T.c.rune)
        end
    else
        self.costValue:SetText("None")
        T.SetTextColor(self.costValue, T.c.muted)
    end
    self.costSub:SetText("You have " .. (model.runes or 0) .. " Runes")

    T.SetButtonEnabled(self.undo, pending)
    local canApply = pending and apply and apply.ok
    T.SetButtonEnabled(self.apply, canApply)
    if pending and apply and not apply.ok then
        self.apply.tooltipTitle = CA_UNABLE_TO_SAVE_PENDING_BUILD or "Cannot apply"
        self.apply.tooltipText = ns.Api.ApplyErrorText(apply)
    else
        self.apply.tooltipTitle = "Apply"
        self.apply.tooltipText = "Learn the staged changes. Removing talents costs Runes of Ascension; you confirm the cost first."
    end
end
