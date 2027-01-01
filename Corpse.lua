-- Streamline: when you die and release your spirit, the arrow points to your body.
-- It goes back to your quest or waypoint once you're alive again.
local _, ns = ...

local canFind = C_DeathInfo and C_DeathInfo.GetCorpseMapPosition and C_Map and C_Map.GetBestMapForUnit
    and C_Map.GetMapInfo and UnitIsGhost and true or false

local WORLD = 1 -- map types up to this one are too big to measure on
local body      -- where it is, while you're a ghost
local ticker

function ns.CanFindBody() return canFind end

-- Your map, then the ones around it, because the graveyard can be in the next zone.
local function FindBody()
    local map = C_Map.GetBestMapForUnit("player")
    for _ = 1, 6 do
        local info = map and map ~= 0 and C_Map.GetMapInfo(map)
        if not info or (info.mapType or 0) <= WORLD then return nil end
        local pos = C_DeathInfo.GetCorpseMapPosition(map)
        if pos then
            local x, y = pos:GetXY()
            if x and y and (x > 0 or y > 0) then return map, x, y end
        end
        map = info.parentMapID
    end
end

local function Stop()
    if ticker then ticker:Cancel() end
    ticker, body = nil, nil
    ns.SetDetour(nil)
end

local function Update()
    if not (ns.db.corpseArrow and UnitIsGhost("player")) then Stop() return end
    local ok, map, x, y = pcall(FindBody)
    if ok and map then
        if not body then
            body = { note = "Your body" }
            if ns.db.waypointArrow then ns.Print("The arrow points to your body.") end
        end
        body.map, body.x, body.y = map, x, y
        ns.SetDetour(body)
    end
    -- Keep looking: the place can arrive late, and the map to measure on changes as you run.
    if not ticker then ticker = C_Timer.NewTicker(2, Update) end
end

if canFind then
    -- PLAYER_ALIVE also fires when you release your spirit.
    for _, event in ipairs({ "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD" }) do
        ns.On(event, function() C_Timer.After(0.5, Update) end)
    end
    ns.OnOptionChanged("corpseArrow", Update)
end
