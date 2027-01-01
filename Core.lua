-- Streamline: shared setup, saved settings, event handling and slash commands.
local ADDON, ns = ...
ns.name = ADDON

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
ns.defaults = {
    -- Questing
    autoAccept     = true,
    autoTurnIn     = true,
    autoGossip     = true,
    skipTrivial    = true,
    bestReward     = true,
    questTiming    = true,
    groupFinder    = true,
    questGuide     = true,
    questArrow     = true,
    dungeonQuests  = true,
    groupQuests    = true,
    -- Inventory
    sellJunk       = true,
    autoRepair     = true,
    guildRepair    = true,
    restock        = true,
    fastLoot       = true,
    trackAlts      = true,
    auctionPrices  = true,
    sellProtect    = true,
    -- Loot
    lootAdvice     = true,
    lootAdviceJunk = false,
    dropAdvice     = true,
    -- Stats
    trackStats     = true,
    combatStats    = true,
    levelRecap     = true,
    -- Travel
    servicePlaces  = true,
    newFlights     = true,
    gatherSpots    = true,
    innReminder    = true,
    -- On your screen
    questCard      = true,
    questItemButton = true,
    questTimer     = true,
    goalBar        = true,
    flightTimer    = true,
    waypointArrow  = true,
    clickArrow     = true,
    corpseArrow    = true,
    coords         = true,
    perfBar        = true,
    mailCollect    = true,
    minimapButton  = true,
    -- Tooltips
    questTooltip   = true,
    altTooltip     = true,
    priceTooltip   = true,
    playerNotes    = true,
    -- Alerts
    questDoneAlert = true,
    leaveReminder  = true,
    bagWarn        = true,
    bagWarnAt      = 3,
    rareAlert      = true,
    treasureAlert  = true,
    buffReminder   = true,
    petReminder    = true,
    groupNotes     = true,
    rankWarn       = true,
    trainWarn      = true,
    talentWarn     = true,
    gearGrown      = true,
    gearWarn       = true,
    supplyWarn     = true,
    -- Other
    declineDuels   = false,
    screenText     = true,
    sounds         = true,
    quiet          = false,
    problemNotice  = true,
    -- Sizes, in percent of normal. Changed with ns.SetSize.
    arrowSize      = 100,
    textSize       = 100,
    barSize        = 100,
    cardSize       = 100,
}

-- Switches that used to be part of another one. The first time they load they copy that one's
-- setting, so something you had turned off doesn't come back on.
local SPLIT_FROM = {
    dropAdvice    = "lootAdvice",
    priceTooltip  = "auctionPrices",
    treasureAlert = "rareAlert",
    petReminder   = "buffReminder",
    groupNotes    = "playerNotes",
}

local function NoQuestPlaces()
    if ns.CanLocateQuests and not ns.CanLocateQuests() then
        return "This game version doesn't share quest locations with addons."
    end
end

