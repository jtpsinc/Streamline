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
local seller      -- the sale in progress, see ns.SellJunk
local guildRepair -- the timer checking what the guild paid for, while it runs
local SALE_WAIT = 3   -- seconds a sale may hold up repairs and restocking, or a busy item the sale
local LATE_WAIT = 30  -- seconds until a sale the vendor never confirmed is forgotten
local GOLD_WAIT = 0.5 -- seconds the Buyback tab gets to show a sale before gold alone is proof enough
local DATA_WAIT = 10  -- seconds the game gets to load an item's name, or what's on the Buyback tab

-- What was sold but isn't confirmed yet, oldest first, from any sale:
-- { sale, bag, slot, link, count, price, due, late, gone }
local sent = {}
local had = {} -- link -> how many your bags held before those

-- Items can leave your bags in other ways, so a sale only counts with proof from the vendor: a new entry
-- on the Buyback tab, or gold that nothing else explains. Each proof is good for one sale.
-- { money, gold = unexplained so far, entries = { [key] = new and not used yet },
--   owed = { [key] = counted because of its gold, entry still to come } }; nil while nothing is being sold
local proof
local tabRead  -- did the last look at the Buyback tab work? nil: this game version has none
local Watch    -- looks at the vendor's Buyback tab, further down

local function ProofKey(link, count) return ("%s x%d"):format(ns.ItemIDFromLink(link) or link, count) end

local function SeeGold()
    if not proof then return end
    local money = GetMoney()
    proof.gold = proof.gold + math.max(money - proof.money, 0)
    proof.money = money
end
ns.On("PLAYER_MONEY", SeeGold)

-- Something new on the tab, sold by Streamline or by you. Its price explains some of the gold.
local function SeeEntry(offer)
    if not proof then return end
    local key = ProofKey(offer.link, offer.count)
    if (proof.owed[key] or 0) > 0 then
        proof.owed[key] = proof.owed[key] - 1
    else
        proof.entries[key] = (proof.entries[key] or 0) + 1
        proof.gold = proof.gold - offer.price
    end
end

-- Use up a proof for this item, if there is one. left: it's gone from its slot and from your bags.
local function Proven(item, left, now)
    local key = ProofKey(item.link, item.count)
    if (proof.entries[key] or 0) > 0 then
        proof.entries[key] = proof.entries[key] - 1
        return true
    end
    if not left then return false end
    -- Gold alone has to do if the tab can't show it, such as when it's full of entries just like this one.
    -- While the tab is still loading, the gold may be from something else you sold.
    item.gone = item.gone or now
    local wait = tabRead and GOLD_WAIT or tabRead == false and DATA_WAIT or 0
    local value = item.price * item.count
    if now < item.gone + wait or proof.gold < value then return false end
    proof.gold = proof.gold - value
    proof.owed[key] = (proof.owed[key] or 0) + 1
    return true
end

-- link -> how many are in your bags
local function BagTotals()
    local totals = {}
    for bag = 0, NUM_BAGS do
        for slot = 1, (GetNumSlots(bag) or 0) do
            local link, _, count = ItemAt(bag, slot)
            if link then totals[link] = (totals[link] or 0) + (count or 1) end
        end
    end
    return totals
end

local function CountSales()
    if #sent == 0 then return end
    SeeGold()
    Watch()
    local now, totals = GetTime(), BagTotals()
    local sold, lateItems, lateGold = {}, 0, 0
    -- What has left its slot goes first. The rest only counts if the tab says so, in case something
    -- just like it was put in its place.
    for _, leftSlot in ipairs({ true, false }) do
        for _, item in ipairs(sent) do
            local link, _, count = ItemAt(item.bag, item.slot)
            if not sold[item] and (link ~= item.link or count ~= item.count) == leftSlot then
                local fewer = had[item.link] - (totals[item.link] or 0) >= item.count
                if (leftSlot or fewer) and Proven(item, leftSlot and fewer, now) then
                    local sale, value = item.sale, item.price * item.count
                    sold[item] = true
                    had[item.link] = had[item.link] - item.count
                    sale.sold, sale.earned = sale.sold + 1, sale.earned + value
                    if sale.finished then lateItems, lateGold = lateItems + 1, lateGold + value end
                    ns.Count("junkSold")
                    ns.Count("junkGold", value)
                end
            end
        end
    end
    for i = #sent, 1, -1 do
        if sold[sent[i]] or now >= sent[i].late then table.remove(sent, i) end
    end
    if lateItems > 0 then
        ns.Print(("The vendor took its time, but %d more junk item%s sold for %s."):format(
            lateItems, lateItems == 1 and "" or "s", ns.Money(lateGold)))
    end
end

local function FindSent(bag, slot)
    for i, item in ipairs(sent) do if item.bag == bag and item.slot == slot then return i, item end end
end

