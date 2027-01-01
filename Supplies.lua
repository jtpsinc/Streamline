-- Streamline: a warning when your gear is close to breaking, or you're low on food, water or ammo.
-- It checks as things change and once more when you leave an inn or city. It never buys or repairs:
-- auto-repair and /sl restock do that at vendors.
--   /sl check    see all of it any time
local _, ns = ...

local GetItemSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local SpellName = (C_Spell and C_Spell.GetSpellName) or function(id) return GetSpellInfo and (GetSpellInfo(id)) end

local WORN = 25              -- percent
local ENOUGH = { food = 5, water = 5, ammo = 200 }
local AGAIN = 600            -- seconds before leaving an inn repeats something you've been told
local SETTLE = 8             -- seconds after a loading screen before bags and gear can be trusted
local EAT, DRINK = 433, 430  -- the spells behind basic food and drink; higher kinds share their names
local CONSUMABLE, FOOD_AND_DRINK = 0, 5
local NO_MANA = { WARRIOR = true, ROGUE = true }

local told = {}              -- what you've been told about, until it's fixed
local lastTold, settledAt = 0, 0
local pending, leaving, wasResting = false, false, false

-- Things you've had enough of before. Someone who never carries water isn't told they're out of it.
local function Usual()
    StreamlineCharDB = StreamlineCharDB or {}
    StreamlineCharDB.supplies = StreamlineCharDB.supplies or {}
    return StreamlineCharDB.supplies
end

-- Lowest percent of wear left, that item's link, and how many items are broken. nil without gear that wears.
local function Gear()
    if not GetInventoryItemDurability then return nil end
    local lowest, link, broken = nil, nil, 0
    for slot = 1, 18 do
        local now, max = GetInventoryItemDurability(slot)
        if now and max and max > 0 then
            local percent = now / max * 100
            if now == 0 then broken = broken + 1 end
            if not lowest or percent < lowest then lowest, link = percent, GetInventoryItemLink("player", slot) end
        end
    end
    return lowest, link, broken
end

-- How much food and water you can use is in your bags, or nil while the game is still loading items.
local function FoodAndWater()
    local eat, drink = SpellName(EAT), SpellName(DRINK)
    if not (eat and drink and GetItemSpell and GetItemInfoInstant and ns.ItemAt) then return nil end
    local slots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    if (slots(0) or 0) == 0 then return nil end -- even an empty backpack has slots
    local food, water, level = 0, 0, UnitLevel("player")
    for bag = 0, ns.NUM_BAGS do
        for slot = 1, (slots(bag) or 0) do
            local link, _, count = ns.ItemAt(bag, slot)
            if link then
                local id, _, _, _, _, class, subclass = GetItemInfoInstant(link)
                if class == CONSUMABLE then
                    local name, _, _, _, minLevel = ns.GetItemInfo(link)
                    if not name then
                        if C_Item and C_Item.RequestLoadItemDataByID and id then C_Item.RequestLoadItemDataByID(id) end
                        return nil
                    end
                    local use = GetItemSpell(link)
                    if use and (minLevel or 0) <= level then
                        local both = subclass == FOOD_AND_DRINK and use ~= eat and use ~= drink
                        if use == eat or both then food = food + (count or 1) end
                        if use == drink or both then water = water + (count or 1) end
                    end
                end
            end
        end
    end
    return food, water
end

-- How much ammo you have, or nil if your weapon doesn't need any.
local function Ammo()
    if not (UnitUsesAmmo and UnitUsesAmmo("player") and GetInventoryItemCount) then return nil end
    if C_PaperDollInfo and C_PaperDollInfo.AmmoNeeded and not C_PaperDollInfo.AmmoNeeded() then return nil end
    local AMMO_SLOT = 0
    if not GetInventoryItemLink("player", AMMO_SLOT) then return 0 end
    return GetInventoryItemCount("player", AMMO_SLOT) or 0
end

-- { food =, water =, ammo = }, leaving out what doesn't apply to you. loaded is false if it's too early to say.
local function Supplies()
    local food, water = FoodAndWater()
    local have = { food = food, water = water, ammo = Ammo() }
    if NO_MANA[select(2, UnitClass("player")) or ""] then have.water = nil end
    return have, food ~= nil
end

---------------------------------------------------------------------------
-- Checking
---------------------------------------------------------------------------
local ORDER = { "food", "water", "ammo" }
local Later