-- On/off options, in the order the options window shows them.
--   needs  another option (or a list, any one of which will do) this one does nothing without
--   idle   returns why there's nothing to see right now even though it's on, or nil
--   keep   "Turn everything off" leaves this one as it is
ns.options = {
    { section = "Questing", key = "autoAccept", label = "Accept quests automatically",
      tip = "Accepts a quest as soon as its text opens. Hold Shift to read it first." },
    { section = "Questing", key = "autoTurnIn", label = "Turn in finished quests automatically",
      tip = "Completes quests you've finished. Stops and lets you decide when you must pick a reward or pay gold." },
    { section = "Questing", key = "autoGossip", label = "Pick quests from NPC dialog",
      needs = { "autoTurnIn", "autoAccept" },
      tip = "When an NPC offers quests, opens your finished ones first, then new ones, so you don't have to click "
        .. "through. Opens finished ones only while turning in is on, and new ones only while accepting is on." },
    { section = "Questing", key = "skipTrivial", label = "Ignore gray (low-level) quests", needs = "autoAccept",
      tip = "Doesn't accept quests that are too low level to give much experience. You can still accept them yourself." },
    { section = "Questing", key = "bestReward", label = "Point out the most valuable reward",
      tip = "When a quest makes you choose a reward, says which one sells for the most. You still choose." },
    { section = "Questing", key = "questTiming", label = "Learn how long quests take",
      tip = "Times each step of your quests to estimate how long the rest will take, for the quest list, the "
        .. "stats window and the quest time-left bar. Off, nothing is timed and what it learned is kept." },
    { section = "Questing", key = "groupFinder", label = "Spot chat about your quests",
      tip = "When someone in a chat channel (General, Looking for Group...) mentions a quest you have, "
        .. "shows their message with a link to whisper them, so you can team up." },
    { section = "Questing", key = "questGuide", label = "Say where to go for quests", idle = NoQuestPlaces,
      tip = "When you accept a quest, chat says where to go: the zone, coordinates, distance and direction. When it's "
        .. "done, where to turn it in. Click the link to point the arrow there. Where to go, on the Tools "
        .. "page, lists every quest." },
    { section = "Questing", key = "questArrow", label = "Point the arrow at quests for you", needs = "waypointArrow",
      idle = NoQuestPlaces,
      tip = "The arrow at the top of the screen points to each quest you accept, then to where you turn it in, then "
        .. "to the nearest quest you have left. It never replaces a waypoint or quest you picked yourself. Off, "
        .. "it only points where you tell it to." },
    { section = "Questing", key = "dungeonQuests", label = "List your quests when you enter a dungeon",
      tip = "When you enter a dungeon or raid, lists which of your quests are for it and what each still needs, so you "
        .. "don't miss one. Says nothing if there are none. Dungeon quests, on the Tools page, lists them any time." },
    { section = "Questing", key = "groupQuests", label = "Offer to share quests with your group",
      tip = "When you accept a quest and someone in your group isn't on it, says who, with a link to share it. "
        .. "It never shares by itself. Group quests, on the Tools page, shows who is on each quest and what they "
        .. "still need. For groups of up to five." },

    { section = "Inventory", key = "sellJunk", label = "Sell gray junk at vendors",
      tip = "Sells all gray (poor quality) items when you open a vendor." },
    { section = "Inventory", key = "autoRepair", label = "Repair gear at vendors",
      tip = "Repairs everything when you open a vendor that can repair." },
    { section = "Inventory", key = "guildRepair", label = "Use guild funds for repairs", needs = "autoRepair",
      tip = "Tries guild funds first, then your own gold if the guild can't cover it." },
    { section = "Inventory", key = "restock", label = "Restock items at vendors",
      idle = function()
          if ns.RestockEmpty and ns.RestockEmpty() then
              return "Your restock list is empty. Add something on the Tools page."
          end
      end,
      tip = "Tops up items on your restock list (food, water, ammo, reagents) when a vendor sells them. "
        .. "Set it up on the Tools page. The list is per character." },
    { section = "Inventory", key = "fastLoot", label = "Faster auto-loot",
      tip = "Grabs all loot instantly when auto-loot is on, instead of waiting for the loot window." },
    { section = "Inventory", key = "trackAlts", label = "Remember your characters' gold and items",
      tip = "Records each character's bags, bank and gold as you play them, for My characters on the Tools "
        .. "page, the item tooltips and the profession shopping list. Off, nothing new is recorded and what's saved stays." },
    { section = "Inventory", key = "auctionPrices", label = "Remember auction prices",
      tip = "Records the lowest price of items you see at the auction house, and uses it in loot advice. "
        .. "Off, nothing new is recorded and what's saved stays." },
    { section = "Inventory", key = "sellProtect", label = "Warn if you sell something a quest needs",
      tip = "If you sell an item one of your quests still needs, says so right away with a link to buy it back from that "
        .. "vendor. Streamline also leaves it out when it sells your gray junk." },

    { section = "Loot", key = "lootAdvice", label = "Advise what to do with loot",
      tip = "When you loot something, says in chat what to do with it: EQUIP (an upgrade by item level), "
        .. "KEEP, AUCTION, SELL or DROP. It only advises and never deletes anything." },
    { section = "Loot", key = "lootAdviceJunk", label = "Include gray junk in loot advice", needs = "lootAdvice",
      tip = "Gives a line for every gray item too. Off, gray items are summed up in one line." },
    { section = "Loot", key = "dropAdvice", label = "Say what to drop when bags are full",
      tip = "When your bags are full and you loot something worth keeping, points out the cheapest thing you "
        .. "could drop. Never gear, quest items or supplies, and it never deletes anything." },

    { section = "Stats", key = "trackStats", label = "Track your play for the stats window",
      tip = "Counts experience, gold, quests, kills, deaths and what Streamline did for you, for the stats "
        .. "window. Session goals use it for their time estimate. Off, the window keeps what it has but stops adding to it." },
    { section = "Stats", key = "combatStats", label = "Count attacks, fights and damage", needs = "trackStats",
      tip = "Counts the attacks you use, your fights, and your damage from the game's damage meter, "
        .. "shown in the stats window and under Attacks on the Tools page." },
    { section = "Stats", key = "levelRecap", label = "Recap each time you level up", needs = "trackStats",
      tip = "When you level up, chat sums up the level you finished: how long it took, kills, quests, deaths and gold. "
        .. "This level, on the Tools page, shows it so far." },

    { section = "Travel", key = "servicePlaces", label = "Remember repairs, vendors, mailboxes and inns",
      tip = "Remembers where they are when you use them, for the buttons on the Tools page that point the arrow to the "
        .. "closest one. All your characters on the same side share the list. Off, nothing new is recorded and what's "
        .. "saved stays." },
    { section = "Travel", key = "newFlights", label = "New flight master close by",
      idle = function()
          if ns.CanReadFlights and not ns.CanReadFlights() then
              return "This game version doesn't share flight masters with addons."
          end
      end,
      tip = "When you pass within 300 yards of a flight master you haven't visited, says so with a link that points the "
        .. "arrow there. Once for each until you log in again. New flight masters, on the Tools page, lists them any time." },
    { section = "Travel", key = "gatherSpots", label = "Remember where you gather herbs and ore",
      tip = "Remembers each spot you pick herbs or mine, for the Herbs and Ore buttons on the Tools page. It only "
        .. "knows places you've gathered at yourself. Off, nothing new is recorded and what's saved stays." },
    { section = "Travel", key = "innReminder", label = "Remind you to log out at an inn",
      tip = "If you start logging out away from an inn or city, reminds you that resting there builds up rested "
        .. "experience. Not at the highest level. Hearthstone, on the Tools page, says where yours takes you." },

    { section = "On your screen", key = "questCard", label = "Quest card for new and finished quests", idle = NoQuestPlaces,
      tip = "Shows a card for 20 seconds with what to do, where to go, the quest's own written directions and who "
        .. "gave it to you. It stays while your mouse is on it. Drag it to move it. Clicking a quest's "
        .. "name in chat brings it back." },
    { section = "On your screen", key = "questItemButton", label = "Button for usable quest items",
      tip = "Shows a button for quest items you can use. Bind a key in Key Bindings > AddOns > Streamline. "
        .. "Move quest button, on the Tools page, lets you drag it. It can't change during combat, so it updates after the fight." },
    { section = "On your screen", key = "questTimer", label = "Quest time-left bar", needs = "questTiming",
      tip = "Shows your progress on a quest and about how long the rest will take. The bar appears when you make "
        .. "progress. Drag it to move it." },
    { section = "On your screen", key = "goalBar", label = "Session goal bar",
      idle = function()
          if not (StreamlineCharDB and StreamlineCharDB.goal) then
              return "You haven't set a goal. Set one on the Tools page."
          end
      end,
      tip = "Shows the progress bar for a level or gold goal you set on the Tools page. "
        .. "Off, the bar is hidden but your goal is kept." },
    { section = "On your screen", key = "flightTimer", label = "Flight timer bar",
      tip = "Learns how long each flight route takes, then shows a countdown bar the next time you fly it. "
        .. "The bar shows only while you're flying." },
    { section = "On your screen", key = "waypointArrow", label = "Waypoint arrow at the top of the screen",
      idle = function()
          if not (StreamlineCharDB and StreamlineCharDB.waypoint) then
              return "The arrow has nowhere to point yet. Click a quest, or put a pin on the map."
          end
      end,
      tip = "Shows which way to go to your quest, or to a spot you marked or put a pin on, and how far it is. "
        .. "It turns as you turn: green and pointing up means straight ahead, red means behind you. Drag it to "
        .. "move it, or right-click it to clear it. Off, the arrow is hidden but your waypoint is kept." },
    { section = "On your screen", key = "clickArrow", label = "Click a quest to point the arrow at it",
      needs = "waypointArrow",
      tip = "Click a quest in the list on your screen, in the quest log or on the map, and the arrow points to it. "
        .. "Putting a pin on the map works too. The round icon next to a quest moves the arrow without opening the map." },
    { section = "On your screen", key = "corpseArrow", label = "Point the arrow at your body when you die",
      needs = "waypointArrow",
      idle = function()
          if ns.CanFindBody and not ns.CanFindBody() then return "This game version doesn't say where your body is." end
      end,
      tip = "After you release your spirit, the arrow shows the way back to your body. Once you're alive again, "
        .. "it goes back to your quest or waypoint." },
    { section = "On your screen", key = "coords", label = "Coordinates under the minimap",
      tip = "Shows your map coordinates under the minimap." },
    { section = "On your screen", key = "perfBar", label = "Performance line on screen",
      tip = "Shows your frame rate and the CPU time and memory your addons use. Hover it for more, including "
        .. "your graphics card. Drag it to move it." },
    { section = "On your screen", key = "mailCollect", label = "Collect-all button at mailboxes",
      idle = function()
          if OpenAllMail then return "Your game has its own Open All button at mailboxes, so this one stays hidden." end
      end,
      tip = "Adds a button that takes all gold and items from your mail. Cash-on-delivery mail is skipped. "
        .. "Hidden if the game already has its own Open All button." },
    -- keep: so it's still there to click when everything is off.
    { section = "On your screen", key = "minimapButton", label = "Minimap button", keep = true,
      tip = "A gear button on the edge of the minimap. Click it for this window, right-click it for the "
        .. "stats window, and drag it to move it around the minimap. Off, open this window by typing /sl, or under "
        .. "AddOns in the game's options." },

    { section = "Tooltips", key = "questTooltip", label = "Show where to go in the quest log", idle = NoQuestPlaces,
      tip = "Point at a quest in your quest log to see where to go, how far it is and who gave it to you." },
    { section = "Tooltips", key = "altTooltip", label = "Show alts' item counts in tooltips",
      tip = "Item tooltips show how many of that item each of your characters has in their bags and bank. "
        .. "Log in to each character once (and open their bank) to record them." },
    { section = "Tooltips", key = "priceTooltip", label = "Show auction prices in tooltips",
      tip = "Item tooltips show the lowest price you last saw at the auction house, and when you saw it." },
    { section = "Tooltips", key = "playerNotes", label = "Show player notes in tooltips",
      tip = "Shows your notes about players when you point at them. "
        .. "To write one, target the player and use the note buttons on the Tools page." },

    { section = "Alerts", key = "questDoneAlert", label = "Quest ready to turn in",
      tip = "Tells you the moment you finish a quest's objectives." },
    { section = "Alerts", key = "leaveReminder", label = "Another quest close by before you leave", idle = NoQuestPlaces,
      tip = "When you finish a quest and another one you haven't finished is within 300 yards, says so before you head "
        .. "off to turn it in, with a link that points the arrow there." },
    { section = "Alerts", key = "bagWarn", label = "Bags nearly full",
      tip = "Warns once when your free bag slots drop to the limit (3 by default, change it on the Tools page)." },
    { section = "Alerts", key = "rareAlert", label = "Rare enemy nearby",
      tip = "Alerts you when a rare enemy shows up on a nameplate, your target, your mouseover or your minimap. "
        .. "Each one alerts once per 5 minutes." },
    { section = "Alerts", key = "treasureAlert", label = "Treasure on your minimap",
      tip = "Alerts you when a treasure appears on your minimap. Each one alerts once per 5 minutes." },
    { section = "Alerts", key = "buffReminder", label = "Missing buffs",
      tip = "Out of combat, shows a line near the top of the screen when you're missing a long-lasting "
        .. "self-buff your class knows (like Demon Skin or Arcane Intellect)." },
    { section = "Alerts", key = "petReminder", label = "Missing pet",
      tip = "Out of combat, reminds warlocks and hunters near the top of the screen when their pet isn't out." },
    { section = "Alerts", key = "groupNotes", label = "Someone you've noted joins your group",
      tip = "Shows your note in chat when a player you've written one about is in your group." },
    { section = "Alerts", key = "rankWarn", label = "Old spell rank on your action bar",
      idle = function()
          if ns.CanReadRanks and not ns.CanReadRanks() then return "This game version doesn't let addons read spell ranks." end
      end,
      tip = "Warns you when a spell on your action bars is an old rank and the highest rank you know isn't on any "
        .. "bar. Checks when you log in, learn spells or change your bars. Old spell ranks, on the Tools "
        .. "page, lists them any time." },
    { section = "Alerts", key = "trainWarn", label = "New spells at your trainer",
      idle = function()
          if ns.CanReadTrainers and not ns.CanReadTrainers() then return "This game version doesn't let addons read trainers." end
          if ns.KnowsTrainers and not ns.KnowsTrainers() then
              return "Visit your class trainer once, so Streamline can remember what they teach."
          end
      end,
      tip = "Remembers what your trainers teach when you visit them. When you level up, says what you can learn and "
        .. "what it costs, with a link that points the arrow to the trainer. New spells, on the Tools page, "
        .. "shows it any time." },
    { section = "Alerts", key = "talentWarn", label = "Talent points to spend",
      idle = function()
          if ns.CanReadTalents and not ns.CanReadTalents() then return "This game version doesn't let addons read talents." end
      end,
      tip = "Reminds you when you level up or log in with talent points you haven't spent. It never spends them for you." },
    { section = "Alerts", key = "gearGrown", label = "Better gear you've grown into",
      tip = "When you level up, says if something in your bags that you were too low a level for beats what you're "
        .. "wearing, by item level. It never puts anything on. Better gear, on the Tools page, shows it any time." },
    { section = "Alerts", key = "gearWarn", label = "Gear close to breaking",
      tip = "Warns once when your most worn item is down to 25%, and again if something breaks. If it isn't "
        .. "repaired, leaving an inn or city reminds you. Gear and supplies, on the Tools page, shows "
        .. "it any time." },
    { section = "Alerts", key = "supplyWarn", label = "Low on food, water or ammo",
      tip = "Warns once when you have fewer than 5 food or water, or fewer than 200 ammo, and again when you leave an "
        .. "inn or city. Only for things you've carried enough of before. Gear and supplies, on the Tools "
        .. "page, shows them any time." },

    { section = "Other", key = "declineDuels", label = "Decline duel requests",
      tip = "Turns down duel requests for you." },
    { section = "Other", key = "screenText", label = "Big messages on screen", keep = true,
      tip = "Shows alerts such as \"Quest ready to turn in\" in large text on screen. Off, they show only in chat." },
    { section = "Other", key = "sounds", label = "Alert sounds", keep = true,
      tip = "Plays a sound with quest, rare, treasure, quest chat and goal alerts. Off, they're silent." },
    { section = "Other", key = "quiet", label = "Fewer chat messages", keep = true,
      tip = "Hides routine messages such as junk sold or repairs. Warnings still show." },
    { section = "Other", key = "problemNotice", label = "Say when Streamline has a problem",
      tip = "If something in Streamline goes wrong, says so once, with a link to a report you can copy to GitHub. "
        .. "Nothing is ever sent by itself. Report a problem, on the Tools page, opens it any time." },
}

