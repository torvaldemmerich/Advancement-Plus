std = "lua51"
max_line_length = 140
-- Globals this addon defines (WoW requires these names).
globals = {
    "BINDING_NAME_COAPLANNER_VANITY",
    "AdvancementPlus", "AdvancementPlusDB", "SlashCmdList", "SLASH_COAPLANNER1", "SLASH_COAPLANNER2", "SLASH_COAPLANNER3",
    "BINDING_HEADER_COAPLANNER", "BINDING_NAME_COAPLANNER_TOGGLE", "StaticPopupDialogs", "UISpecialFrames",
    "ToggleCollections",
}
-- WoW 3.3.5 + Ascension client globals we read.
read_globals = {
    "geterrorhandler",
    "time",
    "C_CharacterAdvancement", "C_ClassInfo", "C_GameMode", "CharacterAdvancementUtil", "BuildCreatorUtil",
    "SPEC_SWAP_SPELLS", "IsSpellKnown", "GetSpellDescription",
    "UnitName", "GetRealmName", "WorldFrame", "strfind", "GetUnitSpeed", "ERR_CHANGE_SPEC_MOVING",
    "C_VanityCollection", "wipe", "C_Hook", "BreakUpLargeNumbers", "bit", "Item", "GetItemQualityColor", "GetItemInfo",
    "ItemData", "GetCursorPosition", "GetAuctionItemSubClasses", "TryCacheItem", "date", "GetTime",
    "C_Appearance", "C_AppearanceCollection", "C_AppearanceOutfit", "AppearanceUtil", "C_ItemSet", "WARDROBE_MODEL_SETUP",
    "WARDROBE_MODEL_SETUP_GEAR", "GetInventoryItemID", "GetInventoryItemTexture", "INVSLOT_MAINHAND", "SetModelApplyComponents", "RunNextFrame",
    "GetItemIcon", "TRANSMOG_AVAILABLE_ON_WEB", "TRANSMOG_AVAILABLE_ON_BAZAAR", "C_UICamera", "GetItemInventoryType",
    "INVTYPE_INDEX_TO_SLOT",
    "Const", "Enum", "Collections", "IsCustomClass", "Internal_CopyToClipboard", "LineMixin", "Mixin",
    "Vector2D", "CreateVector2D", "CreateFrame", "UIParent", "GameTooltip", "DEFAULT_CHAT_FRAME", "UIErrorsFrame",
    "UnitClass", "UnitLevel", "GetItemCount", "GetSpellInfo", "GetSpellLink", "GetCoinTextureString",
    "InCombatLockdown", "IsModifiedClick", "ChatEdit_InsertLink", "PlaySound", "StaticPopup_Show",
    "CANCEL", "APPLY", "DISCARD", "GO_BACK", "CA_UNABLE_TO_SAVE_PENDING_BUILD",
    "strmatch", "strlower", "strtrim", "tinsert",
}
