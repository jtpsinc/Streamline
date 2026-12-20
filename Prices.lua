-- Streamline: auction price memory. Records the lowest buyout per item while you browse the auction
-- house, then shows it in item tooltips and in loot advice. Saved per realm in StreamlinePricesDB.
local _, ns = ...

-- This realm's prices. Returns nil until the realm name is known (shortly after login).
local function DB(create)
    local realm = ns.RealmKey and ns.RealmKey()
    if not realm then return nil end
    StreamlinePricesDB = StreamlinePricesDB or {}
    if create and not StreamlinePricesDB[realm] then StreamlinePricesDB[realm] = {} end
    return StreamlinePricesDB[realm]
end

local function Record(itemID, unitPrice)
    if not ns.db.auctionPrices or not itemID or not unitPrice or unitPrice <= 0 then return end
    local db = DB(true)
    if db then db[itemID] = { p = math.floor(unitPrice), t = time() } end
end

-- Last seen lowest price for one item, and when it was seen.
function ns.AuctionPrice(itemID)
    local db = itemID and DB()
    local e = db and db[itemID]
    if e then return e.p, e.t end
end

-- Newer auction house
ns.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
    if not (C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return end
    pcall(function()
        for _, r in ipairs(C_AuctionHouse.GetBrowseResults() or {}) do
            Record(r.itemKey and r.itemKey.itemID, r.minPrice)
        end
    end)
end)

ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, itemID)
    if not (C_AuctionHouse and C_AuctionHouse.GetCommoditySearchResultInfo) then return end
    pcall(function()
        local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, 1)
        Record(itemID, r and r.unitPrice)
    end)
end)

-- Older auction house: each search page lists auctions; keep the cheapest per item.
ns.On("AUCTION_ITEM_LIST_UPDATE", function()
    if not (GetNumAuctionItems and GetAuctionItemInfo) then return end
    pcall(function()
        local cheapest = {}
        for i = 1, (GetNumAuctionItems("list") or 0) do
            local info = { GetAuctionItemInfo("list", i) }
            local count, buyout, itemID = info[3], info[10], info[17]
            if itemID and buyout and buyout > 0 and count and count > 0 then
                local each = buyout / count
                if not cheapest[itemID] or each < cheapest[itemID] then cheapest[itemID] = each end
            end
        end
        for itemID, each in pairs(cheapest) do Record(itemID, each) end
    end)
end)

ns.OnItemTooltip(function(tooltip, itemID)
    if not ns.db.auctionPrices then return end
    local price, seen = ns.AuctionPrice(itemID)
    if price then
        tooltip:AddDoubleLine(("Auction price (seen %s)"):format(ns.Ago(seen)), ns.Money(price) .. " each",
            1, 0.82, 0, 1, 1, 1)
    end
end)
