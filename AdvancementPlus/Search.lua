-- Search: matches talents by name or tooltip text. Tooltip text is read once per spell and cached.
local _, ns = ...
local Search = {}
ns.Search = Search

local cache = {}
local misses = {}   -- spellID -> empty answers so far; spells with no text stop being re-read after MAX_MISSES
local MAX_MISSES = 3
local tip

local function TooltipText(spellID)
    if not spellID then return "" end
    local text = cache[spellID]
    if text then return text end
    local parts = {}
    if GetSpellDescription then
        local description = GetSpellDescription(spellID)
        if description and description ~= "" then parts[1] = description end
    end
    if #parts == 0 then
        if not tip then
            tip = CreateFrame("GameTooltip", "AdvancementPlusScanTip", nil, "GameTooltipTemplate")
        end
        tip:SetOwner(WorldFrame, "ANCHOR_NONE")
        tip:ClearLines()
        if tip.SetSpellByID then
            tip:SetSpellByID(spellID)
        else
            tip:SetHyperlink("spell:" .. spellID)
        end
        for i = 2, tip:NumLines() do
            local line = _G["AdvancementPlusScanTipTextLeft" .. i]
            local t = line and line:GetText()
            if t then parts[#parts + 1] = t end
        end
        tip:Hide()
    end
    text = strlower(table.concat(parts, " "))
    if text == "" then
        -- an empty answer may mean the spell is not loaded yet: ask again a few times, then accept it
        misses[spellID] = (misses[spellID] or 0) + 1
        if misses[spellID] < MAX_MISSES then return text end
    end
    cache[spellID] = text
    return text
end

-- Returns the lower-case query, or nil when there is nothing to search for (under 2 letters).
function Search.Normalize(query)
    query = strlower(strtrim(query or ""))
    if #query < 2 then return nil end
    return query
end

-- query must come from Search.Normalize.
function Search.Match(node, query)
    if strfind(strlower(node.name), query, 1, true) then return true end
    -- the first rank is enough: later ranks only change numbers
    return strfind(TooltipText(node.spells[1]), query, 1, true) ~= nil
end
