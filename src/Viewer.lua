-- Almanac's viewer: a window that shows this character's newest snapshot at a glance: when it was taken and why, and
-- one row per section with how much it holds (or the error that cost the section). Opened from Almanac's line in the
-- game's Addon Compartment (a right-click) or the button on its page (Options.lua). It only reads: the snapshots
-- themselves are written for agents and other addons.
--
-- Drawn only with the game's own pieces, by name:
--   the window   PortraitFrameTemplateNoCloseButton: the game's portrait window (its NineSlice border laid out as
--                "PortraitFrameTemplate", Forever's corner offsets included; the round portrait, here Almanac's icon;
--                the title strip; the tiled rock and the streaks under the title). Not PortraitFrameTemplate itself:
--                its close button goes through HideUIPanel, which an addon's frame must not call.
--   the close    FloatingFrameCloseButtonDefaultAnchors, the red button that only hides its parent, at the size and
--                place Forever gives its windows' own (28 x 28, TOPRIGHT 0, 3)
--   the list     a WowScrollBoxList with a MinimalScrollBar beside it (as the character window's Skills list), a
--                linear view with a row height per kind
--   the rows     as the character sheet's stats: the header plate (atlas UI-Character-Info-Title) under a section's
--                name, the stripe (atlas UI-Character-Info-Line-Bounce2) behind every other row, a gold label and a
--                white value
--   the words    the game's font objects, restyled with Swatch.Style
-- Nothing is built when the file loads: the window is made on first open, so a mistake in it cannot stop the
-- snapshots (Core.lua loads first). It is movable by its title strip (where it is left is kept in
-- AlmanacDB.settings.viewer) and Escape closes it (UISpecialFrames).

local ADDON, Almanac = ...

local ui = {}
Almanac.ui = ui

--------------------------------------------------------------------------------
-- What to show (pure; almanac/tools/test_viewer.lua checks it)
--------------------------------------------------------------------------------

-- "3 minutes ago": seconds -> words.
function ui.age(seconds)
    seconds = tonumber(seconds) or 0
    if seconds < 0 then seconds = 0 end
    local function unit(n, word) return n .. " " .. word .. (n == 1 and "" or "s") .. " ago" end
    if seconds < 60 then return "just now" end
    if seconds < 3600 then return unit(math.floor(seconds / 60), "minute") end
    if seconds < 86400 then return unit(math.floor(seconds / 3600), "hour") end
    return unit(math.floor(seconds / 86400), "day")
end

local function count(value)
    local n = 0
    for _ in pairs(value) do n = n + 1 end
    return n
end

-- A child table's list, for the summary: the table itself when it is a list, or its `list` field (Collections keeps
-- { owned, total, list = { ... } }). A short list of plain numbers is not a list of things but one game call's returns
-- kept together (Character's armor = UnitArmor's), so it does not count.
local TUPLE = 8
local function listOf(child)
    if type(child) ~= "table" then return nil end
    if #child == 0 and type(child.list) == "table" then child = child.list end
    local n = #child
    if n == 0 or (n <= TUPLE and type(child[1]) == "number") then return nil end
    return n
end

