-- Slots: the game's specialization slots ("Specialization I" ... "XX"). Each slot keeps its own build and is
-- switched by casting its spell (SPEC_SWAP_SPELLS).
--
-- Taint rules (this addon runs insecure code):
--   * Casting is protected, so the menu casts through secure action buttons (Ui/SlotsMenu.lua). This file
--     never casts and never calls SpecializationUtil: its helpers hide UI panels and write the game's
--     slot-name table, which would taint the default UI.
--   * The game keeps slot names in a file only its secure code may write, so renames live in our
--     saved variables. Without a rename, a slot shows its spell's name, as the game's own slot list does.
local _, ns = ...
local Slots = {}
ns.Slots = Slots

local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X",
    "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX" }
Slots.ROMAN = ROMAN

function Slots.IsAvailable()
    return type(SPEC_SWAP_SPELLS) == "table" and #SPEC_SWAP_SPELLS > 0
        and C_CharacterAdvancement ~= nil and C_CharacterAdvancement.GetActiveSpecID ~= nil
end

function Slots.Count()
    return Slots.IsAvailable() and #SPEC_SWAP_SPELLS or 0
end

function Slots.Active()
    return Slots.IsAvailable() and C_CharacterAdvancement.GetActiveSpecID() or nil
end

function Slots.Spell(index)
    return SPEC_SWAP_SPELLS[index]
end

-- Name of the slot's spell (what a secure button casts), e.g. "Specialization II".
function Slots.SpellName(index)
    local spellID = Slots.Spell(index)
    return spellID and GetSpellInfo(spellID) or nil
end

function Slots.IsUnlocked(index)
    if index == 1 then return true end
    local spellID = Slots.Spell(index)
    return spellID ~= nil and spellID > 0 and IsSpellKnown(spellID) and true or false
end

local function CharacterNames(create)
    local db = ns.db
    if not db then return nil end
    local key = UnitName("player") .. "-" .. GetRealmName()
    if create then
        db.slotNames = db.slotNames or {}
        db.slotNames[key] = db.slotNames[key] or {}
    end
    return db.slotNames and db.slotNames[key]
end

function Slots.DefaultName(index)
    return Slots.SpellName(index) or ("Specialization " .. (ROMAN[index] or tostring(index)))
end

function Slots.Name(index)
    local names = CharacterNames(false)
    return (names and names[index]) or Slots.DefaultName(index)
end

-- The edit box limits names to 36 letters; no byte-based cut here, it could split a UTF-8 letter.
function Slots.Rename(index, name)
    name = strtrim(name or "")
    local names = CharacterNames(true)
    if not names then return end
    if name == "" or name == Slots.DefaultName(index) then
        names[index] = nil
    else
        names[index] = name
    end
end

-- Rows for the menu: every unlocked slot plus the next locked ones (at most two), so players see that more exist.
function Slots.List()
    local rows, locked = {}, 0
    local active = Slots.Active()
    for index = 1, Slots.Count() do
        local unlocked = Slots.IsUnlocked(index)
        if unlocked or locked < 2 then
            rows[#rows + 1] = { index = index, name = Slots.Name(index), unlocked = unlocked, active = index == active }
        end
        if not unlocked then locked = locked + 1 end
    end
    return rows, Slots.Count()
end

-- Why a switch cannot start now, or nil when it can. Checked before staged changes are discarded.
function Slots.BlockReason(index)
    if InCombatLockdown() then return "You cannot switch specializations in combat." end
    if not Slots.IsUnlocked(index) then return "That slot is not unlocked." end
    if index == Slots.Active() then return "That slot is already active." end
    if GetUnitSpeed("player") > 0 then return ERR_CHANGE_SPEC_MOVING or "You cannot switch specializations while moving." end
    return nil
end
