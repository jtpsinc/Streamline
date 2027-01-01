-- Streamline: trainer reminder. Remembers what each trainer teaches, at what level and for how much,
-- when you visit them. When you level up, says what you can learn, and can point the arrow there.
-- It never trains anything for you.
--   /sl train    what you can learn now, or what comes next
local _, ns = ...

local Book = C_SpellBook
local canRead = GetNumTrainerServices and GetTrainerServiceInfo and GetTrainerServiceCost and Book
    and Book.GetSpellBookItemInfo and Book.GetSpellBookSkillLineInfo and Book.GetNumSpellBookSkillLines
    and Enum and Enum.SpellBookSpellBank and Enum.SpellBookItemType and true or false

local visiting              -- the trainer whose window is open: { name, map, x, y }
local readPending = false
local filterTold = false
local levelToTell           -- a level you reached that hasn't been mentioned yet,
local firstToTell           -- and the first one, if you gained several at once

local function Trainers()
    StreamlineCharDB = StreamlineCharDB or {}
    StreamlineCharDB.trainers = StreamlineCharDB.trainers or {}
    return StreamlineCharDB.trainers
end

function ns.CanReadTrainers() return canRead end
function ns.KnowsTrainers() return next(Trainers()) ~= nil end

---------------------------------------------------------------------------
-- Reading a trainer's list
---------------------------------------------------------------------------
-- Class, riding and weapon trainers. Professions follow your skill, not your level, and pets their own.
local function IsLevelTrainer()
    if IsTradeskillTrainer and IsTradeskillTrainer() then return false end
    local kinds = Enum.TrainerType
    local kind = C_Trainer and C_Trainer.GetTrainerType and C_Trainer.GetTrainerType()
    return not (kinds and kind and (kind == kinds.Pet or kind == kinds.Tradeskills))
end

