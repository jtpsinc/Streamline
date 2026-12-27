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
-- Vendor: sell junk, then repair, then restock.
-- All of it belongs to one visit. When the vendor closes, or the feature is turned off, anything
-- still waiting is cancelled, so it can't carry on at the next vendor.
---------------------------------------------------------------------------
local visits = 0  -- ns.merchantVisit is this visit's number, or nil while no vendor is open
local seller      -- the sale in progress: { timer, manual, total, sold, earned, onDone }
local guildRepair -- the timer checking what the guild paid for, while it runs

local function StopSelling()
    local sale = seller
    seller = nil
    if sale then sale.timer:Cancel() end
    return sale
end

local function AbandonSale(why)
    local sale = StopSelling()
    ns.Print(("Stopped selling because %s (%d of %d sold, %s)."):format(
        why, sale.sold, sale.total, ns.Money(sale.earned)), true)
    return sale
end

-- Turned off part-way through an automatic sale. One you asked for with /sl sell carries on.
local function StopAutoSale()
    if not seller or seller.manual or ns.db.sellJunk then return end
    local sale = AbandonSale("you turned it off")
    if sale.onDone then sale.onDone() end -- repairs and restocking have their own switches
end

ns.OnOptionChanged("sellJunk", StopAutoSale)

function ns.SellJunk(manual, onDone)
    if seller then
        if manual then seller.manual = true end -- you've asked for this sale now, so let it finish
        return
    end
    if not ns.merchantVisit then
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
    local index = 0
    local sale = { manual = manual, total = #queue, sold = 0, earned = 0, onDone = onDone }
    seller = sale
    sale.timer = C_Timer.NewTicker(0.2, function()
        if not (sale.manual or ns.db.sellJunk) then return StopAutoSale() end
        for _ = 1, 6 do
            index = index + 1
            local item = queue[index]
            if not item then
                StopSelling()
                ns.Print(("Sold %d junk item%s for %s."):format(
                    sale.sold, sale.sold == 1 and "" or "s", ns.Money(sale.earned)))
                if onDone then onDone() end
                return
            end
            -- Only sell if the slot still holds the same item.
            if ItemAt(item.bag, item.slot) == item.link then
                UseItem(item.bag, item.slot)
                sale.sold, sale.earned = sale.sold + 1, sale.earned + item.value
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

local function CancelGuildRepair()
    if guildRepair then guildRepair:Cancel() end
    guildRepair = nil
end

-- Turned off while waiting for the guild: never fall back to your own gold.
ns.OnOptionChanged("autoRepair", function()
    if not ns.db.autoRepair then CancelGuildRepair() end
end)

local function CanRepairHere() return CanMerchantRepair and CanMerchantRepair() end

local function Repair()
    if guildRepair or not ns.merchantVisit or not ns.db.autoRepair or not CanRepairHere() then return end
    local cost, canRepair = GetRepairAllCost()
    if not canRepair or not cost or cost <= 0 then return end

    if ns.db.guildRepair and IsInGuild() and CanGuildBankRepair and CanGuildBankRepair() then
        RepairAllItems(true)
        -- The bill can take a moment to clear, so look three times before using your own gold.
        local looks = 0
        guildRepair = C_Timer.NewTicker(0.5, function()
            if not ns.db.autoRepair or not CanRepairHere() then return CancelGuildRepair() end
            looks = looks + 1
            local left, still = GetRepairAllCost()
            left = still and left or 0
            if left > 0 and looks < 3 then return end
            CancelGuildRepair()
            ns.Count("guildRepairGold", math.max(cost - left, 0))
            if left > 0 then
                PersonalRepair(left) -- the guild couldn't cover it
            else
                ns.Count("repairs")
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

local function EndVisit()
    ns.merchantVisit = nil
    if seller then AbandonSale("the vendor closed") end
    if guildRepair then
        CancelGuildRepair()
        ns.Print("The vendor closed before the guild repair was confirmed. Your own gold wasn't used.")
    end
end

ns.On("MERCHANT_SHOW", function()
    EndVisit() -- in case the last vendor went away without saying so
    visits = visits + 1
    ns.merchantVisit = visits
    if ns.Paused() then return end
    if ns.db.sellJunk then
        ns.SellJunk(false, RepairThenRestock) -- sell first, so the gold helps pay for the rest
    else
        RepairThenRestock()
    end
end)

ns.On("MERCHANT_CLOSED", EndVisit)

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
