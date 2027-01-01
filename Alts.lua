-- Streamline: alt tracker. Remembers each character's bags, bank and gold, then shows in item
-- tooltips how many each of your characters has. Bank contents update when you open the bank.
-- Saved account-wide in StreamlineAltsDB[realm][character].
local _, ns = ...

local C = C_Container
local GetNumSlots = (C and C.GetContainerNumSlots) or GetContainerNumSlots

local realm, me, data
local bankOpen = false
local bagsPending, bankPending = false, false

local function LastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

-- Every container ID that might be part of the bank in this game version.
local function BankContainers()
    local list, seen = {}, {}
    local function add(id)
        if id and not seen[id] then seen[id] = true; list[#list + 1] = id end
    end
    add(BANK_CONTAINER or -1)
    local first = LastBag() + 1
    for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do add(bag) end
    if REAGENTBANK_CONTAINER then add(REAGENTBANK_CONTAINER) end
    if Enum and Enum.BagIndex then
        for name, id in pairs(Enum.BagIndex) do
            if type(name) == "string" and name:find("^CharacterBankTab") then add(id) end
        end
    end
    return list
end

local function CountContainers(bags)
    local counts = {}
    for _, bag in ipairs(bags) do
        for slot = 1, (GetNumSlots(bag) or 0) do
            local link, _, count = ns.ItemAt(bag, slot)
            local id = link and tonumber(link:match("item:(%d+)"))
            if id then counts[id] = (counts[id] or 0) + (count or 1) end
        end
    end
    return counts
end

local function ScanBags()
    bagsPending = false
    if not data or not ns.db.trackAlts then return end
    local bags = {}
    for bag = 0, LastBag() do bags[#bags + 1] = bag end
    data.bags = CountContainers(bags)
    data.gold = GetMoney()
    data.level = UnitLevel("player")
    data.updated = time()
end

local function ScanBank()
    bankPending = false
    if not data or not bankOpen or not ns.db.trackAlts then return end
    data.bank = CountContainers(BankContainers())
end

local function Later(which)
    if which == "bags" then
        if bagsPending then return end
        bagsPending = true
        C_Timer.After(1, ScanBags)
    else
        if bankPending then return end
        bankPending = true
        C_Timer.After(0.5, ScanBank)
    end
end

-- Switched back on: record this character now instead of waiting for the next change.
ns.OnOptionChanged("trackAlts", function()
    if ns.db.trackAlts then
        Later("bags")
        if bankOpen then Later("bank") end
    end
end)

ns.On("PLAYER_ENTERING_WORLD", function()
    if data then return end
    StreamlineAltsDB = StreamlineAltsDB or {}
    me = UnitName("player")
    realm = GetRealmName()
    if not realm or realm == "" then realm = GetNormalizedRealmName and GetNormalizedRealmName() end
    if not realm or realm == "" then realm = select(2, UnitFullName("player")) end
    if not realm or realm == "" then realm = "Your realm" end
    if not me then return end
    -- 1.3.0 could save characters under a blank realm name; move them over.
    local blank = StreamlineAltsDB[""]
    if blank and realm ~= "" then
        StreamlineAltsDB[realm] = StreamlineAltsDB[realm] or {}
        for name, c in pairs(blank) do
            if not StreamlineAltsDB[realm][name] then StreamlineAltsDB[realm][name] = c end
        end
        StreamlineAltsDB[""] = nil
    end
    StreamlineAltsDB[realm] = StreamlineAltsDB[realm] or {}
    data = StreamlineAltsDB[realm][me] or {}
    StreamlineAltsDB[realm][me] = data
    data.class = select(2, UnitClass("player"))
    ScanBags()
end)

ns.On("BAG_UPDATE_DELAYED", function()
    Later("bags")
    if bankOpen then Later("bank") end
end)
ns.On("PLAYER_MONEY", function() Later("bags") end)
ns.On("PLAYER_LEVEL_UP", function() Later("bags") end)
-- No scan at logout: by then the game has already emptied your bag and gold data.
ns.On("BANKFRAME_OPENED", function() bankOpen = true; Later("bank") end)
ns.On("BANKFRAME_CLOSED", function() bankOpen = false end)
ns.On("PLAYERBANKSLOTS_CHANGED", function() if bankOpen then Later("bank") end end)

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------
local function Colored(name, class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and c.colorStr then return "|c" .. c.colorStr .. name .. "|r" end
    return name
end

local function AddLines(tooltip, itemID)
    if not ns.db or not ns.db.altTooltip or not itemID or not realm then return end
    local chars = StreamlineAltsDB and StreamlineAltsDB[realm]
    if not chars then return end

    local rows, total = {}, 0
    for name, c in pairs(chars) do
        local bags = c.bags and c.bags[itemID] or 0
        local bank = c.bank and c.bank[itemID] or 0
        if bags + bank > 0 then
            total = total + bags + bank
            rows[#rows + 1] = { name = name, class = c.class, bags = bags, bank = bank }
        end
    end
    if #rows == 0 then return end
    table.sort(rows, function(a, b) return a.bags + a.bank > b.bags + b.bank end)

    for _, r in ipairs(rows) do
        local where
        if r.bags > 0 and r.bank > 0 then
            where = ("%d (bags %d, bank %d)"):format(r.bags + r.bank, r.bags, r.bank)
        elseif r.bank > 0 then
            where = ("%d (bank)"):format(r.bank)
        else
            where = ("%d (bags)"):format(r.bags)
        end
        tooltip:AddDoubleLine(Colored(r.name, r.class) .. (r.name == me and " (you)" or ""), where,
            1, 1, 1, 0.8, 0.8, 0.8)
    end
    if #rows > 1 then
        tooltip:AddDoubleLine("All characters", tostring(total), 1, 0.82, 0, 1, 0.82, 0)
    end
end

ns.OnItemTooltip(AddLines)

-- For other features: this realm's key, and how many of an item your other characters have.
function ns.RealmKey() return realm end

function ns.AltCount(itemID)
    local chars = realm and StreamlineAltsDB and StreamlineAltsDB[realm]
    if not chars or not itemID then return 0 end
    local total = 0
    for name, c in pairs(chars) do
        if name ~= me then
            total = total + (c.bags and c.bags[itemID] or 0) + (c.bank and c.bank[itemID] or 0)
        end
    end
    return total
end

---------------------------------------------------------------------------
-- /sl alts
---------------------------------------------------------------------------
local function Ago(t)
    if not t then return "never" end
    local s = time() - t
    if s < 3600 then return "just now" end
    if s < 86400 then return ("%d hours ago"):format(math.floor(s / 3600)) end
    return ("%d days ago"):format(math.floor(s / 86400))
end

function ns.AltsCommand(rest)
    local sub, arg = (rest or ""):match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()
    local chars = realm and StreamlineAltsDB and StreamlineAltsDB[realm]
    if not chars then
        ns.Print("No characters recorded yet.", true)
        return
    end

    if sub == "forget" then
        local name = arg ~= "" and (arg:sub(1, 1):upper() .. arg:sub(2):lower())
        if not name or not chars[name] then
            ns.Print("Usage: /sl alts forget <character name>", true)
        elseif name == me then
            ns.Print("You can't forget the character you're playing.", true)
        else
            chars[name] = nil
            ns.Print(name .. " was removed from the alt tracker.", true)
        end
        return
    end

    local list, total = {}, 0
    for name, c in pairs(chars) do
        list[#list + 1] = { name = name, c = c }
        total = total + (c.gold or 0)
    end
    table.sort(list, function(a, b) return (a.c.gold or 0) > (b.c.gold or 0) end)
    ns.Print(("characters on %s (log in to each one once to add it):"):format(realm), true)
    for _, e in ipairs(list) do
        local className = e.c.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.c.class]
            or e.c.class or "?"
        ns.Line(("   %s, level %s %s: %s  (updated %s)%s"):format(
            Colored(e.name, e.c.class), e.c.level or "?", className, ns.Money(e.c.gold or 0),
            e.name == me and "now" or Ago(e.c.updated),
            ns.InWindow() and e.name ~= me and ("  " .. ns.Link("forget", e.name, "Remove", "ff5555")) or ""))
    end
    ns.Line("   Total gold: " .. ns.Money(total))
end

ns.OnLink("forget", function(name)
    ns.Print(("Stop tracking %s? %s"):format(name, ns.Link("forgetyes", name, "Yes, remove", "ff5555")), true)
end)
ns.OnLink("forgetyes", function(name)
    ns.AltsCommand("forget " .. name)
    return true
end)