-- One short phrase for what a section holds, without knowing the section: a list is "N entries"; a table of fields
-- names its biggest lists ("completed 312, log 24"), or counts its fields when it has none.
function ui.summarize(value)
    if type(value) ~= "table" then return tostring(value) end
    local n = #value
    if n > 0 then return n .. (n == 1 and " entry" or " entries") end
    local lists = {}
    for key, child in pairs(value) do
        local size = listOf(child)
        if size then lists[#lists + 1] = { tostring(key), size } end
    end
    if #lists > 0 then
        table.sort(lists, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
        local parts = {}
        for i = 1, math.min(3, #lists) do parts[i] = lists[i][1] .. " " .. lists[i][2] end
        return table.concat(parts, ", ")
    end
    local fields = count(value)
    if fields == 0 then return "empty" end
    return fields .. (fields == 1 and " field" or " fields")
end

-- snapshot: the newest one (or nil); now: epoch seconds; info: { kept, keep, characters } for the footer line.
-- Returns { lines = { header text, ... }, rows = { { name, text, failed }, ... } }.
function ui.describe(snapshot, now, info)
    info = info or {}
    if type(snapshot) ~= "table" then
        return {
            lines = { "No snapshot yet.", "Almanac takes the first one 8 seconds after the world loads." },
            rows = {},
        }
    end
    local lines = {}
    local when = snapshot.localTime or snapshot.utc or "an unknown time"
    local age = snapshot.time and now and (" (" .. ui.age(now - snapshot.time) .. ")") or ""
    lines[1] = (snapshot.character and (snapshot.character .. ": ") or "") .. "taken " .. when .. age
    local game = type(snapshot.game) == "table" and snapshot.game.version
    lines[2] = "Why: " .. tostring(snapshot.trigger or "unknown") .. (game and (", game " .. tostring(game)) or "")
    if info.kept then
        lines[3] = ("%d of %d snapshots kept for this character"):format(info.kept, info.keep or info.kept)
            .. (info.characters and info.characters > 1 and (", %d characters saved"):format(info.characters) or "")
    end

    local rows = {}
    local names = {}
    for name in pairs(type(snapshot.data) == "table" and snapshot.data or {}) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local ok, text = pcall(ui.summarize, snapshot.data[name])
        rows[#rows + 1] = { name = name, text = ok and text or "unreadable", failed = not ok }
    end
    local failed = {}
    for name in pairs(type(snapshot.errors) == "table" and snapshot.errors or {}) do failed[#failed + 1] = name end
    table.sort(failed)
    for _, name in ipairs(failed) do
        local message = tostring(snapshot.errors[name]):gsub("%s+", " ")
        if #message > 70 then message = message:sub(1, 67) .. "..." end
        rows[#rows + 1] = { name = name, text = "failed: " .. message, failed = true }
    end
    return { lines = lines, rows = rows }
end

-- Gathers what describe needs from the live addon.
function ui.model()
    local snapshot = Almanac.GetLatest()
    local info
    if snapshot then
        local key = Almanac.characterKey()
        local char = AlmanacDB and AlmanacDB.characters and AlmanacDB.characters[key]
        info = {
            kept = char and char.order and #char.order or 1,
            keep = AlmanacDB and AlmanacDB.settings and AlmanacDB.settings.maxSnapshots,
            characters = #Almanac.Characters(),
        }
    end
    return ui.describe(snapshot, time(), info)
end

-- The list's entries for a model: its header lines under "Snapshot", then a row per section under "Sections" (none
-- when there are none: no snapshot yet). A section that failed is told in the danger tone.
function ui.entries(model)
    local entries = { { kind = "header", text = "Snapshot" } }
    for _, line in ipairs(model.lines) do entries[#entries + 1] = { kind = "line", text = line } end
    if #model.rows > 0 then
        entries[#entries + 1] = { kind = "header", text = "Sections" }
        for _, row in ipairs(model.rows) do
            entries[#entries + 1] = { label = row.name, value = row.text, tone = row.failed and "danger" or nil }
        end
    end
    return entries
end

--------------------------------------------------------------------------------
-- The rows the list shows (pure): the entries, each with its height and, for a row, whether it has the stripe (every
-- other row under a header, the first of them too, as the character sheet stripes its stats).
--------------------------------------------------------------------------------

local HEADER_HEIGHT = 40 -- CharacterStatFrameCategoryTemplate (Blizzard_UIPanels_Game/Camelot/CharacterFrame.xml:77)
local ROW_HEIGHT = 23    -- the stats rows (CharacterFrame.xml:176)
ui.HEADER_HEIGHT, ui.ROW_HEIGHT = HEADER_HEIGHT, ROW_HEIGHT

function ui.rows(entries)
    local rows, striped = {}, false
    for i, entry in ipairs(entries) do
        local kind = entry.kind or "row"
        local row = { kind = kind, text = entry.text, label = entry.label, value = entry.value, tone = entry.tone,
            extent = kind == "header" and HEADER_HEIGHT or ROW_HEIGHT }
        if kind == "header" then
            striped = false
        elseif kind == "row" then
            striped = not striped
            row.striped = striped
        end
        rows[i] = row
    end
    return rows
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------

local WIDTH, HEIGHT = 480, 520
-- what is inside the window: in from its sides, and under the portrait (PANEL_INSET_*, Blizzard_SharedXML/Mainline/
-- SharedUIPanelTemplates.lua:4-9)
local INSET_LEFT, INSET_RIGHT, INSET_TOP, INSET_BOTTOM = 4, 6, 60, 4
local GUTTER = 20                 -- room at the list's right for the scroll bar
local LABEL_X, VALUE_X = 11, 8    -- a row's label in from its left, its value in from its right (CharacterFrame.xml:114, :188)
local LABEL_WIDTH, GAP = 140, 8
local HEADER_ATLAS = "UI-Character-Info-Title"
local STRIPE_ATLAS = "UI-Character-Info-Line-Bounce2"
local WHITE = { 1, 1, 1 }
local GOLD = { 1, 0.82, 0 }
local DANGER = { 0.92, 0.33, 0.33 }
local MUTED = { 0.6, 0.6, 0.64 }

-- Swatch's look on one of our font strings (Swatch is a dependency; nothing where it is missing).
local function style(fontString)
    if Swatch and Swatch.Style then Swatch.Style(fontString) end
end

local function color(fontString, rgb) fontString:SetTextColor(rgb[1], rgb[2], rgb[3]) end

-- Where the window was left, kept beside Core.lua's own settings (Almanac.Database makes sure the tables are there).
local function place()
    local settings = Almanac.Database().settings
    settings.viewer = type(settings.viewer) == "table" and settings.viewer or {}
    return settings.viewer
end

local window, box -- made on first open

-- A list frame's pieces, made the first time the list hands it out. The list keeps one pool for every kind, so a frame
-- that showed a header may show a row next: each has every piece, and each init shows only its own.
local function pieces(frame)
    if frame.almanac then return frame.almanac end
    local p = {}
    p.plate = frame:CreateTexture(nil, "BACKGROUND")
    p.plate:SetAtlas(HEADER_ATLAS, true) -- (at the game's own size, centred, as the character window draws it)
    p.plate:SetPoint("CENTER", frame, "CENTER", 0, 0)
    p.stripe = frame:CreateTexture(nil, "BACKGROUND")
    p.stripe:SetAtlas(STRIPE_ATLAS, true)
    p.stripe:SetPoint("CENTER", frame, "CENTER", 0, 0)
    p.text = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    p.text:SetWordWrap(false)
    style(p.text)
    p.label = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    p.label:SetPoint("LEFT", frame, "LEFT", LABEL_X, 0)
    p.label:SetWidth(LABEL_WIDTH)
    p.label:SetJustifyH("LEFT")
    p.label:SetWordWrap(false)
    style(p.label)
    color(p.label, GOLD)
    p.value = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    p.value:SetPoint("LEFT", p.label, "RIGHT", GAP, 0)
    p.value:SetPoint("RIGHT", frame, "RIGHT", -VALUE_X, 0)
    p.value:SetJustifyH("LEFT")
    p.value:SetWordWrap(false)
    style(p.value)
    frame.almanac = p
    return p
end

local TONES = { danger = DANGER, muted = MUTED }

local function initialize(frame, row)
    local p = pieces(frame)
    frame:SetHeight(row.extent)
    local header, isRow = row.kind == "header", row.kind == "row"
    p.plate:SetShown(header)
    p.stripe:SetShown(isRow and row.striped == true)
    p.text:SetShown(not isRow)
    p.label:SetShown(isRow)
    p.value:SetShown(isRow)
    if isRow then
        p.label:SetText(row.label)
        p.value:SetText(row.value or "")
        color(p.value, TONES[row.tone] or WHITE)
    else
        p.text:ClearAllPoints()
        if header then
            p.text:SetPoint("CENTER", frame, "CENTER", 0, 1) -- (CharacterFrame.xml:91)
            p.text:SetJustifyH("CENTER")
        else
            p.text:SetPoint("LEFT", frame, "LEFT", LABEL_X, 0)
            p.text:SetPoint("RIGHT", frame, "RIGHT", -VALUE_X, 0)
            p.text:SetJustifyH("LEFT")
        end
        p.text:SetText(row.text)
        color(p.text, TONES[row.tone] or WHITE)
    end
end

-- Every time it opens (and on a new snapshot while it shows) it reads the newest snapshot.
local function render()
    if not box then return end
    box:SetDataProvider(CreateDataProvider(ui.rows(ui.entries(ui.model()))), ScrollBoxConstants.RetainScrollPosition)
end

local function build()
    local saved = place()
    local frame = CreateFrame("Frame", ADDON .. "Window", UIParent, "PortraitFrameTemplateNoCloseButton")
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true) -- (a click on it brings it over the other windows)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true) -- (and goes no further)
    local point = type(saved.point) == "string" and saved.point or "CENTER"
    local rel = type(saved.rel) == "string" and saved.rel or point
    frame:SetPoint(point, UIParent, rel, tonumber(saved.x) or 0, tonumber(saved.y) or 0)
    UISpecialFrames[#UISpecialFrames + 1] = frame:GetName() -- (Escape closes it)

    -- the template's title and portrait
    frame:SetTitle("Almanac")
    style(frame:GetTitleText())
    local icon = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "IconTexture")
    if icon then frame:SetPortraitToAsset(icon) end

    -- the close button: only hides its parent
    local close = CreateFrame("Button", nil, frame, "FloatingFrameCloseButtonDefaultAnchors")
    close:SetSize(28, 28)
    close:ClearAllPoints()
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 3)
    close:SetFrameLevel(510) -- (over the border, as the title strip: SharedUIPanelTemplates.xml:134)

    -- the title strip drags the window; where it is left is saved
    local strip = frame.TitleContainer
    strip:EnableMouse(true)
    strip:RegisterForDrag("LeftButton")
    strip:SetScript("OnDragStart", function() frame:StartMoving() end)
    strip:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        frame:SetUserPlaced(false) -- (its place is kept in Almanac's table, not by the game as well)
        local t = place()
        local at, _, to, x, y = frame:GetPoint()
        t.point, t.rel, t.x, t.y = at or "CENTER", to or at or "CENTER", x or 0, y or 0
    end)

    -- the list and its scroll bar (as the Skills list: Blizzard_UIPanels_Game/Camelot/SkillsFrame.xml:123,162)
    box = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
    box:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET_LEFT, -INSET_TOP)
    box:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(INSET_RIGHT + GUTTER), INSET_BOTTOM)
    local bar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 5, -2)
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 5, 4)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtentCalculator(function(_, row) return row.extent end)
    view:SetElementInitializer("Frame", initialize)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
    bar:SetHideIfUnscrollable(true) -- (no bar while everything fits)

    frame:SetScript("OnShow", render)
    window = frame
end

-- Shows the window, or hides it when it shows.
function ui.toggleViewer()
    if not window then build() end
    window:SetShown(not window:IsShown())
end

-- A snapshot taken while the window is open: show it.
Almanac.OnSnapshot(function()
    if window and window:IsShown() then render() end
end)
