-- Section "reputation": every faction with its standing. Collapsed faction headers hide their children, so they are
-- expanded for the moment of reading and collapsed again afterwards. At logout (Almanac.loggingOut, see Core.lua) they
-- are left alone, so the factions under a collapsed header are missing from that snapshot.

local _, Almanac = ...
local call = Almanac.call

local function factionList()
    local list = {}
    for index = 1, (call("C_Reputation.GetNumFactions") or 0) do
        local data = call("C_Reputation.GetFactionDataByIndex", index)
        if type(data) == "table" then list[#list + 1] = { index = index, data = data } end
    end
    return list
end

Almanac.RegisterSection("reputation", function()
    if not Almanac.api("C_Reputation.GetFactionDataByIndex") then return nil end

    -- Top down, one header at a time (not ExpandAllFactionHeaders): a collapsed header inside a collapsed one is only met
    -- once its parent is open, and what was collapsed must be collapsed again afterwards.
    local collapsed = {}
    local expand = not Almanac.loggingOut and Almanac.api("C_Reputation.ExpandFactionHeader")
    local index = 1
    while expand and index <= (call("C_Reputation.GetNumFactions") or 0) and index <= 500 do
        local data = call("C_Reputation.GetFactionDataByIndex", index)
        if type(data) == "table" and data.isHeader and data.isCollapsed and not collapsed[data.name] then
            collapsed[data.name] = true
            pcall(expand, index)
        end
        index = index + 1
    end

    local ok, result = pcall(function()
        local factions, header = {}, nil
        for _, item in ipairs(factionList()) do
            local d = item.data
            if Almanac.loggingOut and d.isHeader and d.isCollapsed then Almanac.MarkPartial("reputation") end
            if d.isHeader and not d.isHeaderWithRep then
                header = d.name
            else
                if d.isHeader then header = d.name end
                factions[#factions + 1] = {
                    factionID = d.factionID, name = d.name, header = header, standing = d.reaction,
                    standingLabel = _G["FACTION_STANDING_LABEL" .. tostring(d.reaction)],
                    value = d.currentStanding, floor = d.currentReactionThreshold, ceiling = d.nextReactionThreshold,
                    atWar = d.atWarWith or nil, watched = d.isWatched or nil, accountWide = d.isAccountWide or nil,
                }
            end
        end
        local watched = call("C_Reputation.GetWatchedFactionData")
        return { factions = factions, watched = type(watched) == "table" and watched.name or nil }
    end)

    -- collapse back what was collapsed, bottom up so the indexes above stay put
    if next(collapsed) then
        local list = factionList()
        for i = #list, 1, -1 do
            if list[i].data.isHeader and collapsed[list[i].data.name] then
                call("C_Reputation.CollapseFactionHeader", list[i].index)
            end
        end
    end
    if not ok then error(result, 0) end
    return result
end)
