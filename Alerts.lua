-- Streamline: rare enemy and treasure alerts.
-- (A death recap was tried here, but WoW: Forever doesn't let addons read the combat log.)
local _, ns = ...

local RARE_KIND = { rare = "rare", rareelite = "rare elite", worldboss = "world boss" }
local lastAlert = {} -- name -> GetTime(), so the same rare doesn't alert again for 5 minutes

local function WhereAmI()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return "" end
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return "" end
    local x, y = pos:GetXY()
    return (" (you're at %.1f, %.1f)"):format(x * 100, y * 100)
end

local function Alert(name, text)
    local now = GetTime()
    if lastAlert[name] and now - lastAlert[name] < 300 then return end
    lastAlert[name] = now
    ns.Count("raresSpotted")
    ns.Print(text .. WhereAmI(), true)
    if ns.db.screenText and RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, text,
            (ChatTypeInfo and ChatTypeInfo.RAID_WARNING) or { r = 1, g = 0.5, b = 0 })
    end
    ns.Sound("RAID_WARNING")
end

local function CheckUnit(unit)
    if not ns.db.rareAlert or not unit or not UnitExists(unit) or UnitIsDead(unit) then return end
    local kind = RARE_KIND[UnitClassification(unit) or ""]
    if not kind or not UnitCanAttack("player", unit) then return end
    local name = UnitName(unit) or "?"
    local level = UnitLevel(unit)
    Alert(name, ("Rare nearby: %s (level %s %s)"):format(name, (level and level > 0) and level or "??", kind))
end

-- Newer game clients can hide some unit details from addons; if so, just skip that unit quietly.
local function SafeCheck(unit) pcall(CheckUnit, unit) end

ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit) SafeCheck(unit) end)
ns.On("PLAYER_TARGET_CHANGED", function() SafeCheck("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() SafeCheck("mouseover") end)

-- Whether to alert for a mark on the minimap. Its icon's name says if it's a rare or a treasure.
local function WantsMark(info)
    local icon = (info.atlasName or ""):lower()
    if icon:find("loot", 1, true) then return ns.db.treasureAlert end
    if icon:find("kill", 1, true) then return ns.db.rareAlert end
    return ns.db.rareAlert or ns.db.treasureAlert -- can't tell which
end

-- Rares and treasures marked on the minimap (in game versions that have them).
ns.On("VIGNETTE_MINIMAP_UPDATED", function(_, guid, onMinimap)
    if not (ns.db.rareAlert or ns.db.treasureAlert) or not onMinimap or not guid then return end
    if not (C_VignetteInfo and C_VignetteInfo.GetVignetteInfo) then return end
    pcall(function()
        local info = C_VignetteInfo.GetVignetteInfo(guid)
        if info and info.name and info.name ~= "" and WantsMark(info) then
            Alert(info.name, "On your minimap: " .. info.name)
        end
    end)
end)
