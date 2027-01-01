-- Streamline: where to go for your quests.
-- When you accept a quest, or finish its objectives, says where to go in chat and on a small card.
-- The same details show when you point at a quest in the quest log, and with /sl where.
-- Places come from the game's own map data, and written directions from the quest's own text.
local _, ns = ...

local QL = C_QuestLog
local canLocate = QL and QL.GetNumQuestLogEntries and QL.GetInfo and QL.GetLogIndexForQuestID and QL.GetQuestsOnMap
    and C_Map and C_Map.GetMapInfo and C_Map.GetBestMapForUnit and true or false

local CONTINENT = 2      -- map types up to this one cover a whole continent or more
local TRIES = 6          -- a new quest's place can take a moment to arrive, so look this often,
local TRY_EVERY = 0.5    -- this many seconds apart
local CARD_SECONDS = 20

local card
local offered = {}       -- questID -> who is offering it, until you accept it
local announcing = {}    -- questID -> true while waiting for its place

function ns.CanLocateQuests()
    return canLocate
end

local function Try(fn, ...)
    if not fn then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end

---------------------------------------------------------------------------
-- Where a quest is
---------------------------------------------------------------------------
local function OnMap(mapID, questID)
    if not mapID or mapID == 0 then return nil end
    for _, q in ipairs(Try(QL.GetQuestsOnMap, mapID) or {}) do
        if q.questID == questID and not q.isMapIndicatorQuest and q.x and q.y and (q.x > 0 or q.y > 0) then
            return { map = mapID, x = q.x, y = q.y }
        end
    end
end

-- The place on the map, and the next stop on the way there if the game suggests one (a boat, a portal).
local function FindSpot(questID)
    local spot = OnMap(Try(GetQuestUiMapID, questID, true), questID)
    local here = not spot and Try(C_Map.GetBestMapForUnit, "player")
    for _ = 1, 3 do -- the map you're on, then the ones around it
        local info = here and Try(C_Map.GetMapInfo, here)
        if spot or not info or (info.mapType or 0) <= CONTINENT then break end
        spot = OnMap(here, questID)
        here = info.parentMapID
    end
    local map, x, y = Try(QL.GetNextWaypoint, questID)
    return spot, map and x and y and { map = map, x = x, y = y } or nil
end

local function Place(spot)
    local info = Try(C_Map.GetMapInfo, spot.map)
    if info and (info.mapType or 0) <= CONTINENT then
        -- Coordinates on a whole continent don't help; name the zone instead.
        local zone = Try(C_Map.GetMapInfoAtPosition, spot.map, spot.x, spot.y)
        return zone and zone.name or info.name or "?"
    end
    return ("%s %.1f, %.1f"):format(info and info.name or "Map", spot.x * 100, spot.y * 100)
end

local POINTS = { "north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest" }

-- How far and which way, in words, and the number of yards.
local function Range(spot)
    local north, west = Try(ns.YardsTo, spot.map, spot.x, spot.y)
    if not north then return west == "continent" and "on another continent" or nil end
    local yards = math.sqrt(north * north + west * west)
    if yards < 30 then return "right by you", yards end
    local step = yards < 200 and 10 or 50
    local point = math.floor(math.deg(math.atan2(-west, north)) / 45 + 0.5) % 8 + 1
    return ("about %s yards %s"):format(ns.Num(math.floor(yards / step + 0.5) * step), POINTS[point]), yards
end

local function PlaceAndRange(spot)
    local range = Range(spot)
    return Place(spot) .. (range and (", " .. range) or "")
end

---------------------------------------------------------------------------
-- Directions in the quest's own text: up to two sentences that mention a compass direction
---------------------------------------------------------------------------
local COMPASS = {}
for _, point in ipairs(POINTS) do
    for _, ending in ipairs({ "", "ern", "ward", "wards", "erly" }) do COMPASS[point .. ending] = true end
end

