-- Streamline: coordinates on the minimap, and a waypoint arrow.
--   /sl way 45.2 67.8 Some note    point an arrow at those coordinates on your current map
--   /sl way clear
-- Map positions aren't available inside dungeons, so both hide there.
local _, ns = ...

local coordsFrame, coordsText
local arrowFrame, arrow, arrowText
local ARRIVED_YARDS = 8

local function PlayerMapPos(mapID)
    if not (C_Map and C_Map.GetPlayerMapPosition) then return end
    mapID = mapID or (C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    local pos = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
    if pos then
        local x, y = pos:GetXY()
        if x and y and (x > 0 or y > 0) then return x, y, mapID end
    end
end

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

local function ClearWaypoint(quiet)
    StreamlineCharDB = StreamlineCharDB or {}
    StreamlineCharDB.waypoint = nil
    if arrowFrame then arrowFrame:Hide() end
    if not quiet then ns.Print("Waypoint cleared.", true) end
end

local function UpdateArrow()
    local wp = Waypoint()
    if not wp then arrowFrame:Hide() return end
    local ok, err = pcall(function()
        local px, py = PlayerMapPos(wp.map)
        local facing = GetPlayerFacing and GetPlayerFacing()
        if not px or not facing then
            arrow:Hide()
            arrowText:SetText((wp.note or "Waypoint") .. "\n(not on this map)")
            return
        end
        local north, west = Offset(wp.map, px, py, wp.x, wp.y)
        if not north then arrow:Hide() return end
        local yards = math.floor(math.sqrt(north * north + west * west))
        if yards < ARRIVED_YARDS then
            ns.Notice("You've arrived" .. (wp.note and (": " .. wp.note) or "") .. ".")
            ClearWaypoint(true)
            return
        end
        -- Angles count counter-clockwise from north, same as GetPlayerFacing().
        arrow:SetRotation(math.atan2(west, north) - facing)
        arrow:Show()
        arrowText:SetText(("%s\n%d yards"):format(wp.note or "Waypoint", yards))
    end)
    if not ok then arrow:Hide() end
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
    StreamlineCharDB = StreamlineCharDB or {}
    StreamlineCharDB.waypoint = { map = mapID, x = x / 100, y = y / 100, note = note ~= "" and note or nil }
    arrowFrame:SetShown(ns.db.waypointArrow)
    ns.Print(("Waypoint set at %.1f, %.1f%s. Drag the arrow to move it."):format(x, y,
        note ~= "" and (" (" .. note .. ")") or ""), true)
    if not ns.db.waypointArrow then
        ns.Print("The waypoint arrow is turned off. Type /sl on arrow to show it.", true)
    end
end

ns.OnOptionChanged("waypointArrow", function()
    if arrowFrame then arrowFrame:SetShown(ns.db.waypointArrow and Waypoint() ~= nil) end
end)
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
    arrowFrame:SetSize(60, 90)
    arrowFrame:SetClampedToScreen(true)
    arrowFrame:SetMovable(true)
    arrowFrame:EnableMouse(true)
    arrowFrame:RegisterForDrag("LeftButton")
    arrowFrame:SetScript("OnDragStart", arrowFrame.StartMoving)
    arrowFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, px, py = self:GetPoint()
        ns.db.arrowPos = { point, relPoint, px, py }
    end)
    local pos = ns.db.arrowPos
    if pos then arrowFrame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else arrowFrame:SetPoint("TOP", UIParent, "TOP", 0, -150) end
    arrow = arrowFrame:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
    arrow:SetSize(48, 48)
    arrow:SetPoint("TOP")
    arrowText = arrowFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    arrowText:SetPoint("TOP", arrow, "BOTTOM", 0, -2)
    local arrowElapsed = 0
    arrowFrame:SetScript("OnUpdate", function(_, dt)
        arrowElapsed = arrowElapsed + dt
        if arrowElapsed >= 0.05 then arrowElapsed = 0; UpdateArrow() end
    end)
    arrowFrame:SetShown(ns.db.waypointArrow and Waypoint() ~= nil)
end)
