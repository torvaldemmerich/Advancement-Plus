-- Node: one talent button (square icon, state ring, rank badge). Choice cells use two half-width nodes.
local _, ns = ...
local T = ns.Theme
local Node = {}
ns.Node = Node

local RING = {
    added = "added", removed = "removed", learned = "learned", available = "learnable", locked = "locked",
}
local FILL = {
    added = "addedBg", removed = "removedBg", learned = "learnedBg", available = "availableBg", locked = "surface",
}
local RANK_COLOR = {
    added = "added", removed = "removed", learned = "accentHi", available = "learnable", locked = "lockedFg",
}

-- Soft blue glow around talents that can take a point now: 1px rings outside the tile, fading outwards. All glows pulse
-- together from one driver, so the tree breathes as one.
local GLOW_ALPHA = { 0.6, 0.36, 0.2, 0.09 } -- inner to outer
local GLOW_EDGE = { edgeFile = T.WHITE, edgeSize = 1 }
local glowing = {}
local pulse = CreateFrame("Frame")
pulse:Hide()
pulse:SetScript("OnUpdate", function()
    local window = ns.UI and ns.UI.frame
    if not (window and window:IsVisible()) then return end
    local a = 0.55 + 0.45 * math.sin(GetTime() * 3.5) -- about 1.8 s per breath
    for glow in pairs(glowing) do glow:SetAlpha(a) end
end)

local function SetGlow(b, on)
    if on then
        b.glow:Show()
        glowing[b.glow] = true
        pulse:Show()
    else
        b.glow:Hide()
        glowing[b.glow] = nil
        if not next(glowing) then pulse:Hide() end
    end
end

local function CreateGlow(b)
    local glow = CreateFrame("Frame", nil, b)
    glow:SetAllPoints(b)
    glow:SetFrameLevel(b:GetFrameLevel()) -- rings at +1, under the rank badge (+2)
    local c = T.c.learnable -- soft blue: learned talents own the mint
    for i, a in ipairs(GLOW_ALPHA) do
        local ring = CreateFrame("Frame", nil, glow)
        ring:SetPoint("TOPLEFT", -i, i)
        ring:SetPoint("BOTTOMRIGHT", i, -i)
        ring:SetBackdrop(GLOW_EDGE)
        ring:SetBackdropBorderColor(c[1], c[2], c[3], a)
    end
    glow:Hide()
    b.glow = glow
end

local function NextRankSpell(node)
    local index = node.plan < node.max and (node.plan + 1) or math.max(node.plan, 1)
    return node.spells[index] or node.spells[1]
end

local function OnEnter(self)
    local node = self.node
    if not node then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local spellID = NextRankSpell(node)
    if spellID and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(spellID)
    elseif spellID then
        GameTooltip:SetHyperlink("spell:" .. spellID)
    else
        GameTooltip:SetText(node.name, 1, 1, 1)
    end
    local c = T.c
    GameTooltip:AddLine(string.format("Rank %d/%d", node.plan, node.max), c.text[1], c.text[2], c.text[3])
    if node.plan ~= node.known then
        GameTooltip:AddLine(string.format("Currently learned: rank %d", node.known), c.muted[1], c.muted[2], c.muted[3])
    end
    if self.isChoice then
        GameTooltip:AddLine("Choice: only one of the two can be taken.", c.muted[1], c.muted[2], c.muted[3], true)
    end
    if node.levelLocked then
        GameTooltip:AddLine(string.format("Requires level %d", node.levelReq), c.orange[1], c.orange[2], c.orange[3])
    end
    if node.gateLocked then
        GameTooltip:AddLine(string.format("Requires %d points spent in this tree", node.gate), c.orange[1], c.orange[2], c.orange[3])
    end
    if node.canAdd then
        GameTooltip:AddLine("Left-click: learn", c.green[1], c.green[2], c.green[3])
    end
    if node.canRemove then
        GameTooltip:AddLine("Right-click: unlearn", c.muted[1], c.muted[2], c.muted[3])
    end
    GameTooltip:Show()
end

local function OnLeave()
    GameTooltip:Hide()
end

local function OnClick(self, button)
    if self.node then
        ns.UI:OnNodeClick(self.node, button)
    end
end

function Node.Create(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.highlight = b:CreateTexture(nil, "HIGHLIGHT")
    b.highlight:SetAllPoints(b.icon)
    b.highlight:SetTexture(1, 1, 1, 0.15)
    CreateGlow(b)

    b.badge = CreateFrame("Frame", nil, b)
    b.badge:SetHeight(13)
    b.badge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 5, -5)
    b.badge:SetFrameLevel(b:GetFrameLevel() + 2)
    T.Paint(b.badge, T.c.bg, T.c.bg)
    b.rank = T.Text(b.badge, 10, T.c.text, T.font.bold)
    b.rank:SetPoint("CENTER", 0, 0)

    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", OnLeave)
    b:SetScript("OnClick", OnClick)
    return b
end

-- opts: nil for a normal node;
--   { size = px, faded = bool } for one side of a side-by-side choice;
--   { half = 1|2 } for the compact split fallback (when there is no room beside the cell);
--   search = true (matches the search: yellow ring) / false (does not match: faded) / nil (no search).
function Node.Set(b, node, opts)
    local size = T.size
    opts = opts or {}
    b.node = node
    b.isChoice = opts.size ~= nil or opts.half ~= nil
    if opts.half then
        b:SetSize(size.half, size.node)
    else
        b:SetSize(opts.size or size.node, opts.size or size.node)
    end

    local state = opts.faded and "locked" or node.state
    T.Paint(b, T.c[FILL[state]], T.c[RING[state]], 2)

    b.icon:SetTexture(node.icon)
    if opts.half then
        b.icon:SetTexCoord(0.27, 0.73, 0.08, 0.92)
    else
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    local dim = state == "locked"
    b.icon:SetDesaturated(dim)
    if opts.search == false then
        b:SetAlpha(0.18)
    elseif opts.faded then
        b:SetAlpha(0.45)
    else
        b:SetAlpha(dim and 0.5 or (state == "removed" and 0.85 or 1))
    end
    if opts.search then
        b:SetBackdropBorderColor(T.c.bright[1], T.c.bright[2], T.c.bright[3], 1) -- search match
        b:SetAlpha(1)
    end
    SetGlow(b, node.canAdd and state ~= "removed" and not opts.faded and opts.search ~= false)

    local showRank
    if b.isChoice then
        showRank = not opts.half and node.max > 1
    else
        showRank = node.max > 1 or node.plan > 0 or node.known > 0
    end
    if showRank then
        b.rank:SetText(node.plan .. "/" .. node.max)
        T.SetTextColor(b.rank, T.c[RANK_COLOR[state]])
        b.badge:SetWidth(b.rank:GetStringWidth() + 6)
        b.badge:Show()
    else
        b.badge:Hide()
    end
    b:Show()
end
