-- Streamline: your hearthstone and rested experience, and a reminder to log out at an inn.
--   /sl hearth
local _, ns = ...

local HEARTHSTONE = 6948
local ItemCooldown = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
local ItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local AGAIN = 300 -- seconds before the reminder repeats
local reminded

-- Nothing more to gain from resting at the highest level.
local function AtTop()
    if IsPlayerAtEffectiveMaxLevel then return ns.Try(IsPlayerAtEffectiveMaxLevel) and true or false end
    local top = ns.Try(GetMaxPlayerLevel)
    return top and top > 0 and UnitLevel("player") >= top or false
end

local function Resting() return ns.Try(IsResting) and true or false end

function ns.HearthCommand()
    local home = ns.Clean(ns.Try(GetBindLocation))
    ns.Print(home and home ~= "" and ("Your hearthstone takes you to %s."):format(home)
        or "This game version doesn't say where your hearthstone takes you.", true)

    if ns.Try(ItemCount, HEARTHSTONE) == 0 then
        ns.Line("   You don't have it with you. An innkeeper can give you a new one.")
    else
        local start, length = ns.Try(ItemCooldown, HEARTHSTONE)
        start, length = ns.Clean(start), ns.Clean(length)
        if start and length then
            if start > GetTime() then start = start - 2 ^ 32 / 1000 end -- the game's clock can wrap around
            local left = length > 0 and start + length - GetTime() or 0
            -- The short wait after any spell isn't worth mentioning.
            ns.Line(left > 2 and ("   Ready in |cffffd200%s|r."):format(ns.Duration(left)) or "   |cff33ff33It's ready.|r")
        end
    end

    if not AtTop() then
        local rested, full = ns.Clean(ns.Try(GetXPExhaustion)) or 0, UnitXPMax("player") or 0
        ns.Line("   Rested experience: " .. (rested > 0 and full > 0
            and ("%s, which is %d%% of a level. Kills give double until it runs out."):format(ns.Num(rested), rested / full * 100)
            or "none.") .. (Resting() and " You're gaining more right here." or " An inn or city gives you more."))
    end
    local inn = ns.ServiceLink("inn", "Closest inn")
    if inn then ns.Line("   " .. inn) end
end

-- In an inn or city you log out at once, so a countdown already means you're somewhere else.
local function LeavingGame()
    if not ns.db.innReminder or Resting() or AtTop() then return end
    if reminded and GetTime() - reminded < AGAIN then return end
    reminded = GetTime()
    ns.Notice("Log out at an inn or in a city to build up rested experience.", ns.ServiceLink("inn", "Closest inn"))
end
ns.On("PLAYER_CAMPING", LeavingGame)
ns.On("PLAYER_QUITING", LeavingGame)
