-- Options: Almanac's page in the game's own Settings (Options > AddOns > Almanac), a vertical layout built from the
-- game's controls, and its line in the game's Addon Compartment. Almanac has nothing to set: the page holds one button,
-- which opens the viewer (Viewer.lua).
--
--   Almanac.registerSettings()   adds the page (at login; again, harmlessly, on a compartment click)
--   Almanac.openSettings()       opens it
--
-- The compartment line: a click opens the page, a right-click opens or closes the viewer.

local _, Almanac = ...
local ui = Almanac.ui -- (Viewer.lua)

local category -- the page, once registered

function Almanac.registerSettings()
    if category or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory("Almanac")
    layout:AddInitializer(CreateSettingsButtonInitializer("The viewer", "Open the viewer",
        function() ui.toggleViewer() end,
        "Shows the newest snapshot of the character you are playing: when it was taken and why, and a row per " ..
            "section with how much it holds. It only reads: it never takes a snapshot or changes one. Also a " ..
            "right-click on Almanac's line in the Addon Compartment.", true))
    Settings.RegisterAddOnCategory(category)
end

-- The game will not open its Settings for an addon in combat (ShowUIPanel refuses and says an addon was blocked), so a
-- click in combat opens the page once combat ends.
local combatWait
local function openWhenFree(id)
    if not (InCombatLockdown and InCombatLockdown() == true) then return Settings.OpenToCategory(id) end
    if not combatWait then
        combatWait = CreateFrame("Frame")
        combatWait:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            if self.id then Settings.OpenToCategory(self.id) end
        end)
    end
    combatWait.id = id
    combatWait:RegisterEvent("PLAYER_REGEN_ENABLED")
    print("|cff55ff55Almanac|r settings open when combat ends")
end

function Almanac.openSettings()
    Almanac.registerSettings() -- (normally done already, at login)
    if category then openWhenFree(category:GetID()) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    Almanac.registerSettings()
end)

--------------------------------------------------------------------------------
-- The line in the game's Addon Compartment (the TOC names these three): a click opens the page, a right-click the
-- viewer; hovering says what the addon does (its Notes) and what the clicks do.
--------------------------------------------------------------------------------

function Almanac_OnAddonCompartmentClick(_, mouseButton)
    if mouseButton == "RightButton" then
        ui.toggleViewer()
    else
        Almanac.openSettings()
    end
end

function Almanac_OnAddonCompartmentEnter(addonName, line)
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata
    GameTooltip:SetOwner(line, "ANCHOR_LEFT")
    GameTooltip:SetText(meta and meta(addonName, "Title") or addonName)
    local notes = meta and meta(addonName, "Notes")
    if notes then GameTooltip:AddLine(notes, 1, 1, 1, true) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: settings", 1, 0.82, 0)
    GameTooltip:AddLine("Right-click: the viewer", 1, 0.82, 0)
    GameTooltip:Show()
end

function Almanac_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
