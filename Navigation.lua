-- Streamline: coordinates on the minimap, and a waypoint arrow at the top of the screen.
--   /sl way 45.2 67.8 Some note    point an arrow at those coordinates on your current map
--   /sl way clear
-- The arrow can also point to a quest, see QuestGuide.lua.
-- Map positions aren't available inside dungeons, so both hide there.
local _, ns = ...

local coordsFrame, coordsText
local arrowFrame, arrow, distanceText, noteText
local bearing            -- which way the target is, counter-clockwise from north, or nil if that's unknown
local ARROW_HEIGHT = 104

local function PlayerMapPos(mapID)
    if not (C_Map and C_Map.GetPlayerMapPosition) then return end
    mapID = mapID or (C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    local pos = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
    if pos then
        local x, y = pos:GetXY()
        if x and y and (x > 0 or y > 0) then return x, y, mapID end
    end
end
ns.PlayerMapPos = PlayerMapPos

---------------------------------------------------------------------------
-- Minimap coordinates
---------------------------------------------------------------------------
local function UpdateCoords()
    if not ns.db.coords then coordsText:SetText("") return end
    local ok, x, y = pcall(PlayerMapPos)
    coordsText:SetText((ok and x) and ("%.1f, %.1f"):format(x * 100, y * 100) or "")
end

---------------------------------------------------------------------------
-- Waypoint arrow
---------------------------------------------------------------------------
local function Waypoint()
    StreamlineCharDB = StreamlineCharDB or {}
    return StreamlineCharDB.waypoint
end

-- Yards from you to the target, split into north and west, from map coordinates.
-- Map x grows to the east and map y to the south.
local function Offset(mapID, px, py, tx, ty)
    if C_Map.GetMapWorldSize then
        local width, height = C_Map.GetMapWorldSize(mapID)
        if width and width > 0 and height and height > 0 then
            return -(ty - py) * height, -(tx - px) * width
        end
    end
    if C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local _, here = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(px, py))
        local _, there = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(tx, ty))
        if here and there then
            local hx, hy = here:GetXY()
            local tx2, ty2 = there:GetXY()
            return tx2 - hx, ty2 - hy -- world x points north, world y points west
        end
    end
end

-- Yards north and west from you to a spot on any map, or nil and "continent" if it's across the sea.
function ns.YardsTo(mapID, x, y)
    local px, py = PlayerMapPos(mapID)
    if px then
        local north, west = Offset(mapID, px, py, x, y)
        if north then return north, west end
    end
    -- You're on another map, so compare places in the world instead.
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local hx, hy, here = PlayerMapPos()
    if not hx then return nil end
    local myContinent, me = C_Map.GetWorldPosFromMapPos(here, CreateVector2D(hx, hy))
    local continent, there = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(x, y))
    if not me or not there then return nil end
    if myContinent ~= continent then return nil, "continent" end
    local mx, my = me:GetXY()
    local tx, ty = there:GetXY()
    return tx - mx, ty - my -- world x points north, world y points west
end

-- How many yards away a spot is in a straight line, or nil if that can't be told from here.
function ns.Yards(mapID, x, y)
    local north, west = ns.Try(ns.YardsTo, mapID, x, y)
    return north and math.sqrt(north * north + west * west) or nil
end

-- A target that goes first for now, such as your body. It isn't saved, and your waypoint is kept.
local detour
local function Target() return detour or Waypoint() end

local function ShowArrow()
    local wp = Target()
    if not arrowFrame then return end
    local show = ns.db.waypointArrow and wp ~= nil
    arrowFrame:SetShown(show)
    -- What hangs below the arrow makes room for it while it's at the top of the screen.
    ns.ReserveTop(show and not ns.db.arrowPos and ARROW_HEIGHT * ns.Scale("arrowSize") - 4 or 0)
end
ns.OnOptionChanged("arrowSize", ShowArrow)

-- wp = { map, x, y, note } or nil to clear it. For a quest also quest = its ID, done = ready to turn in,
-- auto = Streamline picked it, not you.
function ns.SetWaypoint(wp)
    StreamlineCharDB = StreamlineCharDB or {}
    StreamlineCharDB.waypoint = wp
    ShowArrow()
end

ns.GetWaypoint = Waypoint

-- wp = { map, x, y, note } or nil to go back to the waypoint.
function ns.SetDetour(wp)
    detour = wp
    ShowArrow()
end

