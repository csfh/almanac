-- Offline test for Almanac's viewer (Viewer.lua) and the compartment's right-click that opens it (Options.lua), against
-- a stub game (tools/world.lua), since the game itself is not at hand. What it can show: the words it says about a
-- snapshot are right, nothing is built until the window is first opened, the window is the game's own portrait window
-- with the safe close button, its list is the game's scroll list with a row per section under the game's header
-- plates, the list redraws on a new snapshot and reuses its frames, the window keeps where it was dragged (without
-- disturbing Core.lua's own settings) and Escape closes it. What it cannot: how it looks, or that the client accepts a
-- call.
--   lua5.1 tools/test_viewer.lua        (from the addon root, or from anywhere)

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local addon = here .. "/../src/"
local W = dofile(here .. "/world.lua")

local passed, failed = 0, 0
local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end

local function list(n)
    local t = {}
    for i = 1, n do t[i] = { id = i } end -- (rows: a few plain numbers would be one call's returns)
    return t
end

local function snapshot(extra)
    local s = {
        id = "20261128-202410-aaaa", character = "Tester-Realm", trigger = "login", time = 1000,
        localTime = "2026-11-28 20:24:10", utc = "2026-11-29T01:24:10Z", game = { version = "1.60.1" },
        data = {
            quests = { log = list(24), completed = list(312), counts = { total = 24 } },
            bags = list(5),
            character = { name = "Tester", level = 12, class = "Mage" },
            world = {},
        },
    }
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
end

-- the words that show: on a font string that shows, in frames that all show (a pooled row left over is hidden)
local function texts(world)
    local seen = {}
    for _, o in ipairs(world.all("fontstring")) do
        local t = rawget(o, "text")
        if t and t ~= "" and world.visible(o) then seen[t] = o end
    end
    return seen
end

--------------------------------------------------------------------------------
-- Words (pure)
--------------------------------------------------------------------------------

local world = W.boot({}, addon)
local ui = world.ns.ui
check(type(ui) == "table", "Viewer.lua puts its functions on Almanac.ui")

check(ui.age(0) == "just now" and ui.age(59) == "just now", "under a minute is just now")
check(ui.age(-30) == "just now" and ui.age(nil) == "just now", "a clock that went backwards, or nothing, is just now")
check(ui.age(60) == "1 minute ago" and ui.age(150) == "2 minutes ago", "minutes")
check(ui.age(3600) == "1 hour ago" and ui.age(7300) == "2 hours ago", "hours")
check(ui.age(86400) == "1 day ago" and ui.age(3 * 86400 + 5) == "3 days ago", "days")

check(ui.summarize(list(3)) == "3 entries" and ui.summarize(list(1)) == "1 entry", "a list is its entries")
check(ui.summarize({ log = list(24), completed = list(312), counts = { total = 24 } }) == "completed 312, log 24",
    "a table of fields names its biggest lists, biggest first")
check(ui.summarize({ a = list(2), b = list(9), c = list(5), d = list(7) }) == "b 9, d 7, c 5",
    "and only the three biggest")
check(ui.summarize({ b = list(2), a = list(2) }) == "a 2, b 2", "equal lists go by name")
check(ui.summarize({ name = "x", level = 12, class = "Mage" }) == "3 fields", "scalar fields are counted")
check(ui.summarize({ mounts = { owned = 2, total = 9, list = { {}, {} } }, pets = { owned = 0, list = {} } }) == "mounts 2",
    "a list kept under `list` is counted by its owner's name")
check(ui.summarize({ name = "x", armor = { 1, 2, 3, 4, 5 }, attackPower = { 1, 2, 3 } }) == "3 fields",
    "a few numbers from one game call are not a list")
local ids = {}
for i = 1, 312 do ids[i] = 1000 + i end
check(ui.summarize({ completed = ids, armor = { 1, 2, 3 } }) == "completed 312", "a long list of numbers is (quest IDs)")
check(ui.summarize({ name = "x" }) == "1 field", "one field")
check(ui.summarize({}) == "empty", "an empty section is empty")
check(ui.summarize("hello") == "hello" and ui.summarize(5) == "5", "a plain value is itself")

local none = ui.describe(nil, 2000)
check(none.lines[1] == "No snapshot yet." and #none.rows == 0, "no snapshot yet says so and has no rows")
check(none.lines[2]:find("8 seconds"), "and says when the first one comes")
check(#ui.describe("junk", 2000).rows == 0, "a damaged snapshot is treated as none")

local full = ui.describe(snapshot(), 1300, { kept = 3, keep = 12, characters = 2 })
check(full.lines[1] == "Tester-Realm: taken 2026-11-28 20:24:10 (5 minutes ago)", "first line: who, when, how long ago: " .. full.lines[1])
check(full.lines[2] == "Why: login, game 1.60.1", "second line: the trigger and the game: " .. full.lines[2])
check(full.lines[3] == "3 of 12 snapshots kept for this character, 2 characters saved", "third line: what is kept: " .. tostring(full.lines[3]))
local names = {}
for _, r in ipairs(full.rows) do names[#names + 1] = r.name end
check(table.concat(names, ",") == "bags,character,quests,world", "a row per section, by name: " .. table.concat(names, ","))
check(full.rows[1].text == "5 entries" and full.rows[3].text == "completed 312, log 24" and full.rows[4].text == "empty",
    "each row says what the section holds")
check(not full.rows[1].failed, "a section that read is not failed")
check(ui.describe(snapshot(), 1300, { kept = 1, keep = 12, characters = 1 }).lines[3] == "1 of 12 snapshots kept for this character",
    "one character: no characters count")
check(ui.describe(snapshot(), 1300).lines[3] == nil, "no footer without the numbers")

local noTime = ui.describe(snapshot({ time = false, localTime = false, game = false, trigger = false }), 1300)
check(noTime.lines[1] == "Tester-Realm: taken 2026-11-29T01:24:10Z", "no clock: the UTC time, no age: " .. noTime.lines[1])
check(noTime.lines[2] == "Why: unknown", "no trigger, no game: " .. noTime.lines[2])

local broken = ui.describe(snapshot({
    errors = { spells = "Almanac/Sections/Spells.lua:12:   attempt to index\n a nil value", talents = ("x"):rep(200) },
}), 1300)
check(#broken.rows == 6, "a failed section is a row of its own")
check(broken.rows[5].name == "spells" and broken.rows[5].failed, "failed sections come after the others, by name")
check(broken.rows[5].text == "failed: Almanac/Sections/Spells.lua:12: attempt to index a nil value",
    "the message loses its line breaks: " .. broken.rows[5].text)
check(#broken.rows[6].text == #"failed: " + 70 and broken.rows[6].text:sub(-3) == "...", "a long message is cut short")

local real = ui.summarize
ui.summarize = function() error("boom") end
local unreadable = ui.describe(snapshot(), 1300)
ui.summarize = real
check(unreadable.rows[1].text == "unreadable" and unreadable.rows[1].failed, "a section that cannot be summarised is unreadable, not an error")

--------------------------------------------------------------------------------
-- The toc: the viewer and its page load after Core.lua and every section
--------------------------------------------------------------------------------

local lines = {}
for line in assert(io.open(addon .. "Almanac.toc")):lines() do
    if line ~= "" and not line:find("^##") then lines[#lines + 1] = line end
end
local position = {}
for i, line in ipairs(lines) do position[line] = i end
check(position["Core.lua"] and position["Viewer.lua"] and position["Options.lua"], "the toc lists Core, Viewer and Options")
check(position["Minimap.lua"] == nil, "and no Minimap.lua: the compartment's line took the button's place")
check(position["Viewer.lua"] > position["Core.lua"], "Viewer.lua loads after Core.lua (it uses Almanac.OnSnapshot)")
check(position["Options.lua"] == position["Viewer.lua"] + 1, "Options.lua loads right after Viewer.lua")
local lastSection = 0
for i, line in ipairs(lines) do if line:find("^Sections\\") then lastSection = i end end
check(position["Viewer.lua"] > lastSection, "and after every section")
check(position["Collapsed.lua"] and position["Core.lua"] < position["Collapsed.lua"] and position["Collapsed.lua"] < lastSection,
    "Collapsed.lua loads after Core.lua and before the sections")

--------------------------------------------------------------------------------
-- The ledger's entries (pure): the header lines, then a row per section
--------------------------------------------------------------------------------

local entries = ui.entries(ui.describe(snapshot({ errors = { spells = "bad" } }), 1300, { kept = 3, keep = 12, characters = 1 }))
check(entries[1].kind == "header" and entries[1].text == "Snapshot", "the entries start under a Snapshot header")
check(entries[2].kind == "line" and entries[2].text == "Tester-Realm: taken 2026-11-28 20:24:10 (5 minutes ago)"
    and entries[4].kind == "line" and entries[4].text == "3 of 12 snapshots kept for this character", "then the header lines")
check(entries[5].kind == "header" and entries[5].text == "Sections", "then a Sections header")
check(entries[6].label == "bags" and entries[6].value == "5 entries" and entries[6].kind == nil and entries[6].tone == nil,
    "then a row per section: its name and what it holds")
check(entries[10].label == "spells" and entries[10].value == "failed: bad" and entries[10].tone == "danger",
    "a failed section in the danger tone")
local empty = ui.entries(ui.describe(nil, 2000))
check(#empty == 3 and empty[3].kind == "line", "no snapshot: the header and its two lines, and no Sections header")


--------------------------------------------------------------------------------
-- The list's rows (pure): heights, and the stripe behind every other row under a header
--------------------------------------------------------------------------------

local rows = ui.rows(entries)
check(#rows == #entries, "a list row per entry")
check(rows[1].kind == "header" and rows[1].extent == 40, "a header is 40 tall (the character sheet's header plate)")
check(rows[2].kind == "line" and rows[2].extent == 23 and rows[2].striped == nil, "a line is a row tall, with no stripe")
check(rows[6].kind == "row" and rows[6].extent == 23 and rows[6].label == "bags", "a section's row is a row tall")
check(rows[6].striped == true and rows[7].striped == false and rows[8].striped == true,
    "the first row under a header has the stripe, then every other one")
local restart = ui.rows({ { label = "a" }, { label = "b" }, { kind = "header", text = "H" }, { label = "c" } })
check(restart[1].striped and not restart[2].striped and restart[4].striped, "a header starts the stripes again")
check(rows[10].tone == "danger", "a row keeps its tone")

--------------------------------------------------------------------------------
-- Load and login: nothing is built
--------------------------------------------------------------------------------

local config = { snapshot = snapshot(), now = 1300, characters = { "Tester-Realm" },
    db = { settings = { maxSnapshots = 7 }, characters = { ["Tester-Realm"] = { order = { "a", "b" } } } } }
world = W.boot(config, addon)
check(world.named("AlmanacWindow") == nil, "loading the files builds no window (it is built on first open)")
world.snapshotTaken()
check(world.named("AlmanacWindow") == nil, "a snapshot with the window never opened builds nothing")
world.login()
check(world.named("AlmanacWindow") == nil, "logging in still builds no window")
check(world.env.AlmanacDB.settings.maxSnapshots == 7, "Core.lua's own setting is untouched")
check(world.view == nil, "and no scroll list is made")

--------------------------------------------------------------------------------
-- A right-click on the compartment's line: opens, draws, closes, reopens the same window
--------------------------------------------------------------------------------

local function rightClick() world.env.Almanac_OnAddonCompartmentClick("Almanac", "RightButton") end
rightClick()
local viewer = world.named("AlmanacWindow")
check(viewer ~= nil and viewer.shown, "a right-click opens the viewer")
check(#world.settings.opened == 0, "and not the page")
check(W.last(viewer, "SetFrameStrata")[1] == "DIALOG", "a window in the dialog strata")
check(W.count(viewer, "SetMovable") == 1 and W.last(viewer, "SetMovable")[1] == true, "it is movable")
check(W.last(viewer, "SetClampedToScreen")[1] == true, "and kept on the screen")
local specials = 0
for _, name in ipairs(world.env.UISpecialFrames) do if name == "AlmanacWindow" then specials = specials + 1 end end
check(specials == 1, "the window is a special frame once, so Escape closes it")

-- the game's portrait window, by name; its safe close button; Almanac's icon and title
check(viewer.template == "PortraitFrameTemplateNoCloseButton", "the viewer is the game's portrait window, without " ..
    "the close button that calls HideUIPanel: " .. tostring(viewer.template))
check(viewer.layoutType == "PortraitFrameTemplate" and viewer.NineSlice.template == "NineSlicePanelTemplate",
    "(its border: the NineSlice layout PortraitFrameTemplate)")
local close
for _, f in ipairs(world.frames) do
    if f.parent == viewer and f.frameKind == "Button" then close = f end
end
check(close ~= nil and close.template == "FloatingFrameCloseButtonDefaultAnchors", "with the game's floating close button")
check(close and close.width == 28 and close.height == 28, "at Forever's size for a window's close button")
local at = close and close.points[#close.points]
check(at and at[1] == "TOPRIGHT" and at[2] == viewer and at[4] == 0 and at[5] == 3, "and its place, TOPRIGHT 0, 3")
for _, f in ipairs(world.frames) do
    check(f.template ~= "PortraitFrameTemplate" and f.template ~= "UIPanelCloseButton"
        and f.template ~= "UIPanelCloseButtonDefaultAnchors", "no close button that calls HideUIPanel: " .. tostring(f.template))
    check(f.template ~= "BackdropTemplate" and W.count(f, "SetBackdrop") == 0, "nothing of the viewer has a backdrop")
end
check(W.last(viewer, "SetPortraitToAsset")[1] == "Interface\\AddOns\\Almanac\\Media\\Almanac",
    "Almanac's icon (its toc's IconTexture) in the portrait's round corner")
check(viewer.TitleContainer.TitleText.text == "Almanac", "the title says Almanac")
local styledTitle = false
for _, s in ipairs(world.styled) do if s.text == viewer.TitleContainer.TitleText then styledTitle = true end end
check(styledTitle, "in Swatch's look")

-- the list: the game's scroll list, with its thin scroll bar
local box, bar
for _, f in ipairs(world.frames) do
    if f.parent == viewer and f.template == "WowScrollBoxList" then box = f end
    if f.parent == viewer and f.template == "MinimalScrollBar" then bar = f end
end
check(box ~= nil and bar ~= nil, "a WowScrollBoxList and a MinimalScrollBar")
check(bar.frameKind == "EventFrame", "the bar is an EventFrame, as the game makes it")
check(box.view == world.view and box.bar == bar, "bound together (ScrollUtil.InitScrollBoxListWithScrollBar)")
check(world.view.frameType == "Frame", "the view makes plain frames")
check(W.last(bar, "SetHideIfUnscrollable")[1] == true, "the bar hides while everything fits")
check(W.last(box, "SetDataProvider")[2] == true, "a redraw keeps the scroll position")
local boxTop = box.points[1]
check(boxTop[1] == "TOPLEFT" and boxTop[4] == 4 and boxTop[5] == -60, "the list starts under the portrait")

-- the words that show
local shown = texts(world)
check(shown["Tester-Realm: taken 2026-11-28 20:24:10 (5 minutes ago)"] ~= nil, "the first header line is drawn")
check(shown["Why: login, game 1.60.1"] ~= nil, "the second header line is drawn")
check(shown["2 of 7 snapshots kept for this character"] ~= nil, "the third header line counts the kept snapshots")
for _, section in ipairs({ "bags", "character", "quests", "world" }) do
    check(shown[section] ~= nil, "the section " .. section .. " has a row")
end
check(shown["completed 312, log 24"] ~= nil and shown["5 entries"] ~= nil and shown["3 fields"] ~= nil, "and says what it holds")
check(shown["Snapshot"] ~= nil and shown["Sections"] ~= nil, "under two section headers")
check(box.extent == 40 + 3 * 23 + 40 + 4 * 23, "the list is as tall as its entries: " .. tostring(box.extent))
local bagsRow = shown["bags"].parent
check(bagsRow.points[1][5] == -(40 + 3 * 23 + 40), "the first section's row sits under the Sections header")
check(shown["character"].parent.points[1][5] == -(40 + 3 * 23 + 40 + 23), "the next row is one row lower")

-- the pieces of a header and of a row
local header = shown["Sections"].parent.almanac
check(header.plate.shown and W.last(header.plate, "SetAtlas")[1] == "UI-Character-Info-Title"
    and W.last(header.plate, "SetAtlas")[2] == true, "a header shows the game's header plate, at its own size")
check(not header.stripe.shown and not header.label.shown, "and no stripe or label")
local bags = bagsRow.almanac
check(W.last(bags.stripe, "SetAtlas")[1] == "UI-Character-Info-Line-Bounce2" and bags.stripe.shown,
    "the first row has the game's stripe")
check(not shown["character"].parent.almanac.stripe.shown and shown["quests"].parent.almanac.stripe.shown,
    "and every other one after it")
check(not bags.plate.shown and not bags.text.shown, "a row shows no plate")
check(bags.label.color[1] == 1 and bags.label.color[2] == 0.82, "a row's label is the game's gold")
check(bags.value.color[1] == 1 and bags.value.color[2] == 1, "its value white")
check(bags.label.template == "GameFontNormal" and bags.value.template == "GameFontHighlight",
    "on the game's font objects")
local styled = {}
for _, s in ipairs(world.styled) do styled[s.text] = true end
check(styled[bags.label] and styled[bags.value] and styled[header.text], "restyled with Swatch")

local fontStringsBefore = #world.all("fontstring")
rightClick()
check(viewer.shown == false, "a second right-click closes it")
rightClick()
check(viewer.shown == true, "a third opens it again")
local windows = 0
for _, f in ipairs(world.frames) do if f.name == "AlmanacWindow" then windows = windows + 1 end end
check(windows == 1, "the window is built once")
check(#world.all("fontstring") == fontStringsBefore, "and its texts are reused, not made again")

-- A new snapshot while open: frames that showed other kinds show these
config.snapshot = snapshot({ time = 1290, trigger = "logout", data = { world = list(2) }, errors = { spells = "bad" } })
world.snapshotTaken()
shown = texts(world)
check(shown["Tester-Realm: taken 2026-11-28 20:24:10 (just now)"] ~= nil, "a new snapshot redraws the header while open")
check(shown["Why: logout, game 1.60.1"] ~= nil, "with its own trigger")
check(shown["world"] ~= nil and shown["2 entries"] ~= nil, "and its section")
check(shown["bags"] == nil and shown["quests"] == nil, "the sections it no longer has are hidden")
check(#box.pool == 9 and box.pool[8].shown == false and box.pool[9].shown == false, "the frames left over are hidden")
check(shown["spells"] ~= nil, "a failed section has a row")
local failedText = shown["failed: bad"]
check(failedText and failedText.color[1] > 0.9 and failedText.color[2] < 0.5, "drawn in red")
check(shown["2 entries"].color[2] == 1, "and a section that read is not")
check(#world.all("fontstring") == fontStringsBefore, "the redraw makes no new texts")

-- a frame that was a row shows a header next: only the header's pieces
config.snapshot = nil
world.snapshotTaken()
local reused = box.pool[1].almanac
check(reused.plate.shown and not reused.label.shown and not reused.value.shown and not reused.stripe.shown,
    "a pooled frame shows only its kind's pieces")
shown = texts(world)
check(shown["No snapshot yet."] ~= nil, "no snapshot: the viewer says so")
check(shown["bags"] == nil and shown["world"] == nil and shown["Sections"] == nil, "and shows no rows")
check(box.extent == 40 + 2 * 23, "and the list is its header and two lines")

-- Closed: a snapshot costs nothing
viewer:Hide()
local before = W.count(box, "SetDataProvider")
config.snapshot = snapshot()
world.snapshotTaken()
check(viewer.shown == false and W.count(box, "SetDataProvider") == before, "a snapshot while closed does not redraw or open it")
rightClick()
check(texts(world)["quests"] ~= nil, "opening it reads the newest snapshot")

--------------------------------------------------------------------------------
-- Closing, moving
--------------------------------------------------------------------------------

close.scripts.OnClick(close)
check(viewer.shown == false, "the close button hides the window")
rightClick()
local strip = viewer.TitleContainer
check(strip.scripts.OnDragStart ~= nil and W.last(strip, "RegisterForDrag")[1] == "LeftButton", "the title strip drags it")
strip.scripts.OnDragStart(strip)
viewer.savedPoint = { "TOPLEFT", nil, "TOPLEFT", 40, -50 }
strip.scripts.OnDragStop(strip)
check(W.count(viewer, "StartMoving") == 1 and W.count(viewer, "StopMovingOrSizing") == 1, "the window can be dragged")
local kept = world.env.AlmanacDB.settings.viewer
check(kept and kept.point == "TOPLEFT" and kept.rel == "TOPLEFT" and kept.x == 40 and kept.y == -50,
    "where it is left is kept, beside Core.lua's settings")
check(world.env.AlmanacDB.settings.maxSnapshots == 7, "which it leaves alone")

-- reopened in a new session: where it was left
local again = W.boot({ snapshot = snapshot(), db = { settings = { viewer = { point = "TOPLEFT", rel = "TOPLEFT", x = 40, y = -50 } } } }, addon)
again.env.Almanac_OnAddonCompartmentClick("Almanac", "RightButton")
local p = again.named("AlmanacWindow").points[1]
check(p[1] == "TOPLEFT" and p[3] == "TOPLEFT" and p[4] == 40 and p[5] == -50, "the next session opens it where it was left")

-- a damaged settings table, and no Swatch: the viewer still opens
local junk = W.boot({ db = { settings = "oops" }, noSwatch = true }, addon)
junk.env.Almanac_OnAddonCompartmentClick("Almanac", "RightButton")
check(junk.named("AlmanacWindow") ~= nil and junk.named("AlmanacWindow").shown and type(junk.env.AlmanacDB.settings) == "table",
    "a damaged settings table is replaced, not an error; no Swatch is no error either")
local junk2 = W.boot({ db = { settings = { viewer = { point = 5, x = "far", y = {} } } } }, addon)
junk2.env.Almanac_OnAddonCompartmentClick("Almanac", "RightButton")
local jp = junk2.named("AlmanacWindow").points[1]
check(jp[1] == "CENTER" and jp[4] == 0 and jp[5] == 0, "a damaged saved place opens it in the middle")

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
