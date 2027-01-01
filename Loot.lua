-- Streamline: loot advice. When you loot something, says in chat whether to EQUIP, KEEP,
-- AUCTION, SELL or DROP it. It only advises: it never deletes or moves anything.
--
-- This file loads before Inventory.lua on purpose, so it reads the loot window before
-- "Faster auto-loot" empties it.
local _, ns = ...

local GetItemInfo   = ns.GetItemInfo
local IsEquippable  = (C_Item and C_Item.IsEquippableItem) or IsEquippableItem
local ItemLevelOf   = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
local CanUse        = C_PlayerInfo and C_PlayerInfo.CanUseItem
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local POOR, COMMON, UNCOMMON = 0, 1, 2
local BIND_ON_PICKUP, BIND_ON_EQUIP = 1, 2
local CLASS = { CONSUMABLE = 0, CONTAINER = 1, WEAPON = 2, ARMOR = 4, REAGENT = 5, PROJECTILE = 6,
                TRADEGOODS = 7, RECIPE = 9, QUIVER = 11, QUEST = 12 }

-- Some game versions have a separate ranged slot (18); others put ranged weapons in slot 16.
local HAS_RANGED_SLOT = pcall(GetInventorySlotInfo, "RANGEDSLOT")
local RANGED = HAS_RANGED_SLOT and { 18 } or { 16 }

-- Which equipment slot(s) each kind of item goes in.
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = RANGED,
    INVTYPE_RANGEDRIGHT = RANGED, INVTYPE_THROWN = RANGED, INVTYPE_RELIC = RANGED,
    INVTYPE_TABARD = { 19 },
}

local VERDICT_COLOR = {
    EQUIP = "|cff00ff66", KEEP = "|cff66ccff", AUCTION = "|cffcc99ff", SELL = "|cffffd200", DROP = "|cffff7744",
}

local function ItemLevel(link)
    if not link then return 0 end
    local ilvl = ItemLevelOf and ItemLevelOf(link)
    if not ilvl then ilvl = select(4, GetItemInfo(link)) end
    return ilvl or 0
end

local function EquipLocOf(link)
    return link and select(9, GetItemInfo(link))
end

local OFF_HAND_WEAPON = { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true }

-- Can this character hold a weapon in each hand? True, or false when it can't or the game doesn't say.
local function CanDualWieldNow()
    if OFF_HAND_WEAPON[EquipLocOf(GetInventoryItemLink("player", 17))] then return true end
    return CanDualWield and CanDualWield() and true or false
end

-- Is a two-handed weapon using the off hand? (With something in both hands, it isn't.)
local function OffHandInUse()
    return not GetInventoryItemLink("player", 17)
        and EquipLocOf(GetInventoryItemLink("player", 16)) == "INVTYPE_2HWEAPON"
end

-- The slots this item could go in with what you're wearing now.
local MAIN_HAND = { 16 }
local function SlotsFor(equipLoc)
    local slots = SLOTS[equipLoc]
    if equipLoc == "INVTYPE_WEAPON" then
        local offHand = GetInventoryItemLink("player", 17)
        local free = not offHand or OFF_HAND_WEAPON[EquipLocOf(offHand)]
        if not free or OffHandInUse() or not CanDualWieldNow() then return MAIN_HAND end
    elseif slots[1] == 17 and OffHandInUse() then
        return MAIN_HAND -- it would replace the two-handed weapon
    end
    return slots
end

-- The equipped item this would replace: the weaker one when there are two slots (rings, trinkets...).
local function EquippedToCompare(equipLoc)
    local weakestLink, weakestLevel
    for _, slot in ipairs(SlotsFor(equipLoc)) do
        local link = GetInventoryItemLink("player", slot)
        local level = link and ItemLevel(link) or 0
        if not weakestLevel or level < weakestLevel then
            weakestLink, weakestLevel = link, level
        end
    end
    return weakestLink, weakestLevel or 0
end

local function IsGear(equipLoc, classID)
    return (equipLoc and SLOTS[equipLoc] ~= nil) or classID == CLASS.WEAPON or classID == CLASS.ARMOR
end

-- Is this text nothing but a count, such as "3/10 " before a name, or ": 3/10" or " x10" after it?
local NUMBER = "%d[%d,%.]*"
local OF = "%(?" .. NUMBER .. "%s*/%s*" .. NUMBER .. "%)?"
local BEFORE = { "^[%s%-]*$", "^[%s%-]*" .. OF .. "%s*:?%s*$", "^[%s%-]*" .. NUMBER .. "%s*x?%s+$" }
local AFTER = { "^%s*$", "^%s*:?%s*" .. OF .. "%s*$", "^%s*:?%s*x%s*" .. NUMBER .. "%s*$" }
local function IsCount(text, patterns)
    for _, pattern in ipairs(patterns) do if text:find(pattern) then return true end end
    return false
end

-- Without colors, and with the plain version of spaces, colons and times signs some languages write differently.
local function Plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\194\160", " "):gsub("\226\128\175", " ")
        :gsub("\239\188\154", ":"):gsub("\195\151", "x"))
