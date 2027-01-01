-- Streamline: the Tools page of the Streamline window. It has a button for everything the chat commands
-- do, and shows the answer in the box under the buttons, so you never have to type.
local _, ns = ...

local ItemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon

local LEFT, WIDTH, GAP, ROW = 16, 139, 6, 28 -- four buttons to a row
local BOX_HEIGHT = 190
local GOLD = { 1, 5, 10, 25, 50, 75, 100, 150, 200, 300, 400, 500, 750, 1000, 2000, 3000, 5000, 10000 }
local AMOUNTS = { 1, 5, 10, 15, 20, 30, 40, 60, 80, 100, 200, 400, 600, 800, 1000 }

local boxText, boxPage, boxScroll -- the answer box
local list = {}          -- the lines of the answer it shows
local again              -- { fn, arg } that makes the list in it, to show it again after a change
local refreshers = {}

local goalLevel, goalGold
local restockItem, restockCount = nil, 20

local function Refresh()
    for _, fn in ipairs(refreshers) do fn() end
end
ns.RefreshTools = Refresh

---------------------------------------------------------------------------
-- The answer box
---------------------------------------------------------------------------
local shown = 0          -- counts up each time the box changes
local function Fill(lines)
    shown = shown + 1
    boxText:SetText(table.concat(lines, "\n"))
    boxPage:SetHeight(boxText:GetStringHeight() + 20)
    boxScroll:SetVerticalScroll(0)
end

-- Lists of items can be missing names the game is still loading. Look again in a second, a few times,
-- unless the box shows something else by then.
local function LookAgain(redo, tries)
    if not ns.loadingItems or tries == 0 then return end
    local this = shown
    C_Timer.After(1, function() if shown == this then redo(tries - 1) end end)
end

-- Run something and show what it says. from = what makes the list it ends with, if it does.
local function Run(fn, arg, from, silent, tries)
    ns.loadingItems = nil
    list = ns.Catch(fn, arg)
    if #list == 0 then list[1] = silent or "Done." end
    again = from
    Fill(list)
    Refresh()
    LookAgain(function(left) Run(fn, arg, from, silent, left) end, tries or 3)
end

local function ShowList(fn, arg) Run(fn, arg, { fn, arg }) end