-- Say what the arrow points to now. routine = leave it out when routine chat messages are off.
function ns.ArrowPointsTo(name, routine)
    if not ns.db.waypointArrow then
        ns.Print("The waypoint arrow is turned off. Turn it on under Switches in the Streamline window.", true)
    elseif detour then
        ns.Print(("The arrow points to %s once you're alive again."):format(name), not routine)
    else
        ns.Print(("The arrow points to %s."):format(name), not routine)
    end
end

-- The waypoint, if it's one for a quest.
function ns.QuestWaypoint()
    local wp = StreamlineCharDB and StreamlineCharDB.waypoint
    return wp and wp.quest and wp or nil
end

local function ClearWaypoint(quiet)
    ns.SetWaypoint(nil)
    if not quiet then ns.Print("Waypoint cleared.", true) end
end

-- The button in the Streamline window: remember where you're standing, so the arrow can lead you back.
function ns.MarkSpot()
    local ok, x, y, map = pcall(PlayerMapPos)
    if not ok or not x then
        ns.Print("There's no map position here to mark.", true)
        return
    end
    ns.SetWaypoint({ map = map, x = x, y = y, note = "Marked spot", leaving = true })
    ns.Print("Marked. Once you walk away, the arrow points back to this spot.", true)
    if not ns.db.waypointArrow then ns.ArrowPointsTo("it") end
end

-- A pin you put on the game's own map works like a waypoint.
local pinsFrom = 0 -- the game can bring back an old pin while it loads; that's not you placing one
local function FollowPin()
    if not (ns.db.clickArrow and ns.db.waypointArrow) then return end
    local point = C_Map.GetUserWaypoint()
    if point and point.uiMapID and point.position then
        local x, y = point.position:GetXY()
        ns.SetWaypoint({ map = point.uiMapID, x = x, y = y, note = "Map pin", pin = true })
        ns.ArrowPointsTo("your map pin", true)
    elseif (Waypoint() or {}).pin then
        ClearWaypoint(true)
        if ns.PointNearest then C_Timer.After(1, ns.PointNearest) end
    end
end

if C_Map and C_Map.GetUserWaypoint then
    ns.On("PLAYER_ENTERING_WORLD", function() pinsFrom = GetTime() + 5 end)
    ns.On("USER_WAYPOINT_UPDATED", function()
        if GetTime() >= pinsFrom then pcall(FollowPin) end
    end)
end

-- How close counts as there, and how far you have to go for the arrow to come back.
-- A quest's objectives are spread around its spot on the map, so that's a wider area.
local function Radius(wp)
    if wp.quest and not wp.done then return 25, 60 end
    return 8, 20
end

-- Where the target is from here. Runs a few times a second.
local function Locate()
    bearing = nil
    local wp = Target()
    if not wp then ShowArrow() return end
    noteText:SetText(wp.note or "Waypoint")
    local north, west = ns.YardsTo(wp.map, wp.x, wp.y)
    if not north then
        distanceText:SetText(west == "continent" and "On another continent" or "Not on this map")
        return
    end
    local yards = math.floor(math.sqrt(north * north + west * west) + 0.5)
    local near, away = Radius(wp)
    if wp.leaving then -- a spot you just marked: you're still on it
        if yards < away then distanceText:SetText("You're here") return end
        wp.leaving = nil
    end
    if yards < (wp.arrived and away or near) then
        if not wp.told and wp ~= detour then
            ns.Notice("You've arrived" .. (wp.note and (": " .. wp.note) or "") .. ".")
        end
        if not wp.quest and wp ~= detour then
            ClearWaypoint(true)
            if ns.PointNearest then C_Timer.After(5, ns.PointNearest) end -- back to your quests
            return
        end
        -- A quest stays: next, the arrow points to where to turn it in.
        wp.arrived, wp.told = true, true
        distanceText:SetText("You're here")
        return
    end
    wp.arrived = nil
    distanceText:SetText(ns.Num(yards) .. " yards")
    bearing = math.atan2(west, north)
end

-- Turn the arrow to match the way you're facing. Runs every frame, so it turns as smoothly as you do.
local function Turn()
    local facing = bearing and GetPlayerFacing and GetPlayerFacing()
    arrow:SetShown(facing and true or false)
    if not facing then return end
    local turn = bearing - facing -- GetPlayerFacing() counts counter-clockwise from north too
    arrow:SetRotation(turn)
    -- 0 is straight ahead (green), 1 is to your side (yellow), 2 is behind you (red).
    local off = math.abs((turn + math.pi) % (2 * math.pi) - math.pi) / (math.pi / 2)
    arrow:SetVertexColor(math.min(1, off), math.min(1, 2 - off), 0.1)
