-- Streamline: auto-restock. Keeps chosen items (food, water, ammo, reagents...) topped up to an
-- amount you set, whenever you visit a vendor that sells them. The list is per character.
--   /sl restock add [item link or name or ID] 20
--   /sl restock remove [item]
--   /sl restock list
local _, ns = ...

local GetItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local function Wants()
    StreamlineCharDB = StreamlineCharDB or {}
    StreamlineCharDB.restock = StreamlineCharDB.restock or {}
    return StreamlineCharDB.restock
end

local function ItemLabel(id)
    local _, link = ns.GetItemInfo(id)
    return link or ("item " .. id)
end

local function MerchantItemID(i)
    if GetMerchantItemID then
        local id = GetMerchantItemID(i)
        if id then return id end
    end
    local link = GetMerchantItemLink(i)
    return link and tonumber(link:match("item:(%d+)"))
end

-- price (per purchase), how many items one purchase gives, how many purchases are left (-1 = unlimited)
local function MerchantInfo(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(i)
        if info then return info.price, info.stackCount, info.numAvailable end
    end
    local _, _, price, quantity, numAvailable = GetMerchantItemInfo(i)
    return price, quantity, numAvailable
end

-- For the options: true when there's nothing on this character's list.
function ns.RestockEmpty() return next(Wants()) == nil end

function ns.Restock()
    if not ns.db.restock or not ns.merchantOpen then return end
    local wants = Wants()
    if not next(wants) then return end

    local bought, spent, short = {}, 0, {}
    for i = 1, (GetMerchantNumItems() or 0) do
        local id = MerchantItemID(i)
        local target = id and wants[id]
        local usesTokens = GetMerchantItemCostInfo and (GetMerchantItemCostInfo(i) or 0) > 0
        if target and not usesTokens then
            local need = target - (GetItemCount(id) or 0)
            if need > 0 then
                local price, perBuy, available = MerchantInfo(i)
                price, perBuy = price or 0, math.max(perBuy or 1, 1)
                local buys = math.ceil(need / perBuy)
                if available and available >= 0 then buys = math.min(buys, available) end
                local wanted = buys
                if price > 0 then buys = math.min(buys, math.floor((GetMoney() - spent) / price)) end

                if buys > 0 then
                    if perBuy == 1 then
                        local maxStack = math.max(GetMerchantItemMaxStack and GetMerchantItemMaxStack(i) or 1, 1)
                        local left = buys
                        while left > 0 do
                            local n = math.min(left, maxStack)
                            BuyMerchantItem(i, n)
                            left = left - n
                        end
                    else
                        for _ = 1, buys do BuyMerchantItem(i) end -- each purchase is a bundle of perBuy
                    end
                    spent = spent + buys * price
                    bought[#bought + 1] = ("%dx %s"):format(buys * perBuy, ItemLabel(id))
                    ns.Count("restocked", buys * perBuy)
                    ns.Count("restockGold", buys * price)
                end
                if buys < wanted then short[#short + 1] = ItemLabel(id) end
            end
        end
    end

    if #bought > 0 then
        ns.Print(("Restocked %s for %s."):format(table.concat(bought, ", "), ns.Money(spent)))
    end
    if #short > 0 then
        ns.Print("Couldn't fully restock " .. table.concat(short, ", ")
            .. " (not enough gold, or the vendor ran out).", true)
    end
end

-- Find an item ID in "[link] 20", "12345 20" or "Item Name 20". Returns id, count (count may be nil).
local function ParseItemAndCount(text)
    text = text or ""
    local id = tonumber(text:match("item:(%d+)"))
    if id then return id, tonumber(text:match("|h|r%s*(%d+)%s*$")) end
    local num, count = text:match("^(%d+)%s*(%d*)%s*$")
    if num then return tonumber(num), tonumber(count) end
    local name, n = text:match("^(.-)%s+(%d+)%s*$")
    if not name then name = text end
    if name ~= "" and GetItemInfoInstant then
        local found = GetItemInfoInstant(name)
        if found then return found, tonumber(n) end
    end
    return nil
end

function ns.RestockCommand(rest)
    local sub, args = (rest or ""):match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()
    local wants = Wants()

    if sub == "add" or sub == "set" then
        local id, count = ParseItemAndCount(args)
        if not id or not count then
            ns.Print("Usage: /sl restock add [item] 20. Shift-click an item to put its link in chat.", true)
            return
        end
        if count <= 0 then
            wants[id] = nil
            ns.Print("Stopped restocking " .. ItemLabel(id) .. ".", true)
        else
            wants[id] = math.min(count, 1000)
            ns.Print(("Will keep %d of %s in your bags when a vendor sells it."):format(wants[id], ItemLabel(id)), true)
        end
    elseif sub == "remove" or sub == "delete" then
        local id = ParseItemAndCount(args)
        if id and wants[id] then
            wants[id] = nil
            ns.Print("Stopped restocking " .. ItemLabel(id) .. ".", true)
        else
            ns.Print("That item isn't on your restock list. Type /sl restock list to see it.", true)
        end
    elseif sub == "list" or sub == "" then
        if not next(wants) then
            ns.Print("Your restock list is empty. Add something with /sl restock add [item] 20", true)
            return
        end
        ns.Print("restock list for this character:", true)
        for id, count in pairs(wants) do
            DEFAULT_CHAT_FRAME:AddMessage(("   %s: keep %d (you have %d)"):format(
                ItemLabel(id), count, GetItemCount(id) or 0))
        end
        if not ns.db.restock then
            DEFAULT_CHAT_FRAME:AddMessage("   Restocking is turned off in the options.")
        end
    else
        ns.Print("Usage: /sl restock add [item] 20, /sl restock remove [item], /sl restock list", true)
    end
end