-- What's low right now: { key, text }
local function Low()
    local low, loaded = {}, true
    if ns.db.gearWarn then
        local lowest, link, broken = Gear()
        if lowest and broken > 0 then
            low[1] = { key = "broken", text = ("%d broken item%s (%s)"):format(broken, broken == 1 and "" or "s", link or "?") }
        elseif lowest and lowest <= WORN then
            low[1] = { key = "worn", text = ("gear worn down to %d%% (%s)"):format(lowest, link or "?") }
        end
    end
    if ns.db.supplyWarn then
        local have
        have, loaded = Supplies()
        local usual = Usual()
        for _, kind in ipairs(ORDER) do
            local count = have[kind]
            if count and count >= ENOUGH[kind] then
                usual[kind] = true
            elseif count and usual[kind] then
                low[#low + 1] = { key = kind, text = count == 0 and ("no " .. kind) or ("%s (%d left)"):format(kind, count) }
            end
        end
    end
    return low, loaded
end

local function Check()
    pending = false
    if not (ns.db.gearWarn or ns.db.supplyWarn) then leaving = false return end
    if GetTime() < settledAt then Later(settledAt - GetTime()) return end
    -- Each of these ends with an event that checks again.
    if InCombatLockdown() or UnitIsDeadOrGhost("player") or ns.merchantVisit then return end
    local ok, low, loaded = pcall(Low)
    if not ok then return end
    if not loaded then Later(5) end

    local isLow, news, texts = {}, false, {}
    for _, item in ipairs(low) do
        isLow[item.key] = true
        news = news or not told[item.key]
        texts[#texts + 1] = item.text
    end
    for key in pairs(told) do
        -- Not loaded yet isn't the same as topped up.
        if not isLow[key] and (loaded or not ENOUGH[key]) then told[key] = nil end
    end
    local goingOut = leaving
    leaving = false
    if #low == 0 or not (news or (goingOut and GetTime() - lastTold >= AGAIN)) then return end
    for key in pairs(isLow) do told[key] = true end
    lastTold = GetTime()
    ns.Notice((goingOut and "Before you head out: " or "Running low: ") .. table.concat(texts, ", ") .. ".",
        (isLow.broken or isLow.worn) and ns.ServiceLink and ns.ServiceLink("repair", "Closest repairs") or nil)
end

function Later(seconds)
    if pending then return end
    pending = true
    C_Timer.After(seconds or 2, Check)
end

function ns.CheckCommand()
    local lowest, link, broken = Gear()
    ns.Print("before you head out:", true)
    local function Line(text, bad)
        ns.Line("   " .. (bad and "|cffff5555" or "|cff33ff33") .. text .. "|r")
    end
    if lowest then
        Line(("Gear: most worn is at %d%%"):format(lowest) .. (broken > 0 and (", %d broken"):format(broken) or ""),
            lowest <= WORN)
        local fix = lowest < 100 and ns.ServiceLink and ns.ServiceLink("repair", "Closest repairs")
        if link and lowest < 100 then ns.Line("      " .. link .. (fix and ("  " .. fix) or "")) end
    end
    local have, loaded = Supplies()
    if not loaded then
        ns.Line("   Food and water: the game is still loading your items, try again in a moment.")
    end
    local label = { food = "Food", water = "Water", ammo = "Ammo" }
    for _, kind in ipairs(ORDER) do
        if have[kind] then Line(("%s: %s"):format(label[kind], ns.Num(have[kind])), have[kind] < ENOUGH[kind]) end
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
for _, event in ipairs({ "UPDATE_INVENTORY_DURABILITY", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "PLAYER_ALIVE",
    "PLAYER_UNGHOST", "MERCHANT_CLOSED" }) do
    ns.On(event, function() Later() end)
end
ns.On("PLAYER_ENTERING_WORLD", function()
    wasResting = IsResting and IsResting() or false
    settledAt = GetTime() + SETTLE
    Later(SETTLE)
end)
ns.On("PLAYER_UPDATE_RESTING", function()
    local resting = IsResting and IsResting() or false
    if wasResting and not resting then leaving = true; Later() end
    wasResting = resting
end)
for _, key in ipairs({ "gearWarn", "supplyWarn" }) do
    ns.OnOptionChanged(key, function() told = {}; Later() end)
end
