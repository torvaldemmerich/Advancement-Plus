-- Tree: one talent tree panel (header, connector lines, gates, nodes, passives rail).
local _, ns = ...
local T = ns.Theme
local Node = ns.Node
local Tree = {}
ns.Tree = Tree

local PAD_LEFT, PAD_RIGHT, PAD_TOP, PAD_BOTTOM, HEADER = 52, 24, 14, 18, 32
local PAD_X = PAD_RIGHT
local LOCK_ICON = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK"
local LINE_TEXTURE = "Interface\\Common\\White256x256"

local function Vec(x, y)
    if CreateVector2D then return CreateVector2D(x, y) end
    return Vector2D(x, y)
end

local TreeMixin = {}

function Tree.Create(parent)
    local self = setmetatable({}, { __index = TreeMixin })
    local f = T.Panel(parent, T.c.surface, T.c.border)
    self.frame = f

    self.title = T.Text(f, 14, T.c.light, T.font.head)
    self.title:SetPoint("TOPLEFT", 24, -PAD_TOP)
    -- "N points to spend" (mint, with a dot) or "all N points spent"; in a box so it can flash on open
    self.pointsBox = CreateFrame("Frame", nil, f)
    self.pointsBox:SetSize(1, 16)
    self.pointsBox:SetPoint("TOPRIGHT", -PAD_X, -PAD_TOP + 1)
    self.points = T.Text(self.pointsBox, 13, T.c.muted, T.font.body)
    self.points:SetPoint("RIGHT", 0, 0)
    self.points:SetJustifyH("RIGHT")
    self.pointsDot = T.Rect(self.pointsBox, T.c.accentHi)
    self.pointsDot:SetSize(6, 6)
    self.pointsDot:SetPoint("RIGHT", self.points, "LEFT", -7, 0)

    self.canvas = CreateFrame("Frame", nil, f)
    self.canvas:SetPoint("TOPLEFT", PAD_LEFT, -(PAD_TOP + HEADER))

    self.railLine = T.Rect(self.canvas, T.c.border, "BORDER")
    self.railLine:SetWidth(1)

    self.nodes, self.lines, self.decor = {}, {}, {}
    return self
end

-- Three soft pulses of the "points to spend" line (on window open, when points are left).
function TreeMixin:Flash()
    local box, start = self.pointsBox, GetTime()
    box:SetScript("OnUpdate", function()
        local t = GetTime() - start
        if t > 2 then
            box:SetAlpha(1)
            box:SetScript("OnUpdate", nil)
            return
        end
        box:SetAlpha(0.6 + 0.4 * math.cos(t * 3 * math.pi))
    end)
end

function TreeMixin:AcquireNode(i)
    local b = self.nodes[i]
    if not b then
        b = Node.Create(self.canvas)
        self.nodes[i] = b
    end
    return b
end

function TreeMixin:AcquireLine(i)
    local tex = self.lines[i]
    if not tex then
        tex = self.canvas:CreateTexture(nil, "BORDER")
        tex:SetTexture(LINE_TEXTURE)
        tex:SetBlendMode("ALPHAKEY")
        if LineMixin then
            Mixin(tex, LineMixin)
            tex:SetThickness(2)
            tex:SetRelativePoint("BOTTOMLEFT")
        end
        self.lines[i] = tex
    end
    return tex
end

-- The gate marker: a faint line across the locked row and a lock badge in the left margin.
function TreeMixin:Gate()
    if self.gate then return self.gate end
    local g = {}
    g.line = self.canvas:CreateTexture(nil, "BORDER")
    g.line:SetHeight(1)
    g.line:SetTexture(T.c.gate[1], T.c.gate[2], T.c.gate[3], 0.45)

    local badge = CreateFrame("Frame", nil, self.canvas)
    badge:SetSize(40, 22)
    badge:EnableMouse(true)
    T.Paint(badge, T.c.surface, T.c.gate, 1)
    badge.icon = badge:CreateTexture(nil, "ARTWORK")
    badge.icon:SetSize(14, 14)
    badge.icon:SetPoint("LEFT", 4, 0)
    badge.icon:SetTexture(LOCK_ICON)
    badge.text = T.Text(badge, 13, T.c.gate, T.font.bold)
    badge.text:SetPoint("LEFT", badge.icon, "RIGHT", 3, 0)
    badge:SetScript("OnEnter", function(b)
        local info = b.info
        if not info then return end
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText("Locked row", 1, 1, 1)
        GameTooltip:AddLine(string.format("Spend %d more point%s in this tree to unlock the talents below this line.",
            info.need, info.need == 1 and "" or "s"), T.c.gate[1], T.c.gate[2], T.c.gate[3], true)
        GameTooltip:AddLine(string.format("Required: %d   ·   Spent: %d", info.value, info.spent),
            T.c.muted[1], T.c.muted[2], T.c.muted[3])
        GameTooltip:Show()
    end)
    badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    g.badge = badge
    self.gate = g
    return g
