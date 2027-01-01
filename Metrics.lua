-- Streamline: stats. Tracks your play (XP, gold, quests, kills, combat) and what Streamline
-- did for you, for this session and for the character's whole history.
-- Everything stays on your PC in WTF\...\SavedVariables\Streamline.lua; nothing is sent anywhere.
local _, ns = ...

local session = {}   -- counters since login or /reload (or /sl stats session)
local life           -- this character's all-time counters (saved between sessions)
local started = false -- true once the session has begun
local tracked = 0     -- seconds of this session counted before tracking was last switched on
local runningSince    -- GetTime() when tracking last started; nil while it's off
local lifeFrom = 0    -- how far into this session the all-time stats were reset; earlier time isn't theirs
local lastXP, lastXPMax, lastMoney

---------------------------------------------------------------------------
-- Counting
---------------------------------------------------------------------------
function ns.Count(key, amount)
    amount = amount or 1
    if amount == 0 then return end
    if ns.db and not ns.db.trackStats then return end -- "Track your play" is off
    session[key] = (session[key] or 0) + amount
    if life then life[key] = (life[key] or 0) + amount end
end

-- How long this session has been tracked. Time with "Track your play" off isn't included.
local function Elapsed()
    return tracked + (runningSince and (GetTime() - runningSince) or 0)
end

-- The part of this session that still has to be added to the all-time total.
local function UnsavedTime()
    return Elapsed() - lifeFrom
end

local function RestartClock()
    tracked, lifeFrom = 0, 0
    runningSince = ns.db.trackStats and GetTime() or nil
end

ns.OnOptionChanged("trackStats", function()
    if not started then return end
    if ns.db.trackStats then
        runningSince = runningSince or GetTime()
    else
        tracked, runningSince = Elapsed(), nil
    end
end)

-- For other features (session goals): this session's counters and its length in seconds.
function ns.SessionStats()
    return session, Elapsed()
end

local function NewLife()
    return { since = date("%Y-%m-%d") }
end

table.insert(ns.inits, function()
    StreamlineCharDB = StreamlineCharDB or {}
    StreamlineCharDB.stats = StreamlineCharDB.stats or NewLife()
    life = StreamlineCharDB.stats
end)

ns.On("PLAYER_ENTERING_WORLD", function()
    if started then return end -- only the first time after login or /reload
    started = true
    RestartClock()
    lastXP, lastXPMax = UnitXP("player"), UnitXPMax("player")
    lastMoney = GetMoney()
end)

-- Session time is added to the all-time total when you log out or /reload.
ns.On("PLAYER_LOGOUT", function()
    if life then life.timePlayed = (life.timePlayed or 0) + UnsavedTime() end
end)

ns.On("PLAYER_XP_UPDATE", function(_, unit)
    if unit and unit ~= "player" then return end
    if not lastXP then return end
    local xp = UnitXP("player")
    local gained
    if xp < lastXP then
        -- Leveled up: the rest of the old level plus progress into the new one.
        gained = (lastXPMax or 0) - lastXP + xp
    else
        gained = xp - lastXP
    end
    if gained > 0 then ns.Count("xp", gained) end
    lastXP, lastXPMax = xp, UnitXPMax("player")
end)

ns.On("PLAYER_LEVEL_UP", function() ns.Count("levels") end)

ns.On("PLAYER_MONEY", function()
    if not lastMoney then return end
    local money = GetMoney()
    local delta = money - lastMoney
    if delta > 0 then ns.Count("goldEarned", delta) elseif delta < 0 then ns.Count("goldSpent", -delta) end
    lastMoney = money
end)

ns.On("QUEST_TURNED_IN", function() ns.Count("questsDone") end)
ns.On("PLAYER_DEAD", function() ns.Count("deaths") end)

-- Kills are counted from the "X dies, you gain N experience" chat message. (WoW: Forever blocks
-- addons from the combat log, and touching it shows an "only available to the Blizzard UI" error.)
-- Turn a game format string such as "%s dies, you gain %d experience." into a Lua pattern.
local function FormatToPattern(fmt)
    fmt = fmt:gsub("%%%d?%$?([sd])", "\1%1")
    fmt = fmt:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    fmt = fmt:gsub("\1s", ".+")
    fmt = fmt:gsub("\1d", "%%d+")
    return fmt
end

local killPattern
do
    local fmt = COMBATLOG_XPGAIN_FIRSTPERSON -- "%s dies, you gain %d experience."
    local prefix = fmt and fmt:match("^(.-%%d)")
    killPattern = prefix and ("^" .. FormatToPattern(prefix)) or " dies, "
