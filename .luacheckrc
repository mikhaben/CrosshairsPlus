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
    "C_AddOns",
    "C_NamePlate",
    "C_Timer",
    "CreateFrame",
    "CrosshairsPlusFrame",
    "FACTION_BAR_COLORS",
    "GameFontNormal",
    "GetAddOnMemoryUsage",
    "GetCVar",
    "GetTime",
    "GetUnitName",
    "issecretvalue",
    "LibStub",
    "RAID_CLASS_COLORS",
    "Settings",
    "UIParent",
    "UnitCanAttack",
    "UnitClass",
    "UnitClassification",
    "UnitExists",
    "UnitIsDead",
    "UnitIsEnemy",
    "UnitIsPlayer",
    "UnitIsTapDenied",
    "UnitIsUnit",
    "UnitLevel",
    "UnitReaction",
    "UnitThreatSituation",
    "UpdateAddOnMemoryUsage",
}

files["test/perf/"] = { std = "max" }
