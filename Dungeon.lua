-- Streamline: which of your quests are for a dungeon. Listed when you enter it, and any time from the Tools page.
--   /sl dungeon
local _, ns = ...

local QL = C_QuestLog
local TAGS = { [81] = true, [62] = true, [85] = true, [88] = true, [89] = true } -- dungeon, raid, heroic, 10 and 25
local AGAIN = 1800           -- seconds before going back in lists them again
local told = {}              -- dungeon -> when you were last told

function ns.IsDungeonQuest(questID)
    local tag = QL and ns.Try(QL.GetQuestTagInfo, questID)
    return type(tag) == "table" and TAGS[tag.tagID] or false
end

-- "The Deadmines" and "Deadmines" are the same place.
local function Plain(name)
    return (tostring(name or ""):lower():gsub("^%s*the%s+", ""):gsub("%p", ""):gsub("%s+", " "):match("^%s*(.-)%s*$"))
end

local function Mentions(text, place)
    return type(text) == "string" and #place > 3 and Plain(text):find(place, 1, true) ~= nil
end

-- Your quests for one dungeon. The quest log usually files them under its name; for the rest, look at
-- where the game puts them on the map and what their text says.
local function QuestsFor(name, map)
    local place, found = Plain(name), {}
    local onMap = {}
    for _, q in ipairs(map and QL and ns.Try(QL.GetQuestsOnMap, map) or {}) do onMap[q.questID or 0] = true end
    for _, q in ipairs(ns.LogQuests()) do
        local story, summary = ns.Try(GetQuestLogQuestText, q.index)
        local isHere = Plain(q.header) == place or onMap[q.id]
            or (map and ns.Try(GetQuestUiMapID, q.id, true) == map)
            or Mentions(summary, place) or Mentions(q.title, place)
            or (ns.IsDungeonQuest(q.id) and Mentions(story, place))
        if isHere then found[#found + 1] = q end
    end
    return found
end

local function List(quests)
    for _, entry in ipairs(quests) do
        local q = ns.LookAtQuest(entry.id)
        if q then
            ns.Line(("   %s: %s"):format(ns.QuestLink(q), q.done and "|cff33ff33ready to turn in|r"
                or #q.todo > 0 and table.concat(q.todo, "; ") or "click its name for details"))
        end
    end
end

-- The dungeon or raid you're in: its name and ID, or nil.
local function Inside()
    local name, kind, _, _, _, _, _, id = nil, nil
    if GetInstanceInfo then name, kind, _, _, _, _, _, id = GetInstanceInfo() end
    if (kind == "party" or kind == "raid") and name and name ~= "" then return name, id or name end
end

-- The dungeon's own map, or nil. Without one the game can give the zone outside, whose quests aren't for it.
local DUNGEON_MAP = 4
local function Map()
    local map = C_Map and ns.Try(C_Map.GetBestMapForUnit, "player")
    local info = map and ns.Try(C_Map.GetMapInfo, map)
    return info and info.mapType == DUNGEON_MAP and map or nil
end

local function Arrived()
    local name, id = Inside()
    if not name or not ns.db.dungeonQuests then return end
    if told[id] and GetTime() - told[id] < AGAIN then return end
    local quests = QuestsFor(name, Map())
    if #quests == 0 then return end
    told[id] = GetTime()
    local count = #quests == 1 and "1 quest" or (#quests .. " quests")
    ns.Print(("you have %s for %s:"):format(count, name), true)
    List(quests)
    ns.ScreenText(("%s for %s, listed in chat"):format(count, name))
end

function ns.DungeonCommand()
    if not ns.CanLocateQuests() then
        ns.Print("This game version doesn't let addons read your quest log.", true)
        return
    end
    local listed, any = {}, false
    local name = Inside()
    if name then
        local quests = QuestsFor(name, Map())
        ns.Print(#quests > 0 and ("your quests for %s:"):format(name) or ("none of your quests are for %s."):format(name), true)
        List(quests)
        for _, q in ipairs(quests) do listed[q.id] = true end
        any = true
    end
    local byPlace, order = {}, {}
    for _, q in ipairs(ns.LogQuests()) do
        if not listed[q.id] and ns.IsDungeonQuest(q.id) then
            local place = q.header or "Other"
            if not byPlace[place] then byPlace[place] = {}; order[#order + 1] = place end
            table.insert(byPlace[place], q)
        end
    end
    if #order == 0 then
        if not any then ns.Print("None of your quests are for a dungeon or raid.", true) end
        return
    end
    ns.Print(any and "other dungeon and raid quests:" or "your dungeon and raid quests:", true)
    for _, place in ipairs(order) do
        ns.Line("   |cffffd100" .. place .. "|r")
        List(byPlace[place])
    end
end

ns.On("PLAYER_ENTERING_WORLD", function()
    if Inside() then C_Timer.After(5, function() xpcall(Arrived, geterrorhandler()) end) end
end)
ns.OnOptionChanged("dungeonQuests", function()
    if ns.db.dungeonQuests then Arrived() end
end)
