-- Streamline: quest list (/sl quests) and group quest finder.
local _, ns = ...

local QL = C_QuestLog
local canRead = QL and QL.GetNumQuestLogEntries and QL.GetInfo

local function Reward(fn, questID)
    if not fn then return 0 end
    local ok, value = pcall(fn, questID)
    return ok and tonumber(value) or 0
end

local function LevelColor(level)
    local c = GetQuestDifficultyColor and level and level > 0 and GetQuestDifficultyColor(level)
    if c then return ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) end
    return "|cffffffff"
end

---------------------------------------------------------------------------
-- /sl quests: your quests by zone, best experience first
---------------------------------------------------------------------------
function ns.QuestsCommand()
    if not canRead then
        ns.Print("This game version doesn't let addons read the quest log.", true)
        return
    end
    local zones, order, zone = {}, {}, "Other"
    for i = 1, (QL.GetNumQuestLogEntries() or 0) do
        local info = QL.GetInfo(i)
        if info and info.isHeader then
            zone = info.title or "Other"
        elseif info and info.questID and info.questID > 0 and not info.isHidden then
            if not zones[zone] then zones[zone] = {}; order[#order + 1] = zone end
            table.insert(zones[zone], {
                title = info.title or "?",
                level = info.level or 0,
                xp = Reward(GetQuestLogRewardXP, info.questID),
                money = Reward(GetQuestLogRewardMoney, info.questID),
                done = QL.IsComplete and QL.IsComplete(info.questID),
                group = (info.suggestedGroup or 0) > 0,
                id = info.questID,
            })
        end
    end
    if #order == 0 then
        ns.Print("Your quest log is empty (or every zone in it is collapsed).", true)
        return
    end

    ns.Print("your quests by zone, best experience first:", true)
    local totalXP, totalTime, timed = 0, 0, 0
    for _, z in ipairs(order) do
        table.sort(zones[z], function(a, b) return a.xp > b.xp end)
        ns.Line("  |cffffd200" .. z .. "|r")
        for _, q in ipairs(zones[z]) do
            totalXP = totalXP + q.xp
            local rewards = {}
            if q.xp > 0 then rewards[#rewards + 1] = ns.Num(q.xp) .. " xp" end
            if q.money > 0 then rewards[#rewards + 1] = ns.Money(q.money) end
            local left = not q.done and ns.QuestTimeLeft and ns.QuestTimeLeft(q.id)
            if left then
                totalTime, timed = totalTime + left, timed + 1
                rewards[#rewards + 1] = "|cff66ccffabout " .. ns.Duration(left) .. " left|r"
            end
            local color = LevelColor(q.level)
            local title = ("%s[%d] %s|r"):format(color, q.level, q.title)
            if ns.InWindow() then -- there, clicking a quest shows its details
                title = ("%s%d|r %s"):format(color, q.level, ns.Link("quest", q.id, q.title, color:match("%x%x%x%x%x%x$")))
            end
            ns.Line(("    %s%s%s%s"):format(title,
                q.group and " (group)" or "",
                q.done and " |cff33ff33ready to turn in|r" or "",
                #rewards > 0 and ("  " .. table.concat(rewards, ", ")) or ""))
        end
    end
    ns.Line(("  %s xp waiting in your quest log. Collapsed zones aren't included."):format(
        ns.Num(totalXP)))
    if timed > 0 then
        ns.Line(("  About %s of objectives left in the %d quest%s with an estimate, not counting travel."):format(
            ns.Duration(totalTime), timed, timed == 1 and "" or "s"))
    end
end

---------------------------------------------------------------------------
-- Group quest finder: watch chat channels for people mentioning your quests
---------------------------------------------------------------------------
local titles = {}       -- lowercase title -> title
local refreshPending = false
local recent = {}       -- sender..title -> GetTime()

local function RefreshTitles()
    refreshPending = false
    if not canRead then return end
    wipe(titles)
    for i = 1, (QL.GetNumQuestLogEntries() or 0) do
        local info = QL.GetInfo(i)
        -- Very short titles ("Wanted!") would match too much chat.
        if info and not info.isHeader and info.title and #info.title >= 6 then
            titles[info.title:lower()] = info.title
        end
    end
end

ns.On("QUEST_LOG_UPDATE", function()
    if refreshPending then return end
    refreshPending = true
    C_Timer.After(1, RefreshTitles)
end)

local function OnChannelMessage(msg, sender)
    if type(msg) ~= "string" or type(sender) ~= "string" then return end
    -- Some chat is hidden from addons ("secret") in newer game versions; leave it alone.
    if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return end
    local me = UnitName("player")
    local short = sender:match("^[^-]+") or sender
    if short == me then return end
    local lower = msg:lower()
    for lowerTitle, title in pairs(titles) do
        if lower:find(lowerTitle, 1, true) then
            local key = sender .. lowerTitle
            local now = GetTime()
            if recent[key] and now - recent[key] < 120 then return end
            recent[key] = now
            ns.Print(("|cff66ccff%s|r mentioned your quest |cffffd200%s|r: \"%s\"  |Hplayer:%s|h|cff33ff33[Whisper]|r|h"):format(
                short, title, msg, sender), true)
            ns.Sound("TELL_MESSAGE")
            return
        end
    end
end

ns.On("CHAT_MSG_CHANNEL", function(_, msg, sender)
    if not ns.db.groupFinder or not next(titles) then return end
    pcall(OnChannelMessage, msg, sender)
end)
