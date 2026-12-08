-- Offline test of the logout snapshot (Core.lua). Run from the repository root:
-- lua5.1 tools/test_logout.lua
-- A real quit can fire PLAYER_LOGOUT after the client has torn the player down
-- (max health 0). That must not replace the session's snapshot. A quit that
-- still has the player, such as /reload, still records one.

local now = 1800000000
local onEvent, timers
local maxHealth = 100

local function loadAlmanac()
    AlmanacDB = nil
    timers = {}
    maxHealth = 100
    time = function() return now end
    GetTime = function() return now end
    date = os.date
    random = math.random
    UnitName = function() return "Tester" end
    GetNormalizedRealmName = function() return "Realm" end
    GetRealmName = function() return "Realm" end
    GetBuildInfo = function() return "1.0", "1", "Jan 1 2026", 10000 end
    UnitHealthMax = function() return maxHealth end
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    CreateFrame = function()
        return {
            RegisterEvent = function() end,
            UnregisterEvent = function() end,
            SetScript = function(_, _, handler) onEvent = handler end,
        }
    end

    local Almanac = {}
    for _, file in ipairs({ "src/Util.lua", "src/Core.lua" }) do
        assert(loadfile(file))("Almanac", Almanac)
    end
    Almanac.RegisterSection("character", function()
        return { health = { max = UnitHealthMax("player") } }
    end)
    return Almanac
end

local function enterWorld() onEvent(nil, "PLAYER_ENTERING_WORLD", true, false) end
local function fireTimers() for _, fn in ipairs(timers) do fn() end; timers = {} end

local failures = 0
local function check(name, condition)
    if not condition then failures = failures + 1 end
    print((condition and "ok   " or "FAIL ") .. name)
end

do
    local Almanac = loadAlmanac()
    enterWorld(); fireTimers()
    local kept = Almanac.GetLatest()
    maxHealth = 0
    onEvent(nil, "PLAYER_LOGOUT")
    local latest = Almanac.GetLatest()
    check("a torn-down quit does not replace the session snapshot",
        latest == kept and latest.trigger == "login" and latest.data.character.health.max == 100)
end

do
    local Almanac = loadAlmanac()
    enterWorld(); fireTimers()
    local kept = Almanac.GetLatest()
    onEvent(nil, "PLAYER_LOGOUT")
    local latest = Almanac.GetLatest()
    check("a quit that still has the player records a logout snapshot",
        latest ~= kept and latest.trigger == "logout" and latest.data.character.health.max == 100)
end