-- Refused, and now you're selling or using it yourself: that won't be Streamline's sale.
if hooksecurefunc and C and C.UseContainerItem then
    hooksecurefunc(C, "UseContainerItem", function(bag, slot)
        local i, item = FindSent(bag, slot)
        if item and GetTime() >= item.due then
            table.remove(sent, i)
            had[item.link] = had[item.link] - item.count
        end
    end)
end

-- Sell the next few, if they're still there. What's in the slot now is what counts, not what was there
-- when the vendor opened.
local function SellSome(sale)
    local now, totals, sold, i = GetTime(), BagTotals(), 0, 1
    while sold < 6 and sale.queue[i] do
        local item = sale.queue[i]
        local link, _, count, _, locked = ItemAt(item.bag, item.slot)
        item.giveUp = item.giveUp or now + SALE_WAIT
        if link == item.link and locked and now < item.giveUp then
            i = i + 1 -- the game is busy with it, so try again next time
        else
            table.remove(sale.queue, i)
            if link == item.link and not locked then
                if not proof then
                    Watch() -- what's on the tab now is no proof
                    proof = { money = GetMoney(), gold = 0, entries = {}, owed = {} }
                end
                -- Still here from an earlier try, so that one wasn't taken.
                local before = FindSent(item.bag, item.slot)
                if before then table.remove(sent, before) end
                local onItsWay = false
                for _, other in ipairs(sent) do onItsWay = onItsWay or other.link == link end
                if not onItsWay then had[link] = totals[link] end

                item.sale, item.count, item.due, item.late = sale, count or 1, now + SALE_WAIT, now + LATE_WAIT
                table.insert(sent, item)
                UseItem(item.bag, item.slot)
                sold = sold + 1
            end
        end
    end
end

-- unconfirmed: how many may still turn out to be sold
local function FinishSale(sale, unconfirmed)
    sale.finished = true
    if seller == sale then seller = nil end
    local missed = sale.total - sale.sold - unconfirmed
    if sale.stopped and sale.sold < sale.total then
        ns.Print(("Stopped selling because %s (%d of %d sold, %s)."):format(
            sale.stopped, sale.sold, sale.total, ns.Money(sale.earned)), true)
    elseif sale.sold == 0 then
        ns.Print(unconfirmed > 0 and "The vendor hasn't taken your junk yet." or "None of your junk was sold.", true)
    else
        ns.Print(("Sold %d junk item%s for %s.%s%s"):format(sale.sold, sale.sold == 1 and "" or "s", ns.Money(sale.earned),
            unconfirmed > 0 and (" %d not confirmed yet."):format(unconfirmed) or "",
            missed > 0 and (" %d didn't sell."):format(missed) or ""))
    end
    -- Repairs and restocking have their own switches, so they go ahead, but only at the same vendor.
    if sale.onDone and sale.visit == ns.merchantVisit then sale.onDone() end
end

