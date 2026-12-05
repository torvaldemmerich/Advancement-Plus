-- State: builds the view model from the game. No UI code here.
local _, ns = ...
local Api = ns.Api
local State = {}
ns.State = State

local RAIL_MIN_X = 10   -- spec-tree column holding the level passives / free choices

local function NodeState(node)
    if node.plan > node.known then return "added" end
    if node.plan < node.known then return "removed" end
    if node.plan > 0 then return "learned" end
    if node.canAdd then return "available" end
    return "locked"
end

local function BuildTree(classToken, tabToken, level)
    local isClass = (tabToken == Api.CLASS_TAB)
    local tree = { tabToken = tabToken, isClass = isClass, nodes = {}, cells = {}, gates = {}, byId = {} }
    tree.invest = Api.TabInvestment(classToken, tabToken)

    local cellsByKey = {}
    local maxX, maxY, railMaxY = 0, 0, -1
    for _, entry in ipairs(Api.Entries(classToken, tabToken)) do
        local spells = entry.Spells or {}
        local node = {
            id = entry.ID,
            entry = entry,
            name = entry.Name or ("#" .. tostring(entry.ID)),
            x = tonumber(entry.PositionX) or 0,
            y = tonumber(entry.PositionY) or 0,
            group = entry.Group or 0,
            gate = (isClass and entry.RequiredTabAEInvestment or entry.RequiredTabTEInvestment) or 0,
            cost = (isClass and entry.AECost or entry.TECost) or 0,
            levelReq = entry.RequiredLevel or 0,
            max = math.max(#spells, 1),
            spells = spells,
            known = Api.KnownRank(entry.ID),
            plan = Api.PlanRank(entry.ID),
            canAdd = Api.CanAdd(entry.ID),
            canRemove = Api.CanRemove(entry.ID),
        }
        if entry.Icon and entry.Icon ~= "" then
            node.icon = "Interface\\Icons\\" .. entry.Icon
        else
            node.icon = Api.SpellIcon(spells[1]) or "Interface\\Icons\\INV_Misc_QuestionMark"
        end
        node.rail = (not isClass) and node.x >= RAIL_MIN_X
        node.state = NodeState(node)
        node.gateLocked = node.gate > 0 and tree.invest < node.gate
        node.levelLocked = node.levelReq > level

        tree.nodes[#tree.nodes + 1] = node
        tree.byId[node.id] = node
        if node.rail then
            railMaxY = math.max(railMaxY, node.y)
        else
            maxX = math.max(maxX, node.x)
        end
        maxY = math.max(maxY, node.y)

        local key = node.x .. ":" .. node.y
        local cell = cellsByKey[key]
        if not cell then
            cell = { x = node.x, y = node.y, rail = node.rail, nodes = {} }
            cellsByKey[key] = cell
            tree.cells[#tree.cells + 1] = cell
        end
        cell.nodes[#cell.nodes + 1] = node
    end
    for _, cell in ipairs(tree.cells) do
        table.sort(cell.nodes, function(a, b) return a.id < b.id end)
    end
    tree.maxX, tree.maxY, tree.hasRail = maxX, maxY, railMaxY >= 0

    -- One gate line per distinct requirement, at the first row that needs it.
    local gateRows = {}
    for _, node in ipairs(tree.nodes) do
        if node.gate > 0 and not node.rail and (not gateRows[node.gate] or node.y < gateRows[node.gate]) then
            gateRows[node.gate] = node.y
        end
    end
    for value, row in pairs(gateRows) do
        tree.gates[#tree.gates + 1] = { value = value, row = row, open = tree.invest >= value }
    end
    table.sort(tree.gates, function(a, b) return a.row < b.row end)
    return tree
end

function State.Build()
    local model = { ok = false }
    if not Api.IsAvailable() then
        model.error = "The Character Advancement API is not available on this client."
        return model
    end
    model.classToken = Api.ClassToken()
    model.level = UnitLevel("player")
    model.specID = Api.ActiveSpecID()
    model.spec = Api.SpecInfo(model.specID)
    model.specToken = Api.SpecToken(model.spec)
    model.specs = Api.Specs()
    model.pending = Api.IsPending()
    model.runes = Api.RunesHeld()
    model.remainingAE, model.remainingTE = Api.Remaining()

    if not model.classToken then
        model.error = "Unknown class."
        return model
    end

    model.class = BuildTree(model.classToken, Api.CLASS_TAB, model.level)
    model.class.spent = model.class.invest
    model.class.total = model.class.invest + model.remainingAE
    if model.specToken then
        model.specTree = BuildTree(model.classToken, model.specToken, model.level)
        model.specTree.spent = model.specTree.invest
        model.specTree.total = model.specTree.invest + model.remainingTE
    end

    model.changes = {}
    for _, tree in ipairs({ model.class, model.specTree }) do
        for _, node in ipairs(tree.nodes) do
            if node.plan ~= node.known then
                model.changes[#model.changes + 1] = node
            end
        end
    end
    table.sort(model.changes, function(a, b) return a.name < b.name end)

    if model.pending then
        model.apply = Api.ApplyInfo()
    end
    model.ok = true
    return model
end

function State.Debug()
    local Print = ns.Print
    if not Api.IsAvailable() then
        Print("C_CharacterAdvancement / C_ClassInfo / CharacterAdvancementUtil missing.")
        return
    end
    local model = State.Build()
    Print(string.format("class=%s file=%s level=%s specID=%s specToken=%s pending=%s runes=%s",
        tostring(model.classToken), tostring(Api.ClassFile()), tostring(model.level), tostring(model.specID),
        tostring(model.specToken), tostring(model.pending), tostring(model.runes)))
    for _, tree in ipairs({ model.class, model.specTree }) do
        if tree then
            local cells, choices, rail = #tree.cells, 0, 0
            for _, cell in ipairs(tree.cells) do
                if #cell.nodes > 1 then choices = choices + 1 end
                if cell.rail then rail = rail + 1 end
            end
            Print(string.format("tree %s: %d nodes, %d cells, %d choice cells, %d rail cells, spent %d/%d, grid %dx%d, gates %d",
                tostring(tree.tabToken), #tree.nodes, cells, choices, rail, tree.spent or 0, tree.total or 0,
                tree.maxX + 1, tree.maxY + 1, #tree.gates))
        end
    end
    if model.apply then
        Print(string.format("apply ok=%s marks=%s gold=%s reason=%s", tostring(model.apply.ok),
            tostring(model.apply.marks), tostring(model.apply.gold), tostring(model.apply.reason)))
    end
    Print("share: " .. tostring(ns.Share.BuildUrl(model)))
end
