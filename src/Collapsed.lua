-- Reads a list whose collapsed headers hide the rows under them: quests, reputation and currencies.
--
-- The reader expands those headers, reads, and collapses them again. At logout it does neither. A section supplies the
-- game calls and how a row becomes a record. Logout is Almanac.loggingOut, set by Core around the logout snapshot
-- only, and only this reader checks it. While it is set, a header that is still collapsed marks the section partial
-- (Almanac.MarkPartial), so that snapshot keeps the previous copy of the section.
--
--   result = Almanac.readCollapsed(name, game, rowRecord, finish)
--
-- `name` is the section. A falsy `game.ready` leaves the section out and does not touch a header. `game.count` is the
-- length now, and nil counts as 0. `game.row(index)` is one row; a value that is not a table is dropped. `game.isHeader`
-- and `game.isCollapsed` say that this row is a closed header. `game.key(row, index)` names it, so the same header is
-- closed again. `game.expand(index)` and `game.collapse(index)` are the game calls, or nil when this client has none.
-- The reader pcalls both. With `game.requireBoth`, it expands only when both calls exist. `game.pass` is "bottom" or "top".
--
-- "bottom" is the quest log: one pass over a count frozen before the loop, from the end toward the start, with no cap.
-- A header is expanded even when its key was already seen, and a row that expand reveals is not visited. "top" is
-- reputation and currencies: the count is read again each row, so a header revealed just under the one opened is met
-- next. The walk stops at 500, and a key already expanded is skipped.
--
-- `rowRecord(row)` returns the record to keep, or nil when the row is not a record. `finish(records)` returns the
-- section table. The read runs inside a pcall. Headers this reader opened are closed again even when that read raises,
-- and the error is then raised with no extra location.

local _, Almanac = ...

local CAP = 500

local function touch(fn, index)
    if fn then pcall(fn, index) end
end

-- skipSeen is the top-down walk: a header whose key is already in `seen` stays as it is.
local function open(game, seen, index, skipSeen)
    local row = game.row(index)
    if type(row) ~= "table" or not game.isHeader(row) or not game.isCollapsed(row) then return end
    local id = game.key(row, index)
    if skipSeen and seen[id] then return end
    seen[id] = true
    touch(game.expand, index)
end

local function expandBottom(game, seen)
    local count = game.count() or 0
    for index = count, 1, -1 do
        open(game, seen, index, false)
    end
end

local function expandTop(game, seen)
    local index = 1
    while index <= (game.count() or 0) and index <= CAP do
        open(game, seen, index, true)
        index = index + 1
    end
end

-- Indexes are from this read, after the expand. The expand pass's indexes are already stale: opening a header shifts
-- every row after it. Bottom up, so closing one leaves the indexes still to come where they were.
local function restore(game, seen)
    if not next(seen) then return end
    local list = {}
    for index = 1, (game.count() or 0) do
        local row = game.row(index)
        if type(row) == "table" then list[#list + 1] = { index = index, row = row } end
    end
    for i = #list, 1, -1 do
        local item = list[i]
        if game.isHeader(item.row) and seen[game.key(item.row, item.index)] then
            touch(game.collapse, item.index)
        end
    end
end

local function collect(name, game, rowRecord, finish, loggingOut)
    local records = {}
    for index = 1, (game.count() or 0) do
        local row = game.row(index)
        if type(row) == "table" then
            if loggingOut and game.isHeader(row) and game.isCollapsed(row) then Almanac.MarkPartial(name) end
            local record = rowRecord(row)
            if record ~= nil then records[#records + 1] = record end
        end
    end
    return finish(records)
end

function Almanac.readCollapsed(name, game, rowRecord, finish)
    if not game.ready() then return nil end
    local loggingOut = Almanac.loggingOut
    local seen = {}
    local allowed = game.expand
    if game.requireBoth then allowed = allowed and game.collapse end
    if not loggingOut and allowed then
        if game.pass == "bottom" then expandBottom(game, seen) else expandTop(game, seen) end
    end
    local ok, result = pcall(collect, name, game, rowRecord, finish, loggingOut)
    restore(game, seen)
    if not ok then error(result, 0) end
    return result
end
