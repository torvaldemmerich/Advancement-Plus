-- Wardrobe models: how one appearance is shown on a model frame (tiles and the big character), following the game's
-- own Wardrobe (Descension_AppearanceUI/AppearanceModelMixin.lua): items are tried on a lightly dressed player and
-- framed with the appearance's UI camera; weapons and illusions use the game's weapon display creature (44472);
-- creatures show their display; item sets and outfits are dressed piece by piece.
local _, ns = ...
local WData = ns.WardrobeData
local WModels = {}
ns.WardrobeModels = WModels

local WEAPON_DISPLAY = 44472 -- creature the game's Wardrobe uses to show weapons and illusions
local WEAPON_SLOTS = { [16] = true, [17] = true, [18] = true }

local function Safe(fn, ...)
    if type(fn) == "function" then pcall(fn, ...) end
end

-- Runs fn once the item is in the client cache (fn is skipped if the model has moved on meanwhile).
local function WhenLoaded(model, token, itemID, fn)
    local run = function()
        if model.token == token then fn() end
    end
    if Item and Item.CreateFromID and itemID then
        Item:CreateFromID(itemID):ContinueOnLoad(run)
    else
        run()
    end
end

local function Camera(model, camera)
    if camera and model.ApplyUICamera then Safe(model.ApplyUICamera, model, camera, true) end
    if model.FreezeSequence then Safe(model.FreezeSequence, model) end
end

-- A player model wearing only the neutral pieces the game uses for that slot (so the item stands out).
local function DressBase(model, slot)
    if SetModelApplyComponents then SetModelApplyComponents(false) end
    model:SetUnit("player")
    if SetModelApplyComponents then SetModelApplyComponents(true) end
    model:Undress()
    local setup = WARDROBE_MODEL_SETUP and slot and WARDROBE_MODEL_SETUP[slot]
    if setup and WARDROBE_MODEL_SETUP_GEAR then
        for gearSlot, show in pairs(setup) do
            if show and WARDROBE_MODEL_SETUP_GEAR[gearSlot] then model:TryOn(WARDROBE_MODEL_SETUP_GEAR[gearSlot]) end
        end
    end
end

local function ItemSlot(itemID, categoryID)
    if GetItemInventoryType and INVTYPE_INDEX_TO_SLOT then
        local ok, invType = pcall(GetItemInventoryType, itemID)
        if ok and invType and INVTYPE_INDEX_TO_SLOT[invType] then return INVTYPE_INDEX_TO_SLOT[invType] end
    end
    local cat = categoryID and AppearanceUtil and AppearanceUtil.GetCategorySlotID and AppearanceUtil.GetCategorySlotID(categoryID)
    return cat
end

local function ShowCreature(model, token, displayID, after)
    if model.SetDisplayInfo then
        -- the game's extension takes a callback once the creature is loaded
        Safe(model.SetDisplayInfo, model, displayID, function()
            if model.token == token and after then after() end
        end)
    else
        model:SetCreature(displayID)
        if after then after() end
    end
end

