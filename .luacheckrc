std = "lua51"
max_line_length = false
exclude_files = { "**/Libs/**", "build/**" }
ignore = { "212/self" }

globals = {
    "CrosshairsPlusDB",
    "SLASH_CROSSHAIRSPLUS1",
    "SLASH_CROSSHAIRSPLUS2",
    "SlashCmdList",
}

read_globals = {
    "BOOKTYPE_SPELL",
    "C_AddOns",
    "C_Item",
    "C_NamePlate",
    "C_Spell",
    "C_SpellBook",
    "C_AddOnProfiler",
    "C_Timer",
    "CheckInteractDistance",
    "CreateFrame",
    CrosshairsPlus = { fields = { RC = { read_only = false } } },
    "CrosshairsPlusFrame",
    "Enum",
    "FACTION_BAR_COLORS",
    "GameFontNormal",
    "GetAddOnMemoryUsage",
    "GetCVar",
    "GetInventoryItemLink",
    "GetInventorySlotInfo",
    "GetSpellBookItemName",
    "GetTime",
    "GetUnitName",
    "InCombatLockdown",
    "issecretvalue",
    "Item",
    "LibStub",
    "RAID_CLASS_COLORS",
    "Settings",
    "UIParent",
    "UnitCanAssist",
    "UnitCanAttack",
    "UnitClass",
    "UnitClassification",
    "UnitExists",
    "UnitIsDead",
    "UnitIsDeadOrGhost",
    "UnitIsEnemy",
    "UnitIsPlayer",
    "UnitIsTapDenied",
    "UnitIsUnit",
    "UnitLevel",
    "UnitRace",
    "UnitReaction",
    "UnitThreatSituation",
    "UpdateAddOnMemoryUsage",
    "tremove",
    "wipe",
}

files["test/perf/"] = { std = "max" }
