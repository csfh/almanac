-- Offline test of the sections that read the game's lists: auras (the game raises while they are secret), equipped bags,
-- nested collapsed headers of currencies and reputation, and recipes. Run from the repository root:
--   lua tools/test_sections.lua

local sections = {}
local Almanac = {}
assert(loadfile("src/Util.lua"))("Almanac", Almanac)
assert(loadfile("src/Collapsed.lua"))("Almanac", Almanac)
Almanac.RegisterSection = function(name, collect) sections[name] = collect end
Almanac.Caches = function() return Almanac.caches end
local marked = {} -- names marked partial at logout (Core.lua carries those sections forward)
Almanac.MarkPartial = function(name) marked[name] = true end

local failures = 0
local function check(name, condition)
    if not condition then failures = failures + 1 end
    print((condition and "ok   " or "FAIL ") .. name)
end

GetTime = function() return 100 end
time = function() return 1 end
C_Timer = { After = function() end }
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end } end

for _, file in ipairs({ "Auras", "Equipment", "Currencies", "Reputation", "Skills", "Quests" }) do
    assert(loadfile("src/Sections/" .. file .. ".lua"))("Almanac", Almanac)
end

-- Auras: the game raises while the player's auras are secret
do
    local secret = true
    C_UnitAuras = { GetAuraDataByIndex = function(_, index)
        if secret then error("Auras cannot be accessed when secret while tainted") end
        if index == 1 then return { name = "Fortitude", duration = 100, expirationTime = 150 } end
    end }
    local result = sections.auras()
    check("auras read while secret: restricted is said", result and result.restricted == true)
    secret = false
    result = sections.auras()
    check("auras readable: listed, not restricted", result and #result.buffs == 1 and result.restricted == nil)
end

-- Equipment: the bags are read from the slots the game names
do
    local links = {
        [31] = "|cffffffff|Hitem:4500:0::::::::|h[Traveler's Backpack]|h|r",
        [20] = "|cffffffff|Hitem:1:0::::::::|h[Not a bag]|h|r", -- what used to be read as Bag1
    }
    GetInventoryItemLink = function(_, slot) return links[slot] end
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    C_Container = { ContainerIDToInventoryID = function(bag) return 30 + bag end }
    local result = sections.equipment()
    local bySlot = {}
    for _, item in ipairs(result.items) do bySlot[item.slot] = item end
    check("the equipped bag is read from the slot the game gives", bySlot[31] and bySlot[31].slotName == "Bag1")
    check("inventory slot 20 is not taken for a bag", bySlot[20] and bySlot[20].slotName == "Tabard" or bySlot[20] == nil)
end

-- Currencies: a collapsed header inside a collapsed header
do
    local rows = {
        { isHeader = true, name = "Outer", isHeaderExpanded = false, children = {
            { isHeader = true, name = "Inner", isHeaderExpanded = false, children = {
                { name = "Deep coin", currencyID = 9, quantity = 3 },
            } },
        } },
    }
    local function flat()
        local out = {}
        local function walk(list)
            for _, row in ipairs(list) do
                out[#out + 1] = row
                if row.isHeader and row.isHeaderExpanded then walk(row.children) end
            end
        end
        walk(rows)
        return out
    end
    C_CurrencyInfo = {
        GetCurrencyListSize = function() return #flat() end,
        GetCurrencyListInfo = function(i) return flat()[i] end,
        ExpandCurrencyList = function(i, expand) flat()[i].isHeaderExpanded = expand end,
    }
    local result = sections.currencies()
    check("a currency under two collapsed headers is read", result and #result.list == 1 and result.list[1].name == "Deep coin")
    check("both headers are collapsed again afterwards", rows[1].isHeaderExpanded == false and rows[1].children[1].isHeaderExpanded == false)
end

-- Reputation: the same
do
    local rows = {
        { isHeader = true, name = "Outer", isCollapsed = true, isHeaderWithRep = false, children = {
            { isHeader = true, name = "Inner", isCollapsed = true, isHeaderWithRep = false, children = {
                { name = "Deep faction", factionID = 5, reaction = 4 },
            } },
        } },
    }
    local function flat()
        local out = {}
        local function walk(list)
            for _, row in ipairs(list) do
                out[#out + 1] = row
                if row.isHeader and not row.isCollapsed then walk(row.children) end
            end
        end
        walk(rows)
        return out
    end
    C_Reputation = {
        GetNumFactions = function() return #flat() end,
        GetFactionDataByIndex = function(i) return flat()[i] end,
        ExpandFactionHeader = function(i) flat()[i].isCollapsed = false end,
        CollapseFactionHeader = function(i) flat()[i].isCollapsed = true end,
        GetWatchedFactionData = function() return nil end,
    }
    local result = sections.reputation()
    check("a faction under two collapsed headers is read", result and #result.factions == 1 and result.factions[1].name == "Deep faction")
    check("both headers are collapsed again afterwards", rows[1].isCollapsed and rows[1].children[1].isCollapsed)
end

-- Quests expand once, bottom up, over the count taken before the loop. A header that expand reveals is not opened.
do
    local expands = 0
    local rows = {
        { isHeader = true, title = "Outer", isCollapsed = true, children = {
            { isHeader = true, title = "Inner", isCollapsed = true, children = {
                { title = "Deep quest", questID = 4 },
            } },
        } },
    }
    local function flat()
        local out = {}
        local function walk(list)
            for _, row in ipairs(list) do
                out[#out + 1] = row
                if row.isHeader and not row.isCollapsed then walk(row.children) end
            end
        end
        walk(rows)
        return out
    end
    C_QuestLog = {
        GetNumQuestLogEntries = function() return #flat(), 0 end,
        GetInfo = function(i) return flat()[i] end,
        ExpandQuestHeader = function(i) expands = expands + 1; flat()[i].isCollapsed = false end,
        CollapseQuestHeader = function(i) flat()[i].isCollapsed = true end,
    }
    local result = sections.quests()
    check("a quest header revealed by expand is not opened in that pass", expands == 1 and result and #result.log == 0)
    check("the outer quest header is collapsed again", rows[1].isCollapsed == true and rows[1].children[1].isCollapsed == true)
end

do
    local expands = 0
    C_QuestLog = {
        GetNumQuestLogEntries = function() return 2, 0 end,
        GetInfo = function() return { isHeader = true, title = "Same", isCollapsed = true } end,
        ExpandQuestHeader = function() expands = expands + 1 end,
        CollapseQuestHeader = function() end,
    }
    sections.quests()
    check("a quest header is expanded even when its title was already expanded", expands == 2)
end

do
    local expanded = 0
    C_QuestLog = {
        GetNumQuestLogEntries = function() return 501, 0 end,
        GetInfo = function(i) if i == 501 then return { isHeader = true, title = "Last", isCollapsed = true } end end,
        ExpandQuestHeader = function(i) expanded = i end,
        CollapseQuestHeader = function() end,
    }
    sections.quests()
    check("the quest expand pass has no 500 cap", expanded == 501)
end

do
    local expands = 0
    local rows = {
        { isHeader = true, name = "Same", isCollapsed = true },
        { isHeader = true, name = "Same", isCollapsed = true },
    }
    C_Reputation = {
        GetNumFactions = function() return #rows end,
        GetFactionDataByIndex = function(i) return rows[i] end,
        ExpandFactionHeader = function() expands = expands + 1 end,
        CollapseFactionHeader = function() end,
        GetWatchedFactionData = function() return nil end,
    }
    sections.reputation()
    check("a reputation header whose name was already expanded is skipped", expands == 1)
end

do
    local gets = 0
    C_Reputation = {
        GetNumFactions = function() return 600 end,
        GetFactionDataByIndex = function() gets = gets + 1; return { name = "Faction", reaction = 4 } end,
        ExpandFactionHeader = function() end,
        CollapseFactionHeader = function() end,
        GetWatchedFactionData = function() return nil end,
    }
    sections.reputation()
    -- 500 reads while expanding, then all 600 while recording. Nothing was collapsed, so restore does not walk.
    check("the reputation expand pass stops at 500", gets == 1100)
end

-- Recipes: a failed read leaves what was remembered alone
do
    Almanac.caches = { recipes = { Alchemy = { recipes = { 1 }, remembered = true } } }
    local frame
    CreateFrame = function() frame = { RegisterEvent = function() end, SetScript = function(self, _, f) self.onEvent = f end }; return frame end
    local timers = {}
    C_Timer = { After = function(_, f) timers[#timers + 1] = f end }
    assert(loadfile("src/Sections/Skills.lua"))("Almanac", Almanac)
    C_TradeSkillUI = {
        GetBaseProfessionInfo = function() return { professionName = "Alchemy", professionID = 171 } end,
        GetProfessionSpells = function() error("bad profession") end,
    }
    frame.onEvent()
    for _, f in ipairs(timers) do f() end
    check("a failed recipe read keeps the remembered list", Almanac.caches.recipes.Alchemy.remembered == true)
    C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionName = "", professionID = 171 } end
    C_TradeSkillUI.GetProfessionSpells = function() return { 1 } end
    for _, f in ipairs(timers) do f() end
    check("a window that closed (empty name) makes no entry", Almanac.caches.recipes[""] == nil)
end

-- At logout the headers are left as they are: nothing is expanded or collapsed (the UI is going away), and what is
-- under a collapsed header is not read. Outside logout the same headers are opened and closed again.
do
    local expands, collapses = 0, 0
    local header = { isHeader = true, title = "Zone", isCollapsed = true }
    C_QuestLog = {
        GetNumQuestLogEntries = function() return 1, 1 end, -- one header row, one quest under it that is hidden
        GetInfo = function(index) if index == 1 then return header end end,
        ExpandQuestHeader = function() expands = expands + 1; header.isCollapsed = false end,
        CollapseQuestHeader = function() collapses = collapses + 1; header.isCollapsed = true end,
    }
    Almanac.loggingOut = true
    local result = sections.quests()
    check("at logout a collapsed quest header is not expanded or collapsed", expands == 0 and collapses == 0)
    check("and its quest is counted as hidden, not read", result and result.hiddenByCollapse == 1 and #result.log == 0)
    check("and the quests section marks itself partial", marked.quests == true)
    Almanac.loggingOut = false
    sections.quests()
    check("outside logout the quest header is opened and closed again", expands == 1 and collapses == 1)
end

do
    local expands, collapses = 0, 0
    local rows = { { isHeader = true, name = "Outer", isCollapsed = true, isHeaderWithRep = false },
        { name = "Faction", factionID = 7, reaction = 4 } }
    C_Reputation = {
        GetNumFactions = function() return #rows end,
        GetFactionDataByIndex = function(i) return rows[i] end,
        ExpandFactionHeader = function() expands = expands + 1 end,
        CollapseFactionHeader = function() collapses = collapses + 1 end,
        GetWatchedFactionData = function() return nil end,
    }
    Almanac.loggingOut = true
    local result = sections.reputation()
    check("at logout a collapsed reputation header is left alone, and what is read is kept",
        expands == 0 and collapses == 0 and result and #result.factions == 1)
    check("and the reputation section marks itself partial", marked.reputation == true)
    Almanac.loggingOut = false
    sections.reputation()
    check("outside logout the reputation header is expanded and collapsed again", expands == 1 and collapses == 1)
end

do
    local expands = 0
    local rows = { { isHeader = true, name = "Zone", isHeaderExpanded = false }, { name = "Coin", currencyID = 3, quantity = 1 } }
    C_CurrencyInfo = {
        GetCurrencyListSize = function() return #rows end,
        GetCurrencyListInfo = function(i) return rows[i] end,
        ExpandCurrencyList = function(_, expand) expands = expands + (expand and 1 or 0) end,
    }
    Almanac.loggingOut = true
    local result = sections.currencies()
    check("at logout a collapsed currency header is not expanded", expands == 0 and result and #result.list == 1)
    check("and the currencies section marks itself partial", marked.currencies == true)
    Almanac.loggingOut = false
    marked = {}
    sections.currencies()
    sections.reputation()
    sections.quests()
    check("outside logout nothing marks itself partial", next(marked) == nil)
    check("outside logout the currency header is expanded", expands == 1)
end

do
    local collapses = 0
    local header = { isHeader = true, title = "Zone", isCollapsed = true }
    C_QuestLog = {
        GetNumQuestLogEntries = function() return 1, 0 end,
        GetInfo = function(index) if index == 1 then return header end end,
        ExpandQuestHeader = function() header.isCollapsed = false end,
        CollapseQuestHeader = function() collapses = collapses + 1; header.isCollapsed = true end,
        GetAllCompletedQuestIDs = function() return { "a", 1 } end,
    }
    Almanac.loggingOut = false
    local ok, err = pcall(sections.quests)
    check("a quest read that raises still collapses the header it opened",
        ok == false and collapses == 1 and header.isCollapsed == true)
    check("and the error is the read's own", type(err) == "string" and err:find("compare", 1, true) ~= nil)
end

do
    Almanac.loggingOut = false
    C_QuestLog = {}
    check("quests without GetInfo are left out", sections.quests() == nil)
    C_Reputation = {}
    check("reputation without GetFactionDataByIndex is left out", sections.reputation() == nil)
    C_CurrencyInfo = { GetCurrencyListSize = function() return 0 end }
    check("currencies of size 0 are left out", sections.currencies() == nil)
    C_CurrencyInfo = {}
    check("currencies without a list size are left out", sections.currencies() == nil)
end

print(failures == 0 and "all ok" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