end

function ns.WayCommand(rest)
    rest = rest or ""
    if rest:lower() == "clear" or rest:lower() == "off" then
        ClearWaypoint()
        return
    end
    local x, y, note = rest:match("^([%d%.]+)[,%s]+([%d%.]+)%s*(.*)$")
    x, y = tonumber(x), tonumber(y)
    if not x or not y or x < 0 or x > 100 or y < 0 or y > 100 then
        ns.Print("Usage: /sl way 45.2 67.8 [note], or /sl way clear", true)
        return
    end
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not mapID then
        ns.Print("Can't place a waypoint here (no map for this area).", true)
        return
    end
    ns.SetWaypoint({ map = mapID, x = x / 100, y = y / 100, note = note ~= "" and note or nil })
    ns.Print(("Waypoint set at %.1f, %.1f%s. Follow the arrow at the top of your screen."):format(x, y,
        note ~= "" and (" (" .. note .. ")") or ""), true)
    if not ns.db.waypointArrow then ns.ArrowPointsTo("it") end
end

ns.OnOptionChanged("waypointArrow", ShowArrow)
-- A hidden frame doesn't run its once-a-moment update, so this also stops the coordinate checks.
ns.OnOptionChanged("coords", function()
    if coordsFrame then coordsFrame:SetShown(ns.db.coords) end
end)

table.insert(ns.inits, function()
    -- Coordinates under the minimap.
    coordsFrame = CreateFrame("Frame", nil, Minimap)
    coordsFrame:SetSize(80, 14)
    coordsFrame:SetPoint("TOP", Minimap, "BOTTOM", 0, -2)
    coordsText = coordsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    coordsText:SetPoint("CENTER")
    local elapsed = 0
    coordsFrame:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 0.2 then elapsed = 0; UpdateCoords() end
    end)
    coordsFrame:SetShown(ns.db.coords)

    -- The arrow.
    arrowFrame = CreateFrame("Frame", "StreamlineArrow", UIParent)
    arrowFrame:SetSize(90, ARROW_HEIGHT)
    arrowFrame:SetClampedToScreen(true)
    arrowFrame:SetMovable(true)
    arrowFrame:EnableMouse(true)
    arrowFrame:RegisterForDrag("LeftButton")
    arrowFrame:SetScript("OnDragStart", arrowFrame.StartMoving)
    arrowFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, px, py = self:GetPoint()
        ns.db.arrowPos = { point, relPoint, px, py }
        ShowArrow() -- the bars don't need to make room for it anymore
    end)
    arrowFrame:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "RightButton" and not detour then ClearWaypoint() end
    end)
    arrowFrame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Streamline arrow", 1, 1, 1)
        if ns.db.clickArrow then GameTooltip:AddLine("Click a quest or put a pin on the map to point it there.") end
        GameTooltip:AddLine("|cffffd100Right-click|r  clear it")
        GameTooltip:AddLine("|cffffd100Drag|r  move it")
        GameTooltip:Show()
    end)
    arrowFrame:SetScript("OnLeave", GameTooltip_Hide)
    ns.Sized(arrowFrame, "arrowSize", "arrowPos", function() return UIParent, ns.BelowPerfLine() + 2 end)
    arrow = arrowFrame:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture("Interface\\AddOns\\" .. ns.name .. "\\Arrow") -- Arrow.tga, pointing up
    arrow:SetSize(72, 72)
    arrow:SetPoint("TOP")
    distanceText = arrowFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    distanceText:SetPoint("TOP", arrowFrame, "TOP", 0, -74)
    noteText = arrowFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    noteText:SetPoint("TOP", distanceText, "BOTTOM", 0, -2)
    noteText:SetWidth(280)
    noteText:SetWordWrap(false) -- long quest names get cut off instead of wrapping
    local sinceLocate = 1 -- look right away the first time
    arrowFrame:SetScript("OnUpdate", function(_, dt)
        sinceLocate = sinceLocate + dt
        if sinceLocate >= 0.1 then
            sinceLocate = 0
            pcall(Locate)
        end
        if not pcall(Turn) then arrow:Hide() end
    end)
    ShowArrow()
end)
