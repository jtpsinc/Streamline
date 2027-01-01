-- Streamline: the way to the closest repairs, vendor, mailbox, flight master or inn.
-- Each is remembered when you use it, for all your characters on the same side. Flight masters also
-- come from the game's own map, so those can be found before you've been there.
--   /sl near repair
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
local function MapFlightPoints()
    local points = {}
    if not (C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap and C_Map) then return points end
    local sides = Enum and Enum.FlightPathFaction or {}
    local mine = sides[ns.Try(UnitFactionGroup, "player") or ""]
    local map = C_Map.GetBestMapForUnit("player")
    for _ = 1, 4 do
        local info = map and C_Map.GetMapInfo(map)
        if not info or (info.mapType or 0) < CONTINENT then break end
        for _, node in ipairs(C_TaxiMap.GetTaxiNodesForMap(map) or {}) do
            if node.position and (node.faction == (sides.Neutral or 0) or node.faction == mine) then
                local x, y = node.position:GetXY()
                points[#points + 1] = { map = map, x = x, y = y, name = node.name, isNew = node.isUndiscovered }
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
-- Events
---------------------------------------------------------------------------
ns.On("MERCHANT_SHOW", function()
    local name = ns.NpcName()
    Remember("vendor", name)
    if ns.Try(CanMerchantRepair) then Remember("repair", name) end
end)
ns.On("MAIL_SHOW", function() Remember("mail") end)
ns.On("TAXIMAP_OPENED", function() Remember("flight", ns.NpcName()) end)

-- An innkeeper offers to make the inn your home.
ns.On("GOSSIP_SHOW", function()
    for _, option in ipairs(C_GossipInfo and ns.Try(C_GossipInfo.GetOptions) or {}) do
        if ns.Clean(option.icon) == INN_ICON then Remember("inn", ns.NpcName()) return end
    end
end)
ns.On("CONFIRM_BINDER", function() Remember("inn", ns.NpcName()) end)
