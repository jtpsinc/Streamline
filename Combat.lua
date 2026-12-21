-- Streamline: combat metrics. Attacks used, fights, and damage.
-- Attacks are counted from your own spell casts. WoW: Forever blocks addons from the combat log, so
-- plain melee swings can't be counted. Damage comes from the game's built-in damage meter, which
-- addons may read once a fight is over.
local _, ns = ...

local IsHarmful = (C_Spell and C_Spell.IsSpellHarmful) or IsHarmfulSpell
local SpellName = (C_Spell and C_Spell.GetSpellName) or function(id) return (GetSpellInfo(id)) end
local AUTO_ATTACK = 6603 -- turning melee auto-attack on; not an attack by itself

-- Newer game versions hide ("secret") some combat values from addons; using one is an error.
local function Secret(v) return issecretvalue and issecretvalue(v) end

-- Counting needs both "Count attacks, fights and damage" and "Track your play" on.
local function Counting() return ns.db and ns.db.combatStats and ns.db.trackStats end

---------------------------------------------------------------------------
-- Attacks: spells and abilities used on enemies, plus wand, bow and gun shots
---------------------------------------------------------------------------
local function OnCast(spellID)
    if Secret(spellID) then
        -- We can't tell which spell it was, so count it only during a fight.
        if InCombatLockdown() then ns.Count("attacks") end
        return
    end
    if not spellID or spellID == AUTO_ATTACK or not (IsHarmful and IsHarmful(spellID)) then return end
    ns.Count("attacks")
    local session = ns.SessionStats()
    session.attackSpells = session.attackSpells or {}
    session.attackSpells[spellID] = (session.attackSpells[spellID] or 0) + 1
end

local casts = CreateFrame("Frame")
casts:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
casts:SetScript("OnEvent", function(_, _, _, _, spellID)
    if Counting() then pcall(OnCast, spellID) end
end)

---------------------------------------------------------------------------
-- Damage: how much the game's overall damage meter total grew since we last looked
---------------------------------------------------------------------------
local DM = C_DamageMeter
local TYPE = Enum and Enum.DamageMeterType
local OVERALL = Enum and Enum.DamageMeterSessionType and Enum.DamageMeterSessionType.Overall
local canMeter = DM and DM.GetCombatSessionFromType and TYPE and OVERALL
local last -- { damage, taken, seconds } already counted; nil until the first reading

-- Your total for one kind of number, and how long the meter has been recording.
local function MyTotal(meterType)
    local s = DM.GetCombatSessionFromType(OVERALL, meterType)
    if not s then return 0, 0 end
    local seconds = s.durationSeconds or 0
    for _, source in ipairs(s.combatSources or {}) do
        if source.isLocalPlayer then return source.totalAmount or 0, seconds end
    end
    return 0, seconds
end

local function ReadMeter()
    local damage, seconds = MyTotal(TYPE.DamageDone)
    local taken = MyTotal(TYPE.DamageTaken)
    if Secret(damage) or Secret(taken) or Secret(seconds) then return end -- still hidden; next fight catches up
    if last then
        -- A smaller total means the meter was reset, so everything on it is new.
        local reset = damage < last.damage or taken < last.taken or seconds < last.seconds
        local from = reset and { damage = 0, taken = 0, seconds = 0 } or last
        ns.Count("damageDone", damage - from.damage)
        ns.Count("damageTaken", taken - from.taken)
        ns.Count("meterTime", seconds - from.seconds)
    end
    last = { damage = damage, taken = taken, seconds = seconds }
end

local function ReadMeterSoon()
    if not canMeter or not Counting() then return end
    C_Timer.After(1.5, function()
        if not InCombatLockdown() and Counting() then pcall(ReadMeter) end
    end)
end

-- The meter can survive a /reload, so the first reading is only a starting point.
ns.On("PLAYER_ENTERING_WORLD", function() if not last then ReadMeterSoon() end end)
ns.On("DAMAGE_METER_RESET", function()
    if last then last = { damage = 0, taken = 0, seconds = 0 } end
end)

-- When counting is switched back on, damage done while it was off isn't counted: start from now.
local function CountingChanged()
    last = nil
    ReadMeterSoon()
end
ns.OnOptionChanged("combatStats", CountingChanged)
ns.OnOptionChanged("trackStats", CountingChanged)

-- Why there are no damage numbers, or nil if the meter is working.
local function MeterProblem()
    if not canMeter then return "this game version doesn't have a damage meter addons can read" end
    if DM.IsDamageMeterAvailable then
        local ok, available, reason = pcall(DM.IsDamageMeterAvailable)
        if ok and available == false then
            return (reason and reason ~= "") and reason or "the game's damage meter isn't available right now"
        end
    end
    if C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("damageMeterEnabled") == "0" then
        return "the game's damage meter is off. Type /console damageMeterEnabled 1 to turn it on"
    end
end

-- For the stats window: show "meter off" instead of a misleading zero.
function ns.MeterOff() return MeterProblem() ~= nil end

---------------------------------------------------------------------------
-- Fights
---------------------------------------------------------------------------
local fightStart
ns.On("PLAYER_REGEN_DISABLED", function() fightStart = Counting() and GetTime() or nil end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if fightStart and Counting() then
        ns.Count("fights")
        ns.Count("fightTime", GetTime() - fightStart)
    end
    fightStart = nil
    ReadMeterSoon()
end)

---------------------------------------------------------------------------
-- /sl attacks
---------------------------------------------------------------------------
function ns.AttacksCommand()
    local s = ns.SessionStats()
    local attacks, kills, fights = s.attacks or 0, s.kills or 0, s.fights or 0
    local function Line(text) DEFAULT_CHAT_FRAME:AddMessage("   " .. text) end

    ns.Print(("attacks this session: %s%s"):format(ns.Num(attacks),
        kills > 0 and (" (%.1f per kill)"):format(attacks / kills) or ""), true)
    local list = {}
    for id, count in pairs(s.attackSpells or {}) do
        list[#list + 1] = { name = SpellName(id) or ("Spell " .. id), count = count }
    end
    table.sort(list, function(a, b) return a.count > b.count end)
    for i = 1, math.min(#list, 10) do
        Line(("%s: %d (%d%%)"):format(list[i].name, list[i].count, math.floor(list[i].count / attacks * 100 + 0.5)))
    end
    if fights > 0 then
        Line(("%d fight%s, %d seconds each on average."):format(fights, fights == 1 and "" or "s",
            math.floor((s.fightTime or 0) / fights + 0.5)))
    end
    local damage, seconds = s.damageDone or 0, s.meterTime or 0
    if damage > 0 or (s.damageTaken or 0) > 0 then
        Line(("Damage: %s done%s, %s taken."):format(ns.Num(damage),
            seconds > 0 and (" (%.1f per second)"):format(damage / seconds) or "", ns.Num(s.damageTaken)))
    else
        local problem = MeterProblem()
        Line(problem and ("No damage numbers: " .. problem .. ".") or "No damage recorded yet. It updates after each fight.")
    end
    Line("Plain melee swings aren't counted as attacks; the game doesn't let addons see them.")
end