end

ns.On("CHAT_MSG_COMBAT_XP_GAIN", function(_, msg)
    if msg and msg:find(killPattern) then
        ns.Count("kills")
        ns.Count("attackKills") -- kills since attacks were first counted (1.5.0), for attacks per kill
    end
end)

---------------------------------------------------------------------------
-- Formatting
---------------------------------------------------------------------------
local function Num(n)
    n = math.floor((n or 0) + 0.5)
    if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
    local s = tostring(n)
    while true do
        local changed
        s, changed = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if changed == 0 then return s end
    end
end

local function Time(seconds)
    seconds = math.floor(seconds or 0)
    local h, m = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
    if h >= 24 then return ("%dd %dh"):format(math.floor(h / 24), h % 24) end
    if h > 0 then return ("%dh %dm"):format(h, m) end
    return ("%dm"):format(m)
end

local function Gold(copper)
    copper = math.floor(copper or 0)
    if copper < 0 then return "-" .. ns.Money(-copper) end
    return ns.Money(copper)
end

-- Per-hour rate, or a dash until there's enough time to make it meaningful.
local function PerHour(amount, seconds)
    if not seconds or seconds < 120 then return nil end
    return (amount or 0) * 3600 / seconds
end

local function Get(t, key) return t and t[key] or 0 end

-- Rough count of clicks Streamline did for you.
local function ClicksSaved(t)
    return Get(t, "autoAccepted") + Get(t, "autoTurnedIn") + Get(t, "dialogSkips")
        + Get(t, "junkSold") + Get(t, "repairs")
end

local function AttacksPerKill(t)
    local kills = Get(t, "attackKills")
    return kills > 0 and ("%.1f"):format(Get(t, "attacks") / kills) or "-"
end

local function AverageFight(t)
    local fights = Get(t, "fights")
    return fights > 0 and ("%ds"):format(Get(t, "fightTime") / fights + 0.5) or "-"
end

-- Damage numbers come from the game's damage meter; say so when it's off instead of showing 0.
local function Damage(t, key)
    local amount = Get(t, key)
    if amount == 0 and ns.MeterOff and ns.MeterOff() then return "meter off" end
    return Num(amount)
end

local function DamagePerSecond(t)
    local seconds = Get(t, "meterTime")
    return seconds > 0 and ("%.1f"):format(Get(t, "damageDone") / seconds) or "-"
end

local function TimePerQuest(t, seconds)
    local done = Get(t, "questsDone")
    return done > 0 and Time(seconds / done) or "-"
end

local function CurrentQuest()
    local left = ns.CurrentQuestTimeLeft and ns.CurrentQuestTimeLeft()
    return left and ("about " .. ns.Duration(left)) or "-"
end

local function TimeToLevel()
    local max = UnitXPMax("player")
    if not max or max == 0 then return "Max level" end
    local rate = PerHour(session.xp, Elapsed())
    if not rate or rate <= 0 then return "-" end
    return Time((max - UnitXP("player")) / rate * 3600)
end

---------------------------------------------------------------------------
-- What the window shows. Each row: label, then a function for this session and one for all time.
-- A header with newColumn starts the right half of the window.
---------------------------------------------------------------------------
local function LifeTime() return Get(life, "timePlayed") + UnsavedTime() end

-- For the level recap: this character's all-time counters and time played.
function ns.LifeStats() return life, LifeTime() end

local function Blank() return "" end