end

-- Is this objective about exactly this item? The game gives no item ID with it, only text such as
-- "3/10 Linen Cloth" or "Linen Cloth: 3/10", so all of it but the count has to be the name.
local function IsAbout(text, name)
    text, name = Plain(text), Plain(name)
    local first, last = text:find(name, 1, true)
    while first do
        if IsCount(text:sub(1, first - 1), BEFORE) and IsCount(text:sub(last + 1), AFTER) then return true end
        first, last = text:find(name, first + 1, true)
    end
    return false
end

-- Every quest in your log that asks for this item: { { title, id, needs } }, or nil if none does. The
-- game doesn't mark all of them as quest items. Also returns true if a quest's text isn't loaded yet.
local QL = C_QuestLog
local canReadQuests = QL and QL.GetNumQuestLogEntries and QL.GetInfo and QL.GetQuestObjectives
local function QuestsNeeding(name)
    if not canReadQuests or not name then return nil end
    local quests, loading = {}, false
    for i = 1, (QL.GetNumQuestLogEntries() or 0) do
        local info = QL.GetInfo(i)
        if info and not info.isHeader and info.questID then
            local needs
            for _, o in ipairs(QL.GetQuestObjectives(info.questID) or {}) do
                if o.type == "item" then
                    if not o.text or not Plain(o.text):find("[^%d%s%p]") then
                        loading = true -- only the count so far
                    elseif IsAbout(o.text, name) then
                        needs = math.max(needs or 0, o.numRequired or 1)
                    end
                end
            end
            if needs then quests[#quests + 1] = { title = info.title or "a quest", id = info.questID, needs = needs } end
        end
    end
    return #quests > 0 and quests or nil, loading
end
ns.QuestsNeeding = QuestsNeeding

-- Free slots in the player's smallest equipped bag, for comparing bag drops.
local function SmallestBagSize()
    local smallest
    local getSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    for bag = 1, (ns.NUM_BAGS or 4) do
        local size = getSlots(bag) or 0
        if not smallest or size < smallest then smallest = size end
    end
    return smallest or 0
end

-- ", last seen on the auction house for 1g 20s" when Streamline has recorded a price.
local function AuctionNote(itemID)
    local price = ns.db.auctionPrices and ns.AuctionPrice and ns.AuctionPrice(itemID)
    return price and (", last seen on the auction house for " .. ns.Money(price)) or ""
end

-- How a piece of gear compares, by item level, with what you're wearing now. nil if it isn't gear, and
-- nil and true if the game is still loading it.
--   usable     your class can wear it, though you may still be too low a level
--   minLevel   the level you need for it
--   isUpgrade  its item level is higher, by these numbers: level, vs (in words)
--   slot       where it would go
--   offHand    you'd have to give up your two-handed weapon for it
--   alsoOff    what's in your off hand, if this needs both hands
function ns.CompareGear(link)
    local name, _, _, _, minLevel, _, _, _, equipLoc = GetItemInfo(link)
    if not name then return nil, true end
    if not (equipLoc and SLOTS[equipLoc]) then return nil end
    local itemID = GetItemInfoInstant and GetItemInfoInstant(link)
    local usable = IsEquippable(link) and true or false
    if usable and CanUse and itemID then usable = CanUse(itemID) and true or false end
    if equipLoc == "INVTYPE_WEAPONOFFHAND" and not CanDualWieldNow() then usable = false end
    local current, currentLevel = EquippedToCompare(equipLoc)
    local level = ItemLevel(link)
    return {
        name = name, usable = usable, minLevel = minLevel or 0, level = level, isUpgrade = level > currentLevel,
        vs = current and ("item level %d vs %d on your %s"):format(level, currentLevel, current)
            or ("item level %d, and that slot is empty"):format(level),
        slot = SlotsFor(equipLoc)[1],
        offHand = SLOTS[equipLoc][1] == 17 and OffHandInUse(),
        alsoOff = equipLoc == "INVTYPE_2HWEAPON" and GetInventoryItemLink("player", 17) or nil,
    }
end

-- Decide what to do with one item. Returns verdict, reason.
function ns.AdviseItem(link, isQuestItem)
    local name, _, quality, _, _, _, _, _, equipLoc, _, sellPrice, classID, _, bindType = GetItemInfo(link)
    if not name then return nil end -- item data not loaded yet
    local itemID = GetItemInfoInstant and GetItemInfoInstant(link)
    sellPrice = sellPrice or 0
    local myLevel = UnitLevel("player")
    local bagsTight = ns.FreeSlots and ns.FreeSlots() <= (ns.db.bagWarnAt or 3)
    local tradeable = bindType ~= BIND_ON_PICKUP and (quality or 0) >= UNCOMMON

    if isQuestItem or classID == CLASS.QUEST or QuestsNeeding(name) then
        return "KEEP", "quest item"
    end
    if itemID and ns.RestockWants and ns.RestockWants(itemID) then
        return "KEEP", "on your restock list"
    end

    -- Gray gear still goes through the upgrade check below (it can help a brand-new character).
    local gear = IsGear(equipLoc, classID)
    if quality == POOR and not gear then
        if bagsTight then return "DROP", "gray junk and your bags are nearly full (" .. ns.Money(sellPrice) .. " each)" end
        return "SELL", "gray junk, sells automatically at a vendor (" .. ns.Money(sellPrice) .. " each)"
    end

    if classID == CLASS.CONTAINER then
        return "KEEP", ("a bag: equip it if it's bigger than your smallest bag (%d slots), otherwise sell it"):format(
            SmallestBagSize())
    end
    if classID == CLASS.PROJECTILE or classID == CLASS.QUIVER then
        return "KEEP", "ammo or ammo bag"
    end

    local item = ns.CompareGear(link)
    if item then
        if item.usable and item.isUpgrade then
            if item.minLevel > myLevel then
                return "KEEP", ("upgrade once you reach level %d (%s)"):format(item.minLevel, item.vs)
            end
            if item.offHand then
                return "KEEP", "goes in your off hand, so you'd have to give up your two-handed weapon (" .. item.vs .. ")"
            end
            return "EQUIP", "upgrade by item level: " .. item.vs .. ". Check the stats suit you"
        end

        local why = not item.usable and "you can't use it" or "not an upgrade"
        if tradeable and bindType == BIND_ON_EQUIP then
            return "AUCTION", why .. ", but it's Bind on Equip, so other players may buy it" .. AuctionNote(itemID)
        end
        if bagsTight then
            return "SELL", why .. "; sell it at a vendor to make space (" .. ns.Money(sellPrice) .. ")"
        end
        return "SELL", why .. " (" .. ns.Money(sellPrice) .. ")"
    end

    if classID == CLASS.CONSUMABLE then
        return "KEEP", "food, potion or other consumable"
    end
    if classID == CLASS.TRADEGOODS or classID == CLASS.REAGENT then
        return "KEEP", "crafting material for professions or the auction house"
    end
    if classID == CLASS.RECIPE then
        return tradeable and "AUCTION" or "KEEP", "recipe: learn it if it's for your profession" .. AuctionNote(itemID)
    end

    if sellPrice == 0 then
        return "KEEP", "can't be sold to vendors, so it may be needed for something"
    end
    if tradeable then
        return "AUCTION", "uncommon or better, may sell well to other players" .. AuctionNote(itemID)
    end
    if bagsTight and not gear then
        return "DROP", "low value and your bags are nearly full (" .. ns.Money(sellPrice) .. ")"
    end
    return "SELL", "vendor item (" .. ns.Money(sellPrice) .. ")"
end

---------------------------------------------------------------------------
-- When bags are full: point out the cheapest thing you could drop.
---------------------------------------------------------------------------
-- True when the game marks what's in this bag slot as belonging to a quest, or starting one.
local function IsQuestSlot(bag, slot)
    if C_Container and C_Container.GetContainerItemQuestInfo then
        local info = C_Container.GetContainerItemQuestInfo(bag, slot)
        return info and (info.isQuestItem or info.questID) and true or false
    elseif GetContainerItemQuestInfo then
        local isQuestItem, questID = GetContainerItemQuestInfo(bag, slot)
        return (isQuestItem or questID) and true or false
    end
    return false
end

-- Only gray or white items the loot advice itself would call DROP, so never gear, quest items or supplies.
local function CheapestInBags()
    local bestLink, bestValue, bestQuality
    for bag = 0, (ns.NUM_BAGS or 4) do
        local getSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
        for slot = 1, (getSlots(bag) or 0) do
            local link, quality, count, noValue = ns.ItemAt(bag, slot)
            if link and not noValue then
                quality = (quality and quality >= 0) and quality or select(3, GetItemInfo(link))
                local value = ns.SellPrice(link) * (count or 1)
                if value > 0 and (quality == POOR or quality == COMMON)
                    and not IsQuestSlot(bag, slot) and ns.AdviseItem(link) == "DROP" then
                    -- Prefer gray items, then the lowest value.
                    local better = not bestLink
                        or (quality == POOR and bestQuality ~= POOR)
                        or (quality == bestQuality and value < bestValue)
                    if better then bestLink, bestValue, bestQuality = link, value, quality end
                end
            end
        end
    end
    return bestLink, bestValue
end

---------------------------------------------------------------------------
-- Reading the loot window
---------------------------------------------------------------------------
local adviceGiven = false

ns.On("LOOT_READY", function()
    local advise, roomTip = ns.db.lootAdvice, ns.db.dropAdvice
    if adviceGiven or not (advise or roomTip) then return end
    adviceGiven = true

    local grays, grayValue, needsRoom = 0, 0, false
    for i = 1, GetNumLootItems() do
        local link = GetLootSlotLink(i)
        local slotType = GetLootSlotType and GetLootSlotType(i)
        local isItem = link and (not slotType or slotType == (Enum and Enum.LootSlotType and Enum.LootSlotType.Item or 1))
        if isItem then
            local _, _, quantity, _, quality, locked, isQuestItem = GetLootSlotInfo(i)
            local verdict, reason = ns.AdviseItem(link, isQuestItem)
            if quality == POOR and not ns.db.lootAdviceJunk and verdict ~= "DROP" and verdict ~= "EQUIP" then
                grays = grays + 1
                grayValue = grayValue + ns.SellPrice(link) * (quantity or 1)
            elseif verdict then
                if advise then
                    ns.Print(("%s%s|r %s%s - %s"):format(VERDICT_COLOR[verdict] or "", verdict, link,
                        (quantity or 1) > 1 and (" x" .. quantity) or "", reason), true)
                    ns.Count("lootAdvised")
                    if verdict == "EQUIP" then ns.Count("upgradesFound") end
                end
                if verdict == "EQUIP" or verdict == "KEEP" or verdict == "AUCTION" then needsRoom = true end
            end
        end
    end

    if advise and grays > 0 then
        ns.Print(("%d gray junk item%s (%s), sells automatically at a vendor."):format(
            grays, grays == 1 and "" or "s", ns.Money(grayValue)))
    end

    if roomTip and needsRoom and ns.FreeSlots and ns.FreeSlots() == 0 then
        local link, value = CheapestInBags()
        if link then
            ns.Notice("Bags full!")
            ns.Print(("To make room you could drop %s (%s), the cheapest thing that's safe to lose. "
                .. "Streamline won't delete anything for you."):format(link, ns.Money(value)), true)
        else
            ns.Notice("Bags full! Nothing safe to drop, so visit a vendor.")
        end
    end
end)

ns.On("LOOT_CLOSED", function() adviceGiven = false end)