-- The sale is finished after SALE_WAIT at the latest. Its timer goes on while something may still be confirmed.
local function SaleTick(sale)
    CountSales()
    if not sale.stopped then SellSome(sale) end
    local unconfirmed, hold = 0, false
    for _, item in ipairs(sent) do
        if item.sale == sale then
            unconfirmed = unconfirmed + 1
            hold = hold or GetTime() < item.due
        end
    end
    if not sale.finished and not hold and (sale.stopped or #sale.queue == 0) then FinishSale(sale, unconfirmed) end
    if sale.finished and unconfirmed == 0 then
        sale.timer:Cancel()
        if #sent == 0 and not seller then proof = nil end
    end
end

-- Nothing more is sold. What's already on its way to the vendor still gets counted.
local function StopSelling(why)
    local sale = seller
    seller = nil
    sale.stopped = why
    SaleTick(sale)
end

-- Turned off part-way through an automatic sale. One you asked for with /sl sell carries on.
ns.OnOptionChanged("sellJunk", function()
    if seller and not seller.manual and not ns.db.sellJunk then StopSelling("you turned it off") end
end)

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
            local link, quality, _, noValue, locked = ItemAt(bag, slot)
            if link and not locked and not noValue then
                if quality == nil or quality < 0 then quality = select(3, ns.GetItemInfo(link)) end
                local price = ns.SellPrice(link)
                if quality == POOR and price > 0
                    and not (ns.db.sellProtect and ns.QuestsNeeding and ns.QuestsNeeding(ns.GetItemInfo(link))) then
                    queue[#queue + 1] = { bag = bag, slot = slot, link = link, price = price }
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
    local sale = { manual = manual, visit = ns.merchantVisit, onDone = onDone, queue = queue, total = #queue,
        sold = 0, earned = 0 }
    seller = sale
    sale.timer = C_Timer.NewTicker(0.2, function() SaleTick(sale) end)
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
    if seller then StopSelling("the vendor closed") end
    if guildRepair then
        CancelGuildRepair()
        ns.Print("The vendor closed before the guild repair was confirmed. Your own gold wasn't used.")
    end
end

---------------------------------------------------------------------------
-- Selling something a quest still needs: say so while the vendor will still give it back
---------------------------------------------------------------------------
local ItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local BAGS_WAIT = 4    -- seconds your bags get to catch up with a sale

local BUYBACK_WAIT = 5 -- seconds to see something you bought back arrive

-- The vendor's Buyback tab when last seen complete, in its order: { { link, count, price, index, twin } }.
-- One sale keeps the same table for as long as it's there; index is nil once it's gone. twin: there has
-- been another one exactly like it, so nobody can tell them apart. Link, count or price can be nil for
-- what was there when the vendor opened, if the game hadn't loaded it yet.
local onTab
local tabUntil         -- while the game can't say everything about the tab: when to stop trying
local unsure = {}      -- sales that could leave a quest short, see Track
local buying           -- what you're buying back: { offer, had, due }
local watcher          -- the timer that looks again while any of those is waiting

local function ItemKey(link) return ns.ItemIDFromLink(link) or link end
local function InBags(offer) return ItemCount and ItemCount(ItemKey(offer.link)) or 0 end

-- The name inside a link can load later than the rest of it, so compare links without it.
local function ItemString(link) return link and (link:match("item:[%-%d:]+") or link) end

-- Could these be the same entry? What isn't known yet could be anything.
local function Fits(a, b)
    return (not a.link or not b.link or ItemString(a.link) == ItemString(b.link))
        and (not a.count or not b.count or a.count == b.count) and (not a.price or not b.price or a.price == b.price)
end

-- Keep an eye on a new sale until it's clear whether a quest is short.
-- final: what your bags should hold once all sales of it so far are through
-- later: how many more of the same item were sold after it, which isn't this sale's doing
local function Track(offer)
    local now, item = GetTime(), ItemKey(offer.link)
    local have = InBags(offer)
    local sale = { offer = offer, item = item, visit = visits, later = 0, seen = have, final = have - offer.count,
        due = now + BAGS_WAIT, dataDue = now + DATA_WAIT }
    for _, other in ipairs(unsure) do
        if other.item == item then
            other.later, other.final = other.later + offer.count, other.final - offer.count
            sale.final = sale.final - other.offer.count
        end
    end
    unsure[#unsure + 1] = sale
end

-- Look at the tab again and note what's new. opening: everything there is from before this visit.
-- Returns false if the game can't say everything about it right now, and nil if it has no such tab.
local function ReadTab(opening)
    if not (GetNumBuybackItems and GetBuybackItemLink and GetBuybackItemInfo) then return nil end
    local now, complete = {}, true
    for i = 1, (GetNumBuybackItems() or 0) do
        local link = GetBuybackItemLink(i)
        local _, _, price, count = GetBuybackItemInfo(i)
        now[i] = { link = link, count = count, price = price }
        complete = complete and link and price and count and true or false
    end
    if not complete and not opening then return false end -- compare once it's all there

    local before, new = onTab or {}, {}
    for _, offer in ipairs(before) do offer.index = nil end
    if onTab and not opening then
        -- New sales go at the end and the rest keep their order, which tells old ones from new ones.
        local from = 1
        for i, offer in ipairs(now) do
            local same
            for j = from, #before do
                if Fits(before[j], offer) then same, from = before[j], j + 1 break end
            end
            if same then
                same.link, same.count, same.price = offer.link, offer.count, offer.price
                now[i] = same
            else
                new[#new + 1] = offer
            end
        end
    end
    local seen = {}
    for i, offer in ipairs(now) do
        offer.index = i
        if offer.link and offer.count and offer.price then
            local key = ("%s %d %d"):format(ItemString(offer.link), offer.count, offer.price)
            local twin = seen[key]
            if twin then offer.twin, twin.twin = true, true else seen[key] = offer end
        end
    end
    onTab = now
    for _, offer in ipairs(new) do
        SeeEntry(offer)
        if ns.db.sellProtect and ns.QuestsNeeding then Track(offer) end
    end
    return complete
end

-- nil while the game hasn't loaded it. Asking makes it load.
local function ItemName(link)
    local name = ns.GetItemInfo(link) or link:match("|h%[(.-)%]|h")
    return name ~= "" and name or nil
end

local function Warn(sale, short)
    local offer = sale.offer
    local back = "It's on the vendor's Buyback tab."
    if offer.index and not offer.twin and sale.visit == ns.merchantVisit then
        back = ns.Link("buyback", ns.NewTicket({ offer = offer, visit = sale.visit }), "Buy it back")
            .. " for " .. ns.Money(offer.price) .. "."
    end
    ns.Print(("You sold %s%s, but %s still need%s it. %s"):format(offer.link, offer.count > 1 and (" x" .. offer.count) or "",
        table.concat(short, " and "), #short == 1 and "s" or "", back), true)
    ns.ScreenText(("You sold %s, but a quest still needs it"):format(ItemName(offer.link) or "something"))
    ns.Sound("IG_QUEST_LOG_ABANDON_QUEST", "IG_MAINMENU_OPEN")
end

-- Warns if this sale leaves any quest short; selling what you have to spare is fine. Returns true once
-- that's settled. Your bags can change a moment later than the vendor's list, and in steps, so having
-- enough proves nothing until the whole sale is through.
local function Settled(sale)
    if not ns.db.sellProtect then return true end
    local name = ItemName(sale.offer.link)
    local quests, loading = ns.QuestsNeeding(name)
    local have, short = InBags(sale.offer), {}
    for _, q in ipairs(quests or {}) do
        -- The count alone isn't enough: a sale that leaves plenty isn't to blame for the next one.
        if math.max(have, sale.final) + sale.later < q.needs then
            short[#short + 1] = ns.Link("quest", q.id, q.title, "ffd200")
        end
    end
    -- It just went down by something else than this sale: either there's more to come, or another sale is
    -- about to show up on the tab. Look once more before blaming this one.
    local dropped = have < sale.seen and have ~= sale.final
    sale.seen = have
    if #short > 0 and dropped then return false end
    if #short > 0 then
        Warn(sale, short)
        return true
    end
    if not name or loading then return GetTime() >= sale.dataDue end
    return not quests or have <= sale.final or GetTime() >= sale.due
end

-- Only say it's bought back once it has left the vendor and is in your bags.
local function CheckBuying()
    local offer = buying.offer
    if not offer.index and InBags(offer) >= buying.had + offer.count then
        buying = nil
        ns.Print(("Bought back %s for %s."):format(offer.link, ns.Money(offer.price)), true)
    elseif GetTime() >= buying.due then
        buying = nil
        ns.Print(("Couldn't confirm that %s came back. Check your bags and the vendor's Buyback tab."):format(offer.link), true)
    end
end

local function StillLoading() return tabUntil and GetTime() < tabUntil and true or false end

Watch = function()
    if not (ns.merchantVisit or buying or #unsure > 0 or #sent > 0 or StillLoading()) then return end
    tabRead = ReadTab()
    if tabRead == false then tabUntil = tabUntil or GetTime() + DATA_WAIT else tabUntil = nil end
    local sales = unsure
    unsure = {}
    for _, sale in ipairs(sales) do if not Settled(sale) then unsure[#unsure + 1] = sale end end
    if buying then CheckBuying() end

    local waiting = buying or #unsure > 0 or StillLoading()
    if waiting and not watcher then
        watcher = C_Timer.NewTicker(0.3, function() xpcall(Watch, geterrorhandler()) end)
    elseif watcher and not waiting then
        watcher:Cancel()
        watcher = nil
    end
end

local function SomethingChanged()
    if ns.merchantVisit then tabUntil = nil end -- worth trying for a while again
    Watch()
end
ns.On("MERCHANT_UPDATE", SomethingChanged)
ns.On("BAG_UPDATE_DELAYED", SomethingChanged)
ns.On("GET_ITEM_INFO_RECEIVED", function()
    if #unsure > 0 or StillLoading() then Watch() end
end)

-- Each link buys back one particular sale, at the price it showed. If that's no longer certain it buys
-- nothing and leaves it to you.
ns.OnLink("buyback", function(what)
    local ticket = ns.Ticket(what)
    local offer = ticket and ticket.offer
    local problem
    if not offer then
        problem = "That link is from before the game last loaded. Look on a vendor's Buyback tab."
    elseif ticket.visit ~= ns.merchantVisit then
        problem = "That link was for an earlier vendor visit. Look on a vendor's Buyback tab."
    elseif buying then
        problem = "One moment, still buying something back."
    elseif not BuybackItem or not ReadTab() then
        problem = "Can't read the vendor's Buyback tab right now. Buy it back there."
    elseif not offer.index then
        problem = "The vendor doesn't have that one anymore."
    elseif offer.twin then
        problem = "You've sold more than one just like that, so this link can't tell which. Pick it on the Buyback tab."
    elseif offer.price > GetMoney() then
        problem = ("You need %s to buy it back."):format(ns.Money(offer.price))
    end
    if problem then
        ns.Print(problem, true)
    else
        buying = { offer = offer, had = InBags(offer), due = GetTime() + BUYBACK_WAIT }
        BuybackItem(offer.index)
    end
    Watch()
end)

ns.On("MERCHANT_SHOW", function()
    EndVisit() -- in case the last vendor went away without saying so
    ReadTab(true)
    visits = visits + 1
    ns.merchantVisit = visits
    SomethingChanged()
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
