-- Streamline: questing helpers.
local _, ns = ...

---------------------------------------------------------------------------
-- Accepting quests
---------------------------------------------------------------------------
-- Some NPCs open a quest's text right away, with no list to skip a gray quest in.
local function IsGrayQuest()
    if not (C_QuestLog and C_QuestLog.IsQuestTrivial and GetQuestID) then return false end
    local ok, gray = pcall(function() return C_QuestLog.IsQuestTrivial(GetQuestID()) end)
    return ok and gray
end

ns.On("QUEST_DETAIL", function()
    if not ns.db.autoAccept or ns.Paused() then return end
    -- Some quests are accepted by the game on their own; leave those alone.
    if QuestGetAutoAccept and QuestGetAutoAccept() then return end
    if ns.db.skipTrivial and IsGrayQuest() then
        ns.Print("This quest is too low level to give much experience. Accept it yourself if you want it.")
        return
    end
    AcceptQuest()
    ns.Count("autoAccepted")
end)

-- A group member shared an escort quest that needs a yes.
ns.On("QUEST_ACCEPT_CONFIRM", function()
    if not ns.db.autoAccept or ns.Paused() then return end
    ConfirmAcceptQuest()
    StaticPopup_Hide("QUEST_ACCEPT")
    ns.Count("autoAccepted")
end)

---------------------------------------------------------------------------
-- Turning quests in
---------------------------------------------------------------------------
ns.On("QUEST_PROGRESS", function()
    if not ns.db.autoTurnIn or ns.Paused() then return end
    if not IsQuestCompletable() then return end
    -- Quests that take gold from you are left for you to decide.
    if GetQuestMoneyToGet and (GetQuestMoneyToGet() or 0) > 0 then return end
    CompleteQuest()
    ns.Count("dialogSkips")
end)

local function SuggestReward(numChoices)
    local bestLink, bestValue = nil, 0
    for i = 1, numChoices do
        local link = GetQuestItemLink("choice", i)
        local _, _, count = GetQuestItemInfo("choice", i)
        local value = ns.SellPrice(link) * math.max(count or 1, 1)
        if link and value > bestValue then
            bestLink, bestValue = link, value
        end
    end
    if bestLink then
        ns.Print(("Reward that sells for the most: %s (%s). Pick whatever is best for you."):format(
            bestLink, ns.Money(bestValue)), true)
    end
end

ns.On("QUEST_COMPLETE", function()
    local numChoices = GetNumQuestChoices() or 0
    if numChoices > 1 then
        -- Never choose a reward for the player; just point out the most valuable one.
        if ns.db.bestReward then SuggestReward(numChoices) end
        return
    end
    if not ns.db.autoTurnIn or ns.Paused() then return end
    GetQuestReward(numChoices) -- 0 = no choice to make, 1 = the only reward
    ns.Count("autoTurnedIn")
end)

---------------------------------------------------------------------------
-- NPC dialog: open finished quests first, then new ones
---------------------------------------------------------------------------
ns.On("GOSSIP_SHOW", function()
    local db = ns.db
    if not db.autoGossip or ns.Paused() or not C_GossipInfo then return end

    if db.autoTurnIn and C_GossipInfo.GetActiveQuests then
        for _, q in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
            if q.isComplete and q.questID then
                C_GossipInfo.SelectActiveQuest(q.questID)
                ns.Count("dialogSkips")
                return
            end
        end
    end

    if db.autoAccept and C_GossipInfo.GetAvailableQuests then
        for _, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
            if q.questID and not q.isIgnored and not (db.skipTrivial and q.isTrivial) then
                C_GossipInfo.SelectAvailableQuest(q.questID)
                ns.Count("dialogSkips")
                return
            end
        end
    end
end)

-- Some NPCs use an older quest-list window instead of dialog.
ns.On("QUEST_GREETING", function()
    local db = ns.db
    if not db.autoGossip or ns.Paused() then return end

    if db.autoTurnIn then
        for i = 1, (GetNumActiveQuests() or 0) do
            local _, isComplete = GetActiveTitle(i)
            if isComplete then
                SelectActiveQuest(i)
                ns.Count("dialogSkips")
                return
            end
        end
    end

    if db.autoAccept then
        for i = 1, (GetNumAvailableQuests() or 0) do
            local isTrivial = GetAvailableQuestInfo and GetAvailableQuestInfo(i)
            if not (db.skipTrivial and isTrivial) then
                SelectAvailableQuest(i)
                ns.Count("dialogSkips")
                return
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Alert when a quest's objectives are done
---------------------------------------------------------------------------
local QL = C_QuestLog
local canScan = QL and QL.GetNumQuestLogEntries and QL.GetInfo and QL.IsComplete
local known       -- questID -> { title, done } from the last scan
local scanPending = false

local function ScanQuestLog()
    scanPending = false
    local now = {}
    for i = 1, (QL.GetNumQuestLogEntries() or 0) do
        local info = QL.GetInfo(i)
        if info and not info.isHeader and info.questID and info.questID > 0 then
            now[info.questID] = { title = info.title, done = QL.IsComplete(info.questID) and true or false }
        end
    end

    if known then
        for id, q in pairs(now) do
            local before = known[id]
            if q.done and before and not before.done then
                if ns.db.questDoneAlert then
                    ns.Notice(("Quest ready to turn in: %s"):format(q.title or "?"))
                    ns.Sound("IG_QUEST_LIST_COMPLETE")
                end
                if ns.QuestFinished then ns.QuestFinished(id) end -- where to turn it in
            end
        end
    end
    known = now
end

if canScan then
    ns.On("QUEST_LOG_UPDATE", function()
        if scanPending then return end
        scanPending = true
        C_Timer.After(0.3, ScanQuestLog) -- this event fires in bursts; scan once per burst
    end)
end
