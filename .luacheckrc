-- Luacheck settings for Almanac. Run from the addon root: luacheck src --no-color
std = "lua51"
max_line_length = false

-- What the addon writes: its saved variables, its public table, its slash command and its two named frames.
globals = {
    "AlmanacDB",
    "Almanac",
    "SLASH_ALMANAC1",
    "AlmanacViewer",
    "AlmanacMinimapButton",
    "SlashCmdList", -- the one slash command is registered here
}

-- What the game provides and the addon only reads (Forever client, Interface 16001).
read_globals = {
    -- frames, tables and constants
    "UIParent", "Minimap", "GameTooltip", "Enum", "UISpecialFrames", "NUM_BAG_SLOTS",
    -- functions
    "CreateFrame", "GetTime", "GetRealmName", "GetNormalizedRealmName", "GetLocale", "GetMinimapShape",
    "GetCursorPosition", "GetCurrentRegion", "GetBuildInfo", "UnitName", "UnitGUID", "UnitClass", "UnitRace",
    "UnitSex", "UnitLevel", "UnitHealthMax", "issecretvalue", "debugprofilestop", "random", "time", "date",
    -- namespaces
    "C_Timer", "C_AddOns",
}
