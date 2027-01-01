std = "lua51"
max_line_length = 120
files["Gearsetter/Data"] = { max_line_length = false }
files["tests"] = { std = "+busted", read_globals = { "SlashCmdList", "GearsetterProbeDB" } }

globals = { "GearsetterDB", "GearsetterProbeDB", "SLASH_GEARSETTER1", "SlashCmdList" }

-- WoW API. Add names here as they are used, so typos are caught.
read_globals = {
    "C_ClassTalents",
    "C_Container",
    "C_Item",
    "C_PlayerInfo",
    "C_SpecializationInfo",
    "C_Timer",
    "CharacterFrame",
    "CharacterMainHandSlot",
    "CharacterSecondaryHandSlot",
    "ClearCursor",
    "CreateFrame",
    "CursorHasItem",
    "EquipCursorItem",
    "GetBuildInfo",
    "GetInventoryItemLink",
    "GetTime",
    "InCombatLockdown",
    "ItemLocation",
    "PaperDollFrame",
    "PaperDollItemsFrame",
    "UnitClass",
    "UnitLevel",
    "date",
}
