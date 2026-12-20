-- Streamline: alerts. Rare enemy and treasure alerts, and a death recap that shows what killed you.
local _, ns = ...

---------------------------------------------------------------------------
-- Rare alerts
---------------------------------------------------------------------------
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
    if RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, text,
            (ChatTypeInfo and ChatTypeInfo.RAID_WARNING) or { r = 1, g = 0.5, b = 0 })
    end
    local sound = SOUNDKIT and SOUNDKIT.RAID_WARNING
    if sound then PlaySound(sound) end
end

local function CheckUnit(unit)
    if not ns.db.rareAlert or not unit or not UnitExists(unit) or UnitIsDead(unit) then return end
    local kind = RARE_KIND[UnitClassification(unit) or ""]
    if not kind or not UnitCanAttack("player", unit) then return end
    local name = UnitName(unit) or "?"
    local level = UnitLevel(unit)
    Alert(name, ("Rare nearby: %s (level %s %s)"):format(name, (level and level > 0) and level or "??", kind))
end

ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit) CheckUnit(unit) end)
ns.On("PLAYER_TARGET_CHANGED", function() CheckUnit("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() CheckUnit("mouseover") end)

-- Rares and treasures marked on the minimap (in game versions that have them).
ns.On("VIGNETTE_MINIMAP_UPDATED", function(_, guid, onMinimap)
    if not ns.db.rareAlert or not onMinimap or not guid then return end
    if not (C_VignetteInfo and C_VignetteInfo.GetVignetteInfo) then return end
    local info = C_VignetteInfo.GetVignetteInfo(guid)
    if info and info.name and info.name ~= "" then
        Alert(info.name, "On your minimap: " .. info.name)
    end
end)

---------------------------------------------------------------------------
-- Death recap
---------------------------------------------------------------------------
local WINDOW = 10      -- seconds of damage to remember
local recent = {}      -- { t, source, ability, amount, overkill, crit }
local lastRecap        -- lines from your last death, for /sl recap
local myGUID

local DAMAGE = {
    SWING_DAMAGE = true, RANGE_DAMAGE = true, SPELL_DAMAGE = true,
    SPELL_PERIODIC_DAMAGE = true, SPELL_BUILDING_DAMAGE = true, ENVIRONMENTAL_DAMAGE = true,
}

local function Prune(now)
    while recent[1] and now - recent[1].t > WINDOW do table.remove(recent, 1) end
    while #recent > 60 do table.remove(recent, 1) end
end

local function OnCombatLog()
    local _, sub, _, _, _, _, _, destGUID = CombatLogGetCurrentEventInfo()
    if not DAMAGE[sub] then return end
    myGUID = myGUID or UnitGUID("player")
    if destGUID ~= myGUID then return end
    local e = { CombatLogGetCurrentEventInfo() } -- only copied for hits on you

    local ability, amount, overkill, crit
    if sub == "SWING_DAMAGE" then
        ability, amount, overkill, crit = "Melee", e[12], e[13], e[18]
    elseif sub == "ENVIRONMENTAL_DAMAGE" then
        local kind = tostring(e[12] or "Environment")
        ability = kind:sub(1, 1):upper() .. kind:sub(2):lower()
        amount, overkill, crit = e[13], e[14], e[19]
    else
        ability, amount, overkill, crit = e[13] or "Spell", e[15], e[16], e[21]
    end

    local now = GetTime()
    recent[#recent + 1] = {
        t = now, source = e[5] or (sub == "ENVIRONMENTAL_DAMAGE" and "Environment") or "Unknown",
        ability = ability, amount = amount or 0, overkill = overkill or 0, crit = crit and true or false,
    }
    Prune(now)
end

local combatLogOK = ns.On("COMBAT_LOG_EVENT_UNFILTERED", function()
    if ns.db.deathRecap then pcall(OnCombatLog) end
end)

local function Num(n)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(math.floor(n)) or tostring(math.floor(n))
end

local function BuildRecap()
    local now = GetTime()
    Prune(now)
    if #recent == 0 then return nil end

    local groups, order, total = {}, {}, 0
    for _, hit in ipairs(recent) do
        local key = hit.source .. "|" .. hit.ability
        local g = groups[key]
        if not g then
            g = { source = hit.source, ability = hit.ability, hits = 0, total = 0, crits = 0 }
            groups[key] = g
            order[#order + 1] = g
        end
        g.hits, g.total = g.hits + 1, g.total + hit.amount
        if hit.crit then g.crits = g.crits + 1 end
        total = total + hit.amount
    end
    table.sort(order, function(a, b) return a.total > b.total end)

    local last = recent[#recent]
    local span = now - recent[1].t
    local lines = {
        ("Death recap: %s damage in the last %.1f seconds."):format(Num(total), span),
        ("   Killing blow: %s from %s for %s%s%s"):format(last.ability, last.source, Num(last.amount),
            last.crit and " (critical)" or "", last.overkill > 0 and (", " .. Num(last.overkill) .. " overkill") or ""),
    }
    for i = 1, math.min(5, #order) do
        local g = order[i]
        lines[#lines + 1] = ("   %s - %s: %s damage from %d hit%s%s"):format(g.source, g.ability, Num(g.total),
            g.hits, g.hits == 1 and "" or "s", g.crits > 0 and (", " .. g.crits .. " critical") or "")
    end
    return lines
end

local function PrintRecap(lines)
    for i, line in ipairs(lines) do
        if i == 1 then ns.Print(line, true) else DEFAULT_CHAT_FRAME:AddMessage(line) end
    end
end

ns.On("PLAYER_DEAD", function()
    if not ns.db.deathRecap or not combatLogOK then return end
    local lines = BuildRecap()
    if lines then
        lastRecap = lines
        PrintRecap(lines)
    end
    wipe(recent)
end)

function ns.ShowRecap()
    if not combatLogOK then
        ns.Print("Death recap isn't available: this game version doesn't let addons read the combat log.", true)
    elseif lastRecap then
        PrintRecap(lastRecap)
    else
        ns.Print("No deaths recorded since you logged in. Nice!", true)
    end
end
