-- Offline test of Almanac's page in the game's Settings and its line in the Addon Compartment (Options.lua), against
-- the stub game (tools/world.lua): the page is the game's vertical layout under AddOns, registered at login, with one
-- button that opens the viewer; a click on the line opens the page, a right-click the viewer; hovering says what
-- Almanac does and what the clicks do; there is no slash command. Also the toc: what it names and needs.
--   lua5.1 tools/test_page.lua        (from the addon root, or from anywhere)

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local addon = here .. "/../src/"
local W = dofile(here .. "/world.lua")
local passed, failed = 0, 0
local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end

--------------------------------------------------------------------------------
-- The toc
--------------------------------------------------------------------------------

local world = W.boot({}, addon)
local meta = world.meta
check(meta.Dependencies == "Swatch", "the toc needs Swatch (the fonts), and nothing else: " .. tostring(meta.Dependencies))
check(meta.Group == nil and meta.OptionalDeps == nil, "no group, no optional dependencies")
check(meta.Version == "0.6.0", "version 0.6.0")
check(meta.IconTexture == "Interface\\AddOns\\Almanac\\Media\\Almanac", "the icon")
check(meta.AddonCompartmentFunc == "Almanac_OnAddonCompartmentClick"
    and meta.AddonCompartmentFuncOnEnter == "Almanac_OnAddonCompartmentEnter"
    and meta.AddonCompartmentFuncOnLeave == "Almanac_OnAddonCompartmentLeave", "the compartment line's three functions")
check(meta.SavedVariables == "AlmanacDB", "the same saved variable")
check(meta.Notes and not meta.Notes:find("/", 1, true), "the notes name no slash command")
local position, n = {}, 0
for line in io.lines(addon .. "Almanac.toc") do
    local file = line:match("^([%w_]+%.lua)%s*$")
    if file then n = n + 1; position[file] = n end
end
check(position["Options.lua"] and position["Viewer.lua"] and position["Options.lua"] > position["Viewer.lua"],
    "the toc loads Options.lua after Viewer.lua")

--------------------------------------------------------------------------------
-- The page
--------------------------------------------------------------------------------

local S = world.settings
check(#S.categories == 0, "no page before the login")
world.login()
check(#S.categories == 1 and S.categories[1].name == "Almanac" and S.categories[1].added,
    "at login: one page, Almanac, under AddOns")
check(#S.items == 1 and S.items[1].kind == "button", "the page holds one button")
local button = S.items[1]
check(button.buttonText == "Open the viewer", "it opens the viewer: " .. tostring(button.buttonText))
check(type(button.tooltip) == "string" and button.tooltip:find("newest snapshot", 1, true),
    "its tooltip says what the viewer shows")
check(button.searchTags == true, "and the Settings search finds it")
check(world.named("AlmanacWindow") == nil, "the page builds no window")
button.click()
check(world.named("AlmanacWindow") and world.named("AlmanacWindow").shown, "the button opens the viewer")
button.click()
check(world.named("AlmanacWindow").shown == false, "and closes it again")
world.login()
check(#S.categories == 1, "a second login registers nothing more")

--------------------------------------------------------------------------------
-- The compartment line
--------------------------------------------------------------------------------

local env = world.env
env.Almanac_OnAddonCompartmentClick("Almanac", "LeftButton")
check(S.opened[1] == S.categories[1]:GetID(), "a click opens the page (by its id)")
check(world.named("AlmanacWindow").shown == false, "and not the viewer")
env.Almanac_OnAddonCompartmentClick("Almanac", "RightButton")
check(world.named("AlmanacWindow").shown == true and #S.opened == 1, "a right-click opens the viewer, not the page")
env.Almanac_OnAddonCompartmentClick("Almanac", "RightButton")
check(world.named("AlmanacWindow").shown == false, "another closes it")

-- a click before the login: the page is registered then
local early = W.boot({}, addon)
early.env.Almanac_OnAddonCompartmentClick("Almanac", "LeftButton")
check(#early.settings.categories == 1 and early.settings.opened[1] == early.settings.categories[1]:GetID(),
    "a click before the login registers the page and opens it")

local line = {}
env.Almanac_OnAddonCompartmentEnter("Almanac", line)
local tip = world.tooltip
check(tip.shown and tip.owner == line, "hovering shows a tooltip at the line")
check(tip.title == "Almanac", "titled Almanac")
check(tip.lines[1] == meta.Notes, "then the notes")
local said = table.concat(tip.lines, " / ")
check(said:find("Click: settings", 1, true) and said:find("Right-click: the viewer", 1, true), "and what each click does")
env.Almanac_OnAddonCompartmentLeave("Almanac", line)
check(world.tooltip.shown == false, "leaving hides it")

local slash
for key in pairs(env) do if type(key) == "string" and key:upper():find("^SLASH") then slash = key end end
check(slash == nil, "no slash command: " .. tostring(slash))

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
