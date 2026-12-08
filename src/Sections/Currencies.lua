-- Section "currencies": every currency the character has, with amounts and caps. A collapsed header hides the
-- currencies under it. The collapsed-header reader opens headers top down and closes them again through
-- C_CurrencyInfo.ExpandCurrencyList (Almanac.call, true to open and false to close). A header is collapsed when it is
-- not expanded. Headers are not rows. At logout they are left alone, and one that is still collapsed marks the
-- section partial so the previous snapshot is kept.

local _, Almanac = ...
local call = Almanac.call

Almanac.RegisterSection("currencies", function()
    local header
    return Almanac.readCollapsed("currencies", {
        -- 0 is no list, same as a missing call: the section is left out of the snapshot.
        ready = function()
            local size = call("C_CurrencyInfo.GetCurrencyListSize")
            if size == 0 then return nil end
            return size
        end,
        count = function() return call("C_CurrencyInfo.GetCurrencyListSize") or 0 end,
        row = function(index) return call("C_CurrencyInfo.GetCurrencyListInfo", index) end,
        isHeader = function(info) return info.isHeader end,
        isCollapsed = function(info) return not info.isHeaderExpanded end,
        key = function(info) return info.name end,
        expand = function(index) call("C_CurrencyInfo.ExpandCurrencyList", index, true) end,
        collapse = function(index) call("C_CurrencyInfo.ExpandCurrencyList", index, false) end,
        pass = "top",
    }, function(info)
        if info.isHeader then
            header = info.name
            return nil
        end
        return {
            currencyID = info.currencyID, name = info.name, header = header, quantity = info.quantity, max = info.maxQuantity,
            weeklyEarned = info.quantityEarnedThisWeek, weeklyMax = info.maxWeeklyQuantity, totalEarned = info.totalEarned,
            discovered = info.discovered, backpack = info.isShowInBackpack or nil, accountWide = info.isAccountWide or nil,
        }
    end, function(list)
        return { list = list }
    end)
end)
