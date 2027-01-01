-- Streamline: the way to the closest repairs, vendor, mailbox, flight master or inn.
-- Each is remembered when you use it, for all your characters on the same side. Flight masters also
-- come from the game's own map, so those can be found before you've been there, and it says so when you
-- pass close to one you haven't visited.
--   /sl near repair
--   /sl flights        the flight masters you haven't visited yet
local _, ns = ...

local KINDS = {
    repair = { the = "the closest repairs", note = "Repairs", visit = "Open a vendor who repairs once" },
    vendor = { the = "the closest vendor", note = "Vendor", visit = "Open a vendor once" },
    mail = { the = "the closest mailbox", note = "Mailbox", visit = "Open a mailbox once" },
    flight = { the = "the closest flight master", note = "Flight master", visit = "Talk to a flight master once" },
    inn = { the = "the closest inn", note = "Inn", visit = "Talk to an innkeeper once" },
}
local SAME_PLACE = 40        -- yards; someone who wanders a little is still the same one
local CONTINENT = 2          -- map types below this one cover the whole world
local INN_ICON = 132052      -- the little icon next to "Make this inn your home"

-- The places of one kind your side can use: { map, x, y, name }
local function Places(kind)
    local side = ns.Try(UnitFactionGroup, "player") or "Neutral"
    local all = ns.db.places or {}
    ns.db.places = all
    all[side] = all[side] or {}
    all[side][kind] = all[side][kind] or {}
    return all[side][kind]
end

