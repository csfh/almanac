-- The stub game Almanac's page and viewer tests use (tools/test_page.lua, tools/test_viewer.lua). It stands in for the
-- parts of the game Viewer.lua and Options.lua touch: frames, textures and font strings that record every call (a few
-- keep state the way the game's widgets do), the stock templates the viewer inherits (their children made as the
-- game's XML makes them), the game's scroll list (a linear view that runs the viewer's initializer on pooled frames, as
-- the game's does), the Settings panel, the tooltip, the toc's metadata and Swatch. On top of it, a stand-in for the
-- part of Almanac's own API the viewer reads, so Core.lua and the sections need not run.
--
--   local W = dofile(here .. "/world.lua")
--   W.last(object, method), W.count(object, method)
--   local world = W.boot(config, addonDir)   Viewer.lua and Options.lua loaded, in the toc's order
--   world.login()          fires PLAYER_LOGIN
--   world.snapshotTaken()  runs the OnSnapshot callbacks
--   world.named(name), world.all(kind), world.visible(object), world.settings (categories, items, opened),
--   world.tooltip, world.styled (what Swatch.Style was given)

local W = {}

function W.last(o, method)
    local calls = o.calls[method]
    return calls and calls[#calls]
end

function W.count(o, method)
    local calls = o.calls[method]
    return calls and #calls or 0
end

-- The toc's metadata, read from the file.
local function tocMeta(addon)
    local meta = {}
    for line in io.lines(addon .. "Almanac.toc") do
        local key, value = line:match("^## ([%w%-]+):%s*(.-)%s*$")
        if key then meta[key] = value end
    end
    return meta
end

-- config: what the game says.
--   config.snapshot    the newest snapshot (nil = none yet)
--   config.now         the game's clock, epoch seconds (default 2000)
--   config.db          the saved variable AlmanacDB as the game loads it (nil = a first run)
--   config.characters  the character keys Almanac.Characters() answers (default one)
--   config.noSwatch    Swatch is missing
function W.boot(config, addon)
    config = config or {}
    local world = { objects = {}, frames = {}, styled = {}, tooltip = { lines = {} },
        settings = { categories = {}, items = {}, opened = {} } }
    local env = setmetatable({}, { __index = _G })
    env._G = env
    world.env = env

    ------------------------------------------------------------------------------
    -- Widgets
    ------------------------------------------------------------------------------

    local newObject
    local methods = {}

    local function record(o, method, ...)
        o.calls[method] = o.calls[method] or {}
        local list = o.calls[method]
        list[#list + 1] = { ... }
    end

    function methods.Show(o)
        local was = o.shown
        o.shown = true
        if not was and o.scripts.OnShow then o.scripts.OnShow(o) end
    end
    function methods.Hide(o)
        local was = o.shown
        o.shown = false
        if was and o.scripts.OnHide then o.scripts.OnHide(o) end
    end
    function methods.SetShown(o, on) if on then methods.Show(o) else methods.Hide(o) end end
    function methods.IsShown(o) return o.shown end
    function methods.SetPoint(o, ...) o.points[#o.points + 1] = { ... } end
    function methods.ClearAllPoints(o) o.points = {} end
    function methods.GetPoint(o) if o.savedPoint then return unpack(o.savedPoint) end return "CENTER", nil, "CENTER", 0, 0 end
    function methods.SetText(o, t) o.text = t end
    function methods.GetText(o) return o.text end
    function methods.SetHeight(o, h) o.height = h end
    function methods.SetWidth(o, w) o.width = w end
    function methods.SetSize(o, w, h) o.width, o.height = w, h end
    function methods.GetName(o) return o.name end
    function methods.GetParent(o) return o.parent end
    function methods.SetScript(o, event, fn) o.scripts[event] = fn end
    function methods.GetScript(o, event) return o.scripts[event] end
    function methods.RegisterEvent(o, event) o.events[event] = true end
    function methods.UnregisterAllEvents(o) o.events = {} end
    function methods.SetTextColor(o, r, g, b) o.color = { r, g, b } end
    function methods.GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
    function methods.GetShadowOffset() return 1, -1 end
    function methods.CreateTexture(o) return newObject("texture", nil, o) end
    function methods.CreateFontString(o, _, _, template) local f = newObject("fontstring", nil, o); f.template = template; return f end
    function methods.CreateMaskTexture(o) return newObject("mask", nil, o) end

    newObject = function(kind, name, parent)
        local o = { kind = kind, name = name, parent = parent, calls = {}, scripts = {}, events = {}, points = {},
            shown = true }
        world.objects[#world.objects + 1] = o
        return setmetatable(o, { __index = function(_, method)
            -- (a widget's methods are capitalised; any other key is a field nobody set: nil, as in the game)
            if type(method) ~= "string" or not method:match("^%u") then return nil end
            return function(self, ...)
                record(self, method, ...)
                local f = methods[method]
                if f then return f(self, ...) end
            end
        end })
    end

    -- The stock templates the viewer inherits, with the children the game's XML gives them.
    local templates = {}
    -- Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:566-656 and PortraitFrame.lua (PortraitFrameMixin)
    templates.PortraitFrameTemplateNoCloseButton = function(f)
        f.layoutType = "PortraitFrameTemplate"
        f.NineSlice = newObject("frame", nil, f)
        f.NineSlice.template = "NineSlicePanelTemplate"
        f.PortraitContainer = newObject("frame", nil, f)
        f.PortraitContainer.portrait = newObject("texture", nil, f.PortraitContainer)
        f.TitleContainer = newObject("frame", nil, f)
        f.TitleContainer.TitleText = newObject("fontstring", nil, f.TitleContainer)
        f.Bg = newObject("texture", nil, f)
        f.TopTileStreaks = newObject("texture", nil, f)
        rawset(f, "SetTitle", function(self, t) record(self, "SetTitle", t); self.TitleContainer.TitleText.text = t end)
        rawset(f, "GetTitleText", function(self) return self.TitleContainer.TitleText end)
        rawset(f, "SetPortraitToAsset", function(self, t)
            record(self, "SetPortraitToAsset", t)
            self.PortraitContainer.portrait.texture = t
        end)
    end
    -- the game's scroll list: the view it is given lays out the provider's rows on pooled frames
    templates.WowScrollBoxList = function(box)
        box.pool = {}
        rawset(box, "SetDataProvider", function(self, provider, retain)
            record(self, "SetDataProvider", provider, retain)
            local view = self.view
            assert(view, "the list was given no view")
            local y = 0
            self.rows = {}
            for i, data in ipairs(provider.items) do
                local frame = self.pool[i]
                if not frame then
                    assert(view.frameType == "Frame", "the view makes plain frames")
                    frame = newObject("frame", nil, self)
                    self.pool[i] = frame
                end
                methods.ClearAllPoints(frame)
                methods.SetPoint(frame, "TOPLEFT", self, "TOPLEFT", 0, -y)
                methods.Show(frame)
                view.initializer(frame, data)
                local extent = view.extent(i, data)
                frame.extent = extent
                y = y + extent
                self.rows[i] = frame
            end
            for i = #provider.items + 1, #self.pool do methods.Hide(self.pool[i]) end
            self.extent = y
        end)
    end
    templates.MinimalScrollBar = function() end
    templates.FloatingFrameCloseButtonDefaultAnchors = function(b)
        -- (CommonUIPanelTemplates.xml:3: its click hides its parent)
        b.scripts.OnClick = function(self) self.parent:Hide() end
    end

    env.CreateFrame = function(kind, name, parent, template)
        local f = newObject("frame", name, parent)
        f.frameKind, f.template = kind, template
        if template and templates[template] then templates[template](f) end
        world.frames[#world.frames + 1] = f
        return f
    end
    env.UIParent = newObject("frame", "UIParent")
    env.UISpecialFrames = {}

    env.CreateScrollBoxListLinearView = function()
        local view = {}
        function view.SetElementExtentCalculator(self, f) self.extent = f end
        function view.SetElementInitializer(self, frameType, f) self.frameType, self.initializer = frameType, f end
        world.view = view
        return view
    end
    env.ScrollUtil = { InitScrollBoxListWithScrollBar = function(box, bar, view)
        box.view, box.bar, bar.box = view, bar, box
    end }
    env.CreateDataProvider = function(items) return { items = items } end
    env.ScrollBoxConstants = { RetainScrollPosition = true }

    ------------------------------------------------------------------------------
    -- The rest of the game
    ------------------------------------------------------------------------------

    env.time = function() return config.now or 2000 end
    local meta = tocMeta(addon)
    env.C_AddOns = { GetAddOnMetadata = function(owner, field)
        if owner == "Almanac" then return meta[field] end
    end }
    world.meta = meta
    env.GameTooltip = {
        SetOwner = function(_, owner) world.tooltip = { owner = owner, lines = {} } end,
        SetText = function(_, t) world.tooltip.title = t end,
        AddLine = function(_, t) world.tooltip.lines[#world.tooltip.lines + 1] = t end,
        Show = function() world.tooltip.shown = true end,
        Hide = function() world.tooltip.shown = false end,
    }
    if not config.noSwatch then
        env.Swatch = { Style = function(text, size) world.styled[#world.styled + 1] = { text = text, size = size } end }
    end

    -- The game's Settings, recording the page: its categories, what it adds in order, what opened.
    local S = world.settings
    env.Settings = {
        RegisterVerticalLayoutCategory = function(name)
            local category = { name = name, id = 4242 + #S.categories }
            function category.GetID(self) return self.id end
            S.categories[#S.categories + 1] = category
            return category, { AddInitializer = function(_, init) S.items[#S.items + 1] = init end }
        end,
        RegisterAddOnCategory = function(category) category.added = true end,
        OpenToCategory = function(id) S.opened[#S.opened + 1] = id end,
    }
    env.CreateSettingsButtonInitializer = function(name, text, click, tooltip, searchTags)
        return { kind = "button", name = name, buttonText = text, click = click, tooltip = tooltip,
            searchTags = searchTags }
    end

    env.AlmanacDB = config.db

    -- The part of Core.lua's API the viewer reads.
    local callbacks = {}
    local ns = {
        GetLatest = function() return config.snapshot end,
        characterKey = function() return "Tester-Realm" end,
        Characters = function() return config.characters or { "Tester-Realm" } end,
        Database = function()
            env.AlmanacDB = type(env.AlmanacDB) == "table" and env.AlmanacDB or {}
            env.AlmanacDB.settings = type(env.AlmanacDB.settings) == "table" and env.AlmanacDB.settings or {}
            return env.AlmanacDB
        end,
        OnSnapshot = function(fn) callbacks[#callbacks + 1] = fn end,
    }
    world.ns = ns

    -- Viewer.lua and Options.lua, in the order the toc lists them.
    for line in io.lines(addon .. "Almanac.toc") do
        local file = line:match("^([%w_]+%.lua)%s*$")
        if file == "Viewer.lua" or file == "Options.lua" then
            local chunk = assert(loadfile(addon .. file))
            setfenv(chunk, env)
            chunk("Almanac", ns)
        end
    end

    function world.login()
        for _, f in ipairs(world.frames) do
            if f.events.PLAYER_LOGIN and f.scripts.OnEvent then f.scripts.OnEvent(f, "PLAYER_LOGIN") end
        end
    end
    function world.snapshotTaken() for _, fn in ipairs(callbacks) do fn({}, "Tester-Realm") end end
    function world.named(name)
        for _, f in ipairs(world.frames) do if f.name == name then return f end end
    end
    function world.all(kind)
        local out = {}
        for _, o in ipairs(world.objects) do if o.kind == kind then out[#out + 1] = o end end
        return out
    end
    function world.visible(o)
        while type(o) == "table" and o ~= env.UIParent do
            if not o.shown then return false end
            o = o.parent
        end
        return true
    end
    return world
end

return W