local optionByKey = {}
for i, opt in ipairs(ns.options) do
    opt.index = i -- the number /sl status shows
    optionByKey[opt.key] = opt
end

-- Why this option does nothing right now because another one is off, or nil if it can work.
function ns.OptionNeeds(opt)
    if not opt.needs then return nil end
    local names = {}
    for _, key in ipairs(type(opt.needs) == "table" and opt.needs or { opt.needs }) do
        if ns.db[key] then return nil end
        names[#names + 1] = '"' .. optionByKey[key].label .. '"'
    end
    return "Does nothing until you turn on " .. table.concat(names, " or ") .. "."
end

-- Why there's nothing to see yet even though it can work, or nil.
function ns.OptionIdle(opt)
    return opt.idle and opt.idle() or nil
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
-- Text goes to chat, or to the Streamline window while one of its buttons is running something.
local caught
function ns.Line(text)
    if caught then
        caught[#caught + 1] = tostring(text)
    else
        DEFAULT_CHAT_FRAME:AddMessage(tostring(text))
    end
end

function ns.Print(msg, important)
    if caught then
        ns.Line((tostring(msg):gsub("^%l", string.upper)))
        return
    end
    if ns.db and ns.db.quiet and not important then return end
    ns.Line("|cff33ccffStreamline:|r " .. tostring(msg))
end

-- Run something and return the lines it would have put in chat, then what it returned.
function ns.Catch(fn, ...)
    local lines, before = {}, caught
    caught = lines
    local ok, result = pcall(fn, ...)
    caught = before
    if not ok then
        ns.Noted(result)
        lines[#lines + 1] = "Something went wrong: " .. tostring(result)
        lines[#lines + 1] = ns.Link("report", 0, "Report a problem")
        result = nil
    end
    return lines, result
end

-- Keep an error for the report you can copy to GitHub (Report.lua).
function ns.Noted(err, stack)
    if ns.RecordProblem then pcall(ns.RecordProblem, err, stack) end
end

-- What to do with an error in Streamline: note it, then let the game show it the way it always does.
function ns.Problem(err)
    ns.Noted(err, ns.Try(debugstack, 2))
    ns.passingOn = true -- Report.lua also hears about errors the game shows, and this one is noted already
    local ok, result = pcall(geterrorhandler(), err)
    ns.passingOn = nil
    return ok and result or err
end

-- True while a button in the Streamline window is running something, so lists can add buttons of their own.
function ns.InWindow() return caught ~= nil end

-- Clickable text: |Haddon:Streamline:<kind>:<what>|h[text]|h, in chat and in the Streamline window.
local linkKinds = {}
function ns.OnLink(kind, fn) linkKinds[kind] = fn end

function ns.Link(kind, what, text, color)
    return ("|cff%s|Haddon:Streamline:%s:%s|h[%s]|h|r"):format(color or "33ff33", kind, what, text)
end

-- Returns whether the link was one of Streamline's, then whether the list it was in has changed.
function ns.FollowLink(link)
    local kind, what = tostring(link):match("^addon:Streamline:(%a+):(.*)$")
    local fn = kind and linkKinds[kind]
    if not fn then return false end
    return true, fn(what)
end

-- A one-time id for a link that may only do exactly what it was made for, such as buying back one
-- particular sale. Old links stay in chat, even after a reload, so an id is never used again.
local tickets, ticketCount = {}, 0
function ns.NewTicket(about)
    ticketCount = ticketCount + 1
    local id = ("%d-%d"):format(time(), ticketCount)
    tickets[id] = about
    return id
end

-- What the ticket was made for, or nil if it's from before a reload.
function ns.Ticket(id) return tickets[id] end

if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("SetItemRef", function(_, link) ns.FollowLink(link) end, linkKinds)
end

-- At the normal size big messages share the game's own message area. At another size they get one of
-- their own, so the game's messages stay as they are.
local messages
local function OwnMessages()
    if messages == nil then
        local ok, f = pcall(function()
            local area = CreateFrame("MessageFrame", nil, UIParent)
            area:SetSize(512, 80)
            area:SetFrameStrata("HIGH")
            area:SetFontObject(ErrorFont or GameFontNormalLarge)
            area:SetJustifyH("CENTER")
            area:SetInsertMode("TOP")
            area:SetFading(true)
            area:SetTimeVisible(3)
            area:SetFadeDuration(1)
            return area
        end)
        messages = ok and f or false
        if messages then ns.Sized(messages, "textSize", nil, ns.BelowBars) end
    end
    return messages
end

function ns.ScreenText(msg)
    if not ns.db.screenText then return end
    local area = ns.Scale("textSize") ~= 1 and OwnMessages() or UIErrorsFrame
    if area then area:AddMessage(msg, 0.3, 1, 0.3) end
end

-- link: clickable text to add in chat, which the big message leaves out.
function ns.Notice(msg, link)
    ns.Print(link and (msg .. " " .. link) or msg, true)
    ns.ScreenText(msg)
end

-- Call one of the game's functions that this version may not have, or that may refuse. nil if so.
function ns.Try(fn, ...)
    if not fn then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end

-- The game hides some values from addons at times; those come back as nil.
function ns.Clean(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- The name of whoever you're talking to.
function ns.NpcName()
    return ns.Clean(ns.Try(UnitName, "npc"))
end

-- Play the first of these game sounds that exists, unless "Alert sounds" is off.
function ns.Sound(...)
    if not ns.db.sounds or not SOUNDKIT then return end
    for i = 1, select("#", ...) do
        local kit = SOUNDKIT[(select(i, ...))]
        if kit then PlaySound(kit) return end
    end
end

-- Holding Shift pauses every automation for that moment.
function ns.Paused()
    return IsShiftKeyDown()
end

local coinString = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString or GetMoneyString
function ns.Money(copper)
    copper = copper or 0
    if coinString then return coinString(copper) end
    return tostring(copper) .. "c"
end

ns.GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

-- Let a feature react when its option is switched on or off.
local optionHooks = {}
function ns.OnOptionChanged(key, fn)
    optionHooks[key] = optionHooks[key] or {}
    table.insert(optionHooks[key], fn)
end

function ns.FireOptionChanged(key)
    for _, fn in ipairs(optionHooks[key] or {}) do
        xpcall(fn, ns.Problem)
    end
end

local function OptionsChanged()
    for _, opt in ipairs(ns.options) do ns.FireOptionChanged(opt.key) end
    if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Turn one option on or off; its feature reacts right away. Changing one while everything is off, or
-- after choosing a quick setup, also changes what gets put back later, so the last thing you did by
-- hand always counts.
function ns.SetOption(key, on)
    ns.db[key] = on and true or false
    if ns.db.savedChoices then ns.db.savedChoices[key] = ns.db[key] end
    if ns.db.mySetup then ns.db.mySetup[key] = ns.db[key] end
    ns.FireOptionChanged(key)
    if ns.RefreshOptions then ns.RefreshOptions() end
end

-- True after "Turn everything off" (or /sl off), until the choices are put back.
function ns.AllOff()
    return ns.db.savedChoices ~= nil
end

-- Turn every feature off, remembering which ones were on, or turn those back on.
-- Returns false if there was nothing to turn back on.
function ns.SetAll(on)
    if on then
        local saved = ns.db.savedChoices
        if not saved then return false end
        for _, opt in ipairs(ns.options) do
            -- Anything you turned on while everything was off stays on.
            if saved[opt.key] and not opt.keep then ns.db[opt.key] = true end
        end
        ns.db.savedChoices = nil
    else
        if not ns.db.savedChoices then
            local saved = {}
            for _, opt in ipairs(ns.options) do saved[opt.key] = ns.db[opt.key] and true or false end
            ns.db.savedChoices = saved
        end
        for _, opt in ipairs(ns.options) do
            if not opt.keep then ns.db[opt.key] = false end
        end
    end
    OptionsChanged()
    return true
end

function ns.ResetOptions()
    ns.ResetSizes()
    for k, v in pairs(ns.defaults) do ns.db[k] = v end
    ns.db.savedChoices, ns.db.mySetup = nil, nil
    OptionsChanged()
end

---------------------------------------------------------------------------
-- Quick setups: one click for a few features or all of them
---------------------------------------------------------------------------
local BASICS = {}
for _, key in ipairs({ "autoAccept", "autoTurnIn", "autoGossip", "skipTrivial", "questGuide", "questArrow", "sellJunk",
    "autoRepair", "guildRepair", "fastLoot", "sellProtect", "waypointArrow", "clickArrow", "corpseArrow",
    "minimapButton", "questDoneAlert", "bagWarn", "gearWarn", "screenText", "sounds", "problemNotice" }) do BASICS[key] = true end

-- Matters of taste rather than help, so a setup leaves them the way you have them.
local PERSONAL = { declineDuels = true, lootAdviceJunk = true, quiet = true }

-- kind is "basics", "everything", or "mine" to go back to how it was before the first of those.
-- Returns false if there's nothing to go back to.
function ns.UseSetup(kind)
    local db = ns.db
    if kind == "mine" and not db.mySetup then return false end
    -- Starting from "everything is off": that remembered your choices, so they're what counts.
    for key, on in pairs(db.savedChoices or {}) do
        local opt = optionByKey[key]
        -- Anything that's on now was turned on by hand since then.
        if opt and not opt.keep then db[key] = on or db[key] or false end
    end
    db.savedChoices = nil
    if kind == "mine" then
        for key, on in pairs(db.mySetup) do if optionByKey[key] then db[key] = on end end
        db.mySetup = nil
    else
        if not db.mySetup then
            db.mySetup = {}
            for _, opt in ipairs(ns.options) do db.mySetup[opt.key] = db[opt.key] and true or false end
        end
        for _, opt in ipairs(ns.options) do
            if not PERSONAL[opt.key] then db[opt.key] = kind == "everything" or BASICS[opt.key] or false end
        end
    end
    OptionsChanged()
    return true
end

function ns.SetupCommand(kind)
    kind = (kind or ""):lower()
    if kind == "basics" then
        ns.UseSetup("basics")
        ns.Print("Just the basics are on: quests, the arrow, selling junk, repairs and the main warnings.", true)
    elseif kind == "everything" then
        ns.UseSetup("everything")
        ns.Print("Every helper is on.", true)
    elseif kind == "mine" then
        if ns.UseSetup("mine") then
            ns.Print("Your own choices are back.", true)
        else
            ns.Print("Your own choices are already in use.", true)
        end
    else
        ns.Print("Usage: /sl setup basics, /sl setup everything, or /sl setup mine", true)
    end
end

function ns.Num(n)
    n = math.floor((n or 0) + 0.5)
    if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
    return tostring(n)
end

function ns.Version()
    local Get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return Get and Get(ADDON, "Version") or "?"
end

function ns.Duration(seconds)
    seconds = math.floor(seconds)
    local h, m = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
    if h > 0 then return ("%dh %dm"):format(h, m) end
    return ("%dm"):format(math.max(m, 1))
end

function ns.Ago(t)
    if not t then return "never" end
    local s = time() - t
    if s < 3600 then return "just now" end
    if s < 86400 then return ("%d hours ago"):format(math.floor(s / 3600)) end
    return ("%d days ago"):format(math.floor(s / 86400))
end

function ns.ItemIDFromLink(link)
    return link and tonumber(link:match("item:(%d+)"))
end

---------------------------------------------------------------------------
-- Tooltip hooks shared by features (alt counts, auction prices, player notes).
-- Each feature registers fn(tooltip, itemID) or fn(tooltip, unit).
---------------------------------------------------------------------------
local itemTooltipFns, unitTooltipFns = {}, {}
function ns.OnItemTooltip(fn) table.insert(itemTooltipFns, fn) end
function ns.OnUnitTooltip(fn) table.insert(unitTooltipFns, fn) end

local function RunItemHooks(tooltip, itemID)
    if not ns.db or not itemID then return end
    for _, fn in ipairs(itemTooltipFns) do pcall(fn, tooltip, itemID) end
end

local function RunUnitHooks(tooltip, unit)
    if not ns.db or not unit then return end
    for _, fn in ipairs(unitTooltipFns) do pcall(fn, tooltip, unit) end
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, info)
        if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
        local id = info and info.id
        if not id and tooltip.GetItem then id = ns.ItemIDFromLink(select(2, tooltip:GetItem())) end
        RunItemHooks(tooltip, id)
    end)
    if Enum.TooltipDataType.Unit then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip)
            if tooltip ~= GameTooltip or not tooltip.GetUnit then return end
            RunUnitHooks(tooltip, select(2, tooltip:GetUnit()))
        end)
    end
else
    local function HookItem(tooltip)
        if not tooltip then return end
        tooltip:HookScript("OnTooltipSetItem", function(self)
            RunItemHooks(self, ns.ItemIDFromLink(select(2, self:GetItem())))
            self:Show()
        end)
    end
    HookItem(GameTooltip)
    HookItem(ItemRefTooltip)
    GameTooltip:HookScript("OnTooltipSetUnit", function(self)
        RunUnitHooks(self, select(2, self:GetUnit()))
        self:Show()
    end)
end

---------------------------------------------------------------------------
-- Sizes, and where things go on the screen when you haven't moved them. From the top down: the
-- performance line, the arrow, the missing-buff line, three bars, and big messages.
---------------------------------------------------------------------------
local SMALLEST, LARGEST = 50, 200
local POSITIONS = { -- the saved positions of what each size changes
    arrowSize = { "arrowPos" },
    textSize = {},
    barSize = { "perfPos", "goalPos", "flightPos", "questTimerPos" },
    cardSize = { "questCardPos" },
}
local sized = {}
local reserved = 0 -- how much room the arrow takes

function ns.Scale(size) return (ns.db[size] or 100) / 100 end

local function Place(s)
    local scale, pos = ns.Scale(s.size), s.posKey and ns.db[s.posKey]
    s.frame:SetScale(scale)
    s.frame:ClearAllPoints()
    if pos then
        s.frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        -- A frame's own scale counts for its distance too, so take it out again.
        local anchor, down, point, x = s.default()
        s.frame:SetPoint(point or "TOP", anchor, point or "TOP", (x or 0) / scale, -down / scale)
    end
end

-- Keep a frame at one of the sizes above. posKey: where its position is saved once you drag it.
-- default() returns what it hangs from until then, how far below the top of that, and the corner and
-- sideways distance if it isn't in the middle.
function ns.Sized(frame, size, posKey, default)
    local s = { frame = frame, size = size, posKey = posKey, default = default }
    sized[#sized + 1] = s
    Place(s)
end

function ns.SetSize(size, percent)
    local before = ns.Scale(size)
    ns.db[size] = math.max(SMALLEST, math.min(LARGEST, percent))
    local ratio = before / ns.Scale(size)
    for _, key in ipairs(POSITIONS[size]) do -- keep what you've moved where you put it
        local pos = ns.db[key]
        if pos then pos[3], pos[4] = (pos[3] or 0) * ratio, (pos[4] or 0) * ratio end
    end
    for _, s in ipairs(sized) do Place(s) end
    ns.FireOptionChanged(size)
end

function ns.ResetSizes()
    for size in pairs(POSITIONS) do
        if ns.Scale(size) ~= 1 then ns.SetSize(size, 100) end
    end
end

local BAR = 18
function ns.BelowPerfLine() return 12 + BAR * ns.Scale("barSize") end
function ns.BuffLineSpot() return ns.TopAnchor(), ns.BelowPerfLine() + 6 end

-- Row 0 is the performance line, which stays above the arrow. Rows 1 to 3 go below it.
local function BarSpot(row)
    if row == 0 then return UIParent, 12 end
    return ns.TopAnchor(), ns.BelowPerfLine() + 6 + 24 * ns.Scale("textSize") + (row - 1) * 24 * ns.Scale("barSize")
end

function ns.BelowBars()
    local _, down = BarSpot(4)
    return UIParent, math.max(182, reserved + down + 6) -- 182: right under the game's own messages
end

function ns.SizeCommand(rest)
    local names = { arrow = "arrowSize", messages = "textSize", bars = "barSize", card = "cardSize" }
    local name, percent = (rest or ""):lower():match("^(%a+)%s+(%d+)")
    if not names[name or ""] then
        ns.Print("Usage: /sl size arrow 120, or messages, bars or card with a number from 50 to 200", true)
        return
    end
    ns.SetSize(names[name], tonumber(percent))
    ns.Print(("Size of %s: %d%%."):format(name, ns.db[names[name]]), true)
end

-- What shows near the top of the screen hangs from here, so it can make room for the waypoint arrow.
local topAnchor
function ns.TopAnchor()
    if not topAnchor then
        topAnchor = CreateFrame("Frame", nil, UIParent)
        topAnchor:SetSize(1, 1)
        topAnchor:SetPoint("TOP", UIParent, "TOP", 0, 0)
    end
    return topAnchor
end

function ns.ReserveTop(height)
    local anchor = ns.TopAnchor()
    anchor:ClearAllPoints()
    anchor:SetPoint("TOP", UIParent, "TOP", 0, -height)
    reserved = height
    for _, s in ipairs(sized) do if s.default == ns.BelowBars then Place(s) end end
end

-- A small movable bar, such as the session goal or the flight timer. row: see BarSpot.
function ns.CreateBar(name, posKey, row)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(260, BAR)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.db[posKey] = { point, relPoint, x, y }
    end)
    ns.Sized(f, "barSize", posKey, function() return BarSpot(row) end)

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.6)
    f.bar = CreateFrame("StatusBar", nil, f)
    f.bar:SetPoint("TOPLEFT", 2, -2)
    f.bar:SetPoint("BOTTOMRIGHT", -2, 2)
    f.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    f.bar:SetMinMaxValues(0, 1)
    f.text = f.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetPoint("CENTER")
    f:Hide()
    return f
