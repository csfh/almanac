-- Section "quests": the whole quest log with objectives, the quests ever completed, and what is tracked.
--
-- A collapsed zone header hides its quests from the API. The collapsed-header reader opens those headers for the read
-- and closes them again afterwards: one bottom-up pass, and only when the client has both an expand and a collapse.
-- A row that opening a header reveals is left for a later snapshot. When the client has no such calls, or at logout
-- when headers are left alone, hiddenByCollapse is how many quests stayed hidden. A header still collapsed at logout
-- marks the section partial, so the logout snapshot keeps the previous quests.

local _, Almanac = ...
local call = Almanac.call

local function headerFunctions()
    local expand = Almanac.api("C_QuestLog.ExpandQuestHeader") or Almanac.api("ExpandQuestHeader")
    local collapse = Almanac.api("C_QuestLog.CollapseQuestHeader") or Almanac.api("CollapseQuestHeader")
    return expand, collapse
end

local function questEntry(info, header)
    local id = info.questID
    local entry = {
        questID = id, title = info.title, header = header, level = info.level, difficultyLevel = info.difficultyLevel,
        suggestedGroup = info.suggestedGroup, frequency = info.frequency, campaignID = info.campaignID,
        isTask = info.isTask or nil, isBounty = info.isBounty or nil, isStory = info.isStory or nil,
        isScaling = info.isScaling or nil, isHidden = info.isHidden or nil, isAutoComplete = info.isAutoComplete or nil,
        isOnMap = info.isOnMap or nil, questClassification = info.questClassification,
    }
    if id then
        entry.complete = call("C_QuestLog.IsComplete", id)
        entry.readyForTurnIn = call("C_QuestLog.ReadyForTurnIn", id)
        entry.failed = call("C_QuestLog.IsFailed", id) or nil
        entry.repeatable = call("C_QuestLog.IsRepeatableQuest", id) or nil
        entry.watchType = call("C_QuestLog.GetQuestWatchType", id)
        local tag = call("C_QuestLog.GetQuestTagInfo", id)
        if type(tag) == "table" then entry.tag = { name = tag.tagName, id = tag.tagID, elite = tag.isElite or nil } end
        local objectives = call("C_QuestLog.GetQuestObjectives", id)
        if type(objectives) == "table" then
            entry.objectives = {}
            for i, objective in ipairs(objectives) do
                entry.objectives[i] = {
                    text = objective.text, type = objective.type, done = objective.finished,
                    have = objective.numFulfilled, need = objective.numRequired,
                }
            end
        end
        local mapID, x, y = call("C_QuestLog.GetNextWaypoint", id)
        if mapID then entry.waypoint = { mapID = mapID, x = x, y = y } end
        local allowed, elapsed = call("C_QuestLog.GetTimeAllowed", id)
        if allowed then entry.timer = { allowed = allowed, elapsed = elapsed } end
    end
    return entry
end

Almanac.RegisterSection("quests", function()
    local expand, collapse = headerFunctions()
    local header
    return Almanac.readCollapsed("quests", {
        ready = function() return Almanac.api("C_QuestLog.GetInfo") end,
        count = function() return call("C_QuestLog.GetNumQuestLogEntries") or 0 end,
        row = function(index) return call("C_QuestLog.GetInfo", index) end,
        isHeader = function(info) return info.isHeader end,
        isCollapsed = function(info) return info.isCollapsed end,
        key = function(info, index) return info.title or ("#" .. index) end,
        expand = expand, collapse = collapse, requireBoth = true, pass = "bottom",
    }, function(info)
        if info.isHeader then
            header = info.title
            return nil
        end
        return questEntry(info, header)
    end, function(log)
        local watched = {}
        for i = 1, (call("C_QuestLog.GetNumQuestWatches") or 0) do
            local id = call("C_QuestLog.GetQuestIDForQuestWatchIndex", i)
            if id then watched[#watched + 1] = id end
        end
        local completed = call("C_QuestLog.GetAllCompletedQuestIDs")
        if type(completed) == "table" then table.sort(completed) end
        local numQuests = select(2, call("C_QuestLog.GetNumQuestLogEntries"))
        local data = {
            log = log, count = #log, max = call("C_QuestLog.GetMaxNumQuestsCanAccept"), watched = watched,
            superTracked = call("C_SuperTrack.GetSuperTrackedQuestID"),
            completedCount = completed and #completed or nil, completed = completed,
        }
        if numQuests and numQuests > #log then data.hiddenByCollapse = numQuests - #log end
        return data
    end)
end)
