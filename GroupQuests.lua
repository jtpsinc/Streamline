-- Streamline: quests and your group. Who is on which quest and what they still need, and links to share
-- a quest. Sharing only happens when you click. For groups of up to five; the game doesn't tell for raids.
--   /sl group
local _, ns = ...

local QL = C_QuestLog
local canRead = QL and QL.IsUnitOnQuest and QL.IsPushableQuest and UnitExists and true or false
local WAIT = 5               -- seconds after you accept one, as others may be accepting it too
local accepted               -- quests accepted in the last few seconds
local PLAYER_LINE = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.QuestPlayer

local function InParty()
    return IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid()) and true or false
end

-- The players with you: { unit, name }
local function Others()
    local others = {}
    for i = 1, 4 do
        local unit = "party" .. i
        if UnitExists(unit) and UnitIsPlayer(unit) then
            others[#others + 1] = { unit = unit, name = ns.Clean(ns.Try(UnitName, unit)) or ("Player " .. i) }
        end
    end
    return others
end

-- Names of who is on this quest, and of who isn't.
local function WhoHas(questID, others)
    local on, off = {}, {}
    for _, o in ipairs(others) do
        local ok, has = pcall(QL.IsUnitOnQuest, o.unit, questID)
        has = ns.Clean(has)
        if ok and has ~= nil then table.insert(has and on or off, o.name) end
    end
    return on, off
end

local function Names(names)
    if #names < 2 then return names[1] or "" end
    return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

local function CanShare(questID) return ns.Try(QL.IsPushableQuest, questID) and true or false end

-- Who is in your group, as one text to compare. If the game hides who someone is, any change to the
-- group counts as different people.
local changes = 0
ns.On("GROUP_ROSTER_UPDATE", function() changes = changes + 1 end)
local function WhoIsHere(others)
    local ids = {}
    for i, o in ipairs(others) do
        ids[i] = tostring(ns.Clean(ns.Try(UnitGUID, o.unit)) or ("unknown" .. changes))
    end
    table.sort(ids)
    return table.concat(ids, " ")
end

-- The link only shares with the people who are in your group now.
local function ShareLink(questID, text, others)
    return ns.Link("share", ns.NewTicket({ quest = questID, group = WhoIsHere(others) }), text)
end

-- How far the others are, the way the game's own quest tooltip says it.
local function Progress(questID)
    local data = C_TooltipInfo and ns.Try(C_TooltipInfo.GetQuestPartyProgress, questID, true, true)
    for _, line in ipairs(type(data) == "table" and data.lines or {}) do
        local text = ns.Clean(line.leftText)
        if type(text) == "string" and text:find("%S") then
            ns.Line((PLAYER_LINE and line.type == PLAYER_LINE and "      " or "         ") .. text)
        end
    end
end

function ns.GroupCommand()
    if not canRead then
        ns.Print("This game version doesn't tell addons about your group's quests.", true)
        return
    elseif not InParty() then
        ns.Print(IsInRaid and IsInRaid() and "The game only says who is on which quest in a group of up to five, not in a raid."
            or "You're not in a group. Once you are, this shows which quests you share and what everyone still needs.", true)
        return
    end
    local others = Others()
    local shared, rest = {}, {}
    for _, q in ipairs(ns.LogQuests()) do
        q.on, q.off = WhoHas(q.id, others)
        q.share = CanShare(q.id)
        if #q.on > 0 then shared[#shared + 1] = q elseif q.share and #q.off > 0 then rest[#rest + 1] = q end
    end
    if #shared == 0 and #rest == 0 then
        ns.Print("You don't have any quests your group could share.", true)
        return
    end
    if #shared > 0 then
        ns.Print("quests you share:", true)
        for _, q in ipairs(shared) do
            ns.Line(("   %s with %s%s"):format(ns.QuestLink(q), Names(q.on), #q.off > 0
                and ("; not " .. Names(q.off) .. (q.share and ("  " .. ShareLink(q.id, "Share", others)) or "")) or ""))
            Progress(q.id)
        end
    end
    if #rest > 0 then
        ns.Print("quests only you have:", true)
        for _, q in ipairs(rest) do ns.Line(("   %s  %s"):format(ns.QuestLink(q), ShareLink(q.id, "Share", others))) end
    end
end

ns.OnLink("share", function(what)
    local ticket = ns.Ticket(what)
    if not ticket then
        ns.Print("That link is from before the game last loaded. Click Group quests on the Tools page for a new one.", true)
        return
    end
    local questID = ticket.quest
    local index = ns.Try(QL.GetLogIndexForQuestID, questID)
    local info = index and ns.Try(QL.GetInfo, index)
    local title = info and info.title or "the quest"
    if not index then
        ns.Print("That quest isn't in your quest log anymore.", true)
        return
    elseif not InParty() then
        ns.Print(IsInRaid and IsInRaid() and "You're in a raid now. This only shares with a group of up to five."
            or "You're not in a group.", true)
        return
    end
    local others = Others()
    local on, off = WhoHas(questID, others)
    if #off == 0 and #on > 0 then
        ns.Print(("Everyone in your group already has %s."):format(title), true)
    elseif not CanShare(questID) then
        ns.Print("The game doesn't let you share that quest.", true)
    elseif WhoIsHere(others) ~= ticket.group then
        ns.Print(("Your group has changed since then. Share %s with %s? %s"):format(title,
            Names(#off > 0 and off or { "your group" }), ShareLink(questID, "Share it", others)), true)
    elseif not (QuestLogPushQuest and pcall(QuestLogPushQuest, index)) then
        ns.Print("This game version doesn't let addons share quests. Use Share Quest in your quest log.", true)
    else
        ns.Print(("Shared %s with your group."):format(title), true)
    end
end)

---------------------------------------------------------------------------
-- Offering to share what you've just accepted
---------------------------------------------------------------------------
local function Offer()
    local quests = accepted or {}
    accepted = nil
    if not ns.db.groupQuests or not InParty() then return end
    local others, offers, more = Others(), {}, 0
    for _, questID in ipairs(quests) do
        local q = ns.LookAtQuest(questID)
        local _, off = WhoHas(questID, others)
        if q and #off > 0 and CanShare(questID) then
            if #offers < 3 then
                offers[#offers + 1] = ("%s %s on %s. %s"):format(Names(off), #off == 1 and "isn't" or "aren't",
                    ns.QuestLink(q), ShareLink(questID, "Share it", others))
            else
                more = more + 1
            end
        end
    end
    for _, text in ipairs(offers) do ns.Print(text, true) end
    if more > 0 then ns.Print(("%d more: see Group quests on the Tools page."):format(more), true) end
end

if canRead then
    ns.On("QUEST_ACCEPTED", function(_, questID)
        if not questID or not ns.db.groupQuests or not InParty() then return end
        if not accepted then
            accepted = {}
            C_Timer.After(WAIT, function() xpcall(Offer, geterrorhandler()) end)
        end
        table.insert(accepted, questID)
    end)
end
