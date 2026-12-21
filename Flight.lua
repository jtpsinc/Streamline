-- Streamline: flight timer. Learns how long each flight route takes, then shows a countdown bar
-- the next time you fly it. Routes are saved in StreamlineDB.flights.
local _, ns = ...

local bar, ticker
local chosen  -- { key, dest, at } after you pick a destination, until you take off
local flying  -- { key, dest, start } while in the air

local function Clock(seconds)
    seconds = math.max(0, math.floor(seconds))
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function Routes()
    ns.db.flights = ns.db.flights or {}
    return ns.db.flights
end

local function Stop()
    if ticker then ticker:Cancel(); ticker = nil end
    if bar then bar:Hide() end
end

local function Tick()
    local now = GetTime()
    local onTaxi = UnitOnTaxi("player")

    if chosen and onTaxi then
        flying = { key = chosen.key, dest = chosen.dest, start = now }
        chosen = nil
    elseif chosen and now - chosen.at > 15 then
        chosen = nil -- never took off
    end

    if flying and not onTaxi then
        local took = now - flying.start
        if took > 5 then
            local routes = Routes()
            local known = routes[flying.key]
            routes[flying.key] = known and math.floor((known + took) / 2) or math.floor(took)
            ns.Count("flights")
        end
        flying = nil
    end

    if not flying then
        if not chosen then Stop() end
        return
    end

    local elapsed = now - flying.start
    local known = Routes()[flying.key]
    if known then
        bar.bar:SetValue(math.min(elapsed / known, 1))
        bar.text:SetText(("Flying to %s: %s left"):format(flying.dest, Clock(known - elapsed)))
    else
        bar.bar:SetValue(0)
        bar.text:SetText(("Flying to %s: %s (first flight, learning this route)"):format(flying.dest, Clock(elapsed)))
    end
    bar:Show()
end

local function CurrentNodeName()
    for i = 1, (NumTaxiNodes and NumTaxiNodes() or 0) do
        if TaxiNodeGetType(i) == "CURRENT" then return TaxiNodeName(i) end
    end
    return "?"
end

if TakeTaxiNode then
    -- Runs after the game's own TakeTaxiNode; doesn't change what it does.
    hooksecurefunc("TakeTaxiNode", function(index)
        if not ns.db or not ns.db.flightTimer then return end
        local ok, origin, dest = pcall(function() return CurrentNodeName(), TaxiNodeName(index) end)
        if not ok or not dest then return end
        chosen = { key = origin .. " > " .. dest, dest = dest:match("^[^,]+") or dest, at = GetTime() }
        if not ticker then ticker = C_Timer.NewTicker(0.5, Tick) end
    end)
end

table.insert(ns.inits, function()
    bar = ns.CreateBar("StreamlineFlightBar", "flightPos", -84)
    bar:SetWidth(320)
    bar.bar:SetStatusBarColor(0.3, 0.8, 0.3)
end)

-- Turned off mid-flight: hide the bar now. This flight isn't learned.
ns.OnOptionChanged("flightTimer", function()
    if not ns.db.flightTimer then
        chosen, flying = nil, nil
        Stop()
    end
end)