-- Names of the spells you must know first and don't, without their rank.
local function Needs(i)
    local needs
    for j = 1, (GetTrainerServiceNumAbilityReq and GetTrainerServiceNumAbilityReq(i) or 0) do
        local ability, has = GetTrainerServiceAbilityReq(i, j)
        if ability and not has then
            needs = needs or {}
            needs[#needs + 1] = (ability:gsub("%s*%(.*$", ""))
        end
    end
    return needs
end

local function ReadTrainer()
    readPending = false
    if not visiting or not visiting.name or not IsLevelTrainer() then return end
    local count = GetNumTrainerServices() or 0
    if count == 0 then return end -- nothing shown yet, or nothing left to learn

    local list, old = {}, Trainers()[visiting.name]
    for i = 1, count do
        local name, kind, _, level, rank = GetTrainerServiceInfo(i)
        if name and (kind == "available" or kind == "unavailable") then
            local skill, _, hasSkill
            if GetTrainerServiceSkillReq then skill, _, hasSkill = GetTrainerServiceSkillReq(i) end
            rank = rank or ""
            list[name .. "|" .. rank] = { name = name, rank = rank, level = level or 0,
                cost = GetTrainerServiceCost(i) or 0, needs = Needs(i),
                skill = skill and not hasSkill and true or nil }
        end
    end

    -- What the trainer's filter menu hides can't be read, so keep what was seen of it before.
    local Shows = GetTrainerServiceTypeFilter or function() return true end
    local hidesLater, hidesNow = Shows("unavailable") == false, Shows("available") == false
    local myLevel = UnitLevel("player")
    for key, spell in pairs(old and old.list or {}) do
        local later = spell.level > myLevel
        if not list[key] and ((later and hidesLater) or (not later and hidesNow)) then list[key] = spell end
    end
    if hidesLater and ns.db.trainWarn and not filterTold then
        filterTold = true
        ns.Print("To be reminded of spells you can learn at later levels, tick Unavailable in this trainer's filter "
            .. "menu once.", true)
    end

    if next(list) or old then
        Trainers()[visiting.name] = { map = visiting.map, x = visiting.x, y = visiting.y, list = list }
    end
end

local function ReadSoon()
    if readPending or not visiting then return end
    readPending = true
    C_Timer.After(0.3, function() xpcall(ReadTrainer, geterrorhandler()) end)
end

---------------------------------------------------------------------------
-- What you can learn
---------------------------------------------------------------------------
-- Every spell in your spell book, passive ones too, with its highest rank (0 if it has none).
local function KnownSpells()
    local known = {}
    local bank, spell = Enum.SpellBookSpellBank.Player, Enum.SpellBookItemType.Spell
    for line = 1, (Book.GetNumSpellBookSkillLines() or 0) do
        local info = Book.GetSpellBookSkillLineInfo(line)
        if info and not info.offSpecID then
            for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = Book.GetSpellBookItemInfo(slot, bank)
                if item and item.itemType == spell and item.name and not item.isOffSpec then
                    local rank = tonumber((item.subName or ""):match("%d+")) or 0
                    known[item.name] = math.max(known[item.name] or 0, rank)
                end
            end
        end
    end
    return known
end

-- Spells your trainers teach that you don't know and could learn at this level, lowest level first.
-- Also returns the lowest level above it that brings something new, and what that is.
local function CanLearn(level)
    local known = KnownSpells()
    local open, later, nextLevel = {}, {}, nil
    for _, trainer in pairs(Trainers()) do
        for key, spell in pairs(trainer.list or {}) do
            local rank = tonumber((spell.rank or ""):match("%d+"))
            local have = known[spell.name]
            if not (have and have >= (rank or 0)) and not spell.skill then
                if spell.level <= level then
                    open[key] = spell
                else
                    later[key] = spell
                end
            end
        end
    end

    -- Leave out what needs a spell you can't get yet, such as higher ranks of a talent you didn't take.
    local ready, names = {}, {}
    for _ = 1, 3 do
        for key, spell in pairs(open) do
            local ok = true
            for _, need in ipairs(spell.needs or {}) do ok = ok and (known[need] or names[need]) and true or false end
            if ok and not ready[key] then ready[key] = spell; names[spell.name] = true end
        end
    end
    for key, spell in pairs(later) do
        local ok = true
        for _, need in ipairs(spell.needs or {}) do ok = ok and (known[need] or names[need]) and true or false end
        if not ok then later[key] = nil
        elseif not nextLevel or spell.level < nextLevel then nextLevel = spell.level end
    end

    local function Sorted(spells, only)
        local out = {}
        for key, spell in pairs(spells) do
            if not only or spell.level == only then out[#out + 1] = { key = key, spell = spell } end
        end
        table.sort(out, function(a, b)
            if a.spell.level ~= b.spell.level then return a.spell.level < b.spell.level end
            return a.key < b.key
        end)
        return out
    end
    return Sorted(ready), nextLevel, nextLevel and Sorted(later, nextLevel) or {}
end

local function HasPlace(trainer) return trainer.map and trainer.x and trainer.y and true or false end

-- The trainer who teaches the most of these, and of those the nearest. Without any, the nearest of all.
-- onMap: only those whose place is known, for the arrow. Returns the name, the trainer and how many.
local function BestTrainer(spells, onMap)
    local best, bestCount, bestYards
    for name, trainer in pairs(Trainers()) do
        local count = 0
        for _, s in ipairs(spells) do if trainer.list and trainer.list[s.key] then count = count + 1 end end
        if (count > 0 or #spells == 0) and (HasPlace(trainer) or not onMap) then
            local yards = math.huge
            if HasPlace(trainer) and ns.YardsTo then
                local ok, north, west = pcall(ns.YardsTo, trainer.map, trainer.x, trainer.y)
                if ok and north then yards = math.sqrt(north * north + west * west) end
            end
            if not best or count > bestCount or (count == bestCount and yards < bestYards) then
                best, bestCount, bestYards = name, count, yards
            end
        end
    end
    return best, best and Trainers()[best], bestCount
end

local function Names(spells)
    local names = {}
    for i, s in ipairs(spells) do
        if i > 6 then names[#names + 1] = ("%d more"):format(#spells - 6) break end
        names[i] = s.spell.name .. (s.spell.rank ~= "" and (" (" .. s.spell.rank .. ")") or "")
    end
    return table.concat(names, ", ")
end

local function Cost(spells)
    local cost = 0
    for _, s in ipairs(spells) do cost = cost + (s.spell.cost or 0) end
    return cost
end


local function Describe(spells)
    local name = BestTrainer(spells)
    local onMap, _, count = BestTrainer(spells, true)
    local arrow = ""
    if onMap then
        -- The arrow may have to go to someone else, if it isn't known where the best one is.
        if onMap ~= name then arrow = (" %s teaches %d of them."):format(onMap, count) end
        arrow = arrow .. " " .. ns.Link("train", 0, "Point the arrow")
    end
    local cost, money = Cost(spells), GetMoney()
    return ("%s to learn from %s: %s.%s%s"):format(
        #spells == 1 and "1 spell" or (#spells .. " spells"), name or "your trainer", Names(spells),
        cost > 0 and (" Cost: " .. ns.Money(cost) .. (money < cost and (" (you have " .. ns.Money(money) .. ")") or "") .. ".") or "",
        arrow)
end

---------------------------------------------------------------------------
-- Telling you
---------------------------------------------------------------------------
local function TellLevel()
    if not levelToTell or not canRead then return end
    if InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED tries again
    local level, first = levelToTell, firstToTell
    levelToTell, firstToTell = nil, nil
    if not ns.db.trainWarn then return end
    local spells = CanLearn(level)
    local new = 0
    for _, s in ipairs(spells) do if s.spell.level >= first then new = new + 1 end end
    if new == 0 then return end
    ns.Print(("Level %d: %s"):format(level, Describe(spells)), true)
    ns.ScreenText(("Level %d: new spells to learn at your trainer"):format(level))
end

function ns.TrainCommand()
    if not canRead then
        ns.Print("This game version doesn't let addons read trainers.", true)
        return
    elseif not ns.KnowsTrainers() then
        ns.Print("Visit your class trainer once, so Streamline can remember what they teach.", true)
        return
    end
    local spells, nextLevel, later = CanLearn(UnitLevel("player"))
    if #spells > 0 then
        ns.Print(Describe(spells), true)
    elseif nextLevel then
        ns.Print(("Nothing to learn right now. At level %d: %s. Cost: %s."):format(nextLevel, Names(later),
            ns.Money(Cost(later))), true)
    else
        ns.Print("Nothing to learn from the trainers you've visited.", true)
    end
end

function ns.PointToTrainer()
    if not canRead then
        ns.Print("This game version doesn't let addons read trainers.", true)
        return
    end
    local spells, _, later = CanLearn(UnitLevel("player"))
    local name, trainer = BestTrainer(#spells > 0 and spells or later, true)
    if not trainer then
        ns.Print("Streamline doesn't know where your trainer is yet. Visit them once to remember it.", true)
        return
    end
    ns.SetWaypoint({ map = trainer.map, x = trainer.x, y = trainer.y, note = name })
    ns.ArrowPointsTo(name)
end
ns.OnLink("train", ns.PointToTrainer)

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
if canRead then
    ns.On("TRAINER_SHOW", function()
        visiting = {}
        pcall(function()
            local name = UnitName("npc")
            if issecretvalue and issecretvalue(name) then name = nil end
            visiting.name = name
            visiting.x, visiting.y, visiting.map = ns.PlayerMapPos()
        end)
        ReadSoon()
    end)
    ns.On("TRAINER_UPDATE", ReadSoon) -- after you learn something or change the filter, too
    ns.On("TRAINER_SERVICE_INFO_NAME_UPDATE", ReadSoon)
    ns.On("TRAINER_CLOSED", function() visiting = nil end)

    ns.On("PLAYER_LEVEL_UP", function(_, level)
        levelToTell = level or UnitLevel("player")
        firstToTell = firstToTell or levelToTell
        C_Timer.After(3, TellLevel)
    end)
    ns.On("PLAYER_REGEN_ENABLED", function()
        if levelToTell then C_Timer.After(1, TellLevel) end
    end)
end
