-- Streamline: quest time estimates. Learns how long each step of a quest (a kill, a pelt, a percent)
-- takes you, then estimates how long the rest will take. Shows a bar for the quest you last made
-- progress on; /sl quests shows the estimate for every quest.
-- Travel and turning the quest in aren't included, because there's nothing to measure them by.
local _, ns = ...

local QL = C_QuestLog
local canRead = QL and QL.GetNumQuestLogEntries and QL.GetInfo and QL.GetQuestObjectives

local IDLE_GAP = 300    -- a longer pause between steps counts as a break, not questing time
local HIDE_AFTER = 300  -- hide the bar after this long without progress

local data              -- saved: quests[id] = { t = seconds, u = steps }, pace[kind] = same
local seen = {}         -- id -> { title, done, need, kind, at = GetTime() of the last step }
local current           -- id of the quest you last made progress on
local bar, ticker
local pending = false

local function Progress(questID)
    local done, need, kind = 0, 0, "count"
    for _, o in ipairs(QL.GetQuestObjectives(questID) or {}) do
        local required = o.numRequired or 0
        if required > 0 then
            need = need + required
            done = done + (o.finished and required or math.min(o.numFulfilled or 0, required))
            if o.type == "progressbar" then kind = "percent" end -- 100 small steps, so a pace of its own
        end
    end
    return done, need, kind
end

local function AddTime(t, key, seconds, steps)
    local e = t[key] or { t = 0, u = 0 }
    e.t, e.u = e.t + seconds, e.u + steps
    t[key] = e
end

-- Seconds left on a quest's objectives, and whether that's only a guess from your usual pace.
-- Returns nil when there's nothing to go on yet, or nothing left to do.
function ns.QuestTimeLeft(questID)
    local q = data and ns.db.questTiming and seen[questID]
    if not q or q.need <= q.done then return nil end
    local own, usual = data.quests[questID], data.pace[q.kind]
    local perStep, guess
    if own and own.u >= 2 then
        perStep = own.t / own.u
    elseif usual and usual.u >= 5 then
        perStep, guess = usual.t / usual.u, true
    else
        return nil
    end
    local left = perStep * (q.need - q.done)
    if q.at then left = left - math.min(GetTime() - q.at, perStep * 0.9) end -- count down between steps
    return math.max(left, 1), guess
end

-- For the stats window: time left on the quest you're working on.
function ns.CurrentQuestTimeLeft()
    return current and ns.QuestTimeLeft(current)
end

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------
local function UpdateBar()
    local q = current and seen[current]
    local show = bar and q and ns.db.questTimer and ns.db.questTiming and q.done < q.need
        and q.at and GetTime() - q.at < HIDE_AFTER
    if not show then
        if bar then bar:Hide() end
        if ticker then ticker:Cancel(); ticker = nil end
        return
    end
    local left = ns.QuestTimeLeft(current)
    local progress = q.kind == "percent" and ("%d%%"):format(q.done / q.need * 100) or ("%d/%d"):format(q.done, q.need)
    bar.bar:SetValue(q.done / q.need)
    bar.text:SetText(("%s: %s - %s"):format(q.title, progress,
        left and ("about " .. ns.Duration(left) .. " left") or "timing your pace"))
    bar:Show()
    if not ticker then ticker = C_Timer.NewTicker(1, UpdateBar) end
end

---------------------------------------------------------------------------
-- Watching progress
---------------------------------------------------------------------------
local function Check(questID, title)
    local done, need, kind = Progress(questID)
    local q = seen[questID]
    if not q then
        seen[questID] = { title = title or "Quest", done = done, need = need, kind = kind }
        return
    end
    local changed = need ~= q.need -- a new stage, or objectives that only now finished loading
    q.title, q.need, q.kind = title or q.title, need, kind
    if done > q.done and not changed then
        local now = GetTime()
        -- The first step after accepting or logging in isn't timed: it would include the trip there.
        local gap = q.at and now - q.at
        if gap and gap <= IDLE_GAP then
            AddTime(data.quests, questID, gap, done - q.done)
            AddTime(data.pace, kind, gap, done - q.done)
        end
        q.at = now
        current = questID
    end
    q.done = done
end

local function Scan()
    pending = false
    if not data or not ns.db.questTiming then return end
    local inLog = {}
    for i = 1, (QL.GetNumQuestLogEntries() or 0) do
        local info = QL.GetInfo(i)
        if info and not info.isHeader and info.questID and info.questID > 0 then
            inLog[info.questID] = true
            Check(info.questID, info.title)
        end
    end
    -- Quests in zones you've collapsed may not be listed, so check the ones we already know too.
    for questID in pairs(seen) do
        if not inLog[questID] then Check(questID) end
    end
    UpdateBar()
end

-- Timing switched off or on. Progress made while it was off isn't timed: start watching from now.
local timing
local function TimingChanged()
    local on = ns.db.questTiming and true or false
    if on == timing then return end
    timing = on
    wipe(seen)
    current = nil
    UpdateBar()
    Scan()
end

local function Forget(questID)
    if not data or not questID then return end
    seen[questID], data.quests[questID] = nil, nil
    if current == questID then current = nil end
    UpdateBar()
end

if canRead then
    table.insert(ns.inits, function()
        StreamlineCharDB = StreamlineCharDB or {}
        data = StreamlineCharDB.questTime or {}
        data.quests, data.pace = data.quests or {}, data.pace or {}
        StreamlineCharDB.questTime = data
        timing = ns.db.questTiming and true or false

        bar = ns.CreateBar("StreamlineQuestTimerBar", "questTimerPos", -108)
        bar:SetWidth(340)
        bar.bar:SetStatusBarColor(0.9, 0.7, 0.1)
        bar.text:SetWidth(330)
        bar.text:SetWordWrap(false) -- long quest names get cut off instead of wrapping
    end)

    ns.On("QUEST_LOG_UPDATE", function()
        if pending then return end
        pending = true
        C_Timer.After(0.3, Scan)
    end)
    -- Fires when a quest is turned in or abandoned.
    ns.On("QUEST_REMOVED", function(_, questID) Forget(questID) end)
    ns.On("QUEST_TURNED_IN", function(_, questID) Forget(questID) end)
    ns.OnOptionChanged("questTimer", UpdateBar)
    ns.OnOptionChanged("questTiming", TimingChanged)
end
