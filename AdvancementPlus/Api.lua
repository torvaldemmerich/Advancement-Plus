-- Api: the only file that talks to C_CharacterAdvancement / C_ClassInfo.
-- Every change goes through the same calls the official CoA talent window uses.
local _, ns = ...
local Api = {}
ns.Api = Api

local RUNE_OF_ASCENSION = 375250
local CLASS_TAB = "Class"

local function CA() return C_CharacterAdvancement end

function Api.IsAvailable()
    return C_CharacterAdvancement ~= nil and C_ClassInfo ~= nil and CharacterAdvancementUtil ~= nil
end

function Api.ClassFile()
    return select(2, UnitClass("player"))
end

-- Class name as the trees use it (e.g. "Ranger").
function Api.ClassToken()
    return CharacterAdvancementUtil.GetClassDBCByFile(Api.ClassFile())
end

Api.CLASS_TAB = CLASS_TAB

function Api.ActiveSpecID()
    return CA().GetActiveChrSpec()
end

function Api.SpecInfo(specID)
    return specID and C_ClassInfo.GetSpecInfoByID(specID) or nil
end

-- Tab name of a spec as the trees use it (e.g. "Dueling").
function Api.SpecToken(specInfo)
    return specInfo and CharacterAdvancementUtil.GetSpecDBCByFile(specInfo.Spec) or nil
end

function Api.Specs()
    local classFile = Api.ClassFile()
    local specs = {}
    for _, spec in ipairs(C_ClassInfo.GetAllSpecs(classFile) or {}) do
        local info = C_ClassInfo.GetSpecInfo(classFile, spec)
        if info then
            specs[#specs + 1] = info
        end
    end
    table.sort(specs, function(a, b) return (a.SortOrder or 0) < (b.SortOrder or 0) end)
    return specs
end

function Api.Entries(classToken, tabToken)
    return CA().GetEntriesByClass(classToken, tabToken, false) or {}
end

function Api.KnownRank(id)
    return CA().GetTalentRankByID(id) or 0
end

function Api.PlanRank(id)
    return CA().GetPendingRankByEntryID(id) or 0
end

function Api.CanAdd(id)
    return CA().CanAddByEntryID(id, 1) and true or false
end

function Api.CanRemove(id)
    return CA().CanRemoveByEntryID(id) and true or false
end

function Api.Add(id)
    if not Api.CanAdd(id) then return false end
    if CharacterAdvancementUtil.MarkForSwap then
        CharacterAdvancementUtil.MarkForSwap(nil)
    end
    CA().AddByEntryID(id, 1)
    return true
end

function Api.Remove(id)
    if not Api.CanRemove(id) then return false end
    if CharacterAdvancementUtil.MarkForSwap then
        CharacterAdvancementUtil.MarkForSwap(nil)
    end
    CA().RemoveByEntryID(id)
    return true
end

function Api.ResetTab(classToken, tabToken)
    CA().ClearPendingBuildByTab(classToken, tabToken, Const.CharacterAdvancement.OnlyClearAllowed)
end

function Api.ResetAll()
    CA().ClearPendingBuild(Const.CharacterAdvancement.OnlyClearAllowed)
end

function Api.IsPending()
    return CA().IsPending() and true or false
end

function Api.Undo()
    if BuildCreatorUtil and BuildCreatorUtil.ClearPendingBuildID then
        BuildCreatorUtil.ClearPendingBuildID()
    end
    CA().CancelPendingBuild()
end

-- Returns a table: ok, reason, traversalError, entryID, entryRank, marks, gold.
function Api.ApplyInfo()
    local ok, reason, traversalError, entryID, entryRank, marks, gold = CA().CanApplyPendingBuild()
    return {
        ok = ok and true or false, reason = reason, traversalError = traversalError,
        entryID = entryID, entryRank = entryRank, marks = marks or 0, gold = gold or 0,
    }
end

-- Same text the official Save button shows when the build cannot be applied.
function Api.ApplyErrorText(info)
    local err = (info.reason and _G[info.reason]) or info.reason or ""
    local entry = info.entryID and CA().GetEntryByInternalID(info.entryID)
    local traversal = info.traversalError and (_G[info.traversalError] or info.traversalError) or ""
    local ok, text = pcall(string.format, err, entry and entry.Name or tostring(info.entryID or ""), info.entryRank or "", traversal)
    return ok and text or err
end

-- Official apply path: shows the official cost confirmation when Runes or gold are charged.
function Api.Apply()
    CharacterAdvancementUtil.ConfirmApplyPendingBuild()
end

function Api.TabInvestment(classToken, tabToken)
    if tabToken == CLASS_TAB then
        return CA().GetPendingTabAEInvestment(classToken, tabToken, 0) or 0
    end
    return CA().GetPendingTabTEInvestment(classToken, tabToken, 0) or 0
end

function Api.Remaining()
    return CA().GetPendingRemainingAE() or 0, CA().GetPendingRemainingTE() or 0
end

function Api.RunesHeld()
    return GetItemCount(RUNE_OF_ASCENSION) or 0
end

function Api.CanSwitchSpec(specID)
    return CA().CanSwitchActiveChrSpec(specID)
end

function Api.SwitchSpec(specID)
    CA().SwitchActiveChrSpec(specID)
end

function Api.SpellIcon(spellID)
    local _, _, icon = GetSpellInfo(spellID or 0)
    return icon
end