local function Directions(text)
    local locale = GetLocale and GetLocale()
    if type(text) ~= "string" or (locale ~= "enUS" and locale ~= "enGB") then return nil end
    text = text:gsub("%s+", " ")
    if not text:find("[%.!%?][\"']?%s*$") then text = text .. "." end
    local found = {}
    for sentence in (text .. " "):gmatch("(.-[%.!%?]+[\"']?)%s") do
        for word in sentence:lower():gmatch("[%a%-]+") do
            if COMPASS[(word:gsub("%-", ""))] then
                found[#found + 1] = sentence:match("^%s*(.*)$")
                break
            end
        end
        if #found == 2 then break end
    end
    if #found == 0 then return nil end
    local result = table.concat(found, " ")
    if #result > 260 then result = result:sub(1, 260):gsub("%s%S*$", "") .. "..." end
    return result
end

---------------------------------------------------------------------------
-- Everything worth saying about one quest
---------------------------------------------------------------------------
local function Facts(questID, info)
    local facts = {}
    if (info.level or 0) > 0 then facts[1] = "Level " .. info.level end
    local tag = Try(QL.GetQuestTagInfo, questID)
    if type(tag) == "table" and tag.tagName and tag.tagName ~= "" then facts[#facts + 1] = tag.tagName end
    if (info.suggestedGroup or 0) > 1 then facts[#facts + 1] = "group of " .. info.suggestedGroup end
    local xp = tonumber((Try(GetQuestLogRewardXP, questID))) or 0
    if xp > 0 then facts[#facts + 1] = ns.Num(xp) .. " xp" end
    return #facts > 0 and table.concat(facts, ", ") or nil
end

local function Look(questID)
    local index = canLocate and Try(QL.GetLogIndexForQuestID, questID)
    local info = index and Try(QL.GetInfo, index)
    if not info or info.isHeader or info.isHidden or info.isTask or info.isBounty then return nil end
    local q = { id = questID, title = info.title or "Quest", facts = Facts(questID, info), todo = {} }
    q.done = Try(QL.IsComplete, questID) and true or false

    local spot, stop = FindSpot(questID)
    q.spot = spot or stop
    -- An arrow can't point across the sea, so there it aims at the next stop on the way.
    q.aim = (spot and stop and not select(2, Range(spot))) and stop or q.spot
    q.first = stop and Try(QL.GetNextWaypointText, questID) or nil
    if q.first == "" then q.first = nil end

    local description, summary = Try(GetQuestLogQuestText, index)
    if not q.done then
        for _, o in ipairs(Try(QL.GetQuestObjectives, questID) or {}) do
            if not o.finished and o.text and o.text ~= "" and #q.todo < 5 then q.todo[#q.todo + 1] = o.text end
        end
        if #q.todo == 0 and type(summary) == "string" and summary ~= "" then q.todo[1] = summary end
        q.directions = Directions(description)
    end
    local from = StreamlineCharDB and StreamlineCharDB.questFrom and StreamlineCharDB.questFrom[questID]
    if from and not (q.done and q.spot) then
        q.from = (from.name or "") .. (from.map and ((from.name and ", " or "") .. Place(from)) or "")
    end
    return q
end

-- For other features: the same details, the place in words, and every quest in your log with the
-- heading it's under (a zone, or a dungeon's name).
ns.LookAtQuest = Look
ns.PlaceAndRange = PlaceAndRange

function ns.LogQuests()
    local quests, header = {}, nil
    for i = 1, (canLocate and QL.GetNumQuestLogEntries() or 0) do
        local info = QL.GetInfo(i)
        if info and info.isHeader then
            header = info.title
        elseif info and info.questID and info.questID > 0 and not info.isHidden and not info.isTask and not info.isBounty then
            quests[#quests + 1] = { id = info.questID, title = info.title or "Quest", header = header, index = i }
        end
    end
    return quests
end

local function Gold(label) return "|cffffd200" .. label .. "|r " end

-- The lines about getting there, for the card, the quest log and /sl where.
local function WhereLines(q)
    local lines = {}
    if q.spot then
        lines[1] = Gold(q.done and "Turn in:" or "Go to:") .. PlaceAndRange(q.spot)
        if q.first then lines[2] = Gold("First:") .. q.first end
    elseif q.done then
        lines[1] = Gold("Turn in:") .. "the game has no map location for this one."
    else
        lines[1] = "The game has no map location for this one."
            .. (q.directions and "" or " Its full text is in your quest log.")
    end
    if q.directions then lines[#lines + 1] = Gold("Directions:") .. '"' .. q.directions .. '"' end
    if q.from and q.from ~= "" then lines[#lines + 1] = Gold("You got it from:") .. q.from end
    return lines
end

local function DetailLines(q)
    local lines = {}
    if q.facts then lines[1] = "|cffaaaaaa" .. q.facts .. "|r" end
    for _, text in ipairs(q.todo) do lines[#lines + 1] = "- " .. text end
    for _, text in ipairs(WhereLines(q)) do lines[#lines + 1] = text end
    return lines
end

---------------------------------------------------------------------------
-- The card
---------------------------------------------------------------------------
local function UpdateCard()
    local q = Look(card.questID)
    if not q then card:Hide() return end
    card.title:SetText((q.done and "Finished: " or "") .. q.title)
    card.body:SetText(table.concat(DetailLines(q), "\n"))
    card.arrow:SetShown(q.spot ~= nil)
    card:SetHeight(card.title:GetStringHeight() + card.body:GetStringHeight() + (q.spot and 52 or 26))
end

local function CardSpot() return UIParent, 220, "TOPRIGHT", -310 end -- left of the quest tracker

local function BuildCard()
    card = CreateFrame("Frame", "StreamlineQuestCard", UIParent)
    card:Hide()
    card:SetSize(300, 120)
    card:SetClampedToScreen(true)
    card:SetMovable(true)
    card:EnableMouse(true)
    card:RegisterForDrag("LeftButton")
    card:SetScript("OnDragStart", card.StartMoving)
    card:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.db.questCardPos = { point, relPoint, x, y }
    end)
    ns.Sized(card, "cardSize", "questCardPos", CardSpot)

    local bg = card:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.75)
    card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    card.title:SetPoint("TOPLEFT", 10, -8)
    card.title:SetWidth(258)
    card.title:SetJustifyH("LEFT")
    card.body = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.body:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -6)
    card.body:SetWidth(280)
    card.body:SetJustifyH("LEFT")

    local close = CreateFrame("Button", nil, card, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function() card:Hide() end)
    card.arrow = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
    card.arrow:SetSize(130, 20)
    card.arrow:SetPoint("BOTTOMLEFT", 10, 8)
    card.arrow:SetText("Point the arrow")
    card.arrow:SetScript("OnClick", function()
        ns.PointToQuest(card.questID)
        card:Hide()
    end)

    -- Once a second: progress and distance change as you go. It stays while your mouse is on it.
    local elapsed = 0
    card:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + dt
        if elapsed < 1 then return end
        self.left = self:IsMouseOver() and math.max(self.left, 5) or self.left - elapsed
        elapsed = 0
        if self.left <= 0 then self:Hide() else UpdateCard() end
    end)
end

local function ShowCard(questID, seconds)
    if not card then BuildCard() end
    card.questID, card.left = questID, seconds
    UpdateCard()
    card:Show()
end

-- While you change the card's size, so there's something to look at.
function ns.PreviewCard()
    if card and card:IsShown() then card.left = math.max(card.left, 8) return end
    local first = ns.LogQuests()[1]
    if first then ShowCard(first.id, 8) end
end

---------------------------------------------------------------------------
-- Chat, with a clickable quest name and arrow link
---------------------------------------------------------------------------
local function QuestLink(q) return ns.Link("quest", q.id, q.title, "ffd200") end
local function ArrowLink(q) return ns.Link("arrow", q.id, "Point the arrow") end
ns.QuestLink = QuestLink

local function ChatLine(q)
    local start = (q.done and "Turn in " or "New quest ") .. QuestLink(q) .. ": "
    if q.spot then
        return start .. PlaceAndRange(q.spot) .. ". " .. ArrowLink(q)
    elseif q.done then
        return start .. (q.from and q.from ~= "" and ("you got it from " .. q.from .. ".") or "no map location for this one.")
    end
    return start .. (q.directions and ('"' .. q.directions .. '"') or "no map location for this one. Click its name for details.")
end

-- Everything about one quest: on the card, or in chat if you've turned the card off.
local function ShowDetails(questID)
    local q = Look(questID)
    if not q then
        ns.Print("That quest isn't in your quest log anymore.", true)
    elseif ns.db.questCard and not ns.InWindow() then
        ShowCard(questID, 60)
    else
        ns.Print("|cffffd200" .. q.title .. "|r" .. (q.spot and ("  " .. ArrowLink(q)) or ""), true)
        for _, text in ipairs(DetailLines(q)) do ns.Line("   " .. text) end
    end
end

---------------------------------------------------------------------------
-- The arrow: points at the quest, then at where to turn it in, then at the nearest quest left
---------------------------------------------------------------------------
-- auto = Streamline picked this quest, not you.
local function Aim(q, auto)
    ns.SetWaypoint({ map = q.aim.map, x = q.aim.x, y = q.aim.y, quest = q.id, done = q.done, auto = auto,
        note = (q.done and "Turn in: " or "") .. q.title })
end

local function AutoArrow()
    return canLocate and ns.db.questArrow and ns.db.waypointArrow
end

local function Nearest()
    local best, bestYards
    for i = 1, (QL.GetNumQuestLogEntries() or 0) do
        local info = QL.GetInfo(i)
        local q = info and not info.isHeader and info.questID and info.questID > 0 and Look(info.questID)
        local yards = q and q.aim and select(2, Range(q.aim))
        if yards and (not bestYards or yards < bestYards) then best, bestYards = q, yards end
    end
    return best
end

-- If the arrow has nothing to point at, give it the nearest quest. The quest log can take a moment
-- to load after logging in, so this can try a few times.
local function PointNearest(tries)
    if not AutoArrow() or ns.GetWaypoint() then return end
    local best = Nearest()
    if best then
        Aim(best, true)
    elseif tries > 1 then
        C_Timer.After(4, function() PointNearest(tries - 1) end)
    end
end

function ns.PointNearest() PointNearest(1) end

-- When you've finished a quest: others you haven't that are close by, before you head off to turn it in.
local CLOSE_BY = 300 -- yards
local function BeforeYouLeave(finished)
    local turnIn = finished.spot and select(2, Range(finished.spot))
    local close = {}
    for _, entry in ipairs(ns.LogQuests()) do
        local q = entry.id ~= finished.id and not (ns.IsDungeonQuest and ns.IsDungeonQuest(entry.id)) and Look(entry.id)
        local yards = q and not q.done and q.aim and select(2, Range(q.aim))
        -- If turning in is closer still, you aren't leaving.
        if yards and yards <= CLOSE_BY and not (turnIn and turnIn <= yards) then
            q.yards = yards
            close[#close + 1] = q
        end
    end
    if #close == 0 then return end
    table.sort(close, function(a, b) return a.yards < b.yards end)
    ns.Print(#close == 1 and "before you leave, another quest is close by:"
        or ("before you leave, %d other quests are close by:"):format(#close), true)
    for i = 1, math.min(#close, 3) do
        ns.Line(("   %s: %s  %s"):format(QuestLink(close[i]), (Range(close[i].aim)), ArrowLink(close[i])))
    end
    ns.ScreenText("Before you leave: " .. close[1].title .. " is close by")
end

local function Announce(questID, tries, isNew)
    local remind = not isNew and ns.db.leaveReminder
    if not (ns.db.questGuide or ns.db.questCard or AutoArrow() or remind) then announcing[questID] = nil return end
    local q = Look(questID)
    if tries > 1 and not (q and q.spot) then
        C_Timer.After(TRY_EVERY, function() Announce(questID, tries - 1, isNew) end)
        return
    end
    announcing[questID] = nil
    if not q then return end
    if ns.db.questGuide then ns.Print(ChatLine(q), true) end
    if ns.db.questCard then ShowCard(questID, CARD_SECONDS) end
    if q.aim and AutoArrow() then
        -- A new quest takes over the arrow unless you picked what it points at.
        local wp = ns.GetWaypoint()
        if not wp or (isNew and wp.auto) then Aim(q, true) end
    end
    if remind and q.done then BeforeYouLeave(q) end
end

local function StartAnnouncing(questID, isNew)
    if not canLocate or not questID or announcing[questID] then return end
    announcing[questID] = true
    C_Timer.After(TRY_EVERY, function() Announce(questID, TRIES, isNew) end)
end

-- Quests.lua calls this when a quest's objectives are done.
function ns.QuestFinished(questID)
    StartAnnouncing(questID, false)
end

local function NoPlace(q)
    ns.Print("The game has no map location for " .. q.title .. ", so the arrow can't point to it.", true)
end

function ns.PointToQuest(questID)
    local q = Look(questID)
    if not q then
        ns.Print("That quest isn't in your quest log anymore.", true)
    elseif not q.aim then
        NoPlace(q)
    else
        Aim(q)
        ns.ArrowPointsTo(q.title)
    end
end

-- The button in the Streamline window: the nearest quest, whatever the arrow points at now.
function ns.PointToNearest()
    local q = canLocate and Nearest()
    if not q then
        ns.Print("None of your quests has a place on the map you can get to from here.", true)
        return
    end
    Aim(q, true)
    ns.ArrowPointsTo(q.title)
end

---------------------------------------------------------------------------
-- Clicking a quest points the arrow at it: in the list on your screen, in the quest log, or its icon
-- there and on the map. These only listen for what the game does when you click.
---------------------------------------------------------------------------
local clicked            -- the quest you just clicked, until the next frame
local reading            -- the quest whose details are open in the quest log
local noPlaceTold = {}

local function FollowClick()
    local questID = clicked
    clicked = nil
    if not questID or not (canLocate and ns.db.clickArrow and ns.db.waypointArrow) then return end
    local q = Look(questID)
    if not q then return end -- not in your log, such as a quest in an area you're passing through
    local wp = ns.GetWaypoint()
    if not q.aim then
        if not noPlaceTold[questID] then NoPlace(q) end
        noPlaceTold[questID] = true
    elseif wp and wp.quest == questID then
        wp.auto = nil -- it's your pick now, so a new quest won't take the arrow
    else
        Aim(q)
        ns.ArrowPointsTo(q.title, true)
    end
end

local function Clicked(questID)
    if not questID or questID == 0 then return end
    if not clicked then C_Timer.After(0, FollowClick) end
    clicked = questID
end

-- Run fn after one of the game's functions, if this game version has it.
local function After(owner, name, fn)
    if hooksecurefunc and type(owner) == "table" and type(owner[name]) == "function" then
        hooksecurefunc(owner, name, fn)
    end
end

table.insert(ns.inits, function()
    -- A quest's name. The game also shows the same details again whenever your quest log changes, so
    -- only a different quest, or opening it from the list on your screen, counts as a click.
    After(_G, "QuestMapFrame_ShowQuestDetails", function(questID)
        if questID ~= reading then Clicked(questID) end
        reading = questID
    end)
    After(_G, "QuestMapFrame_CloseQuestDetails", function() reading = nil end)
    After(_G, "QuestMapFrame_OpenToQuestDetails", Clicked)

    -- A quest's round icon, or "Focus" in its right-click menu. The game also focuses a quest by itself
    -- when you accept one; that isn't a click.
    After(C_SuperTrack, "SetSuperTrackedQuestID", Clicked)
    After(QuestUtil, "CheckAutoSuperTrackQuest", function(questID)
        if clicked == questID then clicked = nil end
    end)
    -- Clicking the icon of the quest the game already focuses on turns its focus off instead.
    After(C_SuperTrack, "ClearAllSuperTracked", function()
        pcall(function()
            local under = GetMouseFoci()[1]
            if under and under.GetQuestID then Clicked(under:GetQuestID()) end
        end)
    end)
end)

local following = false
local function Follow()
    following = false
    local wp = ns.QuestWaypoint()
    if not wp or not ns.PlayerMapPos() then return end -- no position during loading screens and in dungeons
    local q = Look(wp.quest)
    if not q or not q.aim then return end
    if q.done ~= wp.done or q.aim.map ~= wp.map or math.abs(q.aim.x - wp.x) + math.abs(q.aim.y - wp.y) > 0.02 then
        Aim(q, wp.auto)
    end
end

local function FollowSoon()
    if following or not ns.QuestWaypoint() then return end
    following = true
    C_Timer.After(1, Follow)
end

---------------------------------------------------------------------------
-- /sl where: every quest, nearest first. /sl where <part of its name>: that quest's details.
---------------------------------------------------------------------------
function ns.WhereCommand(rest)
    if not canLocate then
        ns.Print("This game version doesn't share quest locations with addons.", true)
        return
    end
    local quests, word = {}, (rest or ""):lower()
    for i = 1, (QL.GetNumQuestLogEntries() or 0) do
        local info = QL.GetInfo(i)
        if info and not info.isHeader and info.questID and info.questID > 0 then
            if word == "" or (info.title or ""):lower():find(word, 1, true) then
                local q = Look(info.questID)
                if q then
                    q.yards = q.spot and select(2, Range(q.spot)) or math.huge
                    q.order = i
                    quests[#quests + 1] = q
                end
            end
        end
    end
    if #quests == 0 then
        ns.Print(word == "" and "Your quest log is empty (or every zone in it is collapsed)."
            or "No quest in your log matches that.", true)
        return
    end
    if word ~= "" and #quests == 1 then ShowDetails(quests[1].id) return end

    table.sort(quests, function(a, b)
        if a.yards ~= b.yards then return a.yards < b.yards end
        return a.order < b.order
    end)
    ns.Print("where your quests are, nearest first. Click a name for details:", true)
    for _, q in ipairs(quests) do
        ns.Line(("   %s: %s%s"):format(QuestLink(q),
            q.done and "|cff33ff33turn in|r at " or "",
            q.spot and (PlaceAndRange(q.spot) .. "  " .. ArrowLink(q)) or "no map location"))
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
-- Who offered it and where you stood. This file loads before Quests.lua, so it's noted before the
-- quest is accepted for you. A quest shared by another player has no giver to go back to.
ns.On("QUEST_DETAIL", function()
    pcall(function()
        local id = GetQuestID()
        if not id or id == 0 or (UnitIsPlayer and UnitIsPlayer("questnpc")) then return end
        local name = UnitName("questnpc")
        if issecretvalue and issecretvalue(name) then name = nil end
        local x, y, map = ns.PlayerMapPos()
        if name then offered[id] = { name = name, map = map, x = x, y = y } end
    end)
end)

if canLocate then
    ns.On("QUEST_ACCEPTED", function(_, questID)
        if not questID then return end
        StreamlineCharDB = StreamlineCharDB or {}
        StreamlineCharDB.questFrom = StreamlineCharDB.questFrom or {}
        StreamlineCharDB.questFrom[questID] = offered[questID]
        offered[questID] = nil
        StartAnnouncing(questID, true)
    end)

    -- Turned in or abandoned.
    ns.On("QUEST_REMOVED", function(_, questID)
        if not questID then return end
        if StreamlineCharDB and StreamlineCharDB.questFrom then StreamlineCharDB.questFrom[questID] = nil end
        local wp = ns.QuestWaypoint()
        if wp and wp.quest == questID then
            ns.SetWaypoint(nil)
            C_Timer.After(2, function() PointNearest(1) end) -- the next quest, unless you just accepted one
        end
        if card and card.questID == questID then card:Hide() end
    end)

    for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_POI_UPDATE", "WAYPOINT_UPDATE", "ZONE_CHANGED_NEW_AREA" }) do
        ns.On(event, FollowSoon)
    end

    ns.On("PLAYER_ENTERING_WORLD", function(_, loggingIn, reloading)
        if loggingIn or reloading then C_Timer.After(4, function() PointNearest(3) end) end
    end)
    ns.OnOptionChanged("questArrow", function()
        local wp = ns.GetWaypoint()
        if ns.db.questArrow then PointNearest(1) elseif wp and wp.auto then ns.SetWaypoint(nil) end
    end)
    ns.OnOptionChanged("waypointArrow", function() PointNearest(1) end)

    ns.OnLink("quest", function(id) ShowDetails(tonumber(id)) end)
    ns.OnLink("arrow", function(id) ns.PointToQuest(tonumber(id)) end)

    if EventRegistry and EventRegistry.RegisterCallback then
        -- Pointing at a quest in the quest log.
        EventRegistry:RegisterCallback("QuestMapLogTitleButton.OnEnter", function(_, _, questID)
            local q = ns.db and ns.db.questTooltip and questID and Look(questID)
            if not q then return end
            GameTooltip:AddLine(" ")
            if q.facts then GameTooltip:AddLine(q.facts, 0.7, 0.7, 0.7, true) end
            for _, text in ipairs(WhereLines(q)) do GameTooltip:AddLine(text, 1, 1, 1, true) end
            GameTooltip:Show()
        end, ns)
    end
end

ns.OnOptionChanged("questCard", function()
    if card and not ns.db.questCard then card:Hide() end
end)
