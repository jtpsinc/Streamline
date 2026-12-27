-- Streamline: inventory helpers.
local _, ns = ...

local C = C_Container
local GetNumSlots = (C and C.GetContainerNumSlots) or GetContainerNumSlots
local GetNumFree  = (C and C.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
local UseItem     = (C and C.UseContainerItem) or UseContainerItem
local NUM_BAGS    = NUM_BAG_SLOTS or 4 -- backpack is bag 0, then bags 1..NUM_BAGS
local POOR        = 0                  -- gray item quality

-- link, quality, count, hasNoValue, isLocked for one bag slot
local function ItemAt(bag, slot)
    if C and C.GetContainerItemInfo then
        local info = C.GetContainerItemInfo(bag, slot)
        if info then
            return info.hyperlink, info.quality, info.stackCount, info.hasNoValue, info.isLocked
        end
    elseif GetContainerItemInfo then
        local _, count, locked, quality, _, _, link, _, noValue = GetContainerItemInfo(bag, slot)
        return link, quality, count, noValue, locked
    end
end

ns.ItemAt = ItemAt
ns.NUM_BAGS = NUM_BAGS

-- Free slots in regular bags (not quivers, soul bags or other special bags).
function ns.FreeSlots()
    local free = 0
    for bag = 0, NUM_BAGS do
        local n, bagType = GetNumFree(bag)
        if n and (bagType == nil or bagType == 0) then free = free + n end
    end
    return free
end

---------------------------------------------------------------------------
-- Vendor: sell junk, then repair
---------------------------------------------------------------------------
local merchantOpen = false
local seller -- the timer selling items, while it runs

local function StopSelling()
    if seller then seller:Cancel() end
    seller = nil
end

function ns.SellJunk(manual, onDone)
    if seller then return end
    if not merchantOpen then
        if manual then ns.Print("Open a vendor first.", true) end
        return
    end

    local queue = {}
    for bag = 0, NUM_BAGS do
        for slot = 1, (GetNumSlots(bag) or 0) do
            local link, quality, count, noValue, locked = ItemAt(bag, slot)
            if link and not locked and not noValue then
                if quality == nil or quality < 0 then quality = select(3, ns.GetItemInfo(link)) end
                local price = ns.SellPrice(link)
                if quality == POOR and price > 0 then
                    queue[#queue + 1] = { bag = bag, slot = slot, link = link, value = price * (count or 1) }
                end
            end
        end
    end

    if #queue == 0 then
        if manual then ns.Print("No gray junk to sell.", true) end
        if onDone then onDone() end
        return
    end

    -- Sell a few at a time so the server keeps up.
    local index, sold, earned = 0, 0, 0
    seller = C_Timer.NewTicker(0.2, function()
        if not merchantOpen then
            StopSelling()
            ns.Print(("Stopped selling because the vendor closed (%d of %d sold, %s)."):format(
                sold, #queue, ns.Money(earned)), true)
            return
        end
        for _ = 1, 6 do
            index = index + 1
            local item = queue[index]
            if not item then
                StopSelling()
                ns.Print(("Sold %d junk item%s for %s."):format(sold, sold == 1 and "" or "s", ns.Money(earned)))
                if onDone then onDone() end
                return
            end
            -- Only sell if the slot still holds the same item.
            if ItemAt(item.bag, item.slot) == item.link then
                UseItem(item.bag, item.slot)
                sold, earned = sold + 1, earned + item.value
                ns.Count("junkSold")
                ns.Count("junkGold", item.value)
            end
        end
    end)
end

local function PersonalRepair(cost)
    if GetMoney() >= cost then
        RepairAllItems()
        ns.Count("repairs")
        ns.Count("repairGold", cost)
        ns.Print("Repaired everything for " .. ns.Money(cost) .. ".")
    else
        ns.Print(("Not enough gold to repair everything (%s needed)."):format(ns.Money(cost)), true)
    end
end

local function Repair()
    if not merchantOpen or not ns.db.autoRepair then return end
    if not (CanMerchantRepair and CanMerchantRepair()) then return end
    local cost, canRepair = GetRepairAllCost()
    if not canRepair or not cost or cost <= 0 then return end

    if ns.db.guildRepair and IsInGuild() and CanGuildBankRepair and CanGuildBankRepair() then
        RepairAllItems(true)
        C_Timer.After(0.5, function()
            local left, still = GetRepairAllCost()
            if still and left and left > 0 then
                ns.Count("guildRepairGold", cost - left)
                PersonalRepair(left) -- the guild couldn't cover it
            else
                ns.Count("repairs")
                ns.Count("guildRepairGold", cost)
                ns.Print("Repaired everything with guild funds (" .. ns.Money(cost) .. ").")
            end
        end)
        return
    end
    PersonalRepair(cost)
end

local function RepairThenRestock()
    Repair()
    if ns.Restock then ns.Restock() end
end

ns.On("MERCHANT_SHOW", function()
    merchantOpen, ns.merchantOpen = true, true
    if ns.Paused() then return end
    if ns.db.sellJunk then
        ns.SellJunk(false, RepairThenRestock) -- sell first, so the gold helps pay for the rest
    else
        RepairThenRestock()
    end
end)

ns.On("MERCHANT_CLOSED", function()
    merchantOpen, ns.merchantOpen = false, false
end)

---------------------------------------------------------------------------
-- Bag sorting
---------------------------------------------------------------------------
function ns.SortBags()
    if InCombatLockdown() then
        ns.Print("Can't sort bags during combat.", true)
        return
    end
    local sort = (C and C.SortBags) or SortBags
    if sort then
        sort()
        ns.Print("Sorting your bags.", true)
    else
        ns.Print("This version of the game has no built-in bag sorting.", true)
    end
end

---------------------------------------------------------------------------
-- Faster auto-loot
---------------------------------------------------------------------------
local GetCVarBoolCompat = (C_CVar and C_CVar.GetCVarBool) or GetCVarBool
local lastLoot = 0

ns.On("LOOT_READY", function(_, autoLoot)
    if not ns.db.fastLoot then return end
    if autoLoot == nil then
        autoLoot = GetCVarBoolCompat("autoLootDefault") ~= IsModifiedClick("AUTOLOOTTOGGLE")
    end
    if not autoLoot then return end
    local now = GetTime()
    if now - lastLoot < 0.3 then return end -- this event can fire twice per corpse
    lastLoot = now
    ns.Count("fastLooted", GetNumLootItems())
    for i = GetNumLootItems(), 1, -1 do
        LootSlot(i)
    end
end)

---------------------------------------------------------------------------
-- Nearly-full bag warning
---------------------------------------------------------------------------
local warned = false
local checkPending = false

local function CheckBags()
    checkPending = false
    if not ns.db.bagWarn then return end
    local free = ns.FreeSlots()
    if free <= ns.db.bagWarnAt then
        if not warned then
            warned = true
            ns.Notice(free == 0 and "Your bags are full!"
                or ("Bags almost full: %d free slot%s left."):format(free, free == 1 and "" or "s"))
        end
    else
        warned = false
    end
end

-- Switched back on: check now, and warn again if the bags are still nearly full.
ns.OnOptionChanged("bagWarn", function()
    warned = false
    CheckBags()
end)

if not ns.On("BAG_UPDATE_DELAYED", CheckBags) then
    -- Older clients: BAG_UPDATE fires in bursts, so check once per burst.
    ns.On("BAG_UPDATE", function()
        if checkPending then return end
        checkPending = true
        C_Timer.After(0.5, CheckBags)
    end)
end
