-- Streamline: mail helper. A "Collect all" button at the mailbox takes every attached gold and item.
-- It never pays cash-on-delivery (COD) mail; those are skipped and left for you.
-- Like the game's own mail, letters with no text disappear once they're emptied.
local _, ns = ...

local button, collector
local startMoney, items, cod, stuck
local index   -- the letter being emptied
local tries   -- how often the current gold or attachment has been asked for without it moving
local skip    -- parts of this letter that wouldn't move: "money" or an attachment slot
local waiting -- what was last asked for, until the server catches up:
              -- { letters, money, itemCount, slot, name, last, untilTime }
local MAX_TRIES, ANSWER_WAIT = 3, 3

local function Header(i)
    local _, _, _, _, money, codAmount, _, itemCount = GetInboxHeaderInfo(i)
    return money or 0, codAmount or 0, itemCount or 0
end

local WHY = {
    bags   = " Your bags are full.",
    closed = " (mailbox closed)",
    off    = " (turned off)",
    new    = " New mail arrived, so click Collect all again for the rest.",
}

local function Stop(reason)
    if collector then collector:Cancel() end
    collector, waiting = nil, nil
    if button then button:Enable() end
    local gold = math.max(GetMoney() - (startMoney or GetMoney()), 0)
    if gold > 0 then ns.Count("mailGold", gold) end
    local parts = {}
    if gold > 0 then parts[#parts + 1] = ns.Money(gold) end
    if items > 0 then parts[#parts + 1] = ("%d item%s"):format(items, items == 1 and "" or "s") end
    local got = #parts > 0 and ("Collected " .. table.concat(parts, " and ") .. " from your mail")
        or (reason == "done" and not stuck) and "Nothing to collect" or "Nothing was collected from your mail"
    ns.Print(got .. "." .. (WHY[reason] or ""), true)
    if stuck then
        ns.Print("Some mail couldn't be collected, so it's still in your mailbox. "
            .. "You may already have an item you can only carry one of.", true)
    end
    if cod > 0 then
        ns.Print(("Skipped %d cash-on-delivery letter%s; they cost gold to open."):format(cod, cod == 1 and "" or "s"), true)
    end
end

local function NextLetter()
    index, tries, skip = index - 1, 0, {}
end

-- Has the server done what was last asked? Returns false while there's still time to wait.
-- Only something that has really left the letter is counted.
local function CheckAnswer(letters)
    local money, codAmount, itemCount = Header(index)
    local same = codAmount == 0 and money == waiting.money and itemCount == waiting.itemCount
        and (not waiting.slot or GetInboxItem(index, waiting.slot) == waiting.name)
    -- A letter with no text disappears with the last thing in it, and a later one takes its place.
    local vanished = waiting.last and letters < waiting.letters and not same
    if vanished or money < waiting.money or itemCount < waiting.itemCount then
        if waiting.slot then items = items + 1 end
        if vanished then NextLetter() end
        tries = 0
    elseif GetTime() < waiting.untilTime then
        waiting.letters = letters
        return false
    else
        tries = tries + 1
        if tries >= MAX_TRIES then
            skip[waiting.slot or "money"], stuck, tries = true, true, 0
        end
    end
    waiting = nil
    return true
end

-- One action at a time from the last letter up, so the server keeps up and earlier letters
-- keep their place when emptied ones disappear.
local function CollectNext()
    if not (MailFrame and MailFrame:IsShown()) then return Stop("closed") end
    local letters = GetInboxNumItems() or 0
    if waiting then
        if letters > waiting.letters then return Stop("new") end -- the letters have moved
        if not CheckAnswer(letters) then return end
    end
    if index < 1 then return Stop("done") end

    local money, codAmount, itemCount = Header(index) -- read again every time, so COD is never paid
    if codAmount > 0 then return NextLetter() end
    local ask = { letters = letters, money = money, itemCount = itemCount, untilTime = GetTime() + ANSWER_WAIT }
    if money > 0 and not skip.money then
        ask.last = itemCount == 0
        waiting = ask
        TakeInboxMoney(index)
        return
    end
    for slot = 1, itemCount > 0 and (ATTACHMENTS_MAX_RECEIVE or 16) or 0 do
        local name = not skip[slot] and GetInboxItem(index, slot)
        if name then
            if ns.FreeSlots and ns.FreeSlots() == 0 then return Stop("bags") end
            ask.slot, ask.name, ask.last = slot, name, money == 0 and itemCount == 1
            waiting = ask
            TakeInboxItem(index, slot)
            return
        end
    end
    NextLetter()
end

local function CollectAll()
    if collector or not (GetInboxNumItems and TakeInboxMoney and TakeInboxItem) then return end
    index, tries, skip = GetInboxNumItems() or 0, 0, {}
    startMoney, items, cod, stuck = GetMoney(), 0, 0, false
    for i = 1, index do
        local _, codAmount = Header(i)
        if codAmount > 0 then cod = cod + 1 end
    end
    if button then button:Disable() end
    collector = C_Timer.NewTicker(0.3, CollectNext)
end

ns.On("MAIL_SHOW", function()
    -- Newer game versions have their own "Open All" button; then this isn't needed.
    if OpenAllMail or not InboxFrame then return end
    if not button then
        button = CreateFrame("Button", "StreamlineCollectMailButton", InboxFrame, "UIPanelButtonTemplate")
        button:SetSize(110, 22)
        button:SetPoint("TOPRIGHT", MailFrame, "TOPRIGHT", -60, -30)
        button:SetText("Collect all")
        button:SetScript("OnClick", CollectAll)
    end
    button:SetShown(ns.db.mailCollect)
end)

ns.OnOptionChanged("mailCollect", function()
    if collector and not ns.db.mailCollect then Stop("off") end
    if button then button:SetShown(ns.db.mailCollect) end
end)

ns.On("MAIL_CLOSED", function()
    if collector then Stop("closed") end
end)