-- Clickable text in the answer: what it says goes on top, with the list still under it.
local function FollowLink(_, link, text, mouseButton, tries)
    local ours, changed
    ns.loadingItems = nil
    local lines = ns.Catch(function() ours, changed = ns.FollowLink(link) end)
    if not ours then
        pcall(SetItemRef, link, text, mouseButton) -- an item
        return
    end
    if changed and again then list = ns.Catch(again[1], again[2]) end
    if #lines > 0 then lines[#lines + 1] = " " end
    for _, line in ipairs(list) do lines[#lines + 1] = line end
    Fill(lines)
    Refresh()
    LookAgain(function(left) FollowLink(nil, link, text, mouseButton, left) end, tries or 3)
end

local function BuildBox(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetPoint("BOTTOMLEFT", 8, 2)
    frame:SetPoint("BOTTOMRIGHT", -4, 2)
    frame:SetHeight(BOX_HEIGHT)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.5)

    boxPage, boxScroll = ns.MakeScrollPage(frame)
    boxText = boxPage:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    boxText:SetPoint("TOPLEFT", 8, -6)
    boxText:SetWidth(575)
    boxText:SetJustifyH("LEFT")
    boxText:SetSpacing(3)
    boxPage:EnableMouse(true)
    boxPage:SetHyperlinksEnabled(true)
    boxPage:SetScript("OnHyperlinkClick", FollowLink)
    boxPage:SetScript("OnHyperlinkEnter", function(self, link)
        if not tostring(link):find("^item:") then return end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        pcall(GameTooltip.SetHyperlink, GameTooltip, link)
        GameTooltip:Show()
    end)
    boxPage:SetScript("OnHyperlinkLeave", GameTooltip_Hide)
    Fill({ "Click a button and the answer shows here.",
        "Words in [brackets] can be clicked too, such as a quest's name or Point the arrow." })
end

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------
local function AddTip(widget, title, text)
    widget:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        GameTooltip:AddLine(text, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", GameTooltip_Hide)
end

local function Header(page, y, text)
    local header = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    header:SetPoint("TOPLEFT", LEFT, y)
    header:SetText(text)
    return y - 18
end

local function Label(page, x, y, width, font)
    local label = page:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", x, y - 6)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end

-- Each entry: { text, tip, what it does }. Returns where the next row goes.
local function Grid(page, y, entries)
    for i, e in ipairs(entries) do
        local button = ns.MakeButton(page, e[1], WIDTH)
        button:SetPoint("TOPLEFT", LEFT + (i - 1) % 4 * (WIDTH + GAP), y - math.floor((i - 1) / 4) * ROW)
        if e.confirm then ns.ConfirmClick(button, e[1], e[3]) else button:SetScript("OnClick", e[3]) end
        AddTip(button, e[1], e[2])
    end
    return y - math.ceil(#entries / 4) * ROW - 8
end

-- [-] value [+]. text() gives the value to show, and step(1) or step(-1) changes it.
local function Stepper(page, x, y, width, text, step)
    local minus = ns.MakeButton(page, "-", 24)
    minus:SetPoint("TOPLEFT", x, y)
    minus:SetScript("OnClick", function() step(-1); Refresh() end)
    local value = Label(page, x + 26, y, width)
    value:SetJustifyH("CENTER")
    local plus = ns.MakeButton(page, "+", 24)
    plus:SetPoint("TOPLEFT", x + 28 + width, y)
    plus:SetScript("OnClick", function() step(1); Refresh() end)
    refreshers[#refreshers + 1] = function() value:SetText(text()) end
end

-- The next number up or down in one of the lists at the top.
local function Next(numbers, value, way)
    if way > 0 then
        for _, n in ipairs(numbers) do if n > value then return n end end
    else
        for i = #numbers, 1, -1 do if numbers[i] < value then return numbers[i] end end
    end
    return value
end

---------------------------------------------------------------------------
-- A square you can drop an item on, and a box to write in
---------------------------------------------------------------------------
-- take(id) runs when an item is dropped. Returns the square's icon.
local function ItemSquare(page, y, title, tip, take)
    local slot = CreateFrame("Button", nil, page)
    slot:SetSize(30, 30)
    slot:SetPoint("TOPLEFT", LEFT, y + 2)
    local edge = slot:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints()
    edge:SetColorTexture(0.6, 0.6, 0.6, 0.6)
    local back = slot:CreateTexture(nil, "BORDER")
    back:SetPoint("TOPLEFT", 1, -1)
    back:SetPoint("BOTTOMRIGHT", -1, 1)
    back:SetColorTexture(0, 0, 0, 0.9)
    local icon = slot:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    local function TakeFromCursor()
        local kind, id = GetCursorInfo()
        if kind == "merchant" and GetMerchantItemID then kind, id = "item", GetMerchantItemID(id) end
        if kind ~= "item" or not id then
            Run(function() ns.Print("Pick up an item from your bags or a vendor and drop it on the square.", true) end)
            return
        end
        ClearCursor()
        take(id)
    end
    slot:SetScript("OnReceiveDrag", TakeFromCursor)
    slot:SetScript("OnClick", TakeFromCursor)
    AddTip(slot, title, tip)
    return icon
end

-- done(text) runs on Enter. Returns the box, or nil if this game version has none.
local function TextBox(page, x, y, width, done)
    local ok, edit = pcall(CreateFrame, "EditBox", nil, page, "InputBoxTemplate")
    if not ok then return nil end
    edit:SetSize(width, 22)
    edit:SetPoint("TOPLEFT", x, y - 1)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(200)
    function edit.Done()
        edit:ClearFocus()
        done((edit:GetText() or ""):match("^%s*(.-)%s*$"))
    end
    edit:SetScript("OnEnterPressed", edit.Done)
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    return edit
end

---------------------------------------------------------------------------
-- Find an item: which of your characters has it
---------------------------------------------------------------------------
local function BuildFind(page, y)
    local function Find(what) Run(ns.FindItem, what) end
    local icon
    icon = ItemSquare(page, y, "Item to find", "Drag an item here from your bags to see which of your characters have it, and "
        .. "how many.", function(id)
        icon:SetTexture(ItemIcon and ItemIcon(id) or nil)
        Find(id)
    end)
    local edit = TextBox(page, LEFT + 44, y, WIDTH * 3 + GAP * 2 - 50, Find)
    local find = ns.MakeButton(page, "Find", WIDTH)
    find:SetPoint("TOPLEFT", LEFT + 3 * (WIDTH + GAP), y)
    find:SetScript("OnClick", function() if edit then edit.Done() else Find("") end end)
    AddTip(find, "Find", "Looks for the name in the box in the bags and banks of all your characters on this realm. "
        .. "To see everything one of them has, click My characters, then Items.")
    return y - ROW - 12
end

---------------------------------------------------------------------------
-- Restock: drop an item on the square, pick how many, add it
---------------------------------------------------------------------------
local function AddRestock()
    if not restockItem then
        ns.Print("First drag an item from your bags or a vendor onto the square.", true)
        return
    end
    ns.RestockCommand(("add %d %d"):format(restockItem, restockCount))
    ns.RestockCommand("list")
end

local function BuildRestock(page, y)
    local icon = ItemSquare(page, y, "Item to restock", "Drag an item here from your bags or a vendor. Streamline buys more of "
        .. "it at vendors that sell it, up to the number you pick.", function(id)
        restockItem = id
        Refresh()
    end)

    local name = Label(page, LEFT + 36, y, 200)
    refreshers[#refreshers + 1] = function()
        local link = restockItem and select(2, ns.GetItemInfo(restockItem))
        name:SetText(link or (restockItem and "item " .. restockItem) or "Drag an item onto the square")
        icon:SetTexture(restockItem and ItemIcon and ItemIcon(restockItem) or nil)
    end
    Stepper(page, LEFT + 250, y, 60, function() return "Keep " .. restockCount end,
        function(way) restockCount = Next(AMOUNTS, restockCount, way) end)
    local add = ns.MakeButton(page, "Add to restock list", WIDTH)
    add:SetPoint("TOPLEFT", LEFT + 3 * (WIDTH + GAP), y)
    add:SetScript("OnClick", function() Run(AddRestock, nil, { ns.RestockCommand, "list" }) end)
    return y - ROW - 12
end

---------------------------------------------------------------------------
-- Goals: a level or an amount of gold
---------------------------------------------------------------------------
local function LowestGoldGoal()
    local have = math.floor(GetMoney() / 10000)
    return math.max(Next(GOLD, have, 1), have + 1)
end

local function BuildGoals(page, y)
    Stepper(page, LEFT, y, 70, function()
        goalLevel = math.max(goalLevel or 0, UnitLevel("player") + 1)
        return "Level " .. goalLevel
    end, function(way) goalLevel = goalLevel + way end)
    local setLevel = ns.MakeButton(page, "Set", 50)
    setLevel:SetPoint("TOPLEFT", LEFT + 126, y)
    setLevel:SetScript("OnClick", function() Run(ns.GoalCommand, tostring(goalLevel)) end)

    Stepper(page, LEFT + 200, y, 80, function()
        goalGold = math.max(goalGold or 0, LowestGoldGoal())
        return ns.Num(goalGold) .. " gold"
    end, function(way) goalGold = Next(GOLD, goalGold, way) end)
    local setGold = ns.MakeButton(page, "Set", 50)
    setGold:SetPoint("TOPLEFT", LEFT + 336, y)
    setGold:SetScript("OnClick", function() Run(ns.GoalCommand, "gold " .. goalGold) end)

    local clear = ns.MakeButton(page, "Clear goal", WIDTH)
    clear:SetPoint("TOPLEFT", LEFT + 3 * (WIDTH + GAP), y)
    clear:SetScript("OnClick", function() Run(ns.GoalCommand, "clear") end)
    return y - ROW - 8
end

---------------------------------------------------------------------------
-- Sizes
---------------------------------------------------------------------------
local SIZES = {
    { "arrowSize", "Arrow" }, { "textSize", "Messages" }, { "barSize", "Bars" }, { "cardSize", "Card" },
}

local function BuildSizes(page, y)
    for i, s in ipairs(SIZES) do
        local size, name = s[1], s[2]
        Stepper(page, LEFT + (i - 1) * (WIDTH + GAP), y, WIDTH - 52, function() return ("%s %d%%"):format(name, ns.db[size]) end,
            function(way)
                ns.SetSize(size, ns.db[size] + way * 10)
                -- Something to look at, if it isn't on your screen already.
                if size == "textSize" then ns.ScreenText("Big messages look like this") end
                if size == "cardSize" then ns.PreviewCard() end
            end)
    end
    return y - ROW - 8
end

---------------------------------------------------------------------------
-- Notes about your target
---------------------------------------------------------------------------
local function QuickNote(text)
    return { text, "Adds \"" .. text .. "\" to your note about the player you have targeted.",
        function() Run(ns.AddToNote, text) end }
end

local function BuildOwnNote(page, y)
    local edit
    edit = TextBox(page, LEFT + 8, y, WIDTH * 3 + GAP * 2 - 8, function(text)
        if text == "" then
            Run(function() ns.Print("Write something in the box first, or use one of the buttons above it.", true) end)
            return
        end
        -- What you wrote stays in the box until it's really saved.
        local saved
        Run(function() saved = ns.AddToNote(text) end)
        if saved then edit:SetText("") end
    end)
    if not edit then return y end
    local save = ns.MakeButton(page, "Save my own words", WIDTH)
    save:SetPoint("TOPLEFT", LEFT + 3 * (WIDTH + GAP), y)
    save:SetScript("OnClick", edit.Done)
    return y - ROW - 8
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
local function Nearest(label, kind, what)
    return { label, ("Points the arrow at the closest %s you've used."):format(what),
        function() Run(ns.PointToService, kind) end }
end

function ns.BuildTools(parent)
    local top = CreateFrame("Frame", nil, parent)
    top:SetPoint("TOPLEFT")
    top:SetPoint("BOTTOMRIGHT", 0, BOX_HEIGHT + 8)
    local page = ns.MakeScrollPage(top)
    BuildBox(parent)

    local y = Header(page, -6, "Show me")
    y = Grid(page, y, {
        { "Where to go", "Every quest, nearest first, with its place, distance and direction. Click a name for details, or "
            .. "Point the arrow.", function() ShowList(ns.WhereCommand, "") end },
        { "Quest list", "Your quests by zone, with their experience and gold and about how long each will take.",
            function() ShowList(ns.QuestsCommand) end },
        { "Dungeon quests", "Your quests for dungeons and raids, and what each still needs. Inside one, those for it come first.",
            function() ShowList(ns.DungeonCommand) end },
        { "Group quests", "Which quests your group shares, what everyone still needs, and links to share the rest.",
            function() ShowList(ns.GroupCommand) end },
        { "New spells", "What you can learn from the trainers you've visited and what it costs, and any talent points you "
            .. "haven't spent.", function() ShowList(ns.SpellsAndTalents) end },
        { "Gear and supplies", "How worn your gear is, and how much food, water and ammo you have.",
            function() ShowList(ns.CheckCommand) end },
        { "Better gear", "Gear in your bags that beats what you're wearing, by item level, now and at later levels.",
            function() ShowList(ns.GearCommand) end },
        { "Old spell ranks", "Spells on your action bars that you know a higher rank of.",
            function() ShowList(ns.RanksCommand) end },
        { "New flight masters", "Flight masters you haven't visited yet, closest first, with links that point the arrow.",
            function() ShowList(ns.FlightsCommand) end },
        { "Hearthstone", "Where your hearthstone takes you, when it's ready, and how much rested experience you have.",
            function() ShowList(ns.HearthCommand) end },
        { "This level", "Time, kills, quests, deaths and gold since this level began.",
            function() ShowList(ns.LevelCommand) end },
        { "Attacks", "Attacks, fights and damage this session.", function() ShowList(ns.AttacksCommand) end },
        { "Performance", "Frame rate, addon CPU and memory use, and your graphics card.",
            function() ShowList(ns.PerfCommand) end },
        { "My characters", "Gold and levels of all your characters on this realm, and what each one has.",
            function() ShowList(ns.AltsCommand, "") end },
        { "Profession help", "With a profession window open: what can still raise your skill, and the materials you need.",
            function() ShowList(ns.ShoppingCommand) end },
        { "Player notes", "Every note you've written about other players.", function() ShowList(ns.NotesCommand) end },
        { "Restock list", "What Streamline keeps stocked for you at vendors. Change or remove items right in the list.",
            function() ShowList(ns.RestockCommand, "list") end },
        { "Stats window", "Your play stats, this session and all time.", function()
            ns.CloseOptions() -- so what opens next isn't hidden behind it
            ns.ToggleStats()
        end },
    })

    y = Header(page, y, "Arrow  |cffaaaaaa(or click a quest, or put a pin on the map)|r")
    y = Grid(page, y, {
        { "Nearest quest", "Points the arrow at the quest closest to you.", function() Run(ns.PointToNearest) end },
        { "My trainer", "Points the arrow at the trainer who can teach you the most right now.",
            function() Run(ns.PointToTrainer) end },
        Nearest("Repairs", "repair", "vendor who repairs gear"),
        Nearest("Vendor", "vendor", "vendor"),
        Nearest("Mailbox", "mail", "mailbox"),
        { "Flight master", "Points the arrow at the closest flight master on the map or that you've talked to.",
            function() Run(ns.PointToService, "flight") end },
        Nearest("Inn", "inn", "innkeeper"),
        { "Herbs", "Points the arrow at the closest spot where you've picked herbs. Click again for the next one.",
            function() Run(ns.PointToGather, "herb") end },
        { "Ore", "Points the arrow at the closest spot where you've mined. Click again for the next one.",
            function() Run(ns.PointToGather, "ore") end },
        { "Mark this spot", "Remembers where you're standing, so the arrow can lead you back here.",
            function() Run(ns.MarkSpot) end },
        { "Clear the arrow", "Removes the arrow until you pick something, or accept a new quest.",
            function() Run(ns.WayCommand, "clear") end },
    })

    y = Header(page, y, "Do it now")
    y = Grid(page, y, {
        { "Sort my bags", "Uses the game's own bag sort.", function() Run(ns.SortBags) end },
        { "Sell gray junk", "Sells your gray items. A vendor must be open.",
            function() Run(ns.SellJunk, true, nil, "Selling your gray junk.") end },
        { "Move quest button", "Unlocks the quest item button so you can drag it. Right-click it when you're done.",
            function()
                ns.CloseOptions()
                ns.ToggleMover()
            end },
        { "New stats session", "Starts a fresh stats session. Your all-time stats are kept.",
            function() Run(ns.StatsCommand, "session") end },
        { "Erase all stats", "Erases this character's all-time stats. This can't be undone, so it takes two clicks.",
            function() Run(ns.StatsCommand, "reset yes") end, confirm = true },
        { "Report a problem", "Makes a report with Streamline's version, your switches and any errors, without any names, "
            .. "for you to copy to GitHub. Nothing is sent by itself.", function() ns.OpenReport() end },
    })

    y = BuildFind(page, Header(page, y, "Find an item  |cffaaaaaa(drop it on the square, or write part of its name)|r") - 2)
    y = BuildGoals(page, Header(page, y, "Goal"))
    y = BuildRestock(page, Header(page, y, "Restock at vendors") - 2)

    y = Header(page, y, "Note about your target")
    y = Grid(page, y, {
        QuickNote("Friendly"), QuickNote("Good player"), QuickNote("Avoid"),
        { "Remove note", "Shows your note about the player you have targeted, with a link to remove it.",
            function() ShowList(ns.AskToRemoveNote) end },
    }) + 6
    y = BuildOwnNote(page, y)

    y = BuildSizes(page, Header(page, y, "Sizes  |cffaaaaaa(the arrow, big messages, bars and quest card)|r"))

    y = Header(page, y, "Warn me when my bags have this many free slots")
    Stepper(page, LEFT, y, 70, function() return ns.db.bagWarnAt .. (ns.db.bagWarnAt == 1 and " slot" or " slots") end,
        function(way) ns.db.bagWarnAt = math.max(0, math.min(30, ns.db.bagWarnAt + way)) end)

    page:SetHeight(-y + ROW + 12)
end