end

function ns.SellPrice(link)
    if not link then return 0 end
    local price = select(11, ns.GetItemInfo(link))
    return price or 0
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers = {}
ns.inits = {}

-- Register a handler. Returns false if this game version doesn't have the event.
function ns.On(event, fn)
    if not handlers[event] then
        local ok = pcall(frame.RegisterEvent, frame, event)
        if not ok then return false end
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
    return true
end

frame:SetScript("OnEvent", function(_, event, ...)
    if not ns.db and event ~= "ADDON_LOADED" then return end
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        xpcall(list[i], ns.Problem, event, ...)
    end
end)

local isNew = false
ns.On("PLAYER_LOGIN", function()
    if not isNew then return end
    C_Timer.After(8, function()
        ns.Print("Welcome! Click the gear on the edge of your minimap to open Streamline. Its Switches page has one-click "
            .. "setups: Just the basics, or Everything.", true)
    end)
end)

ns.On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    isNew = StreamlineDB == nil
    StreamlineDB = StreamlineDB or {}
    local saved = StreamlineDB.savedChoices -- set while everything is turned off
    for key, from in pairs(SPLIT_FROM) do
        if StreamlineDB[key] == nil then StreamlineDB[key] = StreamlineDB[from] end
        if saved and saved[key] == nil then saved[key] = saved[from] end
    end
    for k, v in pairs(ns.defaults) do
        if StreamlineDB[k] == nil then
            local opt = optionByKey[k]
            if saved and opt and not opt.keep then
                -- New in this version while everything is off: stay off until it's all turned back on.
                saved[k], StreamlineDB[k] = v, false
            else
                StreamlineDB[k] = v
            end
        end
    end
    StreamlineDB.deathRecap = nil -- option removed in 1.3.1
    ns.db = StreamlineDB
    for _, fn in ipairs(ns.inits) do
        xpcall(fn, ns.Problem)
    end
