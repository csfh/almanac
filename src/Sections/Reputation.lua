-- Section "reputation": every faction with its standing. A collapsed header hides the factions under it. The
-- collapsed-header reader opens headers top down, so a header inside a collapsed one is met once its parent is open,
-- and closes afterwards the ones it opened. Collapse goes through Almanac.call. At logout the headers are left alone,
-- and one that is still collapsed marks the section partial so the previous snapshot is kept. A header without its
-- own standing is only the name above the rows under it.

local _, Almanac = ...
local call = Almanac.call

Almanac.RegisterSection("reputation", function()
    local header
    return Almanac.readCollapsed("reputation", {
        ready = function() return Almanac.api("C_Reputation.GetFactionDataByIndex") end,
        count = function() return call("C_Reputation.GetNumFactions") or 0 end,
        row = function(index) return call("C_Reputation.GetFactionDataByIndex", index) end,
        isHeader = function(faction) return faction.isHeader end,
        isCollapsed = function(faction) return faction.isCollapsed end,
        key = function(faction) return faction.name end,
        expand = Almanac.api("C_Reputation.ExpandFactionHeader"),
        collapse = function(index) call("C_Reputation.CollapseFactionHeader", index) end,
        pass = "top",
    }, function(faction)
        if faction.isHeader and not faction.isHeaderWithRep then
            header = faction.name
            return nil
        end
        if faction.isHeader then header = faction.name end
        return {
            factionID = faction.factionID, name = faction.name, header = header, standing = faction.reaction,
            standingLabel = _G["FACTION_STANDING_LABEL" .. tostring(faction.reaction)],
            value = faction.currentStanding, floor = faction.currentReactionThreshold, ceiling = faction.nextReactionThreshold,
            atWar = faction.atWarWith or nil, watched = faction.isWatched or nil, accountWide = faction.isAccountWide or nil,
        }
    end, function(factions)
        local watched = call("C_Reputation.GetWatchedFactionData")
        return { factions = factions, watched = type(watched) == "table" and watched.name or nil }
    end)
end)
