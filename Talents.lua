-- Streamline: a reminder that you have talent points to spend, when you level up or log in.
-- It never spends them for you, and doesn't open the talent window: that can only be done safely by you.
local _, ns = ...

local Unspent = C_ClassTalents and C_ClassTalents.HasUnspentTalentPoints
local told = 0               -- how many points you've been told about
local waiting = false        -- a check that had to wait for a fight to end

function ns.CanReadTalents() return Unspent ~= nil end

local function Points()
    local has, class, spec = ns.Try(Unspent)
    has, class, spec = ns.Clean(has), ns.Clean(class), ns.Clean(spec)
    if not has then return 0 end
    return math.max(1, (class or 0) + (spec or 0))
end

-- What to say about your unspent points, or nil if there are none.
function ns.TalentText()
    local points = Points()
    if points == 0 then return nil end
    local key = ns.Clean(ns.Try(GetBindingKey, "TOGGLETALENTS"))
    return ("You have %d talent point%s to spend.%s"):format(points, points == 1 and "" or "s",
        key and (" Press %s to open your talents."):format(key) or "")
end

local function Check()
    if InCombatLockdown() then waiting = true return end
    waiting = false
    local points = Points()
    if points > told and ns.db.talentWarn then ns.Notice(ns.TalentText()) end
    told = points
end

-- The "New spells" button: what your trainers teach, and your talent points.
function ns.SpellsAndTalents()
    ns.TrainCommand()
    local text = ns.TalentText()
    if text then ns.Print(text, true) end
end

if Unspent then
    local function Later(seconds) C_Timer.After(seconds, function() xpcall(Check, geterrorhandler()) end) end
    ns.On("PLAYER_ENTERING_WORLD", function(_, loggingIn, reloading)
        if loggingIn or reloading then Later(10) end
    end)
    ns.On("PLAYER_LEVEL_UP", function() Later(4) end) -- after the game has handed out the point
    ns.On("TRAIT_CONFIG_UPDATED", function() Later(1) end)
    ns.On("PLAYER_REGEN_ENABLED", function() if waiting then Later(2) end end)
    ns.OnOptionChanged("talentWarn", function() told = 0; Check() end)
end