-- Shows info (from WData.Info) on model. categoryID: the category it was listed in. Returns nothing; may finish later.
function WModels.Show(model, info, categoryID)
    local token = {}
    model.token = token
    model:ClearModel()
    model:SetPosition(0, 0, 0)
    model:SetFacing(-0.3)
    if model.icon then model.icon:Hide() end
    local dType, displayID = info.displayType, info.displayID

    if info.outfit then
        DressBase(model, nil)
        for _, id in pairs(WData.OutfitPieces(info.id)) do
            if type(id) == "number" and id ~= 0 then
                local piece = WData.Info(id)
                if piece.displayType == "APPEARANCE_DISPLAY_TYPE_ITEM" and piece.displayID then
                    local itemID = piece.displayID
                    WhenLoaded(model, token, itemID, function() model:TryOn(itemID) end)
                end
            end
        end
        model:SetFacing(0)
    elseif dType == "APPEARANCE_DISPLAY_TYPE_ITEM" then
        local slot = ItemSlot(displayID, categoryID)
        if WEAPON_SLOTS[slot] then
            ShowCreature(model, token, WEAPON_DISPLAY, function()
                WhenLoaded(model, token, displayID, function()
                    model:TryOn(displayID)
                    Camera(model, info.camera)
                end)
            end)
        else
            DressBase(model, slot)
            Camera(model, info.camera)
            WhenLoaded(model, token, displayID, function() model:TryOn(displayID) end)
        end
    elseif dType == "APPEARANCE_DISPLAY_TYPE_CREATURE" then
        ShowCreature(model, token, displayID, function() Camera(model, info.camera) end)
    elseif dType == "APPEARANCE_DISPLAY_TYPE_ITEM_ENCHANT" then
        local slot = AppearanceUtil and AppearanceUtil.GetIllusionCategorySlotID and AppearanceUtil.GetIllusionCategorySlotID(categoryID)
            or INVSLOT_MAINHAND or 16
        local weapon = GetInventoryItemID("player", slot) or GetInventoryItemID("player", INVSLOT_MAINHAND or 16) or 25
        ShowCreature(model, token, WEAPON_DISPLAY, function()
            WhenLoaded(model, token, weapon, function()
                model:TryOn(string.format("item:%d:%d", weapon, displayID), slot)
                if C_UICamera and C_UICamera.GetItemCameraID then Camera(model, C_UICamera.GetItemCameraID(weapon)) end
            end)
        end)
    elseif dType == "APPEARANCE_DISPLAY_TYPE_STATIC_SPELL_VISUAL" or dType == "APPEARANCE_DISPLAY_TYPE_ANIMATED_SPELL_VISUAL" then
        DressBase(model, nil)
        model:SetFacing(-0.65)
        model:SetPosition(-0.12, 0, -0.05)
        if dType == "APPEARANCE_DISPLAY_TYPE_STATIC_SPELL_VISUAL" then
            Safe(model.SetSpellVisual, model, displayID, info.visual or 0)
        else
            Safe(model.SetSpell, model, displayID, info.visual or 0)
        end
    elseif dType == "APPEARANCE_DISPLAY_TYPE_ITEM_SET" then
        DressBase(model, nil)
        model:SetFacing(0)
        model:SetPosition(0.58, 0, -0.05)
        local pieces = C_ItemSet and C_ItemSet.GetAppearances and C_ItemSet.GetAppearances(displayID) or {}
        for _, id in pairs(pieces) do
            if id ~= 0 then
                local piece = WData.Info(id)
                if piece.displayType == "APPEARANCE_DISPLAY_TYPE_ITEM" and piece.displayID then
                    local itemID = piece.displayID
                    WhenLoaded(model, token, itemID, function() model:TryOn(itemID) end)
                end
            end
        end
    elseif dType == "APPEARANCE_DISPLAY_TYPE_SPELL" then
        if model.icon then
            local _, _, icon = GetSpellInfo(displayID or 0)
            model.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            model.icon:Show()
        end
    end
end

-- The big character: your current look (as the game renders you), the staged changes, then the previews (looks
-- clicked but not collected), in click order. previews: list of WData.Info entries.
local function TryOnLook(model, token, info)
    if info.displayType == "APPEARANCE_DISPLAY_TYPE_ITEM" and info.displayID then
        local itemID = info.displayID
        WhenLoaded(model, token, itemID, function() model:TryOn(itemID) end)
    elseif info.displayType == "APPEARANCE_DISPLAY_TYPE_ITEM_SET" and C_ItemSet and C_ItemSet.GetAppearances then
        for _, id in pairs(C_ItemSet.GetAppearances(info.displayID) or {}) do
            local piece = id ~= 0 and WData.Info(id)
            if piece and piece.displayType == "APPEARANCE_DISPLAY_TYPE_ITEM" and piece.displayID then model:TryOn(piece.displayID) end
        end
    elseif info.outfit then
        for _, id in pairs(WData.OutfitPieces(info.id)) do
            local piece = type(id) == "number" and id ~= 0 and WData.Info(id)
            if piece and piece.displayType == "APPEARANCE_DISPLAY_TYPE_ITEM" and piece.displayID then model:TryOn(piece.displayID) end
        end
    end
end

function WModels.ShowCharacter(model, previews)
    model.token = {}
    model:SetUnit("player")
    for _, p in ipairs(WData.PendingList()) do
        local info = WData.Info(p.id)
        if info.reset then
            -- back to the item's own look: try the equipped item on (it shows without the look on it)
            local itemID = WData.EquippedItem(p.category)
            if itemID then model:TryOn(itemID) end
        elseif info.displayType == "APPEARANCE_DISPLAY_TYPE_ITEM" and info.displayID then
            model:TryOn(info.displayID)
        end
    end
    for _, info in ipairs(previews or {}) do TryOnLook(model, model.token, info) end
end
