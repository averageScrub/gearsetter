std = "lua51"
max_line_length = 120
files["Gearsetter/Data"] = { max_line_length = false }
files["tests"] = {
    std = "+busted",
    read_globals = { "SlashCmdList", "GameTooltip", "ItemLocation", "EquipPendingItem", "CancelPendingEquip" },
}

globals = { "GearsetterDB", "SLASH_GEARSETTER1", "SlashCmdList", "UISpecialFrames" }

-- WoW API. Add names here as they are used, so typos are caught.
read_globals = {
    "C_ClassTalents",
    "C_Container",
    "C_Item",
    "C_PlayerInfo",
    "C_SpecializationInfo",
    "C_Timer",
    "CharacterSecondaryHandSlot",
    "ClearCursor",
    "CreateFrame",
    "CursorHasItem",
    "EquipCursorItem",
    "GameRulesUtil",
    "GameTooltip",
    "GetCursorInfo",
    "GetInventoryItemLink",
    "HandleModifiedItemClick",
    "InCombatLockdown",
    "IsItemPreferredArmorType",
    "ItemLocation",
    "GetSpecializationNameForSpecID",
    "LE_UNIT_STAT_AGILITY",
    "LE_UNIT_STAT_STRENGTH",
    "LOCALIZED_CLASS_NAMES_MALE",
    "PanelTemplates_SetNumTabs",
    "PanelTemplates_SetTab",
    "PaperDollFrame",
    "PaperDollItemsFrame",
    "StaticPopup_Visible",
    "UIParent",
    "UnitLevel",
    "hooksecurefunc",
    "strtrim",
    "tContains",
    -- Slot names, already translated by the game.
    "BACKSLOT",
    "CHESTSLOT",
    "FEETSLOT",
    "FINGER0SLOT",
    "FINGER1SLOT",
    "HANDSSLOT",
    "HEADSLOT",
    "LEGSSLOT",
    "MAINHANDSLOT",
    "NECKSLOT",
    "SECONDARYHANDSLOT",
    "SHOULDERSLOT",
    "TRINKET0SLOT",
    "TRINKET1SLOT",
    "WAISTSLOT",
    "WRISTSLOT",
}