end

-- Bracket around a side-by-side choice and the "or" pill between its two talents.
function TreeMixin:ChoiceDecor(i)
    local decor = self.decor[i]
    if decor then return decor end
    local bracket = CreateFrame("Frame", nil, self.canvas)
    bracket:SetBackdrop({ edgeFile = T.WHITE, edgeSize = 1 })
    bracket:SetFrameLevel(self.canvas:GetFrameLevel())

    local pill = CreateFrame("Frame", nil, self.canvas)
    pill:SetSize(22, 16)
    pill:SetFrameLevel(self.canvas:GetFrameLevel() + 6)
    T.Paint(pill, T.c.card, T.c.border2, 1)
    pill.text = T.Text(pill, 10, T.c.muted, T.font.bold)
    pill.text:SetPoint("CENTER", 0, 0)
    pill.text:SetText("or")

    decor = { bracket = bracket, pill = pill }
    self.decor[i] = decor
    return decor
end

-- Pixel position (top-left) of a grid cell.
function TreeMixin.CellPos(_, cell, tree)
    local s = T.size
    local mainW = tree.maxX * s.step + s.node
    if cell.rail then
        return mainW + s.railGap * 2, cell.y * s.step
    end
    return cell.x * s.step, cell.y * s.step
end

-- query: a normalized search (ns.Search.Normalize) or nil. Sets self.hits to the number of matching talents.
function TreeMixin:Render(tree, title, query)
    local s = T.size
    local Search = ns.Search
    local hits = 0
    local function Hit(node)
        if not query then return nil end
        local hit = Search.Match(node, query)
        if hit then hits = hits + 1 end
        return hit
    end
    self.title:SetText(title)
    local left = (tree.total or 0) - (tree.spent or 0)
    self.left = left
    if left > 0 then
        self.points:SetText(string.format("%d point%s to spend", left, left == 1 and "" or "s"))
    else
        self.points:SetText(string.format("all %d points spent", tree.total or 0))
    end
    T.SetTextColor(self.points, left > 0 and T.c.accentHi or T.c.muted)
    T.Shown(self.pointsDot, left > 0)

    local mainW = tree.maxX * s.step + s.node
    local width = tree.hasRail and (mainW + s.railGap * 2 + s.node) or mainW
    local height = tree.maxY * s.step + s.node
    self.canvas:SetSize(width, height)
    self.frame:SetSize(width + PAD_LEFT + PAD_RIGHT, height + PAD_TOP + HEADER + PAD_BOTTOM)

    self.railLine:ClearAllPoints()
    if tree.hasRail then
        self.railLine:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", mainW + s.railGap, 0)
        self.railLine:SetHeight(height)
        self.railLine:Show()
    else
        self.railLine:Hide()
    end

    -- Cell centres, for lines.
    local centre = {}
    local cellOf = {}
    for _, cell in ipairs(tree.cells) do
        local x, y = self:CellPos(cell, tree)
        cell.px, cell.py = x, y
        for _, node in ipairs(cell.nodes) do
            centre[node.id] = { x = x + s.node / 2, y = height - (y + s.node / 2) }
            cellOf[node.id] = cell
        end
    end

    -- Connector lines (ConnectedNodes lists the parents of a node).
    -- Choice cells share one line per neighbour; it lights up when any pair on it is taken.
    local edges, order = {}, {}   -- edges[parentCell][cell] = edge
    for _, node in ipairs(tree.nodes) do
        for _, parentID in ipairs(node.entry.ConnectedNodes or {}) do
            local parentCell, cell = cellOf[parentID], cellOf[node.id]
            if parentCell and cell and parentCell ~= cell then
                local from = edges[parentCell]
                if not from then
                    from = {}
                    edges[parentCell] = from
                end
                local edge = from[cell]
                if not edge then
                    edge = { from = centre[parentID], to = centre[node.id], on = false }
                    from[cell] = edge
                    order[#order + 1] = edge
                end
                local parentNode = tree.byId[parentID]
                if parentNode and parentNode.plan > 0 and node.plan > 0 then
                    edge.on = true
                end
            end
        end
    end
    for i, edge in ipairs(order) do
        local tex = self:AcquireLine(i)
        local col = edge.on and T.c.lineOn or T.c.line
        tex:SetVertexColor(col[1], col[2], col[3], 1)
        if tex.Draw then
            tex:SetStartPoint(Vec(edge.from.x, edge.from.y))
            tex:SetEndPoint(Vec(edge.to.x, edge.to.y))
            tex:Draw()
            tex:Show()
        else
            tex:Hide()
        end
    end
    for i = #order + 1, #self.lines do
        self.lines[i]:Hide()
    end

    -- Gate: like the default window, only the next locked row is marked.
    local nextGate
    for _, gate in ipairs(tree.gates) do
        if not gate.open then
            nextGate = gate
            break
        end
    end
    local g = self:Gate()
    if nextGate then
        local y = nextGate.row * s.step - 7
        g.line:ClearAllPoints()
        g.line:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", -6, -y)
        g.line:SetWidth(mainW + 12)
        g.badge:ClearAllPoints()
        g.badge:SetPoint("RIGHT", self.canvas, "TOPLEFT", -6, -y)
        g.badge.info = { value = nextGate.value, spent = tree.invest, need = nextGate.value - tree.invest }
        g.badge.text:SetText(nextGate.value - tree.invest)
        g.badge:SetWidth(g.badge.text:GetStringWidth() + 26)
        g.line:Show()
        g.badge:Show()
    else
        g.line:Hide()
        g.badge:Hide()
    end

    -- Nodes. Choice cells are drawn side by side ("A or B") when the neighbouring columns
    -- of that row are free, else as two halves of one node.
    local occupied = {}
    for _, cell in ipairs(tree.cells) do
        occupied[(cell.rail and "r" or "") .. cell.x .. ":" .. cell.y] = true
    end
    local n, d = 0, 0
    for _, cell in ipairs(tree.cells) do
        if #cell.nodes == 1 then
            n = n + 1
            local b = self:AcquireNode(n)
            Node.Set(b, cell.nodes[1], { search = Hit(cell.nodes[1]) })
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", cell.px, -cell.py)
        else
            local a, bNode = cell.nodes[1], cell.nodes[2]
            local key = cell.rail and "r" or ""
            local roomy = not occupied[key .. (cell.x - 1) .. ":" .. cell.y] and not occupied[key .. (cell.x + 1) .. ":" .. cell.y]
            if roomy then
                local size, gap = s.choice, s.choiceGap
                local cx = cell.px + s.node / 2
                local y = cell.py + (s.node - size) / 2
                local lefts = { cx - gap / 2 - size, cx + gap / 2 }
                for i, node in ipairs({ a, bNode }) do
                    local other = (i == 1) and bNode or a
                    n = n + 1
                    local btn = self:AcquireNode(n)
                    Node.Set(btn, node, { size = size, faded = other.plan > 0 and node.plan == 0, search = Hit(node) })
                    btn:ClearAllPoints()
                    btn:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", lefts[i], -y)
                end
                d = d + 1
                local decor = self:ChoiceDecor(d)
                local taken = a.plan > 0 or bNode.plan > 0
                local col = taken and T.c.lineOn or T.c.border2
                T.SetBorder(decor.bracket, col)
                decor.bracket:ClearAllPoints()
                decor.bracket:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", lefts[1] - 5, -(y - 5))
                decor.bracket:SetSize(size * 2 + gap + 10, size + 10)
                decor.pill:ClearAllPoints()
                decor.pill:SetPoint("CENTER", self.canvas, "TOPLEFT", cx, -(y + size / 2))
                decor.bracket:Show()
                decor.pill:Show()
            else
                for i, node in ipairs({ a, bNode }) do
                    n = n + 1
                    local btn = self:AcquireNode(n)
                    Node.Set(btn, node, { half = i, search = Hit(node) })
                    btn:ClearAllPoints()
                    btn:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", cell.px + (i - 1) * (s.half + 2), -cell.py)
                end
            end
        end
    end
    for i = n + 1, #self.nodes do
        self.nodes[i]:Hide()
        self.nodes[i].node = nil
    end
    for i = d + 1, #self.decor do
        self.decor[i].bracket:Hide()
        self.decor[i].pill:Hide()
    end
    self.hits = hits
    return self.frame:GetWidth(), self.frame:GetHeight()
end