local function Remember(kind, name)
    if not ns.db.servicePlaces then return end
    local x, y, map = ns.Try(ns.PlayerMapPos) -- nothing in dungeons
    if not x or not map then return end
    local places = Places(kind)
    for i = #places, 1, -1 do
        local p = places[i]
        if p.name == name and (ns.Yards(p.map, p.x, p.y) or math.huge) < SAME_PLACE then table.remove(places, i) end
    end
    places[#places + 1] = { map = map, x = x, y = y, name = name }
end

-- Flight points on the game's map of this zone and of the continent around it.
local canReadFlights = C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap and C_Map and true or false
function ns.CanReadFlights() return canReadFlights end

local function MapFlightPoints()
    local points = {}
    if not canReadFlights then return points end
    local sides = Enum and Enum.FlightPathFaction or {}
    local mine = sides[ns.Try(UnitFactionGroup, "player") or ""]
    local map = C_Map.GetBestMapForUnit("player")
    for _ = 1, 4 do
        local info = map and C_Map.GetMapInfo(map)
        if not info or (info.mapType or 0) < CONTINENT then break end
        for _, node in ipairs(C_TaxiMap.GetTaxiNodesForMap(map) or {}) do
            if node.position and (node.faction == (sides.Neutral or 0) or node.faction == mine) then
                local x, y = node.position:GetXY()
                points[#points + 1] = { id = node.nodeID, map = map, x = x, y = y, name = node.name,
                    isNew = node.isUndiscovered }
            end
        end
        map = info.parentMapID
    end
    return points
end

-- The closest one, or nil and whether you know any at all.
local function Closest(kind)
    local best, bestYards, known
    local function Look(places)
        for _, p in ipairs(places or {}) do
            known = true
            local yards = ns.Yards(p.map, p.x, p.y)
            if yards and (not bestYards or yards < bestYards) then best, bestYards = p, yards end
        end
    end
    Look(Places(kind))
    if kind == "flight" then Look(ns.Try(MapFlightPoints)) end
    return best, known
end

function ns.PointToService(kind)
    local k = KINDS[kind]
    local place, known = Closest(kind)
    if not place then
        ns.Print(known and ("Streamline can't tell which one is closest from here. The ones it knows may be on another "
            .. "continent.") or (k.visit .. ", and Streamline remembers where it is."), true)
        return
    end
    ns.SetWaypoint({ map = place.map, x = place.x, y = place.y, note = place.name or k.note })
    ns.ArrowPointsTo(("%s: %s%s%s"):format(k.the, place.name and (place.name .. ", ") or "",
        ns.PlaceAndRange(place), place.isNew and " (you haven't learned this flight point yet)" or ""))
end
ns.OnLink("service", ns.PointToService)

-- Clickable text that points the arrow to the closest one, or nil if you don't know any.
function ns.ServiceLink(kind, text)
    return Closest(kind) and ns.Link("service", kind, text) or nil
end

function ns.NearCommand(rest)
    local word = (rest or ""):lower()
    local also = { repairs = "repair", mailbox = "mail", flights = "flight", innkeeper = "inn", herbs = "herb" }
    word = also[word] or word
    if KINDS[word] then
        ns.PointToService(word)
    elseif word == "herb" or word == "ore" then
        ns.PointToGather(word)
    else
        ns.Print("Usage: /sl near repair, vendor, mail, flight, inn, herbs or ore", true)
    end
end

---------------------------------------------------------------------------
-- Flight masters you haven't visited
---------------------------------------------------------------------------
local CLOSE_BY = 300         -- yards
local LOOK_EVERY = 3         -- seconds; on a fast mount that's about 50 yards
local LIST_EVERY = 60        -- seconds before the map is read again, unless you change zones
local unvisited, readAt, readMap -- the list, and when and on which map it was read
local toldFlights = {}       -- the ones you've been told about since you logged in
local flightTicker

-- The ones this character has talked to, in case the game's map is slow to notice.
local function Visited()
    StreamlineCharDB = StreamlineCharDB or {}
    StreamlineCharDB.flightsVisited = StreamlineCharDB.flightsVisited or {}
    return StreamlineCharDB.flightsVisited
end

-- Each one once: it can be on the map of the zone and on that of the continent.
local function Unvisited()
    local visited, seen, list = Visited(), {}, {}
    for _, p in ipairs(ns.Try(MapFlightPoints) or {}) do
        if p.id and p.isNew and not visited[p.id] and not seen[p.id] then
            seen[p.id] = true
            list[#list + 1] = p
        end
    end
    return list
end

local function ShortName(p) return p.name and p.name:match("^[^,]+") or "Flight master" end

local function FlightLink(p) return ns.Link("newflight", p.id, "Point the arrow") end

local function LookForFlights()
    if InCombatLockdown() or ns.Try(UnitOnTaxi, "player") or UnitIsDeadOrGhost("player") then return end
    local map = C_Map.GetBestMapForUnit("player")
    if not map then return end
    if not unvisited or map ~= readMap or GetTime() - readAt >= LIST_EVERY then
        unvisited, readAt, readMap = Unvisited(), GetTime(), map
    end
    local closest, closestYards
    for _, p in ipairs(unvisited) do
        local yards = not toldFlights[p.id] and ns.Yards(p.map, p.x, p.y)
        if yards and yards <= CLOSE_BY and (not closest or yards < closestYards) then closest, closestYards = p, yards end
    end
    if not closest then return end
    toldFlights[closest.id] = true
    local wp = ns.GetWaypoint()
    if wp and wp.note == closest.name then return end -- you're on your way there
    ns.Print(("You haven't visited the flight master close by: %s, %s. %s"):format(ShortName(closest),
        ns.PlaceAndRange(closest), FlightLink(closest)), true)
    ns.ScreenText("New flight master close by: " .. ShortName(closest))
end

local function FollowFlightOption()
    if flightTicker then flightTicker:Cancel(); flightTicker = nil end
    if canReadFlights and ns.db.newFlights then
        flightTicker = C_Timer.NewTicker(LOOK_EVERY, function() xpcall(LookForFlights, ns.Problem) end)
    end
end
table.insert(ns.inits, FollowFlightOption)
ns.OnOptionChanged("newFlights", FollowFlightOption)

ns.OnLink("newflight", function(id)
    for _, p in ipairs(ns.Try(MapFlightPoints) or {}) do
        if tostring(p.id) == id then
            ns.SetWaypoint({ map = p.map, x = p.x, y = p.y, note = p.name or "Flight master" })
            ns.ArrowPointsTo(("%s, %s"):format(ShortName(p), ns.PlaceAndRange(p)))
            return
        end
    end
    ns.Print("That flight master isn't on the map you're on now.", true)
end)

function ns.FlightsCommand()
    if not canReadFlights then
        ns.Print("This game version doesn't share flight masters with addons.", true)
        return
    end
    local list = Unvisited()
    for _, p in ipairs(list) do p.yards = ns.Yards(p.map, p.x, p.y) or math.huge end
    table.sort(list, function(a, b)
        if a.yards ~= b.yards then return a.yards < b.yards end
        return a.id < b.id
    end)
    if #list == 0 then
        ns.Print("There's no flight master on this part of the map that you haven't visited.", true)
        return
    end
    ns.Print("flight masters you haven't visited, closest first. Some may be in areas too dangerous for your level:", true)
    for i, p in ipairs(list) do
        if i > 10 then ns.Line(("   and %d more"):format(#list - 10)) break end
        ns.Line(("   %s: %s  %s"):format(ShortName(p), ns.PlaceAndRange(p), FlightLink(p)))
    end
end

-- You're talking to a flight master, so the closest one on the map has been visited.
local function VisitFlightMaster()
    local closest, closestYards
    for _, p in ipairs(ns.Try(MapFlightPoints) or {}) do
        local yards = p.id and ns.Yards(p.map, p.x, p.y)
        if yards and yards < 100 and (not closest or yards < closestYards) then closest, closestYards = p, yards end
    end
    if closest then Visited()[closest.id] = true end
    unvisited = nil
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.On("MERCHANT_SHOW", function()
    local name = ns.NpcName()
    Remember("vendor", name)
    if ns.Try(CanMerchantRepair) then Remember("repair", name) end
end)
ns.On("MAIL_SHOW", function() Remember("mail") end)
ns.On("TAXIMAP_OPENED", function()
    Remember("flight", ns.NpcName())
    VisitFlightMaster()
end)
ns.On("TAXI_NODE_STATUS_CHANGED", function() unvisited = nil end)

-- An innkeeper offers to make the inn your home.
ns.On("GOSSIP_SHOW", function()
    for _, option in ipairs(C_GossipInfo and ns.Try(C_GossipInfo.GetOptions) or {}) do
        if ns.Clean(option.icon) == INN_ICON then Remember("inn", ns.NpcName()) return end
    end
end)
ns.On("CONFIRM_BINDER", function() Remember("inn", ns.NpcName()) end)