-- chat lines printed while fn runs (print is swapped for the time)
local function captured(fn)
    local lines = {}
    local real = print
    print = function(...) lines[#lines + 1] = table.concat({ ... }, " ") end
    local ok, err = pcall(fn)
    print = real
    assert(ok, err)
    return lines
end

local function mentions(lines, text)
    for _, line in ipairs(lines) do if line:find(text, 1, true) then return true end end
    return false
end

do -- a section that could not read everything at logout is carried forward from the snapshot before
    local Almanac = loadAlmanac()
    local rows = { "a", "b" }
    Almanac.RegisterSection("rows", function()
        if Almanac.loggingOut then
            Almanac.MarkPartial("rows") -- (a collapsed header it may not open)
            return { list = { "a" } }
        end
        return { list = rows }
    end)
    Almanac.RegisterSection("whole", function() return { v = Almanac.loggingOut and "logout" or "login" } end)
    enterWorld(); fireTimers()
    Almanac.MarkPartial("rows") -- (not during a snapshot: ignored)
    onEvent(nil, "PLAYER_LOGOUT")
    local latest = Almanac.GetLatest()
    check("logout: a partial section is taken whole from the previous snapshot", latest.trigger == "logout"
        and #latest.data.rows.list == 2 and latest.data.rows.list[2] == "b")
    check("logout: a section that read everything is its own", latest.data.whole.v == "logout")
    check("logout: the snapshot says which sections were carried forward",
        latest.carriedForward and #latest.carriedForward == 1 and latest.carriedForward[1] == "rows")
end

do -- with no snapshot before it, the partial rows are all there is
    local Almanac = loadAlmanac()
    Almanac.RegisterSection("rows", function()
        if Almanac.loggingOut then Almanac.MarkPartial("rows") end
        return { list = { "a" } }
    end)
    enterWorld() -- (the world loaded, but the first snapshot's timer has not fired)
    onEvent(nil, "PLAYER_LOGOUT")
    local latest = Almanac.GetLatest()
    check("logout with nothing before it keeps what was read", latest and #latest.data.rows.list == 1 and latest.carriedForward == nil)
end

do
    local Almanac = loadAlmanac()
    local seen = {}
    Almanac.RegisterSection("flag", function() seen[#seen + 1] = Almanac.loggingOut == true; return { v = 1 } end)
    enterWorld(); fireTimers()
    onEvent(nil, "PLAYER_LOGOUT")
    check("sections see Almanac.loggingOut only during the logout snapshot",
        #seen == 2 and seen[1] == false and seen[2] == true and Almanac.loggingOut == false)
end

do
    local Almanac = loadAlmanac()
    local fail = "no bank"
    Almanac.RegisterSection("broken", function() if fail then error(fail, 0) end return { ok = true } end)
    Almanac.RegisterSection("late", function() if Almanac.loggingOut then error("only at logout", 0) end return { ok = true } end)
    local lines = captured(function() enterWorld(); fireTimers() end)
    check("a failing section is printed once, with its error", #lines == 1
        and lines[1] == "|cff55ff55Almanac|r broken could not be read: no bank")
    lines = captured(function() Almanac.Snapshot("manual") end)
    check("the same section failing again in the session is not printed again", #lines == 0)
    fail = "other"
    lines = captured(function() Almanac.Snapshot("manual") end)
    check("and a new error text for it is still not printed, but saved in the snapshot",
        #lines == 0 and Almanac.GetLatest().errors.broken == "other")
    fail = nil
    lines = captured(function() onEvent(nil, "PLAYER_LOGOUT") end)
    check("at logout a failing section is recorded in the snapshot and not printed",
        #lines == 0 and Almanac.GetLatest().errors.late == "only at logout")
end

do
    local Almanac = loadAlmanac()
    local later = false
    Almanac.OnSnapshot(function() error("callback broke", 0) end)
    Almanac.OnSnapshot(function() later = true end)
    local lines = captured(function() enterWorld(); fireTimers() end)
    check("a failing callback is printed and the callback after it still runs",
        later and mentions(lines, "|cff55ff55Almanac|r snapshot callback 1 could not be read: callback broke"))
    later = false
    lines = captured(function() onEvent(nil, "PLAYER_LOGOUT") end)
    check("at logout a failing callback is not printed, and the one after it still runs", later and #lines == 0)
end

do
    local Almanac = loadAlmanac()
    enterWorld(); fireTimers()
    local kept = Almanac.GetLatest()
    local realBuildInfo = GetBuildInfo
    GetBuildInfo = function() error("client gone", 0) end
    local lines = captured(function() onEvent(nil, "PLAYER_LOGOUT") end)
    GetBuildInfo = realBuildInfo
    check("a logout snapshot that raises is quiet, does not escape, and keeps the session's snapshot",
        #lines == 0 and Almanac.GetLatest() == kept and Almanac.loggingOut == false)
end

do
    -- (a file saved while Almanac had a minimap button: its table goes, the rest of the settings stay)
    local Almanac = loadAlmanac()
    AlmanacDB = { schema = 1, settings = { maxSnapshots = 5, minimap = { hide = true, angle = 33 } } }
    local db = Almanac.Database()
    check("the old minimap button's saved table is cleared, the other settings kept",
        db.settings.minimap == nil and db.settings.maxSnapshots == 5)
end

os.exit(failures == 0 and 0 or 1)
