-- Regression tests for the issues found in the two reviews of 1.15.0, and for what 1.16.0 added. No game
-- needed: run from the addon's folder with    lua5.1 tests/regressions.lua
-- Each test starts a fresh simulated game. Selling and buying back take a moment there, as they do
-- with a real server, and can be refused. Don't put this file in Streamline.toc.
local MODULES = { "Core", "Report", "Performance", "Metrics", "Recap", "QuestGuide", "Dungeon", "GroupQuests", "Loot",
    "Gathering", "Inventory", "Upgrades", "Restock", "Alts", "Trainer", "Talents", "Supplies", "Navigation", "Corpse", "Services",
    "Hearth", "Notes", "Options", "Tools" }

---------------------------------------------------------------------------
-- The simulated game
---------------------------------------------------------------------------
local function Frame(w, kind, name, parent)
    local f = { kind = kind, name = name, parent = parent, shown = true, scripts = {},
        Text = false, TitleText = false, CloseButton = false, ScrollBar = false }
    function f:SetScript(event, fn) self.scripts[event] = fn end
    function f:GetScript(event) return self.scripts[event] end
    function f:Show()
        local was = self.shown
        self.shown = true
        if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function f:Hide() self.shown = false end
    function f:SetShown(on) if on then self:Show() else self:Hide() end end
    function f:IsShown() return self.shown end
    function f:SetParent(p) self.parent = p end
    function f:IsVisible()
        local x = self
        while x do
            if not x.shown then return false end
            x = x.parent
        end
        return true
    end
    function f:SetText(t) self.text = t end
    function f:GetText() return self.text or "" end
    function f:GetStringWidth() return 50 end
    function f:GetStringHeight() return 12 end
    function f:GetHeight() return 700 end
    function f:GetPoint() return "TOP", nil, "TOP", 0, 0 end
    function f:SetHyperlinksEnabled() self.isBox = true end
    function f:CreateTexture() return Frame(w, "Texture", nil, self) end
    function f:CreateFontString()
        local t = Frame(w, "FontString", nil, self)
        self.label = self.label or t
        return t
    end
    w.all[#w.all + 1] = f
    -- Anything else a frame can do is accepted and ignored.
    return setmetatable(f, { __index = function(_, k)
        if type(k) == "string" and k:find("^%u") and not k:find("^On") then return function() end end
    end })
end

local function Position(x, y) return { GetXY = function() return x, y end } end

local function World()
    local w = setmetatable({ now = 100, clock = 1000000, money = 100000, level = 10, log = {}, all = {}, timers = {},
        bag = {}, items = {}, buyback = {}, buybackCalls = 0, lag = 0.1, quests = {}, party = {}, pushed = {}, loot = {},
        at = { 10, 0.5, 0.5 }, known = {}, teaches = {}, SlashCmdList = {}, UISpecialFrames = {} }, { __index = _G })
    w._G = w
    w.tinsert, w.date = table.insert, os.date
    w.GetTime = function() return w.now end
    w.GetFramerate = function() return 60 end
    w.GetNetStats = function() return 0, 0, 20, 20 end
    w.time = function() return w.clock + math.floor(w.now) end
    w.geterrorhandler = function() return function(e) error(e, 0) end end
    w.xpcall = function(fn, _, ...) return true, fn(...) end -- an addon error fails the test

    -- Frames, chat and links
    w.CreateFrame = function(kind, name, parent)
        local f = Frame(w, kind, name, parent)
        if name then w[name] = f end
        w.core = w.core or f
        return f
    end
    w.UIParent, w.Minimap, w.GameTooltip = Frame(w, "Frame"), Frame(w, "Frame"), Frame(w, "GameTooltip")
    w.UIErrorsFrame = { AddMessage = function() end }
    w.DEFAULT_CHAT_FRAME = { AddMessage = function(_, line) w.log[#w.log + 1] = line end }
    local callbacks = {}
    w.EventRegistry = { RegisterCallback = function(_, event, fn, owner) callbacks[event] = { fn, owner } end }
    w.follow = function(link) callbacks.SetItemRef[1](callbacks.SetItemRef[2], link) end

    -- Time
    local function Schedule(delay, fn, once)
        local t = { due = w.now + delay, fn = fn, every = delay, once = once }
        function t:Cancel() self.cancelled = true end
        table.insert(w.timers, t)
        return t
    end
    w.C_Timer = { NewTicker = Schedule, After = function(delay, fn) Schedule(delay, fn, true) end }
    function w.wait(seconds)
        local finish = w.now + seconds
        while true do
            local nextUp
            for _, t in ipairs(w.timers) do
                if not t.cancelled and t.due <= finish and (not nextUp or t.due < nextUp.due) then nextUp = t end
            end
            if not nextUp then break end
            w.now = math.max(w.now, nextUp.due)
            if nextUp.once then nextUp:Cancel() else nextUp.due = nextUp.due + nextUp.every end
            nextUp.fn(nextUp)
        end
        w.now = finish
    end
    function w.fire(event, ...) w.core.scripts.OnEvent(w.core, event, ...) end

    -- The player
    w.GetMoney = function() return w.money end
    w.C_CurrencyInfo = { GetCoinTextureString = function(copper) return copper .. "c" end }
    w.UnitLevel = function() return w.level end
    w.UnitXP, w.UnitXPMax = function() return 0 end, function() return 1000 end
    w.UnitClass = function() return "Mage", "MAGE" end
    w.UnitFactionGroup = function() return "Alliance" end
    w.GetRealmName = function() return "Home" end
    w.IsShiftKeyDown, w.InCombatLockdown = function() return false end, function() return false end
    w.UnitIsDeadOrGhost = function() return false end
    w.target = nil
    w.UnitName = function(unit)
        if unit == "player" then return "Me" end
        if unit == "npc" then return w.npc end
        if unit == "target" then return w.target end
        local member = w.party[tonumber(unit:match("^party(%d)$"))]
        return member and member.name
    end
    w.UnitGUID = function(unit)
        local member = w.party[tonumber(unit:match("^party(%d)$"))]
        return member and ("Player-1-" .. member.name) or nil
    end
    w.UnitExists = function(unit) return w.UnitName(unit) ~= nil end
    w.UnitIsPlayer = w.UnitExists
    w.IsInGroup = function() return #w.party > 0 end
    w.IsInRaid = function() return w.raid or false end
    w.GetNumSubgroupMembers, w.GetNumGroupMembers = function() return #w.party end, function() return #w.party end

    -- Maps: 10 is a zone of 1000 by 1000 yards
    w.C_Map = {
        GetBestMapForUnit = function() return w.at and w.at[1] end,
        GetPlayerMapPosition = function(map) return w.at and w.at[1] == map and Position(w.at[2], w.at[3]) or nil end,
        GetMapInfo = function(map) return { name = "Forest", mapType = 3, mapID = map } end,
        GetMapWorldSize = function() return 1000, 1000 end,
    }

    -- Items. w.item(id, name, price, quality) makes one and returns its link.
    function w.item(id, name, price, quality, extra)
        local link = ("|cffffffff|Hitem:%d:%s|h[%s]|h|r"):format(id, extra or "", name)
        w.items[id] = w.items[id] or { name = name, price = price or 1, quality = quality or 1 }
        return link
    end
    local function IdOf(item) return tonumber(item) or tonumber(tostring(item):match("item:(%d+)")) end
    w.C_Item = {
        GetItemInfo = function(item)
            local i = w.items[IdOf(item)]
            if i then
                return i.name, item, i.quality, i.level or 1, i.minLevel or 1, "", "", 20, i.equip or "", 0, i.price,
                    i.class or 15, i.subclass or 0, 0
            end
        end,
        GetItemInfoInstant = function(item)
            local i = w.items[IdOf(item)]
            return IdOf(item), "", "", "", 0, i and i.class or 15, i and i.subclass or 0
        end,
        GetItemCount = function(item)
            if w.staleCount then return w.staleCount end
            local count = 0
            for slot = 1, 16 do
                if w.bag[slot] and IdOf(w.bag[slot].link) == IdOf(item) then count = count + w.bag[slot].count end
            end
            return count
        end,
    }
    w.C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
        GetContainerNumFreeSlots = function() return 8, 0 end,
        GetContainerItemInfo = function(bag, slot)
            local i = bag == 0 and w.bag[slot]
            return i and { hyperlink = i.link, stackCount = i.count, isLocked = i.locked or false, hasNoValue = false,
                quality = w.items[IdOf(i.link)].quality } or nil
        end,
        UseContainerItem = function(_, slot) w.sell(slot) end,
    }

    -- The vendor. Selling and buying back are answered after w.lag seconds.
    function w.addBuyback(link, count, price)
        table.insert(w.buyback, { link = link, count = count, price = price })
        if #w.buyback > 12 then table.remove(w.buyback, 1) end
    end
    function w.sell(slot)
        local i = w.bag[slot]
        w.sellCalls = (w.sellCalls or 0) + 1
        if not i or i.locked then return end
        i.locked = true
        w.C_Timer.After(w.lag, function()
            i.locked = false
            if w.refuseSales or w.bag[slot] ~= i then return end
            w.bag[slot] = nil
            local price = w.items[IdOf(i.link)].price * i.count
            w.money = w.money + price
            w.addBuyback(i.link, i.count, price)
            w.fire("MERCHANT_UPDATE")
            w.fire("BAG_UPDATE_DELAYED")
        end)
    end
    w.GetNumBuybackItems = function() return #w.buyback end
    w.GetBuybackItemLink = function(i) return w.buyback[i] and w.buyback[i].link end
    w.GetBuybackItemInfo = function(i)
        local b = w.buyback[i]
        if b then return w.items[IdOf(b.link)].name, 1, b.price, b.count, 0, true, false end
    end
    function w.takeBack(i)
        local b = table.remove(w.buyback, i)
        w.money = w.money - b.price
        for slot = 1, 16 do
            if not w.bag[slot] then w.bag[slot] = { link = b.link, count = b.count } break end
        end
        w.fire("MERCHANT_UPDATE")
        w.fire("BAG_UPDATE_DELAYED")
        return b
    end
    w.BuybackItem = function(i)
        w.buybackCalls = w.buybackCalls + 1
        if w.refuseBuyback then return end
        local b = w.buyback[i]
        w.C_Timer.After(w.lag, function()
            for at, entry in ipairs(w.buyback) do
                if entry == b then w.boughtBack = w.takeBack(at) return end
            end
        end)
    end

    -- Quests: { id, title, objectives = { { item, have, need } } }
    local function Quest(id)
        for i, q in ipairs(w.quests) do if q.id == id then return q, i end end
    end
    w.C_QuestLog = {
        GetNumQuestLogEntries = function() return #w.quests end,
        GetInfo = function(i)
            local q = w.quests[i]
            return q and { title = q.title, questID = q.id, level = 10, isHeader = false } or nil
        end,
        GetLogIndexForQuestID = function(id) return (select(2, Quest(id))) end,
        GetQuestObjectives = function(id)
            local out, q = {}, Quest(id)
            for _, o in ipairs(q and q.objectives or {}) do
                out[#out + 1] = { type = "item", text = ("%d/%d %s"):format(o[2], o[3], o[1]), numFulfilled = o[2],
                    numRequired = o[3], finished = o[2] >= o[3] }
            end
            return out
        end,
        IsComplete = function() return false end,
        GetQuestsOnMap = function() return {} end,
        IsPushableQuest = function() return true end,
        IsUnitOnQuest = function(unit, id)
            local member = w.party[tonumber(unit:match("%d"))]
            return member and member[id] or false
        end,
    }
    w.QuestLogPushQuest = function(index) w.pushed[#w.pushed + 1] = index end

    -- Loot and gathering
    w.C_Spell = { GetSpellName = function(id) return ({ [2366] = "Herb Gathering", [2575] = "Mining" })[id] end }
    w.GetNumLootItems = function() return #w.loot end
    w.GetLootSlotLink = function(i) return w.loot[i] and w.loot[i].link end
    w.GetLootSlotInfo = function() return 1, "", 1, nil, 1, false, false end
    w.LootSlot = function() end
    w.GetCVarBool, w.IsModifiedClick = function() return false end, function() return false end
    w.GetLootSourceInfo = function(i) return w.loot[i] and w.loot[i].from, 1 end

    -- Trainers: w.teaches = { { name, level, cost } }
    w.Enum = { SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Spell = 1 }, TrainerType = { Pet = 3, Tradeskills = 2 } }
    w.C_SpellBook = {
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #w.known } end,
        GetSpellBookItemInfo = function(i) return { name = w.known[i], itemType = 1 } end,
    }
    w.GetNumTrainerServices = function() return #w.teaches end
    w.GetTrainerServiceInfo = function(i) return w.teaches[i][1], "available", 1, w.teaches[i][2], "" end
    w.GetTrainerServiceCost = function(i) return w.teaches[i][3] or 0 end
    return w
end

---------------------------------------------------------------------------
-- Starting one, and what a player can see and click
---------------------------------------------------------------------------
-- before(w) runs before the addon loads.
local function Game(before)
    local w, ns = World(), {}
    if before then before(w) end
    for _, name in ipairs(MODULES) do
        setfenv(assert(loadfile(name .. ".lua")), w)("Streamline", ns)
    end
    w.ns, w.cmd = ns, w.SlashCmdList.STREAMLINE
    w.fire("ADDON_LOADED", "Streamline")
    w.fire("PLAYER_ENTERING_WORLD", true, false)
    w.wait(12)
    w.log = {}

    function w.text() return table.concat(w.log, "\n") end
    function w.box()
        for _, f in ipairs(w.all) do if f.isBox then return f.label.text or "" end end
        return ""
    end
    -- The newest clickable text with this label, in chat.
    function w.link(label)
        local found
        for link, text in w.text():gmatch("|H(addon:.-)|h%[(.-)%]|h") do
            if text:find(label, 1, true) then found = link end
        end
        return found
    end
    function w.click(label) w.follow(assert(w.link(label), "no [" .. label .. "] in: " .. w.text())) end
    function w.button(label)
        for _, f in ipairs(w.all) do
            if f.kind == "Button" and f.text == label and f:IsVisible() and f.scripts.OnClick then return f end
        end
        error("no button " .. label, 2)
    end
    function w.press(label)
        local b = w.button(label)
        b.scripts.OnClick(b, "LeftButton")
    end
    function w.openVendor() w.fire("MERCHANT_SHOW") end
    function w.closeVendor() w.fire("MERCHANT_CLOSED") end
    return w
end

local total, failed = 0, 0
local function test(name, fn)
    total = total + 1
    local ok, err = pcall(fn)
    if not ok then failed = failed + 1 end
    print((ok and "PASS  " or "FAIL  ") .. name .. (ok and "" or "\n      " .. tostring(err)))
end
local function equal(got, want, what)
    if got ~= want then error(("%sexpected %s, got %s"):format(what and what .. ": " or "", tostring(want), tostring(got)), 2) end
end
local function has(text, part)
    if not text:find(part, 1, true) then error("missing '" .. part .. "' in: " .. text, 2) end
end
local function hasnt(text, part)
    if text:find(part, 1, true) then error("unexpected '" .. part .. "' in: " .. text, 2) end
end

---------------------------------------------------------------------------
-- 1. Buying back
---------------------------------------------------------------------------
-- Cloth worth 5 each, a quest that needs 20 of it, and a vendor open.
local function ClothShop(stacks)
    local cloth
    local w = Game(function(w)
        cloth = w.item(100, "Linen Cloth", 5)
        w.quests = { { id = 7, title = "Cloth Drive", objectives = { { "Linen Cloth", 0, 20 } } } }
    end)
    for slot, count in ipairs(stacks or { 2 }) do w.bag[slot] = { link = cloth, count = count } end
    w.openVendor()
    w.wait(1)
    w.log = {}
    return w, cloth
end

test("1 a link from an earlier visit never buys a pricier stack of the same item", function()
    local w, cloth = ClothShop({ 2 })
    w.sell(1)
    w.wait(1)
    local old = w.link("Buy it back")
    w.closeVendor()
    w.buyback = {}
    w.addBuyback(cloth, 90, 450)
    w.openVendor()
    w.wait(1)
    w.log = {}
    w.follow(old)
    w.wait(5)
    equal(w.buybackCalls, 0)
    equal(w.money, 100010)
    hasnt(w.text(), "Bought back")
    has(w.text(), "earlier")
end)
test("1 within one visit, a different stack or an identical later sale isn't the one in the link", function()
    for _, replacement in ipairs({ { 90, 450 }, { 2, 10 } }) do
        local w, cloth = ClothShop({ 2 })
        w.sell(1)
        w.wait(1)
        local old = w.link("Buy it back")
        w.takeBack(1)
        w.wait(5)
        w.bag = {}
        w.addBuyback(cloth, replacement[1], replacement[2])
        w.fire("MERCHANT_UPDATE")
        w.wait(5)
        w.follow(old)
        w.wait(5)
        equal(w.buybackCalls, 0, "replacement of " .. replacement[1])
    end
end)
test("1 two sales of different sizes: each link buys back its own", function()
    local w = ClothShop({ 2, 4 })
    w.sell(1)
    w.wait(1)
    local first = w.link("Buy it back")
    has(w.text(), "[Buy it back]|h|r for 10c")
    w.sell(2)
    w.wait(1)
    has(w.text(), "[Buy it back]|h|r for 20c")
    w.follow(first)
    w.wait(1)
    equal(w.buybackCalls, 1)
    equal(w.boughtBack.count, 2)
end)
test("1 two identical sales can't be told apart, so neither link buys", function()
    local w = ClothShop({ 2, 2 })
    w.sell(1)
    w.sell(2)
    w.wait(4)
    w.click("Buy it back")
    w.wait(4)
    equal(w.buybackCalls, 0)
    has(w.text(), "Buyback tab")
end)
test("1 the same item with other properties isn't a match", function()
    local w = ClothShop({ 2 })
    w.sell(1)
    w.wait(1)
    w.buyback[1].link = w.item(100, "Linen Cloth", 5, 1, "77")
    w.click("Buy it back")
    w.wait(4)
    equal(w.buybackCalls, 0)
end)
test("1 success is only claimed once the item is back in your bags", function()
    local w = ClothShop({ 2 })
    w.sell(1)
    w.wait(1)
    w.lag = 0.5
    w.click("Buy it back")
    hasnt(w.text(), "Bought back")
    w.click("Buy it back") -- an impatient second click
    w.wait(0.4)
    hasnt(w.text(), "Bought back")
    w.wait(2)
    has(w.text(), "Bought back")
    equal(w.buybackCalls, 1)
    equal(w.money, 100000)
end)
test("1 a refused buyback, or one that only drops off the list, is never called bought", function()
    for _, dropsOff in ipairs({ false, true }) do
        local w = ClothShop({ 2 })
        w.sell(1)
        w.wait(1)
        w.refuseBuyback = true
        w.click("Buy it back")
        if dropsOff then w.buyback = {} w.fire("MERCHANT_UPDATE") end
        w.wait(10)
        hasnt(w.text(), "Bought back")
        has(w.text(), "Couldn't confirm")
    end
end)
test("1 too little gold, a closed vendor and a link from before a reload", function()
    local w = ClothShop({ 2 })
    w.sell(1)
    w.wait(1)
    w.money = 3
    w.click("Buy it back")
    has(w.text(), "You need 10c")
    w.money = 1000
    w.closeVendor()
    w.click("Buy it back")
    local w2 = ClothShop({ 2 })
    w2.sell(1)
    w2.wait(1)
    w2.follow("addon:Streamline:buyback:1")
    w2.follow("addon:Streamline:buyback:100")
    w.wait(5)
    w2.wait(5)
    equal(w.buybackCalls + w2.buybackCalls, 0)
end)

---------------------------------------------------------------------------
-- 2. and 3. Warning when you sell what a quest needs
---------------------------------------------------------------------------
local function SellWith(quests, before, sold)
    local w, cloth = ClothShop({ before - sold, sold })
    w.quests = quests
    w.sell(2)
    w.wait(5)
    return w, cloth
end
local function Needs(id, title, count) return { id = id, title = title, objectives = { { "Linen Cloth", 0, count } } } end

test("2 every quest that wants the item counts, in any order", function()
    for _, quests in ipairs({ { Needs(1, "Small Order", 1), Needs(2, "Big Order", 10) },
        { Needs(2, "Big Order", 10), Needs(1, "Small Order", 1) } }) do
        local w = SellWith(quests, 12, 9) -- 3 left
        has(w.text(), "You sold")
        has(w.text(), "Big Order")
        hasnt(w.text(), "Small Order") -- 3 is plenty for this one
    end
end)
test("2 all quests that run short are named; having enough for each stays quiet", function()
    local w = SellWith({ Needs(1, "Small Order", 5), Needs(2, "Big Order", 10) }, 12, 9)
    has(w.text(), "Small Order")
    has(w.text(), "Big Order")
    equal(w.text(), (w.text():gsub("\n.*", "")), "one message")
    w = SellWith({ Needs(1, "Small Order", 1), Needs(2, "Big Order", 10) }, 14, 2)
    hasnt(w.text(), "You sold")
end)
test("2 a quest with two objectives for it", function()
    local w = SellWith({ { id = 1, title = "Odd Order", objectives = { { "Linen Cloth", 1, 1 }, { "Linen Cloth", 0, 10 } } } }, 12, 9)
    has(w.text(), "Odd Order")
end)

-- The vendor's list changes first, while the game still counts 10 in your bags.
local function SlowBag()
    local w, cloth = ClothShop({ 9 })
    w.quests = { Needs(1, "Big Order", 10) }
    w.staleCount = 10
    w.addBuyback(cloth, 1, 5)
    w.fire("MERCHANT_UPDATE")
    w.wait(0.35)
    hasnt(w.text(), "You sold")
    return w
end
test("3 the warning waits for the bag count, with or without a bag event", function()
    for _, event in ipairs({ true, false }) do
        local w = SlowBag()
        w.fire("BAG_UPDATE_DELAYED") -- about something else; still 10
        w.wait(0.4)
        w.staleCount = 9
        if event then w.fire("BAG_UPDATE_DELAYED") end
        w.wait(1.5)
        has(w.text(), "You sold")
        w.wait(10)
        equal(select(2, w.text():gsub("You sold", "")), 1, "warnings")
    end
end)
test("3 waiting is limited, and a spare one sold stays quiet", function()
    local w = SlowBag()
    w.wait(30)
    w.staleCount = 9
    w.fire("BAG_UPDATE_DELAYED")
    w.wait(5)
    hasnt(w.text(), "You sold")
end)
test("3 vendor closed before the count changed: still warned, without a link that can't work", function()
    local w = SlowBag()
    w.closeVendor()
    w.staleCount = 9
    w.wait(2)
    has(w.text(), "You sold")
    equal(w.link("Buy it back"), nil)
end)

---------------------------------------------------------------------------
-- 4. Sharing with the group the link was made for
---------------------------------------------------------------------------
local function Party()
    local w = Game(function(w) w.quests = { { id = 7, title = "Wolves" }, { id = 8, title = "Bears" } } end)
    w.party = { { name = "Ann" }, { name = "Bob", [8] = true } }
    w.fire("QUEST_ACCEPTED", 8)
    w.wait(6)
    return w
end
test("4 a share link works in the party it was made for", function()
    local w = Party()
    w.click("Share it")
    equal(#w.pushed, 1)
    equal(w.pushed[1], 2)
end)
test("4 not in a raid, not without a group", function()
    local w = Party()
    w.raid = true
    w.click("Share it")
    w.raid, w.party = false, {}
    w.click("Share it")
    equal(#w.pushed, 0)
    has(w.text(), "raid")
end)
test("4 with other people in the group it asks again, and the new link works", function()
    for _, party in ipairs({ { { name = "Cid" }, { name = "Dee" } }, { { name = "Ann" } },
        { { name = "Ann" }, { name = "Bob", [8] = true }, { name = "Cid" } } }) do
        local w = Party()
        w.party = party
        local old = w.link("Share it")
        w.follow(old)
        equal(#w.pushed, 0)
        has(w.text(), "group has changed")
        w.click("Share it")
        equal(#w.pushed, 1)
        w.follow(old)
        equal(#w.pushed, 1)
    end
end)
test("4 nothing to share once everyone has it", function()
    local w = Party()
    w.party[1][8] = true
    w.click("Share it")
    equal(#w.pushed, 0)
end)

---------------------------------------------------------------------------
-- 5. Herb and ore spots
---------------------------------------------------------------------------
local function Gatherer()
    local w = Game(function(w)
        w.meat = w.item(200, "Wolf Meat")
        w.herb = w.item(201, "Peacebloom")
        w.items[201].class, w.items[201].subclass = 7, 9
    end)
    function w.cast(guid) w.fire("UNIT_SPELLCAST_SENT", "player", "Peacebloom", guid, 2366) end
    function w.open(link, from)
        w.loot = { { link = link, from = from } }
        w.fire("LOOT_READY", false)
        w.fire("LOOT_CLOSED")
    end
    function w.spots()
        local n = 0
        for _, kind in pairs(w.ns.db.gathered or {}) do for _, spots in pairs(kind) do n = n + #spots end end
        return n
    end
    return w
end
test("5 an interrupted or failed herb cast doesn't turn the next loot into an herb spot", function()
    for _, event in ipairs({ "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET" }) do
        for _, from in ipairs({ "Creature-0-1", "GameObject-0-9" }) do
            local w = Gatherer()
            w.cast("c1")
            w.wait(1)
            w.fire(event, "player", "c1", 2366)
            w.wait(2)
            w.open(w.meat, from)
            equal(w.spots(), 0, event .. " then " .. from)
        end
    end
end)
test("5 loot from a creature is never an herb spot, even right after a cast", function()
    local w = Gatherer()
    w.cast("c1")
    w.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 2366)
    w.open(w.herb, "Creature-0-1")
    equal(w.spots(), 0)
end)
test("5 real herbs still count, also when another cast fails meanwhile", function()
    local w = Gatherer()
    w.cast("c1")
    w.fire("UNIT_SPELLCAST_FAILED", "player", "c2", 2366) -- pressing again during the cast
    w.fire("UNIT_SPELLCAST_INTERRUPTED", "party1", "c1", 2366)
    w.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 2366)
    w.open(w.herb, "GameObject-0-9")
    equal(w.spots(), 1)
    equal(w.ns.db.gathered.herb[10][1].name, "Peacebloom")
end)
test("5 if the game won't say where loot is from, only a finished cast counts", function()
    for _, finished in ipairs({ true, false }) do
        local w = Gatherer()
        w.cast("c1")
        if finished then w.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 2366) end
        w.open(w.herb, nil)
        equal(w.spots(), finished and 1 or 0)
    end
end)

---------------------------------------------------------------------------
-- 6. The level recap
---------------------------------------------------------------------------
local function LevelUp()
    local w = Game()
    w.ns.StartLevel()
    for _ = 1, 3 do w.ns.Count("kills") end
    w.wait(600)
    w.level = 11
    w.fire("PLAYER_LEVEL_UP", 11)
    w.wait(1)
    return w
end
test("6 entering the world right after leveling keeps the recap", function()
    local w = LevelUp()
    w.fire("PLAYER_ENTERING_WORLD", false, false)
    w.wait(5)
    has(w.text(), "Recap of level 10: 10m played, 3 kills")
    equal(select(2, w.text():gsub("Recap of", "")), 1, "recaps")
    equal(w.StreamlineCharDB.levelStart.level, 11)
    equal(w.StreamlineCharDB.levelStart.partial, nil)
end)
test("6 so does a reload in those 3 seconds", function()
    local w = LevelUp()
    w.fire("PLAYER_LOGOUT")
    local saved, db = w.StreamlineCharDB, w.StreamlineDB
    local w2 = Game(function(x) x.StreamlineCharDB, x.StreamlineDB, x.level = saved, db, 11 end)
    equal(w2.StreamlineCharDB.levelStart.level, 11)
    equal(w2.StreamlineCharDB.levelStart.partial, nil)
end)
test("6 a level gained without Streamline still starts over", function()
    local w = LevelUp()
    w.wait(5)
    w.log, w.level = {}, 20
    w.fire("PLAYER_ENTERING_WORLD", true, false)
    w.wait(5)
    hasnt(w.text(), "Recap")
    equal(w.StreamlineCharDB.levelStart.level, 20)
    equal(w.StreamlineCharDB.levelStart.partial, true)
end)

---------------------------------------------------------------------------
-- 7. Switches changed by hand while everything is off
---------------------------------------------------------------------------
test("7 tracking turned on by hand survives a setup and going back", function()
    for _, setup in ipairs({ "basics", "everything" }) do
        local w = Game()
        w.ns.SetOption("trackAlts", false)
        w.ns.SetAll(false)
        w.ns.SetOption("trackAlts", true)
        w.ns.UseSetup(setup)
        w.ns.UseSetup("mine")
        equal(w.ns.db.trackAlts, true, setup)
        equal(w.ns.db.lootAdvice, true, "what was on before")
    end
end)
test("7 the last thing you did by hand wins, whichever way you turn things back on", function()
    for _, back in ipairs({ "all", "setup" }) do
        local w = Game()
        w.ns.SetAll(false)
        w.ns.SetOption("trackAlts", true)
        w.ns.SetOption("trackAlts", false)
        if back == "all" then w.ns.SetAll(true) else w.ns.UseSetup("basics") w.ns.UseSetup("mine") end
        equal(w.ns.db.trackAlts, false, back)
        equal(w.ns.db.lootAdvice, true, back)
    end
end)

test("7 also when it's changed by hand after choosing a setup", function()
    local w = Game()
    w.ns.SetOption("trackAlts", false)
    w.ns.UseSetup("basics")
    w.ns.SetAll(false)
    w.ns.SetOption("trackAlts", true)
    w.ns.UseSetup("mine")
    equal(w.ns.db.trackAlts, true)
    w.ns.UseSetup("everything")
    w.ns.SetOption("sellJunk", false)
    w.ns.UseSetup("mine")
    equal(w.ns.db.sellJunk, false)
    equal(w.ns.db.lootAdvice, true)
end)

---------------------------------------------------------------------------
-- 8., 11. and 12. Player notes
---------------------------------------------------------------------------
local function NoteBox(w)
    local box
    for _, f in ipairs(w.all) do if f.kind == "EditBox" then box = f end end
    return box
end
test("8 what you wrote stays in the box until it's saved", function()
    local w = Game()
    w.ns.OpenOptions()
    local box = NoteBox(w)
    box.text = "knows the way"
    w.press("Save my own words")
    has(w.box(), "Click another player first")
    equal(box.text, "knows the way")
    w.target = "Pat"
    w.press("Save my own words")
    equal(w.ns.db.notes["pat-home"], "knows the way")
    equal(box.text, "")
    box.text = "typed"
    w.ns.AddToNote = function() error("boom") end
    w.press("Save my own words")
    equal(box.text, "typed")
end)
test("11 tags are compared whole", function()
    local w = Game()
    w.target = "Pat"
    w.cmd("note target Unfriendly")
    w.ns.AddToNote("Friendly")
    equal(w.ns.db.notes["pat-home"], "Unfriendly, Friendly")
    w.ns.AddToNote("friendly")
    w.ns.AddToNote("Unfriendly")
    equal(w.ns.db.notes["pat-home"], "Unfriendly, Friendly")
    w.ns.AddToNote("Friendly, Good player")
    equal(w.ns.db.notes["pat-home"], "Unfriendly, Friendly, Good player")
    w.cmd("note target Not a good player.")
    w.ns.AddToNote("Good player")
    equal(w.ns.db.notes["pat-home"], "Not a good player., Good player")
end)
-- Asking to remove a note; returns the confirmation link.
local function AskRemove(w)
    w.ns.AskToRemoveNote()
    w.click("Remove this note")
    return w.link("Yes, remove")
end
test("12 a confirmation is only for the note as it was", function()
    local w = Game()
    w.target = "Pat"
    w.cmd("note target First text")
    local old = AskRemove(w)
    w.cmd("note target Second text")
    w.log = {}
    w.follow(old)
    equal(w.ns.db.notes["pat-home"], "Second text")
    has(w.text(), "changed")
    local new = AskRemove(w)
    w.follow(old) -- still no good, although there's a newer one
    equal(w.ns.db.notes["pat-home"], "Second text")
    w.follow(new)
    equal(w.ns.db.notes["pat-home"], nil)
end)
test("12 also after adding to it, changing it back, or removing and rewriting it", function()
    for name, change in pairs({
        add = function(w) w.ns.AddToNote("Friendly") end,
        back = function(w) w.cmd("note target Other") w.cmd("note target First text") end,
        rewrite = function(w) w.cmd("unnote target") w.cmd("note target First text") end,
    }) do
        local w = Game()
        w.target = "Pat"
        w.cmd("note target First text")
        local old = AskRemove(w)
        change(w)
        w.follow(old)
        equal(w.ns.db.notes["pat-home"] ~= nil, true, name)
    end
end)

---------------------------------------------------------------------------
-- 9. Selling gray junk
---------------------------------------------------------------------------
local function JunkShop(stacks, before)
    local w = Game(function(w)
        w.junk = w.item(300, "Broken Tooth", 5, 0)
        if before then before(w) end
    end)
    for slot, count in ipairs(stacks) do w.bag[slot] = { link = w.junk, count = count } end
    w.openVendor()
    return w
end
local function Session(w) return (w.ns.SessionStats()) end
test("9 a stack that shrank before its turn is worth what's left", function()
    local w = JunkShop({ 20 })
    w.bag[1].count = 1
    w.wait(5)
    equal(Session(w).junkGold, 5)
    equal(Session(w).junkSold, 1)
    equal(w.money, 100005)
    has(w.text(), "Sold 1 junk item for 5c")
end)
test("9 locked, refused, moved or swapped items don't count as sold", function()
    local w = JunkShop({ 2, 3 })
    w.bag[1].locked = true
    w.wait(8)
    equal(Session(w).junkSold, 1, "locked")
    equal(Session(w).junkGold, 15, "locked")
    w = JunkShop({ 2 }, function(w) w.refuseSales = true end)
    w.wait(8)
    equal(Session(w).junkSold, nil, "refused")
    hasnt(w.text(), "Sold 1")
    w = JunkShop({ 2 }, function(w) w.lag = 0.5 end)
    w.wait(0.3) -- on its way to the vendor; you drag it somewhere else
    w.bag[5], w.bag[1] = w.bag[1], nil
    w.wait(8)
    equal(Session(w).junkSold, nil, "moved")
    w = JunkShop({ 2 })
    w.bag[1] = { link = w.item(301, "Fine Sword", 900, 3), count = 1 }
    w.wait(8)
    equal(w.sellCalls, nil, "swapped")
end)
test("9 an item that unlocks in time is still sold", function()
    local w = JunkShop({ 2 })
    w.bag[1].locked = true
    w.wait(0.5)
    w.bag[1].locked = false
    w.wait(5)
    equal(Session(w).junkSold, 1)
end)
test("9 many stacks of the same junk add up, and a sale on its way when the vendor closes counts once", function()
    local w = JunkShop({ 1, 2, 3, 4, 5, 6, 7, 8 })
    w.wait(5)
    equal(Session(w).junkSold, 8)
    equal(Session(w).junkGold, 180)
    equal(w.money, 100180)
    w = JunkShop({ 1, 2, 3, 4, 5, 6, 7, 8 })
    w.wait(0.25)
    w.closeVendor()
    w.wait(5)
    equal(Session(w).junkSold, 6)
    equal(Session(w).junkGold, 105)
    has(w.text(), "6 of 8 sold, 105c")
end)

test("9 refused, then sold at a vendor opened right after: counted once", function()
    local w = JunkShop({ 4 }, function(w) w.refuseSales = true end)
    w.wait(0.35)
    w.closeVendor()
    w.refuseSales = false
    w.openVendor()
    w.wait(8)
    equal(w.money, 100020)
    equal(Session(w).junkSold, 1)
    equal(Session(w).junkGold, 20)
end)

---------------------------------------------------------------------------
-- 10. Pointing at a trainer
---------------------------------------------------------------------------
local function Visit(w, name, at, teaches)
    w.npc, w.at, w.teaches = name, at, teaches
    w.fire("TRAINER_SHOW")
    w.wait(1)
    w.fire("TRAINER_CLOSED")
    w.at = { 10, 0.5, 0.5 }
end
test("10 falls back to a trainer whose place is known", function()
    local w = Game()
    Visit(w, "Kate", nil, { { "Blink", 5, 10 }, { "Frost", 5, 10 } })
    Visit(w, "Bob", { 10, 0.2, 0.2 }, { { "Blink", 5, 10 } })
    w.ns.PointToTrainer()
    equal(w.ns.GetWaypoint().note, "Bob")
    w.ns.SetWaypoint(nil)
    w.log = {}
    w.cmd("train")
    has(w.text(), "2 spells to learn from Kate")
    w.click("Point the arrow")
    equal(w.ns.GetWaypoint().note, "Bob")
end)
test("10 doesn't send you to a trainer who teaches none of it", function()
    local w = Game()
    Visit(w, "Kate", nil, { { "Blink", 5, 10 } })
    Visit(w, "Bob", { 10, 0.2, 0.2 }, {})
    Visit(w, "Cid", { 10, 0.3, 0.3 }, { { "Swords", 40, 10 } })
    w.ns.PointToTrainer()
    equal(w.ns.GetWaypoint(), nil)
    has(w.text(), "doesn't know where")
end)
test("10 with both places known, the one who teaches the most still wins", function()
    local w = Game()
    Visit(w, "Kate", { 10, 0.9, 0.9 }, { { "Blink", 5, 10 }, { "Frost", 5, 10 } })
    Visit(w, "Bob", { 10, 0.5, 0.5 }, { { "Blink", 5, 10 } })
    w.ns.PointToTrainer()
    equal(w.ns.GetWaypoint().note, "Kate")
end)

---------------------------------------------------------------------------
-- The second review of 1.15.0: vendors when the game is slow to answer. These start with V.
---------------------------------------------------------------------------
-- Nothing may keep looking forever: how many repeating timers are running.
local function Running(w)
    local n = 0
    for _, t in ipairs(w.timers) do if not t.once and not t.cancelled then n = n + 1 end end
    return n
end
local function Times(w, part) return select(2, w.text():gsub(part, "")) end

-- V1. The item's name isn't loaded yet
-- nameless: the link has no name in it either, as the game gives for an item it doesn't know yet.
local function UnknownCloth(nameless)
    local w = Game(function(w)
        local cloth = w.item(100, "Linen Cloth", 5)
        if nameless then cloth = cloth:gsub("Linen Cloth", "") end
        w.bag[1] = { link = cloth, count = 2 }
        w.quests = { { id = 7, title = "Cloth Drive", objectives = { { "Linen Cloth", 0, 20 } } } }
        local get = w.C_Item.GetItemInfo
        w.C_Item.GetItemInfo = function(item) if not w.unnamed then return get(item) end end
    end)
    w.openVendor()
    w.wait(1)
    w.log, w.unnamed = {}, true
    return w
end
test("V1 the warning still comes when the item's name loads after the sale", function()
    for _, nameless in ipairs({ true, false }) do
        for _, event in ipairs({ true, false }) do
            local w = UnknownCloth(nameless)
            w.sell(1)
            w.wait(w.lag + 0.12)
            w.unnamed = false
            if event then
                w.fire("GET_ITEM_INFO_RECEIVED", 100, true)
                equal(Times(w, "You sold"), 1, "right away")
            end
            w.wait(5)
            equal(Times(w, "You sold"), 1)
            w.click("Buy it back")
            w.wait(1)
            equal(w.boughtBack and w.boughtBack.count, 2)
        end
    end
end)
test("V1 the wait for a name ends, and a spare one still stays quiet", function()
    local w = UnknownCloth(true)
    local before = Running(w)
    w.sell(1)
    w.wait(30)
    equal(Running(w), before)
    w.unnamed = false
    w.fire("GET_ITEM_INFO_RECEIVED", 100, true)
    w.wait(5)
    hasnt(w.text(), "You sold")
    w = UnknownCloth(true)
    w.quests[1].objectives[1][3] = 0
    w.sell(1)
    w.wait(0.3)
    w.unnamed = false
    w.wait(30)
    hasnt(w.text(), "You sold")
end)
test("V1 the same when it's the quest's text that isn't loaded", function()
    local w = ClothShop({ 2 })
    local get = w.C_QuestLog.GetQuestObjectives
    w.C_QuestLog.GetQuestObjectives = function() return { { type = "item", text = " : 0/20", numRequired = 20 } } end
    w.sell(1)
    w.wait(0.5)
    hasnt(w.text(), "You sold")
    w.C_QuestLog.GetQuestObjectives = get
    w.wait(2)
    equal(Times(w, "You sold"), 1)
end)

-- V2. The Buyback tab's details aren't loaded yet. Returns a function that brings them back.
local function HideDetails(w, which)
    local get = w[which or "GetBuybackItemInfo"]
    w[which or "GetBuybackItemInfo"] = function() end
    return function() w[which or "GetBuybackItemInfo"] = get end
end
test("V2 details that come later, without another event, still give one warning with a link", function()
    for _, which in ipairs({ "GetBuybackItemInfo", "GetBuybackItemLink" }) do
        local w = ClothShop({ 2 })
        local comeBack = HideDetails(w, which)
        w.sell(1)
        w.wait(w.lag + 0.12)
        hasnt(w.text(), "You sold")
        comeBack()
        w.wait(8)
        equal(Times(w, "You sold"), 1, which)
        w.click("Buy it back")
        w.wait(1)
        equal(w.boughtBack and w.boughtBack.count, 2)
    end
end)
test("V2 what was on the tab before isn't reported as a new sale", function()
    for _, which in ipairs({ "GetBuybackItemInfo", "GetBuybackItemLink" }) do
        local w, cloth = ClothShop({ 3 })
        w.closeVendor()
        w.addBuyback(cloth, 2, 10)
        w.addBuyback(cloth, 4, 20)
        local comeBack = HideDetails(w, which)
        w.openVendor()
        w.wait(0.12)
        comeBack()
        w.fire("MERCHANT_UPDATE")
        w.wait(8)
        hasnt(w.text(), "You sold")
        w.sell(1)
        w.wait(8)
        equal(Times(w, "You sold"), 1, which)
        has(w.text(), "x3")
    end
end)
test("V2 a sale while the earlier ones are still loading is told apart from them", function()
    local w, cloth = ClothShop({ 3 })
    w.closeVendor()
    w.addBuyback(cloth, 2, 10)
    w.addBuyback(cloth, 4, 20)
    local comeBack = HideDetails(w)
    w.openVendor()
    w.sell(1)
    w.wait(1)
    comeBack()
    w.wait(8)
    equal(Times(w, "You sold"), 1)
    has(w.text(), "x3")
end)
test("V2 also with a full tab, where the oldest entry makes room", function()
    local w, cloth = ClothShop({ 3 })
    w.closeVendor()
    for i = 1, 12 do w.addBuyback(cloth, 10 + i, 50 + i * 5) end
    w.openVendor()
    local comeBack = HideDetails(w)
    w.sell(1)
    w.wait(0.3)
    comeBack()
    w.wait(8)
    equal(#w.buyback, 12)
    equal(Times(w, "You sold"), 1)
    has(w.text(), "x3")
end)
test("V2 if the details never come it gives up, and the next sale works again", function()
    local w = ClothShop({ 2, 3 })
    local before = Running(w)
    local comeBack = HideDetails(w)
    w.sell(1)
    w.wait(40)
    equal(Running(w), before)
    hasnt(w.text(), "You sold")
    comeBack()
    w.sell(2)
    w.wait(8)
    has(w.text(), "x3")
    equal(Running(w), before)
end)

-- V3. and V5. Gray junk counts as sold when the vendor took it, however late, and only then
local function LateShop(stacks, before)
    return JunkShop(stacks, function(w)
        w.CanMerchantRepair, w.IsInGuild = function() return true end, function() return false end
        w.GetRepairAllCost = function() return w.repaired and 0 or 50, not w.repaired end
        w.RepairAllItems = function() w.repaired, w.money = w.now, w.money - 50 end
        if before then before(w) end
    end)
end
test("V3 a sale the server takes its time over still counts, once", function()
    for _, lag in ipairs({ 2.9, 4, 9 }) do
        local w = LateShop({ 2 }, function(w) w.lag = lag end)
        local before = Running(w)
        w.wait(lag + 2)
        equal(w.money, 100010 - 50)
        equal(Session(w).junkSold, 1, lag .. " seconds")
        equal(Session(w).junkGold, 10, lag .. " seconds")
        w.wait(60)
        equal(Session(w).junkSold, 1)
        equal(Session(w).junkGold, 10)
        equal(Running(w), before - 1)
    end
end)
test("V3 repairs don't wait for it, and chat says so when it does go through", function()
    local w = LateShop({ 2 }, function(w) w.lag = 9 end)
    local opened = w.now
    w.wait(5)
    equal(w.repaired ~= nil and w.repaired - opened < 4, true, "repaired in time")
    hasnt(w.text(), "Sold 1")
    w.wait(8)
    has(w.text(), "10c")
    equal(Session(w).junkSold, 1)
end)
test("V3 a refused sale never counts, and the wait for it ends", function()
    local w = LateShop({ 2 }, function(w) w.refuseSales = true end)
    local before = Running(w)
    w.wait(60)
    equal(Session(w).junkSold, nil)
    equal(Session(w).junkGold, nil)
    equal(Running(w), before - 1)
end)
test("V3 refused, and then you sell it yourself: that isn't Streamline's sale", function()
    local w = LateShop({ 2 }, function(w)
        w.refuseSales = true
        w.hooksecurefunc = function(where, name, fn)
            if type(where) == "string" then return end
            local original = where[name]
            where[name] = function(...) original(...) fn(...) end
        end
    end)
    w.wait(5)
    w.refuseSales = false
    w.C_Container.UseContainerItem(0, 1)
    w.wait(5)
    equal(w.money, 100010 - 50)
    equal(Session(w).junkSold, nil)
end)
test("V3 the vendor closes first and another opens: still once", function()
    for _, again in ipairs({ true, false }) do
        local w = LateShop({ 2 }, function(w) w.lag = 4 end)
        w.wait(1)
        w.closeVendor()
        if again then w.wait(0.5) w.openVendor() end
        w.wait(40)
        equal(Session(w).junkSold, 1)
        equal(Session(w).junkGold, 10)
    end
end)

test("V5 a refused stack that leaves your bags some other way isn't a sale", function()
    for _, close in ipairs({ false, true }) do
        local w = LateShop({ 2 }, function(w) w.refuseSales = true end)
        w.wait(0.2 + 0.35)
        w.bag[1] = nil
        w.fire("BAG_UPDATE_DELAYED")
        if close then w.closeVendor() end
        w.wait(40)
        equal(Session(w).junkSold, nil)
        equal(Session(w).junkGold, nil)
        hasnt(w.text(), "Sold 1")
    end
end)
test("V5 two equal stacks, one sold and one lost: one sale", function()
    for lost = 1, 2 do
        local w = LateShop({ 2, 2 }, function(w)
            local sell = w.sell
            w.sell = function(slot) if slot ~= lost then sell(slot) end end
        end)
        w.wait(0.25)
        w.bag[lost] = nil
        w.wait(40)
        equal(w.money, 100010 - 50)
        equal(Session(w).junkSold, 1, "lost " .. lost)
        equal(Session(w).junkGold, 10, "lost " .. lost)
    end
end)
test("V5 something else you sell at the same moment doesn't stand in for it", function()
    local w = LateShop({ 2 }, function(w)
        w.refuseSales = true
        w.bag[9] = { link = w.item(302, "Old Sword", 10, 1), count = 1 }
    end)
    w.wait(0.45)
    w.bag[1], w.refuseSales = nil, false
    w.sell(9)
    w.wait(40)
    equal(w.money, 100010 - 50)
    equal(Session(w).junkSold, nil)
end)
test("V5 nor does it while the tab's details are missing", function()
    local w = LateShop({ 2 }, function(w)
        w.refuseSales = true
        w.bag[9] = { link = w.item(302, "Old Sword", 10, 1), count = 1 }
    end)
    w.wait(0.45)
    local comeBack = HideDetails(w)
    w.bag[1], w.refuseSales = nil, false
    w.sell(9)
    w.wait(5)
    comeBack()
    w.wait(40)
    equal(Session(w).junkSold, nil)
end)
test("V5 a full tab, with different or only identical entries, still counts each sale", function()
    for _, same in ipairs({ true, false }) do
        local w = LateShop({ 2, 2, 2 }, function(w)
            for i = 1, 12 do w.addBuyback(w.junk, same and 2 or i, same and 10 or i * 5) end
        end)
        w.wait(8)
        equal(#w.buyback, 12)
        equal(Session(w).junkSold, 3, same and "identical" or "different")
        equal(Session(w).junkGold, 30)
    end
end)
test("V5 a full tab of identical entries doesn't make a lost stack a sale", function()
    local w = LateShop({ 2 }, function(w)
        w.refuseSales = true
        for _ = 1, 12 do w.addBuyback(w.junk, 2, 10) end
    end)
    w.wait(0.5)
    w.bag[1] = nil
    w.fire("MERCHANT_UPDATE")
    w.wait(40)
    equal(Session(w).junkSold, nil)
end)
test("V5 gold or the tab alone is enough proof, if the game doesn't show the other", function()
    for _, proof in ipairs({ "gold", "tab", "no details" }) do
        local w = LateShop({ 2 }, function(w)
            if proof == "gold" then w.addBuyback = function() end end
            if proof == "no details" then w.GetBuybackItemInfo = function() end end
            if proof == "tab" then
                local fixed = w.money
                w.GetMoney = function() return fixed end
            end
        end)
        w.wait(20)
        equal(Session(w).junkSold, 1, proof)
        equal(Session(w).junkGold, 10, proof)
    end
end)
test("V5 moved and then lost, or still busy for a while", function()
    local w = LateShop({ 2 }, function(w) w.refuseSales = true end)
    w.wait(0.35)
    w.bag[7], w.bag[1] = w.bag[1], nil
    w.wait(1)
    w.bag[7] = nil
    w.wait(40)
    equal(Session(w).junkSold, nil, "moved")
    w = LateShop({ 2 })
    w.bag[1].locked = true
    w.wait(1)
    w.bag[1].locked = false
    w.wait(5)
    equal(Session(w).junkSold, 1, "locked")
    equal(Session(w).junkGold, 10, "locked")
end)
test("V5 the vendor closes while sales are on their way", function()
    local w = LateShop({ 1, 2, 3 }, function(w) w.lag = 1 end)
    w.wait(0.3)
    w.closeVendor()
    w.wait(40)
    equal(w.money, 100030)
    equal(Session(w).junkSold, 3)
    equal(Session(w).junkGold, 30)
end)

-- V4. The bag count comes down in steps
local function Steps(start, sold, needs, steps)
    local w, cloth = ClothShop({ start })
    w.quests = { Needs(1, "Big Order", needs) }
    w.staleCount = start
    w.addBuyback(cloth, sold, sold * 5)
    w.fire("MERCHANT_UPDATE")
    w.fire("BAG_UPDATE_DELAYED")
    for _, step in ipairs(steps) do
        w.wait(step[1])
        w.staleCount = step[2]
        if step.event then w.fire("BAG_UPDATE_DELAYED") end
    end
    w.wait(8)
    return w
end
test("V4 the first drop isn't the last word", function()
    for _, event in ipairs({ true, false }) do
        local w = Steps(11, 2, 10, { { 0.08, 10, event = event }, { 0.6, 9, event = event } })
        equal(Times(w, "You sold"), 1)
        has(w.text(), "x2")
        w.click("Buy it back")
        equal(w.buybackCalls, 1)
        w = Steps(12, 2, 10, { { 0.08, 11, event = event }, { 0.6, 10, event = event } })
        hasnt(w.text(), "You sold")
    end
end)
test("V4 two quick sales: only the one that leaves you short is reported", function()
    for _, slowCount in ipairs({ true, false }) do
        local w, cloth = ClothShop({ 12 })
        w.quests = { Needs(1, "Big Order", 10) }
        w.staleCount = slowCount and 12 or 11
        w.addBuyback(cloth, 1, 5)
        w.fire("MERCHANT_UPDATE")
        w.wait(0.2)
        w.staleCount = slowCount and 11 or 9
        w.addBuyback(cloth, 2, 10)
        w.fire("MERCHANT_UPDATE")
        w.wait(0.7)
        w.staleCount = 9
        w.wait(8)
        equal(Times(w, "You sold"), 1)
        has(w.text(), "x2")
    end
end)
test("V4 two sales seen at once, counted down one after the other", function()
    local w, cloth = ClothShop({ 12 })
    w.quests = { Needs(1, "Big Order", 9) }
    w.staleCount = 12
    w.addBuyback(cloth, 2, 10)
    w.addBuyback(cloth, 3, 15)
    w.fire("MERCHANT_UPDATE")
    w.wait(0.4)
    w.staleCount = 10
    w.wait(0.4)
    w.staleCount = 7
    w.wait(8)
    equal(Times(w, "You sold"), 1)
    has(w.text(), "x3")
end)

-- V6. Which item an objective is about
local function Asks(text, name)
    local w = Game(function(w) w.quests = { { id = 1, title = "Order" } } end)
    w.C_QuestLog.GetQuestObjectives = function() return { { type = "item", text = text, numRequired = 10 } } end
    return w.ns.QuestsNeeding(name) ~= nil
end
test("V6 every way the game writes the count", function()
    for _, text in ipairs({ "3/10 Linen Cloth", "Linen Cloth: 3/10", "Linen Cloth : 3/10", "Linen Cloth 3/10",
        "3 / 10 Linen Cloth", "- 3/10 Linen Cloth", "Linen Cloth (3/10)", "Linen Cloth x10", "Linen Cloth x 10", "10 Linen Cloth",
        "10x Linen Cloth", "Linen Cloth", "1,003/1,500 Linen Cloth", "|cffffffffLinen Cloth: 3/10|r",
        "Linen Cloth\194\160: 3/10", "Linen Cloth\239\188\1543/10" }) do
        equal(Asks(text, "Linen Cloth"), true, text)
    end
    equal(Asks("Recipe: Bread: 0/1", "Recipe: Bread"), true)
    equal(Asks("0/1 Crate 2", "Crate 2"), true)
    equal(Asks("0/5 Wolf (Gray) [Old]%d+", "Wolf (Gray) [Old]%d+"), true)
end)
test("V6 a longer or shorter name is another item", function()
    for _, text in ipairs({ "3/10 Bolt of Linen Cloth", "Bolt of Linen Cloth: 3/10", "3/10 Linen Cloth Bag", "Linen Cloth Bag: 3/10",
        "3/10 Linen Cloths", "3/10 Linen", "Recipe: Linen Cloth: 0/1", "3/10 Linen Cloth-Bag", "0/1 Bolt: Linen Cloth",
        "3/10 Fine-Linen Cloth" }) do
        equal(Asks(text, "Linen Cloth"), false, text)
    end
    equal(Asks("Crate 2: 0/1", "Crate"), false)
    equal(Asks("0/1 2 Crate", "Crate"), false)
    equal(Asks("Linen Cloth Linen: 0/1", "Linen"), false)
end)
test("V6 selling cloth when a quest wants bolts stays quiet; the quests that want cloth are all named", function()
    local w, cloth = ClothShop({ 1, 9 })
    w.quests = { { id = 1, title = "Bolts", objectives = { { "Bolt of Linen Cloth", 0, 10 } } } }
    w.sell(2)
    w.wait(8)
    hasnt(w.text(), "You sold")
    w.bag[2] = { link = cloth, count = 9 }
    w.quests = { w.quests[1], Needs(2, "Big Order", 10), Needs(3, "Small Order", 5),
        { id = 4, title = "Bags", objectives = { { "Linen Cloth Bag", 0, 4 }, { "Linen Cloth", 0, 7 } } } }
    w.sell(2)
    w.wait(8)
    equal(Times(w, "You sold"), 1)
    for _, title in ipairs({ "Big Order", "Small Order", "Bags" }) do has(w.text(), "[" .. title .. "]") end
    hasnt(w.text(), "[Bolts]")
end)

---------------------------------------------------------------------------
-- 1.16.0: gear you've grown into
---------------------------------------------------------------------------
-- worn = { [slot] = link }. w.gear(id, name, slot kind, item level, level needed) makes a piece of gear.
local function Wardrobe(level, more)
    return Game(function(w)
        w.level, w.worn = level, {}
        w.GetInventoryItemLink = function(_, slot) return w.worn[slot] end
        w.C_Item.IsEquippableItem = function(link) return w.items[tonumber(link:match("item:(%d+)"))].equip ~= nil end
        w.C_PlayerInfo = { CanUseItem = function(id) return not w.items[id].forbidden end }
        function w.gear(id, name, equip, itemLevel, minLevel)
            local link = w.item(id, name, 10, 2)
            local i = w.items[id]
            i.equip, i.level, i.minLevel, i.class = equip, itemLevel, minLevel, 4
            return link
        end
        function w.levelUp(to)
            w.level = to
            w.fire("PLAYER_LEVEL_UP", to)
        end
        w.worn[5] = w.gear(501, "Old Robe", "INVTYPE_CHEST", 12, 8)
        local Info = w.C_Item.GetItemInfo
        w.C_Item.GetItemInfo = function(link) -- w.loading: an item the game doesn't know yet
            if w.loading and tostring(link):find("item:" .. w.loading .. ":") then return nil end
            return Info(link)
        end
        if more then more(w) end
    end)
end
local function Put(w, ...) for slot, link in ipairs({ ... }) do w.bag[slot] = { link = link, count = 1 } end end

test("G1 levelling up names gear you can wear from now on, once, and only if it's better", function()
    local w = Wardrobe(14)
    Put(w, w.gear(1, "New Robe", "INVTYPE_ROBE", 20, 15), w.gear(2, "Weak Robe", "INVTYPE_ROBE", 9, 15),
        w.gear(3, "Later Robe", "INVTYPE_ROBE", 30, 16))
    w.levelUp(15)
    w.wait(10)
    has(w.text(), "Level 15")
    has(w.text(), "[New Robe]")
    has(w.text(), "item level 20 vs 12 on your")
    hasnt(w.text(), "Weak Robe")
    hasnt(w.text(), "Later Robe")
    w.log = {}
    w.wait(60)
    hasnt(w.text(), "New Robe")
    w.worn[5] = w.bag[1].link
    w.bag[1] = nil
    w.levelUp(16)
    w.wait(10)
    has(w.text(), "[Later Robe]")
end)
test("G2 quiet about gear you could already wear, can't use, or that a quest wants", function()
    local w = Wardrobe(14)
    Put(w, w.gear(1, "Known Robe", "INVTYPE_ROBE", 20, 14), w.gear(2, "Plate", "INVTYPE_CHEST", 40, 15),
        w.gear(3, "Quest Robe", "INVTYPE_ROBE", 25, 15))
    w.items[2].forbidden = true
    w.quests = { { id = 1, title = "Bring it", objectives = { { "Quest Robe", 0, 1 } } } }
    w.levelUp(15)
    w.wait(20)
    hasnt(w.text(), "better")
end)
test("G3 several levels at once, a fight, and only the best for each spot", function()
    local w = Wardrobe(14)
    local fighting = true
    w.InCombatLockdown = function() return fighting end
    Put(w, w.gear(1, "Good Robe", "INVTYPE_ROBE", 20, 15), w.gear(2, "Best Robe", "INVTYPE_ROBE", 24, 16),
        w.gear(3, "Boots", "INVTYPE_FEET", 18, 15))
    w.levelUp(15)
    w.levelUp(16)
    w.wait(20)
    hasnt(w.text(), "better")
    fighting = false
    w.fire("PLAYER_REGEN_ENABLED")
    w.wait(5)
    has(w.text(), "Level 16: you can wear 2 better things")
    has(w.text(), "[Best Robe]")
    has(w.text(), "[Boots]|h|r: item level 18, and that slot is empty")
    hasnt(w.text(), "Good Robe")
end)
test("G4 waits for an item the game is still loading", function()
    local w = Wardrobe(14)
    Put(w, w.gear(1, "Slow Robe", "INVTYPE_ROBE", 20, 15))
    w.loading = 1
    w.levelUp(15)
    w.wait(7)
    hasnt(w.text(), "better")
    w.loading = nil
    w.wait(3)
    has(w.text(), "[Slow Robe]")
    w = Wardrobe(14)
    Put(w, w.gear(1, "Lost Robe", "INVTYPE_ROBE", 20, 15), w.gear(2, "New Robe", "INVTYPE_ROBE", 18, 15))
    w.loading = 1
    w.levelUp(15)
    w.wait(30)
    has(w.text(), "[New Robe]") -- doesn't wait forever
end)
test("G5 its switch, and the button that lists now and later", function()
    local w = Wardrobe(14)
    w.worn[16] = w.gear(7, "Staff", "INVTYPE_2HWEAPON", 10, 5)
    Put(w, w.gear(1, "New Robe", "INVTYPE_ROBE", 20, 15), w.gear(2, "Later Robe", "INVTYPE_ROBE", 30, 18),
        w.gear(3, "Orb", "INVTYPE_HOLDABLE", 16, 5))
    w.cmd("off gearGrown")
    w.log = {}
    w.levelUp(15)
    w.wait(20)
    hasnt(w.text(), "New Robe")
    w.cmd("")
    w.press("Better gear")
    has(w.box(), "[New Robe]")
    has(w.box(), "Level 18: |cffffffff|Hitem:2:|h[Later Robe]")
    has(w.box(), "give up your two-handed weapon")
    w.bag = {}
    Put(w, w.gear(4, "White Shirt", "INVTYPE_BODY", 1, 1), w.gear(5, "Tabard", "INVTYPE_TABARD", 1, 1))
    w.press("Better gear")
    has(w.box(), "Nothing in your bags")
end)
test("G6 a two-handed weapon says what would have to come off", function()
    local w = Wardrobe(14)
    w.worn[16], w.worn[17] = w.gear(7, "Dagger", "INVTYPE_WEAPON", 10, 5), w.gear(8, "Orb", "INVTYPE_HOLDABLE", 10, 5)
    Put(w, w.gear(1, "Staff", "INVTYPE_2HWEAPON", 20, 15))
    w.levelUp(15)
    w.wait(10)
    has(w.text(), "needs both hands, so your |cffffffff|Hitem:8:|h[Orb]|h|r would have to come off")
end)

---------------------------------------------------------------------------
-- 1.16.0: flight masters you haven't visited
---------------------------------------------------------------------------
-- Zone 10 is 1000 yards across and lies on continent 2. nodes = { { id, name, x, y, faction, new } }
local function Airfield(nodes, before)
    return Game(function(w)
        w.Enum.FlightPathFaction = { Neutral = 0, Horde = 1, Alliance = 2 }
        w.C_Map.GetMapInfo = function(map)
            return map == 10 and { name = "Forest", mapType = 3, parentMapID = 2 } or { name = "Land", mapType = 2 }
        end
        w.nodes, w.reads = nodes, 0
        w.C_TaxiMap = { GetTaxiNodesForMap = function()
            local out = {}
            w.reads = w.reads + 1
            for _, n in ipairs(w.nodes) do
                out[#out + 1] = { nodeID = n[1], name = n[2], position = Position(n[3], n[4]), faction = n[5] or 0,
                    isUndiscovered = n[6] ~= false }
            end
            return out
        end }
        if before then before(w) end
    end)
end

test("F1 says so once when you come within 300 yards, and the link points the arrow", function()
    local w = Airfield({ { 5, "Oak Post, Forest", 0.5, 0.1 } })
    w.wait(30)
    hasnt(w.text(), "flight master")
    w.at = { 10, 0.5, 0.35 }
    w.wait(6)
    has(w.text(), "You haven't visited the flight master close by: Oak Post, Forest 50.0, 10.0, about 250 yards north")
    w.click("Point the arrow")
    equal(w.ns.GetWaypoint().y, 0.1)
    equal(w.ns.GetWaypoint().note, "Oak Post, Forest")
    w.log = {}
    w.at = { 10, 0.5, 0.9 }
    w.wait(90)
    w.at = { 10, 0.5, 0.35 }
    w.wait(30)
    hasnt(w.text(), "haven't visited")
end)
test("F2 quiet about known and enemy ones, in a fight, in the air and while dead", function()
    local w = Airfield({ { 5, "Known", 0.5, 0.5, 0, false }, { 6, "Enemy", 0.5, 0.5, 1 } })
    w.wait(20)
    hasnt(w.text(), "flight master")
    for _, what in ipairs({ "InCombatLockdown", "UnitOnTaxi", "UnitIsDeadOrGhost" }) do
        local busy = true
        local g = Airfield({ { 5, "Oak Post", 0.5, 0.5 } }, function(g) g[what] = function() return busy end end)
        g.wait(20)
        hasnt(g.text(), "flight master")
        busy = false
        g.wait(6)
        has(g.text(), "Oak Post")
    end
end)
test("F3 talking to one counts as visiting it, even if the map still says it's new", function()
    local w = Airfield({ { 5, "Oak Post", 0.5, 0.5 }, { 6, "Far Post", 0.9, 0.9 } }, function(w)
        w.C_TaxiMap.Real = w.C_TaxiMap.GetTaxiNodesForMap
        w.at = nil
    end)
    w.at = { 10, 0.5, 0.5 }
    w.npc = "Gryphon Master"
    w.fire("TAXIMAP_OPENED", 1)
    w.wait(30)
    hasnt(w.text(), "haven't visited")
    w.cmd("flights")
    hasnt(w.text(), "Oak Post")
    has(w.text(), "Far Post")
end)
test("F4 the list: closest first, each once, and only ten", function()
    local nodes = {}
    for i = 1, 13 do nodes[i] = { i, "Post " .. i, 0.5, 0.5 + 0.03 * (14 - i) } end
    local w = Airfield(nodes, function(w) w.at = { 10, 0.5, 0 } end)
    w.cmd("flights")
    local first, second = w.text():find("Post 13", 1, true), w.text():find("Post 12", 1, true)
    assert(first and second and first < second, w.text())
    has(w.text(), "and 3 more")
    equal(select(2, w.text():gsub("Post 13", "")), 1)
    w.nodes = {}
    w.log = {}
    w.cmd("flights")
    has(w.text(), "no flight master")
end)
test("F5 its switch stops the checks, and the map isn't read all the time", function()
    local w = Airfield({ { 5, "Oak Post", 0.5, 0.1 } })
    w.reads = 0
    w.wait(60)
    assert(w.reads <= 4, "read the map " .. w.reads .. " times in a minute")
    w.cmd("off newFlights")
    w.reads, w.log = 0, {}
    w.at = { 10, 0.5, 0.2 }
    w.wait(120)
    equal(w.reads, 0)
    hasnt(w.text(), "Oak Post")
    w.cmd("on newFlights")
    w.wait(6)
    has(w.text(), "Oak Post")
end)
test("F6 game versions without flight points on the map, and places without a position", function()
    local w = Game()
    w.cmd("flights")
    has(w.text(), "doesn't share flight masters")
    w = Airfield({ { 5, "Oak Post", 0.5, 0.5 } }, function(w) w.at = nil end)
    w.wait(30)
    hasnt(w.text(), "Oak Post")
end)

---------------------------------------------------------------------------
-- 1.16.0: the problem report
---------------------------------------------------------------------------
-- Here errors go where they would in the game, instead of failing the test.
local function Shaky(before)
    return Game(function(w)
        w.shown = {}
        w.geterrorhandler = function() return function(err)
            w.shown[#w.shown + 1] = err
            if w.ScriptErrorsFrame then w.ScriptErrorsFrame:DisplayMessageInternal(err, 0, "") end
        end end
        w.xpcall = function(fn, handler, ...)
            local result = { pcall(fn, ...) }
            if not result[1] then handler(result[2]) end
            return unpack(result)
        end
        w.hooksecurefunc = function(object, name, after)
            if type(object) == "string" then return end
            local original = object[name]
            object[name] = function(...) original(...) after(...) end
        end
        w.ScriptErrorsFrame = { DisplayMessageInternal = function() end }
        w.GetBuildInfo = function() return "1.60.1", "70000", "Dec 1 2026", 16001 end
        w.GetLocale = function() return "enUS" end
        w.GetGuildInfo = function() return "Night Owls" end
        if before then before(w) end
    end)
end
local function Broken(w, text) w.ns.On("TEST", function() error("Interface/AddOns/Streamline/Loot.lua:12: " .. text, 0) end) end

test("R1 an error is still shown by the game, counted once, and mentioned in chat once", function()
    local w = Shaky()
    Broken(w, "attempt to index field 'x' (a nil value)")
    for _ = 1, 3 do w.fire("TEST") end
    w.wait(30)
    equal(#w.shown, 3)
    equal(select(2, w.text():gsub("didn't work just now", "")), 1)
    local report = w.ns.ReportText()
    has(report, "1. Loot.lua:12: attempt to index field 'x' (a nil value) (3 times, just now)")
    hasnt(report, "2. ")
end)
test("R2 errors from clicks count too, other addons' don't", function()
    local w = Shaky()
    w.ScriptErrorsFrame:DisplayMessageInternal("Interface/AddOns/Streamline/Tools.lua:5: bad click", 0,
        '[string "@Interface/AddOns/Streamline/Tools.lua"]:5: in function <Interface/AddOns/Streamline/Tools.lua:1>\n'
        .. '[string "@Interface/AddOns/Streamline/Options.lua"]:77: in function "x"')
    w.ScriptErrorsFrame:DisplayMessageInternal("Interface/AddOns/Other/Main.lua:5: not ours\nAddOns/Streamline/Core.lua", 0, "")
    w.ScriptErrorsFrame:DisplayMessageInternal("Interface/AddOns/Streamline/Tools.lua:6: a warning", 1, "")
    w.fire("ADDON_ACTION_FORBIDDEN", "Streamline", "CastSpell()")
    w.fire("ADDON_ACTION_FORBIDDEN", "Other", "Jump()")
    local report = w.ns.ReportText()
    has(report, "Tools.lua:5: bad click")
    has(report, "from Options.lua:77")
    has(report, "The game blocked CastSpell()")
    hasnt(report, "not ours")
    hasnt(report, "a warning")
    hasnt(report, "Jump")
end)
test("R3 no names, realms, guilds, notes or folders in it", function()
    local w = Shaky(function(w)
        w.party = { { name = "Brunhild" } }
        w.target = "Zugzug"
        w.StreamlineAltsDB = { Home = { Bankalt = { bags = {}, bank = {} } } }
        w.StreamlineDB = { notes = { ["grumpy-farrealm"] = "secret note" } }
    end)
    Broken(w, "no value for Brunhild, Zugzug, BANKALT, grumpy of FarRealm, <Night Owls>, Home and Me in C:\\Games\\Me\\x.lua "
        .. "|cffff0000|Hplayer:Brunhild|h[Brunhild]|h|r but Mender and Homestead stay")
    w.fire("TEST")
    local report = w.ns.ReportText()
    for _, name in ipairs({ "Brunhild", "Zugzug", "BANKALT", "grumpy", "FarRealm", "Night Owls", "Games", "secret", "|" }) do
        hasnt(report, name)
    end
    hasnt(report, " Me ")
    hasnt(report, "Home ")
    has(report, "Mender and Homestead stay")
    hasnt(w.ns.ReportLink(), "Brunhild")
    for _, p in ipairs(w.StreamlineDB.problems) do hasnt(p.what, "Brunhild") end
end)
test("R4 the window: read-only boxes, one click to select, and a link that fills in the page", function()
    local w = Shaky()
    w.cmd("off coordinates")
    w.ns.SetSize("arrowSize", 120)
    w.cmd("")
    w.press("Report a problem")
    assert(w.StreamlineReportFrame:IsShown())
    local boxes = {}
    for _, f in ipairs(w.all) do if f.kind == "EditBox" and f.full then boxes[#boxes + 1] = f end end
    equal(#boxes, 2)
    local report, link = boxes[1], boxes[2]
    has(report.text, "game 1.60.1 (70000, 16001), language enUS")
    has(report.text, "Turned off: Coordinates under the minimap")
    has(report.text, "Sizes: arrow 120%")
    has(report.text, "hasn't noticed any errors")
    assert(link.text:find("^https://github%.com/jtpsinc/Streamline/issues/new%?title=[%w%%%-_%.~%+]+&body=[%w%%%-_%.~%+]+$"), link.text)
    local body = link.text:match("&body=(.*)$"):gsub("%+", " "):gsub("%%(%x%x)", function(x) return string.char(tonumber(x, 16)) end)
    has(body, report.text)
    local before = report.text
    report.text = "oops"
    report.scripts.OnTextChanged(report, true)
    equal(report.text, before)
    local selected
    function link.HighlightText() selected = true end
    w.press("Select the link")
    assert(selected)
end)
test("R5 the longest report still fits in a link", function()
    local w = Shaky()
    for _, opt in ipairs(w.ns.options) do w.ns.db[opt.key] = not w.ns.defaults[opt.key] end
    for i = 1, 9 do
        w.ns.RecordProblem("Interface/AddOns/Streamline/Loot.lua:" .. i .. ": " .. ("h\195\169 (x) "):rep(200))
    end
    assert(#w.ns.ReportLink() < 8000, "the link has " .. #w.ns.ReportLink() .. " characters")
    equal(#w.ns.db.problems, 5)
    has(w.ns.ReportText(), "Loot.lua:9")
    hasnt(w.ns.ReportText(), "Loot.lua:4:")
end)
test("R6 its switch, errors before the settings load, and errors of an older version", function()
    local w = Shaky(function(w)
        w.C_AddOns = { GetAddOnMetadata = function() return w.version or "2" end }
        w.StreamlineDB = { problems = { { what = "old one", count = 1, at = 1, version = "1" } } }
        -- An error while the addon is still loading, as soon as it listens for them.
        w.hooksecurefunc = function(object, _, after)
            if type(object) == "string" then return end
            after(object, "Interface/AddOns/Streamline/Loot.lua:9: early one", 0, "")
        end
    end)
    hasnt(w.ns.ReportText(), "old one")
    has(w.ns.ReportText(), "Loot.lua:9: early one")
    w.cmd("off problemNotice")
    w.log = {}
    Broken(w, "quiet one")
    w.fire("TEST")
    w.wait(10)
    hasnt(w.text(), "didn't work")
    has(w.ns.ReportText(), "quiet one")
end)
test("R7 a button that fails says so and offers the report", function()
    local w = Shaky()
    w.ns.CheckCommand = function() error("Interface/AddOns/Streamline/Supplies.lua:3: oh no", 0) end
    w.cmd("")
    w.press("Gear and supplies")
    has(w.box(), "Something went wrong")
    has(w.box(), "[Report a problem]")
    has(w.ns.ReportText(), "Supplies.lua:3: oh no")
end)

print(("%d regression tests, %d passed, %d failed"):format(total, total - failed, failed))
if failed > 0 then error("some tests failed", 0) end
