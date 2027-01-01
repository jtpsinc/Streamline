-- Streamline: a recap of each level, from the same numbers as the stats window.
--   /sl level    the level you're on, so far
local _, ns = ...

-- All-time totals right now. A level's recap is how much they grew since it began.
local function Totals()
    local stats, played = ns.LifeStats()
    return { level = UnitLevel("player"), time = played, kills = stats.kills or 0, quests = stats.questsDone or 0,
        deaths = stats.deaths or 0, gold = (stats.goldEarned or 0) - (stats.goldSpent or 0) }
end

-- partial: the level had already begun, so its numbers aren't complete.
function ns.StartLevel(partial)
    StreamlineCharDB.levelStart = Totals()
    StreamlineCharDB.levelStart.partial = partial or nil
end

local function Count(n, one, many) return ns.Num(n) .. " " .. (n == 1 and one or many) end

local function Describe(from, now)
    local gold = now.gold - from.gold
    return ("%s played, %s, %s, %s, and %s %s.%s"):format(ns.Duration(now.time - from.time),
        Count(now.kills - from.kills, "kill", "kills"), Count(now.quests - from.quests, "quest", "quests"),
        Count(now.deaths - from.deaths, "death", "deaths"), ns.Money(math.abs(gold)), gold < 0 and "spent" or "earned",
        from.partial and " (Counted from part-way through the level.)" or "")
end

-- levelStart.reached is the level you've just gained, saved until its recap has been told. That way
-- entering a dungeon or reloading in between doesn't lose it.
local pending = false
local function LevelDone()
    pending = false
    local from = StreamlineCharDB.levelStart
    local now = Totals()
    if not from or now.level <= from.level then return end
    if ns.db.levelRecap and ns.db.trackStats then
        ns.Print(("Recap of level %s: %s"):format(
            now.level - from.level > 1 and (from.level .. " to " .. now.level - 1) or from.level, Describe(from, now)), true)
    end
    ns.StartLevel(not ns.db.trackStats)
end

function ns.LevelCommand()
    local from = StreamlineCharDB and StreamlineCharDB.levelStart
    if not from then
        ns.Print("Nothing counted yet. Try again in a moment.", true)
        return
    elseif not ns.db.trackStats then
        ns.Print("Turn on \"Track your play for the stats window\" under Switches to count this.", true)
        return
    end
    ns.Print(("level %d so far: %s"):format(from.level, Describe(from, Totals())), true)
    local xp, full = UnitXP("player") or 0, UnitXPMax("player") or 0
    if full > 0 then ns.Line(("   %s experience to level %d."):format(ns.Num(full - xp), from.level + 1)) end
end

-- The quest or kill that did it is counted just after this.
local function TellSoon()
    if pending then return end
    pending = true
    C_Timer.After(3, function() xpcall(LevelDone, geterrorhandler()) end)
end

-- This loads after Metrics.lua, so the clock and the saved stats are ready.
ns.On("PLAYER_ENTERING_WORLD", function()
    if pending then return end
    local from, level = StreamlineCharDB.levelStart, UnitLevel("player")
    if from and from.reached == level and from.level < level then
        TellSoon() -- you reloaded right after gaining it
    elseif not from or from.level ~= level then
        ns.StartLevel(true)
    end
end)
ns.On("PLAYER_LEVEL_UP", function(_, level)
    local from = StreamlineCharDB.levelStart
    if from then from.reached = level or from.level + 1 end
    TellSoon()
end)
ns.OnOptionChanged("trackStats", function()
    local from = StreamlineCharDB and StreamlineCharDB.levelStart
    if from and not ns.db.trackStats then from.partial = true end -- some of it won't be counted
end)
