-- Share: coa-core.org calculator links (build and import).
-- Format: https://coa-core.org/talents/<Class>?spec=<tabId>&level=<n>&build=<id>,<id>x<rank>,...
-- The site lists every entry with a rank in the class tree and the active spec tree, except the spec's
-- identity passive (specInfo.PassiveID), sorted by id.
local _, ns = ...
local Api = ns.Api
local Share = {}
ns.Share = Share

local BASE = "https://coa-core.org/talents/"

local function ClassSlug(model)
    local first = model.class and model.class.nodes[1]
    return (first and first.entry.Class) or model.classToken
end
Share.ClassSlug = ClassSlug

-- Comparable form of a class name or site slug ("Knight of Xoroth" and "Knight-of-Xoroth" are equal).
function Share.SlugKey(text)
    return (strlower(text or ""):gsub("[%s_]", "-"))
end

function Share.TabId(tabToken)
    return tabToken and ns.TabIds and ns.TabIds[strlower(tabToken)] or nil
end

function Share.BuildUrl(model)
    if not (model and model.ok and model.specTree) then return nil end
    local identity = model.spec and model.spec.PassiveID
    local parts = {}
    local ids = {}
    for _, tree in ipairs({ model.class, model.specTree }) do
        for _, node in ipairs(tree.nodes) do
            if node.plan > 0 and node.id ~= identity then
                ids[#ids + 1] = node
            end
        end
    end
    table.sort(ids, function(a, b) return a.id < b.id end)
    for _, node in ipairs(ids) do
        parts[#parts + 1] = node.plan > 1 and (node.id .. "x" .. node.plan) or tostring(node.id)
    end
    local tabId = Share.TabId(model.specToken)
    return string.format("%s%s?spec=%s&level=%d&build=%s", BASE, ClassSlug(model), tostring(tabId or ""),
        model.level or 1, table.concat(parts, ","))
end

function Share.Copy(text)
    if text and Internal_CopyToClipboard then
        Internal_CopyToClipboard(text)
        return true
    end
    return false
end

-- Parse a calculator link. Returns { class, spec, level, entries = { {id, rank}, ... } } or nil, error.
function Share.Parse(text)
    text = strtrim(text or "")
    local class = text:match("talents/([%w_%-]+)")
    local spec = tonumber(text:match("[?&]spec=(%d+)") or "")
    local level = tonumber(text:match("[?&]level=(%d+)") or "")
    local build = text:match("[?&]build=([%dx,]*)")
    if not class or not build then
        return nil, "That does not look like a coa-core.org talent link."
    end
    local entries = {}
    for token in build:gmatch("[^,]+") do
        local id, rank = token:match("^(%d+)x?(%d*)$")
        if id then
            entries[#entries + 1] = { id = tonumber(id), rank = tonumber(rank) or 1 }
        end
    end
    return { class = class, spec = spec, level = level, entries = entries }
end

-- Import runs one pass per frame: adding an entry can unlock others (links, gates), so we keep
-- passing over the remaining entries until a pass adds nothing.
local importer = CreateFrame("Frame")
importer:Hide()

local function FinishImport(job)
    importer:Hide()
    importer.job = nil
    local missing, got = {}, 0
    for _, want in ipairs(job.entries) do
        if Api.PlanRank(want.id) >= want.rank then
            got = got + 1
        else
            local entry = C_CharacterAdvancement.GetEntryByInternalID(want.id)
            missing[#missing + 1] = (entry and entry.Name or tostring(want.id)) .. " " .. Api.PlanRank(want.id) .. "/" .. want.rank
        end
    end
    if #missing == 0 then
        ns.Print("Build staged (" .. got .. " talents). Review the changes, then click Apply.")
    else
        local list = #missing <= 6 and (": " .. table.concat(missing, ", ")) or "."
        ns.Print(string.format("Staged %d of %d talents. Not enough points or level for the rest%s",
            got, #job.entries, list))
    end
    if ns.UI then ns.UI:MarkDirty() end
end

importer:SetScript("OnUpdate", function(self)
    local job = self.job
    local added = false
    for _, want in ipairs(job.entries) do
        local before = Api.PlanRank(want.id)
        while before < want.rank and Api.Add(want.id) do
            added = true
            local now = Api.PlanRank(want.id)
            if now <= before then break end -- not reflected yet; try again next frame
            before = now
        end
    end
    job.idle = added and 0 or (job.idle + 1)
    job.passes = job.passes + 1
    if job.idle >= 3 or job.passes >= 60 then
        FinishImport(job)
    end
end)

function Share.IsImporting()
    return importer.job ~= nil
end

function Share.Import(text, model)
    if importer.job then
        ns.Print("An import is still running.")
        return false
    end
    local link, err = Share.Parse(text)
    if not link then
        ns.Print(err)
        return false
    end
    if Share.SlugKey(link.class) ~= Share.SlugKey(ClassSlug(model)) then
        ns.Print("That link is for " .. link.class .. ", you are playing " .. tostring(ClassSlug(model)) .. ".")
        return false
    end
    local wantTab = Share.TabId(model.specToken)
    if link.spec and wantTab and link.spec ~= wantTab then
        local name = tostring(link.spec)
        for tab, id in pairs(ns.TabIds) do
            if id == link.spec then name = tab end
        end
        ns.Print("That link is for the " .. name .. " specialization. Switch to it first, then import.")
        return false
    end
    if InCombatLockdown() then
        ns.Print("You cannot change talents in combat.")
        return false
    end
    Api.ResetAll()
    importer.job = { entries = link.entries, idle = 0, passes = 0 }
    importer:Show()
    return true
end
