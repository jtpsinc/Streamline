-- Streamline: gear you've grown into. When you level up, says if something in your bags that you were too
-- low a level for beats what you're wearing. It goes by item level, and never puts anything on for you.
--   /sl gear    everything better in your bags, now and at later levels
local _, ns = ...

local GetNumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
local WAIT, TRIES = 5, 5 -- seconds after you level up, and how often to wait for the game to load an item
local ONLY_LOOKS = { [4] = true, [19] = true } -- shirts and tabards

local newLevel           -- a level you reached that hasn't been looked at yet,
local firstNew           -- and the first one, if you gained several at once

-- What beats your gear in your bags: lists of { link, gear } (see ns.CompareGear) for what you can wear at
-- this level, and for what comes later. Of several for the same spot, only the best. The third result is
-- true if the game is still loading an item.
local function BetterGear(level)
    local now, later, loading = {}, {}, false
    local best = {}
    for bag = 0, ns.NUM_BAGS do
        for slot = 1, (GetNumSlots(bag) or 0) do
            local link = ns.ItemAt(bag, slot)
            local gear, notLoaded
            if link then gear, notLoaded = ns.CompareGear(link) end
            if notLoaded then
                loading = true
                ns.Try(C_Item and C_Item.RequestLoadItemDataByID, ns.ItemIDFromLink(link))
            end
            -- Something a quest wants handed in isn't for wearing.
            if gear and gear.usable and gear.isUpgrade and not ONLY_LOOKS[gear.slot]
                and not ns.QuestsNeeding(gear.name) then
                local entry = { link = link, gear = gear }
                if gear.minLevel > level then
                    later[#later + 1] = entry
                elseif not best[gear.slot] or gear.level > best[gear.slot].gear.level then
                    best[gear.slot] = entry
                end
            end
        end
    end
    for _, entry in pairs(best) do now[#now + 1] = entry end
    table.sort(now, function(a, b) return a.gear.slot < b.gear.slot end)

    local worth = {}
    for _, entry in ipairs(later) do
        local rival = best[entry.gear.slot] -- by then you could be wearing this
        if not rival or entry.gear.level > rival.gear.level then worth[#worth + 1] = entry end
    end
    table.sort(worth, function(a, b)
        if a.gear.minLevel ~= b.gear.minLevel then return a.gear.minLevel < b.gear.minLevel end
        return a.gear.slot < b.gear.slot
    end)
    return now, worth, loading
end

local function Describe(entry)
    local gear = entry.gear
    local note = gear.offHand and ". It goes in your off hand, so you'd have to give up your two-handed weapon"
        or gear.alsoOff and (". It needs both hands, so your %s would have to come off"):format(gear.alsoOff) or ""
    return ("%s: %s%s."):format(entry.link, gear.vs, note)
end

---------------------------------------------------------------------------
-- When you level up
---------------------------------------------------------------------------
local function Look(tries)
    if not newLevel or InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED tries again
    local now, _, loading = BetterGear(newLevel)
    if loading and tries > 0 then
        C_Timer.After(1, function() xpcall(Look, ns.Problem, tries - 1) end)
        return
    end
    local level, first = newLevel, firstNew
    newLevel, firstNew = nil, nil
    if not ns.db.gearGrown then return end
    local new = {}
    for _, entry in ipairs(now) do
        -- Only what you couldn't wear before. The rest you've been told about when you looted it.
        if entry.gear.minLevel >= first and not entry.gear.offHand then new[#new + 1] = entry end
    end
    if #new == 0 then return end
    if #new == 1 then
        ns.Print(("Level %d: you can wear something better from your bags now. %s Check the stats suit you."):format(
            level, Describe(new[1])), true)
    else
        ns.Print(("Level %d: you can wear %d better things from your bags now. Check the stats suit you."):format(
            level, #new), true)
        for _, entry in ipairs(new) do ns.Line("   " .. Describe(entry)) end
    end
    ns.ScreenText(("Level %d: better gear in your bags"):format(level))
end

ns.On("PLAYER_LEVEL_UP", function(_, level)
    newLevel = level or UnitLevel("player")
    firstNew = firstNew or newLevel
    C_Timer.After(WAIT, function() xpcall(Look, ns.Problem, TRIES) end)
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if newLevel then C_Timer.After(1, function() xpcall(Look, ns.Problem, TRIES) end) end
end)

---------------------------------------------------------------------------
-- Any time
---------------------------------------------------------------------------
function ns.GearCommand()
    local now, later, loading = BetterGear(UnitLevel("player"))
    if loading then
        ns.loadingItems = true -- the Streamline window looks again by itself
        ns.Print("The game is still loading some of your items, so this may not be everything yet.", true)
    end
    if #now > 0 then
        ns.Print("better than what you're wearing, by item level. Check the stats suit you:", true)
        for _, entry in ipairs(now) do ns.Line("   " .. Describe(entry)) end
    else
        ns.Print("Nothing in your bags that you can wear now has a higher item level than what you have on.", true)
    end
    if #later > 0 then
        ns.Line("For later:")
        for _, entry in ipairs(later) do
            ns.Line(("   Level %d: %s"):format(entry.gear.minLevel, Describe(entry)))
        end
    end
end
