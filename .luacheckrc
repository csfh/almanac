-- Luacheck settings for Almanac. Run from the addon root: luacheck .
std = "lua51"
max_line_length = false

-- What the addon writes: its saved variables, its public table, the compartment line's three functions, and the game's
-- list of windows Escape closes (the viewer joins it).
globals = {
    "UISpecialFrames",
    "AlmanacDB",
    "Almanac",
    "Almanac_OnAddonCompartmentClick", "Almanac_OnAddonCompartmentEnter", "Almanac_OnAddonCompartmentLeave",
}

-- What the game provides and the addon only reads (Forever client, Interface 16001).
read_globals = { "InCombatLockdown",
    -- frames, tables and constants
    "UIParent", "GameTooltip", "Enum", "NUM_BAG_SLOTS",
    -- functions
    "CreateFrame", "GetTime", "GetRealmName", "GetNormalizedRealmName", "GetLocale", "GetCurrentRegion",
    "GetBuildInfo", "UnitName", "UnitGUID", "UnitClass", "UnitRace", "UnitSex", "UnitLevel", "UnitHealthMax",
    "issecretvalue", "debugprofilestop", "random", "time", "date",
    -- namespaces
    "C_Timer", "C_AddOns",
    -- the game's Settings
    "Settings", "CreateSettingsButtonInitializer",
    -- the game's scroll list (the viewer)
    "CreateScrollBoxListLinearView", "ScrollUtil", "CreateDataProvider", "ScrollBoxConstants",
    -- Swatch (a dependency): the fonts
    "Swatch",
}

-- The offline tests stand in for the game: they set its globals.
files["tools/"] = { ignore = { "111", "112", "121", "122", "212/self" } }
