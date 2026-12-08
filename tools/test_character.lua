-- Offline test of the "character" section. Run from the repository root: lua tools/test_character.lua
-- Loads Util.lua and Sections/Character.lua. The section calls many game getters directly, so every global the test
-- does not set gets a stub that returns nothing.

local sections = {}
local Almanac = {}
assert(loadfile("src/Util.lua"))("Almanac", Almanac)
Almanac.RegisterSection = function(name, collect) sections[name] = collect end
assert(loadfile("src/Sections/Character.lua"))("Almanac", Almanac)

-- Secret values (a battleground, combat): this test's secret is the number 777. Comparing a real secret raises in the
-- game ("attempt to compare local 'rating' (a secret number value)"); here it would just be kept, so the test looks for it.
rawset(_G, "issecretvalue", function(value) return value == 777 end)
rawset(_G, "GetCombatRating", function(index)
    if index == 5 then return 777 end
    if index == 6 then return 30 end
    return 0
end)
GetManaRegen = function() return 1.5, 3.0 end
-- This client: honorable kills, dishonorable kills, highest rank. The rank is the third.
GetPVPLifetimeStats = function() return 500, 3, 14 end
setmetatable(_G, { __index = function() return function() end end })
local result = sections.character({})
setmetatable(_G, nil)

local failures = 0
local function check(name, condition)
    if not condition then failures = failures + 1 end
    print((condition and "ok   " or "FAIL ") .. name)
end

local regen = result.manaRegen
check("mana regen is named after what the game returns",
    regen.base == 1.5 and regen.casting == 3.0 and regen.inCombat == nil)
local pvp = result.pvp
check("the highest PvP rank is the third return, not the dishonorable-kill count",
    pvp and pvp.honorableKills == 500 and pvp.highestRank == 14)

local ratings = result.combatRatings
check("a secret combat rating is left out, the others kept", ratings and ratings[5] == nil and ratings[6] == 30)
rawset(_G, "issecretvalue", function(value) return value == 777 end)
check("Almanac.call: no function, nil", Almanac.call("Three") == nil)
rawset(_G, "Three", function() return 1, 777, 3 end)
local a, b, c, n = (function(...) return (select(1, ...)), (select(2, ...)), (select(3, ...)), select("#", ...) end)(
    Almanac.call("Three"))
check("Almanac.call: a secret return is nil, the others stay in their places", a == 1 and b == nil and c == 3 and n == 3)
rawset(_G, "Three", function() return 1, 2, 3 end)
a, b, c = Almanac.call("Three")
check("Almanac.call: nothing secret, as returned", a == 1 and b == 2 and c == 3)

os.exit(failures == 0 and 0 or 1)
