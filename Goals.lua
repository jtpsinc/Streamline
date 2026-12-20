-- Streamline: session goals. A progress bar toward a level or gold goal, with an estimated time
-- to reach it at your current pace.
--   /sl goal 30          reach level 30
--   /sl goal gold 100    have 100 gold
--   /sl goal clear
local _, ns = ...

local bar, ticker

local function Goal()
    StreamlineCharDB = StreamlineCharDB or {}
    return StreamlineCharDB.goal
end

local function LevelNow()
    local max = UnitXPMax("player")
    local frac = (max and max > 0) and (UnitXP("player") / max) or 0
    return UnitLevel("player") + frac
end

local function Duration(seconds)
    seconds = math.floor(seconds)
    local h, m = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
    if h > 0 then return ("%dh %dm"):format(h, m) end
    return ("%dm"):format(math.max(m, 1))
end

-- Returns progress (0..1), label, and an estimate string.
local function Progress(goal)
    local session, elapsed = ns.SessionStats()
    if goal.kind == "level" then
        local now = LevelNow()
        local pct = (now - goal.start) / math.max(goal.target - goal.start, 0.01)
        local eta = "keep playing for an estimate"
        if elapsed >= 300 and (session.xp or 0) > 0 then
            -- Assumes later levels need as much XP as this one, so it's an optimistic guess.
            local max = UnitXPMax("player") or 0
            local remaining = (max - UnitXP("player")) + math.max(goal.target - UnitLevel("player") - 1, 0) * max
            local perSecond = session.xp / elapsed
            eta = "about " .. Duration(remaining / perSecond)
        end
        return pct, ("Goal: level %d"):format(goal.target), eta, now >= goal.target
    else
        local money = GetMoney()
        local pct = (money - goal.start) / math.max(goal.target - goal.start, 1)
        local eta = "keep playing for an estimate"
        local net = (session.goldEarned or 0) - (session.goldSpent or 0)
        if elapsed >= 300 and net > 0 then
            eta = "about " .. Duration((goal.target - money) / (net / elapsed))
        end
        return pct, "Goal: " .. ns.Money(goal.target), eta, money >= goal.target
    end
end

local function Refresh()
    local goal = Goal()
    if not goal or not bar then
        if bar then bar:Hide() end
        if ticker then ticker:Cancel(); ticker = nil end
        return
    end
    local pct, label, eta, reached = Progress(goal)
    if reached then
        StreamlineCharDB.goal = nil
        ns.Notice(label .. " reached!")
        local sound = SOUNDKIT and SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01 or (SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE)
        if sound then PlaySound(sound) end
        Refresh()
        return
    end
    pct = math.max(0, math.min(1, pct))
    bar.bar:SetValue(pct)
    bar.bar:SetStatusBarColor(0.2, 0.7, 1)
    bar.text:SetText(("%s - %d%% - %s"):format(label, math.floor(pct * 100), eta))
    bar:Show()
    if not ticker then ticker = C_Timer.NewTicker(2, Refresh) end
end

table.insert(ns.inits, function()
    bar = ns.CreateBar("StreamlineGoalBar", "goalPos", -60)
    bar:SetWidth(320)
end)
ns.On("PLAYER_ENTERING_WORLD", Refresh)

function ns.GoalCommand(rest)
    local a, b = (rest or ""):lower():match("^(%S*)%s*(%S*)")
    StreamlineCharDB = StreamlineCharDB or {}
    if a == "clear" or a == "off" then
        StreamlineCharDB.goal = nil
        ns.Print("Goal cleared.", true)
    elseif a == "gold" and tonumber(b) then
        local target = math.floor(tonumber(b) * 10000)
        if target <= GetMoney() then
            ns.Print("You already have that much gold. Pick a higher goal.", true)
            return
        end
        StreamlineCharDB.goal = { kind = "gold", target = target, start = GetMoney() }
        ns.Print("New goal: have " .. ns.Money(target) .. ".", true)
    elseif tonumber(a) or (a == "level" and tonumber(b)) then
        local target = math.floor(tonumber(a) or tonumber(b))
        if target <= UnitLevel("player") then
            ns.Print("You're already past that level. Pick a higher goal.", true)
            return
        end
        StreamlineCharDB.goal = { kind = "level", target = target, start = LevelNow() }
        ns.Print(("New goal: reach level %d."):format(target), true)
    elseif a == "" and Goal() then
        local _, label, eta = Progress(Goal())
        ns.Print(label .. ", " .. eta .. ". Type /sl goal clear to remove it.", true)
    else
        ns.Print("Usage: /sl goal 30 (reach level 30), /sl goal gold 100 (have 100 gold), /sl goal clear", true)
    end
    Refresh()
end
