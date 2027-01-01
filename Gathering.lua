-- Streamline: remembers where you picked herbs and mined ore, and points the arrow to the closest spot.
-- It only knows places you've gathered at yourself.
--   /sl near herbs    /sl near ore
--
-- This file loads before Inventory.lua on purpose, so it reads the loot window before
-- "Faster auto-loot" empties it.
local _, ns = ...

local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local SpellName = (C_Spell and C_Spell.GetSpellName) or function(id) return GetSpellInfo and (GetSpellInfo(id)) end

local TRADE_GOODS = 7
local KINDS = { -- the spell that gathers it, and what the game files the item under
    herb = { spell = 2366, subclass = 9, what = "herbs", gather = "Pick an herb", spot = "Herbs" },
    ore = { spell = 2575, subclass = 7, what = "ore", gather = "Mine some ore", spot = "Ore" },
}
local SAME_SPOT = 25         -- yards
local HERE = 40              -- this close, you can see whether it has grown back
local GROWS_BACK = 600       -- seconds before a spot is worth another look

local cast                   -- what you're gathering: { kind, name, guid, at, done }
local looked = {}            -- spot -> when you were last there this session

local function Spots(kind)
    ns.db.gathered = ns.db.gathered or {}
    ns.db.gathered[kind] = ns.db.gathered[kind] or {}
    return ns.db.gathered[kind] -- map -> { { x, y, name, at } }
end

local function Remember(kind, name)
    local x, y, map = ns.Try(ns.PlayerMapPos)
    if not x or not map then return end
    local spots = Spots(kind)
    spots[map] = spots[map] or {}
    for _, s in ipairs(spots[map]) do
        if (ns.Yards(map, s.x, s.y) or math.huge) < SAME_SPOT then
            s.name, s.at = name or s.name, time()
            return
        end
    end
    table.insert(spots[map], { x = math.floor(x * 1e4 + 0.5) / 1e4, y = math.floor(y * 1e4 + 0.5) / 1e4,
        name = name, at = time() })
end

---------------------------------------------------------------------------
-- Noticing that you gathered something
---------------------------------------------------------------------------
-- "herb" or "ore" if this spell gathers it
local function Gathers(spellID)
    local spell = ns.Clean(spellID)
    spell = spell and ns.Try(SpellName, spell)
    for kind, k in pairs(KINDS) do
        if spell and spell == ns.Try(SpellName, k.spell) then return kind end
    end
end

-- The spell you start also names the plant or vein, such as "Copper Vein".
ns.On("UNIT_SPELLCAST_SENT", function(_, unit, target, guid, spellID)
    if not ns.db.gatherSpots or ns.Clean(unit) ~= "player" then return end
    local kind = Gathers(spellID)
    target = ns.Clean(target)
    cast = kind and { kind = kind, name = target ~= "" and target or nil, guid = ns.Clean(guid), at = GetTime() } or nil
end)

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, guid, spellID)
    if not ns.db.gatherSpots or ns.Clean(unit) ~= "player" then return end
    local kind = Gathers(spellID)
    if not kind then return end
    guid = ns.Clean(guid)
    if not cast or cast.kind ~= kind or cast.guid ~= guid then cast = { kind = kind, guid = guid, at = GetTime() } end
    cast.done = true
end)

-- Moving away, being hit or pressing something else: nothing was gathered. Another cast failing while
-- this one goes on, such as pressing the button twice, doesn't matter.
local function Stopped(_, unit, guid)
    if not cast or ns.Clean(unit) ~= "player" then return end
    guid = ns.Clean(guid)
    if not guid or not cast.guid or guid == cast.guid then cast = nil end
end
ns.On("UNIT_SPELLCAST_INTERRUPTED", Stopped)
ns.On("UNIT_SPELLCAST_FAILED", Stopped)
ns.On("UNIT_SPELLCAST_FAILED_QUIET", Stopped)

-- Something that grows or stands in the world, not an enemy. nil if the game won't say.
local function FromTheGround(slot)
    local guid = ns.Clean(ns.Try(GetLootSourceInfo, slot))
    if type(guid) ~= "string" then return nil end
    return guid:find("^GameObject") ~= nil
end

-- The same for the whole loot window.
local function LootFromTheGround()
    local ground
    for i = 1, (GetNumLootItems() or 0) do
        local from = FromTheGround(i)
        if from then return true end
        if from == false then ground = false end
    end
    return ground
end

ns.On("LOOT_READY", function()
    local from = cast
    cast = nil
    if not ns.db.gatherSpots then return end
    if from and GetTime() - from.at < 10 and (GetNumLootItems() or 0) > 0 then
        local ground = LootFromTheGround()
        -- If the game won't say where the loot is from, only trust a cast that finished.
        if ground or (ground == nil and from.done) then
            Remember(from.kind, from.name)
            return
        end
    end
    -- In case this game version's gathering spells go by another name.
    for i = 1, (GetNumLootItems() or 0) do
        local link = GetLootSlotLink(i)
        local class, subclass
        if link and GetItemInfoInstant then class, subclass = select(6, GetItemInfoInstant(link)) end
        for kind, k in pairs(KINDS) do
            if class == TRADE_GOODS and subclass == k.subclass and FromTheGround(i) then
                Remember(kind, link:match("%[(.-)%]"))
                return
            end
        end
    end
end)

---------------------------------------------------------------------------
-- The button: the closest spot you haven't just been to
---------------------------------------------------------------------------
function ns.PointToGather(kind)
    local k, now = KINDS[kind], GetTime()
    local best, bestMap, bestYards, known
    for map, spots in pairs(Spots(kind)) do
        for _, s in ipairs(spots) do
            local yards = ns.Yards(map, s.x, s.y)
            if yards then
                known = true
                if yards < HERE then looked[s] = now end
                local resting = time() - (s.at or 0) < GROWS_BACK or (looked[s] and now - looked[s] < GROWS_BACK)
                if not resting and (not bestYards or yards < bestYards) then best, bestMap, bestYards = s, map, yards end
            end
        end
    end
    if best then
        ns.SetWaypoint({ map = bestMap, x = best.x, y = best.y, note = best.name or k.spot })
        ns.ArrowPointsTo(("the closest %s you know: %s%s"):format(k.what, best.name and (best.name .. ", ") or "",
            ns.PlaceAndRange({ map = bestMap, x = best.x, y = best.y })))
        if ns.InWindow() then ns.Line("Click it again once you're there for the next one.") end
    elseif known then
        ns.Print(("You've been to every spot with %s you know around here in the last 10 minutes."):format(k.what), true)
    else
        ns.Print(k.gather .. " and Streamline remembers the spot. It doesn't know any on this continent yet.", true)
    end
end