end)

---------------------------------------------------------------------------
-- Slash commands: /streamline or /sl
---------------------------------------------------------------------------
-- An option by its number in /sl status, its name (autoAccept), or a word from its label.
-- Returns the option, or nil and the options that matched when more than one did.
local function FindOption(word)
    word = (word or ""):lower()
    if word == "" then return nil end
    if tonumber(word) then return ns.options[tonumber(word)] end
    local matches, starts = {}, {}
    for _, opt in ipairs(ns.options) do
        local key = opt.key:lower()
        if key == word then return opt end
        if key:sub(1, #word) == word then starts[#starts + 1] = opt end
        if key:find(word, 1, true) or opt.label:lower():find(word, 1, true) then
            matches[#matches + 1] = opt
        end
    end
    -- An option whose name starts with the word wins, so "minimap" means the minimap button,
    -- not "Coordinates under the minimap".
    if #starts == 1 then return starts[1] end
    if #matches == 1 then return matches[1] end
    return nil, matches
end

-- /sl toggle, /sl on and /sl off with an option. turnOn is true, false, or nil to flip it.
local function ChangeOption(word, turnOn)
    local opt, matches = FindOption(word)
    if not opt then
        if matches and #matches > 1 then
            ns.Print("More than one option matches. Use its number:", true)
            for _, m in ipairs(matches) do
                ns.Line(("   %d. %s"):format(m.index, m.label))
            end
        else
            ns.Print("No option matches that. Type /sl status to see every option with its number.", true)
        end
        return
    end
    if turnOn == nil then turnOn = not ns.db[opt.key] end
    ns.SetOption(opt.key, turnOn)
    ns.Print(("%d. %s: %s"):format(opt.index, opt.label, turnOn and "|cff33ff33ON|r" or "|cffff5555OFF|r"), true)
    local why = turnOn and (ns.OptionNeeds(opt) or ns.OptionIdle(opt))
    if why then ns.Print(why, true) end
end

local function Help()
    ns.Print("commands:", true)
    local lines = {
        "/sl  - open the Streamline window, which has a button for everything below (or click the gear on the minimap)",
        "/sl stats  - show or hide the stats window",
        "/sl stats session  - start a fresh stats session (all-time stats are kept)",
        "/sl stats reset  - erase this character's all-time stats",
        "/sl restock add [item] 20  - keep 20 of an item stocked (shift-click the item for its link)",
        "/sl restock remove [item]  /  /sl restock list  - manage your restock list",
        "/sl alts  - gold and levels of all your characters on this realm",
        "/sl alts forget <name>  - stop tracking a character",
        "/sl move  - unlock or lock the quest item button so you can drag it",
        "/sl quests  - your quests by zone with their experience and gold, and about how long each will take",
        "/sl where  - where to go for every quest, nearest first",
        "/sl where <part of a quest's name>  - what to do and where to go for that quest",
        "/sl attacks  - attacks, fights and damage this session",
        "/sl perf  - frame rate, addon CPU and memory use, and your graphics card",
        "/sl goal 30  /  /sl goal gold 100  /  /sl goal clear  - session goal bar",
        "/sl way 45.2 67.8 [note]  /  /sl way clear  - waypoint arrow",
        "/sl near repair  - point the arrow to the closest one you know (also vendor, mail, flight, inn, herbs or ore)",
        "/sl flights  - flight masters you haven't visited yet, closest first",
        "/sl hearth  - where your hearthstone takes you, when it's ready, and your rested experience",
        "/sl dungeon  - your dungeon and raid quests, and what each still needs",
        "/sl group  - which quests your group shares, who still needs what, and links to share",
        "/sl level  - time, kills, quests and gold of the level you're on",
        "/sl find <part of an item's name>  - which of your characters has it",
        "/sl note Name text  /  /sl unnote Name  /  /sl notes  - player notes ('target' works as a name; add -Realm for other realms)",
        "/sl shopping  - with a profession open: skill-up recipes and the materials you need",
        "/sl ranks  - spells on your action bars that you know a higher rank of",
        "/sl train  - what you can learn from the trainers you've visited, and what it costs",
        "/sl gear  - gear in your bags that beats what you're wearing, now and at later levels",
        "/sl check  - how worn your gear is, and how much food, water and ammo you have",
        "/sl sort  - sort your bags",
        "/sl sell  - sell gray junk (vendor must be open)",
        "/sl bagwarn <number>  - warn at this many free bag slots",
        "/sl size arrow 120  - size in percent of the arrow, messages, bars or card",
        "/sl setup basics  /  everything  /  mine  - turn on just the basics or every helper, or go back to your choices",
        "/sl status  - every option with its number, on or off, and your free bag slots",
        "/sl toggle <option>  - switch an option: its number from /sl status, or a word from its name",
        "/sl off <option>  /  /sl on <option>  - turn one option off or on, for example /sl off 3",
        "/sl off  /  /sl on  - turn everything off, then back on the way you had it",
        "/sl reset  - put every option back to its default",
        "/sl report  - make a problem report you can copy to GitHub",
        "Hold Shift while talking to an NPC or opening a vendor to pause Streamline.",
    }
    for _, line in ipairs(lines) do ns.Line("   " .. line) end
end

local function Status()
    ns.Print("options. Switch one with /sl toggle and its number, for example /sl toggle 3:", true)
    if ns.AllOff() then
        ns.Line("   |cffff5555Everything is turned off.|r Type /sl on to turn your choices back on.")
    end
    local section
    for _, opt in ipairs(ns.options) do
        if opt.section ~= section then
            section = opt.section
            ns.Line("   |cffffd100" .. section .. "|r")
        end
        local on = ns.db[opt.key]
        local needs = on and ns.OptionNeeds(opt)
        ns.Line(("   %d. %s%s|r  %s%s"):format(
            opt.index, on and "|cff33ff33" or "|cffff5555", on and "ON " or "OFF", opt.label,
            needs and ("  |cff999999" .. needs .. "|r") or ""))
    end
    ns.Line(("   Bag warning at %d free slots. You have %d free now."):format(
        ns.db.bagWarnAt, ns.FreeSlots and ns.FreeSlots() or 0))
end

SLASH_STREAMLINE1 = "/streamline"
SLASH_STREAMLINE2 = "/sl"
SlashCmdList.STREAMLINE = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()

    if cmd == "" or cmd == "options" or cmd == "config" then
        ns.OpenOptions()
    elseif cmd == "help" or cmd == "?" then
        Help()
    elseif cmd == "stats" then
        ns.StatsCommand(rest)
    elseif cmd == "restock" then
        ns.RestockCommand(rest)
    elseif cmd == "alts" or cmd == "alt" then
        ns.AltsCommand(rest)
    elseif cmd == "move" or cmd == "unlock" or cmd == "lock" then
        ns.ToggleMover()
    elseif cmd == "quests" or cmd == "q" then
        ns.QuestsCommand()
    elseif cmd == "where" or cmd == "quest" then
        ns.WhereCommand(rest)
    elseif cmd == "attacks" or cmd == "combat" then
        ns.AttacksCommand()
    elseif cmd == "perf" or cmd == "performance" then
        ns.PerfCommand()
    elseif cmd == "goal" then
        ns.GoalCommand(rest)
    elseif cmd == "way" or cmd == "waypoint" then
        ns.WayCommand(rest)
    elseif cmd == "note" then
        ns.NoteCommand(rest)
    elseif cmd == "unnote" then
        ns.UnnoteCommand(rest)
    elseif cmd == "notes" then
        ns.NotesCommand()
    elseif cmd == "shopping" or cmd == "shop" then
        ns.ShoppingCommand()
    elseif cmd == "recap" then
        ns.Print("Death recap was removed in 1.3.1: WoW: Forever doesn't let addons read the combat log.", true)
    elseif cmd == "ranks" or cmd == "rank" then
        ns.RanksCommand()
    elseif cmd == "train" or cmd == "trainer" then
        ns.SpellsAndTalents()
    elseif cmd == "check" or cmd == "supplies" then
        ns.CheckCommand()
    elseif cmd == "near" or cmd == "nearest" then
        ns.NearCommand(rest)
    elseif cmd == "flights" then
        ns.FlightsCommand()
    elseif cmd == "gear" or cmd == "upgrades" then
        ns.GearCommand()
    elseif cmd == "report" or cmd == "bug" then
        ns.OpenReport()
    elseif cmd == "hearth" or cmd == "hearthstone" then
        ns.HearthCommand()
    elseif cmd == "dungeon" or cmd == "dungeons" then
        ns.DungeonCommand()
    elseif cmd == "group" or cmd == "party" then
        ns.GroupCommand()
    elseif cmd == "level" then
        ns.LevelCommand()
    elseif cmd == "find" then
        ns.FindItem(rest)
    elseif cmd == "size" then
        ns.SizeCommand(rest)
    elseif cmd == "setup" then
        ns.SetupCommand(rest)
    elseif cmd == "sort" then
        ns.SortBags()
    elseif cmd == "sell" then
        ns.SellJunk(true)
    elseif cmd == "status" then
        Status()
    elseif cmd == "bagwarn" then
        local n = tonumber(rest)
        if n and n >= 0 and n <= 100 then
            ns.db.bagWarnAt = math.floor(n)
            ns.Print(("Will warn when you have %d or fewer free bag slots."):format(ns.db.bagWarnAt), true)
        else
            ns.Print("Usage: /sl bagwarn <number>, for example /sl bagwarn 5", true)
        end
    elseif cmd == "toggle" then
        ChangeOption(rest, nil)
    elseif (cmd == "on" or cmd == "off") and rest ~= "" then
        ChangeOption(rest, cmd == "on")
    elseif cmd == "off" then
        ns.SetAll(false)
        ns.Print("Everything is turned off. Type /sl on to turn it back on the way you had it.", true)
    elseif cmd == "on" then
        if ns.SetAll(true) then
            ns.Print("Your features are back on.", true)
        else
            ns.Print("Nothing was turned off with /sl off. To turn on one option, type /sl on and its number "
                .. "from /sl status.", true)
        end
    elseif cmd == "reset" then
        ns.ResetOptions()
        ns.Print("Every option is back to its default.", true)
    else
        Help()
    end
end
