-- Section "currencies": every currency the character has, with amounts and caps. Collapsed headers are expanded for
-- the moment of reading and collapsed again afterwards. At logout (Almanac.loggingOut, see Core.lua) they are left
-- alone, so the currencies under a collapsed header are missing from that snapshot.

local _, Almanac = ...
local call = Almanac.call

Almanac.RegisterSection("currencies", function()
    local size = call("C_CurrencyInfo.GetCurrencyListSize")
    if not size then return nil end

    -- Top down: expanding a header reveals its children just below it, and a collapsed header among them is met next.
    local expandedByUs = {}
    local index = 1
    while not Almanac.loggingOut and index <= (call("C_CurrencyInfo.GetCurrencyListSize") or 0) and index <= 500 do
        local info = call("C_CurrencyInfo.GetCurrencyListInfo", index)
        if type(info) == "table" and info.isHeader and not info.isHeaderExpanded and not expandedByUs[info.name] then
            expandedByUs[info.name] = true
            call("C_CurrencyInfo.ExpandCurrencyList", index, true)
        end
        index = index + 1
    end

    local ok, result = pcall(function()
        local list, header = {}, nil
        for index = 1, (call("C_CurrencyInfo.GetCurrencyListSize") or 0) do
            local info = call("C_CurrencyInfo.GetCurrencyListInfo", index)
            if type(info) == "table" then
                if info.isHeader then
                    if Almanac.loggingOut and not info.isHeaderExpanded then Almanac.MarkPartial("currencies") end
                    header = info.name
                else
                    list[#list + 1] = {
                        currencyID = info.currencyID, name = info.name, header = header, quantity = info.quantity, max = info.maxQuantity,
                        weeklyEarned = info.quantityEarnedThisWeek, weeklyMax = info.maxWeeklyQuantity, totalEarned = info.totalEarned,
                        discovered = info.discovered, backpack = info.isShowInBackpack or nil, accountWide = info.isAccountWide or nil,
                    }
                end
            end
        end
        return { list = list }
    end)

    if next(expandedByUs) then
        for index = (call("C_CurrencyInfo.GetCurrencyListSize") or 0), 1, -1 do
            local info = call("C_CurrencyInfo.GetCurrencyListInfo", index)
            if type(info) == "table" and info.isHeader and expandedByUs[info.name] then
                call("C_CurrencyInfo.ExpandCurrencyList", index, false)
            end
        end
    end
    if not ok then error(result, 0) end
    return result
end)
