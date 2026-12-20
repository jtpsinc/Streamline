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
    questDoneAlert = true,
    bestReward     = true,
    -- Inventory
    sellJunk       = true,
    autoRepair     = true,
    guildRepair    = true,
    fastLoot       = true,
    bagWarn        = true,
    bagWarnAt      = 3,
    -- Loot
    lootAdvice     = true,
    lootAdviceJunk = false,
    -- Other
    declineDuels   = false,
    quiet          = false,
}

-- On/off options, in the order the options panel shows them.
ns.options = {
    { section = "Questing", key = "autoAccept", label = "Accept quests automatically",
      tip = "Accepts a quest as soon as its text opens. Hold Shift to read it first." },
    { section = "Questing", key = "autoTurnIn", label = "Turn in finished quests automatically",
      tip = "Completes quests you've finished. Stops and lets you decide when you must pick a reward or pay gold." },
    { section = "Questing", key = "autoGossip", label = "Pick quests from NPC dialog",
      tip = "When an NPC offers quests, opens your finished ones first, then new ones, so you don't have to click through." },
    { section = "Questing", key = "skipTrivial", label = "Ignore gray (low-level) quests",
      tip = "Doesn't pick up quests that are too low level to give much experience." },
    { section = "Questing", key = "questDoneAlert", label = "Alert when a quest is ready to turn in",
      tip = "Shows a message and plays a sound the moment you finish a quest's objectives." },
    { section = "Questing", key = "bestReward", label = "Point out the reward worth the most gold",
      tip = "When a quest makes you choose a reward, says which one sells for the most. You still choose." },

    { section = "Inventory", key = "sellJunk", label = "Sell gray junk at vendors",
      tip = "Sells all gray (poor quality) items when you open a vendor." },
    { section = "Inventory", key = "autoRepair", label = "Repair gear at vendors",
      tip = "Repairs everything when you open a vendor that can repair." },
    { section = "Inventory", key = "guildRepair", label = "Use guild funds for repairs when allowed",
      tip = "Tries guild funds first, then your own gold if the guild can't cover it." },
    { section = "Inventory", key = "fastLoot", label = "Faster auto-loot",
      tip = "Grabs all loot instantly when auto-loot is on, instead of waiting for the loot window." },
    { section = "Inventory", key = "bagWarn", label = "Warn when bags are nearly full",
      tip = "Warns once when your free bag slots drop to the limit (3 by default, change it with /sl bagwarn <number>)." },

    { section = "Loot", key = "lootAdvice", label = "Advise whether to equip, keep, sell or drop loot",
      tip = "When you loot something, says in chat what to do with it: EQUIP (an upgrade by item level), "
        .. "KEEP, AUCTION, SELL or DROP. If your bags are full, points out the cheapest thing you could drop. "
        .. "It only advises and never deletes anything." },
    { section = "Loot", key = "lootAdviceJunk", label = "Include gray junk in loot advice",
      tip = "Gives a line for every gray item too. Off, gray items are summed up in one line." },

    { section = "Other", key = "declineDuels", label = "Decline duel requests",
      tip = "Turns down duel requests for you." },
    { section = "Other", key = "quiet", label = "Fewer chat messages",
      tip = "Hides routine messages such as junk sold or repairs. Warnings still show." },
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
function ns.Print(msg, important)
    if ns.db and ns.db.quiet and not important then return end
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ccffStreamline:|r " .. tostring(msg))
end

function ns.Notice(msg)
    ns.Print(msg, true)
    if UIErrorsFrame then UIErrorsFrame:AddMessage(msg, 0.3, 1, 0.3) end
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
        xpcall(list[i], geterrorhandler(), event, ...)
    end
end)

ns.On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    StreamlineDB = StreamlineDB or {}
    for k, v in pairs(ns.defaults) do
        if StreamlineDB[k] == nil then StreamlineDB[k] = v end
    end
    ns.db = StreamlineDB
    for _, fn in ipairs(ns.inits) do
        xpcall(fn, geterrorhandler())
    end
end)

---------------------------------------------------------------------------
-- Slash commands: /streamline or /sl
---------------------------------------------------------------------------
local function FindOption(word)
    word = word:lower()
    for _, opt in ipairs(ns.options) do
        if opt.key:lower() == word then return opt end
    end
end

local function Help()
    ns.Print("commands:", true)
    local lines = {
        "/sl  - open the options panel",
        "/sl stats  - show or hide the stats window",
        "/sl stats session  - start a fresh stats session (all-time stats are kept)",
        "/sl stats reset  - erase this character's all-time stats",
        "/sl sort  - sort your bags",
        "/sl sell  - sell gray junk (vendor must be open)",
        "/sl bagwarn <number>  - warn at this many free bag slots",
        "/sl toggle <option>  - turn an option on or off",
        "/sl status  - show every option and your free bag slots",
        "/sl reset  - put every option back to its default",
        "Hold Shift while talking to an NPC or opening a vendor to pause Streamline.",
    }
    for _, line in ipairs(lines) do DEFAULT_CHAT_FRAME:AddMessage("   " .. line) end
end

local function Status()
    ns.Print("current settings:", true)
    for _, opt in ipairs(ns.options) do
        local on = ns.db[opt.key]
        DEFAULT_CHAT_FRAME:AddMessage(("   %s%s|r  %s (%s)"):format(
            on and "|cff33ff33" or "|cffff5555", on and "ON " or "OFF", opt.label, opt.key))
    end
    DEFAULT_CHAT_FRAME:AddMessage(("   Bag warning at %d free slots. You have %d free now."):format(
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
        local opt = FindOption(rest)
        if opt then
            ns.db[opt.key] = not ns.db[opt.key]
            ns.Print(("%s: %s"):format(opt.label, ns.db[opt.key] and "ON" or "OFF"), true)
            if ns.RefreshOptions then ns.RefreshOptions() end
        else
            ns.Print("Unknown option. Type /sl status to see the option names.", true)
        end
    elseif cmd == "reset" then
        for k, v in pairs(ns.defaults) do ns.db[k] = v end
        if ns.RefreshOptions then ns.RefreshOptions() end
        ns.Print("Every option is back to its default.", true)
    else
        Help()
    end
end