local ROWS = {
    { header = "Your play" },
    { "Time played",       function() return Time(Elapsed()) end,
                           function() return Time(LifeTime()) end },
    { "Experience gained", function() return Num(session.xp) end,
                           function() return Num(Get(life, "xp")) end },
    { "Experience / hour", function() local r = PerHour(session.xp, Elapsed()); return r and Num(r) or "-" end,
                           function() local r = PerHour(Get(life, "xp"), LifeTime()); return r and Num(r) or "-" end },
    { "Time to next level", function() return TimeToLevel() end,
                           function() return "" end },
    { "Levels gained",     function() return Num(session.levels) end,
                           function() return Num(Get(life, "levels")) end },
    { "Gold earned",       function() return Gold(session.goldEarned) end,
                           function() return Gold(Get(life, "goldEarned")) end },
    { "Gold spent",        function() return Gold(session.goldSpent) end,
                           function() return Gold(Get(life, "goldSpent")) end },
    { "Net gold / hour",   function()
                               local r = PerHour(Get(session, "goldEarned") - Get(session, "goldSpent"), Elapsed())
                               return r and Gold(r) or "-" end,
                           function()
                               local r = PerHour(Get(life, "goldEarned") - Get(life, "goldSpent"), LifeTime())
                               return r and Gold(r) or "-" end },
    { "Quests completed",  function() return Num(session.questsDone) end,
                           function() return Num(Get(life, "questsDone")) end },
    { "Quests / hour",     function() local r = PerHour(session.questsDone, Elapsed()); return r and ("%.1f"):format(r) or "-" end,
                           function() local r = PerHour(Get(life, "questsDone"), LifeTime()); return r and ("%.1f"):format(r) or "-" end },
    { "Average time per quest", function() return TimePerQuest(session, Elapsed()) end,
                           function() return TimePerQuest(life, LifeTime()) end },
    { "Current quest: time left", CurrentQuest,
                           function() return "" end },
    { "Kills (that gave XP)", function() return Num(session.kills) end,
                           function() return Num(Get(life, "kills")) end },
    { "Deaths",            function() return Num(session.deaths) end,
                           function() return Num(Get(life, "deaths")) end },

    { header = "Combat" },
    { "Attacks used",      function() return Num(session.attacks) end,
                           function() return Num(Get(life, "attacks")) end },
    { "Attacks per kill",  function() return AttacksPerKill(session) end,
                           function() return AttacksPerKill(life) end },
    { "Fights",            function() return Num(session.fights) end,
                           function() return Num(Get(life, "fights")) end },
    { "Average fight",     function() return AverageFight(session) end,
                           function() return AverageFight(life) end },
    { "Damage done",       function() return Damage(session, "damageDone") end,
                           function() return Damage(life, "damageDone") end },
    { "Damage per second", function() return DamagePerSecond(session) end,
                           function() return DamagePerSecond(life) end },
    { "Damage taken",      function() return Damage(session, "damageTaken") end,
                           function() return Damage(life, "damageTaken") end },

    -- Right now only, so the all-time column stays empty (except the card's name, which is long).
    { header = "Performance (right now)", newColumn = true },
    { "Frames per second", ns.Perf.FrameRate, Blank },
    { "Time per frame (game)", ns.Perf.GameTime, Blank },
    { "CPU: all addons",   ns.Perf.AddonsCPU, Blank },
    { "CPU: Streamline",   ns.Perf.OwnCPU, Blank },
    { "Memory: all addons", ns.Perf.AddonsMemory, Blank },
    { "Memory: Streamline", ns.Perf.OwnMemory, Blank },
    { "Graphics card",     Blank, ns.Perf.Card },

    { header = "What Streamline did for you" },
    { "Quests accepted",   function() return Num(session.autoAccepted) end,
                           function() return Num(Get(life, "autoAccepted")) end },
    { "Quests turned in",  function() return Num(session.autoTurnedIn) end,
                           function() return Num(Get(life, "autoTurnedIn")) end },
    { "Dialog clicks skipped", function() return Num(session.dialogSkips) end,
                           function() return Num(Get(life, "dialogSkips")) end },
    { "Junk items sold",   function() return Num(session.junkSold) end,
                           function() return Num(Get(life, "junkSold")) end },
    { "Gold from junk",    function() return Gold(session.junkGold) end,
                           function() return Gold(Get(life, "junkGold")) end },
    { "Repairs (your gold)", function() return Gold(session.repairGold) end,
                           function() return Gold(Get(life, "repairGold")) end },
    { "Repairs (guild gold)", function() return Gold(session.guildRepairGold) end,
                           function() return Gold(Get(life, "guildRepairGold")) end },
    { "Items fast-looted", function() return Num(session.fastLooted) end,
                           function() return Num(Get(life, "fastLooted")) end },
    { "Loot advice given", function() return Num(session.lootAdvised) end,
                           function() return Num(Get(life, "lootAdvised")) end },
    { "Upgrades spotted",  function() return Num(session.upgradesFound) end,
                           function() return Num(Get(life, "upgradesFound")) end },
    { "Items restocked",   function() return Num(session.restocked) end,
                           function() return Num(Get(life, "restocked")) end },
    { "Gold spent restocking", function() return Gold(session.restockGold) end,
                           function() return Gold(Get(life, "restockGold")) end },
    { "Rares & treasures spotted", function() return Num(session.raresSpotted) end,
                           function() return Num(Get(life, "raresSpotted")) end },
    { "Gold collected from mail", function() return Gold(session.mailGold) end,
                           function() return Gold(Get(life, "mailGold")) end },
    { "Flights timed",     function() return Num(session.flights) end,
                           function() return Num(Get(life, "flights")) end },
    { "Duels declined",    function() return Num(session.duelsDeclined) end,
                           function() return Num(Get(life, "duelsDeclined")) end },
    { "Clicks saved (estimate)", function() return Num(ClicksSaved(session)) end,
                           function() return Num(ClicksSaved(life)) end },
}

---------------------------------------------------------------------------
-- The stats window
---------------------------------------------------------------------------
local window, cells, footer
local ROW_H, WIDTH = 17, 400 -- WIDTH is one half of the window

-- One number that fails shows "error" instead of leaving every line after it empty.
local function Value(fn)
    local ok, text = pcall(fn)
    return ok and text or "error"
end

local function Refresh()
    if not window then return end
    for _, cell in ipairs(cells) do
        cell.session:SetText(Value(cell.row[2]))
        cell.life:SetText(Value(cell.row[3]))
    end
    if not ns.db.trackStats then
        footer:SetText("|cffff5555Tracking is turned off|r (Track your play for the stats window), "
            .. "so these numbers aren't growing.")
    else
        footer:SetText(("All time = this character since %s. Drag to move this window."):format(
            life and life.since or "today"))
    end
end

local function BuildWindow()
    local ok, f = pcall(CreateFrame, "Frame", "StreamlineStatsFrame", UIParent, "BasicFrameTemplateWithInset")
    if not ok then
        f = CreateFrame("Frame", "StreamlineStatsFrame", UIParent)
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.85)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
    end
    window = f
    local rows, most = 0, 0
    for _, row in ipairs(ROWS) do
        if row.newColumn then rows = 0 end
        rows = rows + 1
        most = math.max(most, rows)
    end
    f:SetSize(WIDTH * 2, 92 + most * ROW_H)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.db.statsPos = { point, relPoint, x, y }
    end)
    local pos = ns.db.statsPos
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end
    tinsert(UISpecialFrames, "StreamlineStatsFrame") -- Esc closes it

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Streamline Stats " .. ns.Version())

    for half = 1, 2 do
        local colSession = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        colSession:SetPoint("TOPRIGHT", f, "TOPLEFT", half * WIDTH - 130, -32)
        colSession:SetText("This session")
        local colLife = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        colLife:SetPoint("TOPRIGHT", f, "TOPLEFT", half * WIDTH - 18, -32)
        colLife:SetText("All time")
    end

    cells = {}
    local x, y = 0, -50
    for _, row in ipairs(ROWS) do
        if row.newColumn then x, y = WIDTH, -50 end
        if row.header then
            local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            h:SetPoint("TOPLEFT", x + 16, y - 4)
            h:SetText(row.header)
        else
            local label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("TOPLEFT", x + 24, y)
            label:SetText(row[1])
            local s = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            s:SetPoint("TOPRIGHT", f, "TOPLEFT", x + WIDTH - 130, y)
            local l = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            l:SetPoint("TOPRIGHT", f, "TOPLEFT", x + WIDTH - 18, y)
            cells[#cells + 1] = { row = row, session = s, life = l }
        end
        y = y - ROW_H
    end

    footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetPoint("BOTTOM", 0, 12)
    footer:SetWidth(WIDTH * 2 - 30)

    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 1 then elapsed = 0; Refresh() end
    end)
    f:SetScript("OnShow", Refresh)
    f:Hide()
end

function ns.ToggleStats()
    if not window then BuildWindow() end
    ns.statsOpened = true
    if window:IsShown() then window:Hide() else window:Show() end
end

-- /sl stats [session | reset]
function ns.StatsCommand(arg)
    arg = (arg or ""):lower()
    if arg == "" then
        ns.ToggleStats()
    elseif arg == "session" then
        session = {}
        if life then life.timePlayed = LifeTime() end
        RestartClock()
        ns.Print("Started a new stats session.", true)
        Refresh()
    elseif arg == "reset" then
        ns.Print("This erases this character's all-time stats. Type /sl stats reset yes to confirm.", true)
    elseif arg == "reset yes" then
        StreamlineCharDB.stats = NewLife()
        life = StreamlineCharDB.stats
        lifeFrom = Elapsed()
        if ns.StartLevel then ns.StartLevel(true) end -- its recap counts from these
        ns.Print("This character's all-time stats were reset.", true)
        Refresh()
    else
        ns.Print("Usage: /sl stats, /sl stats session, or /sl stats reset", true)
    end
end
