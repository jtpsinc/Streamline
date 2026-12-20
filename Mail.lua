-- Streamline: mail helper. A "Collect all" button at the mailbox takes every attached gold and item.
-- It never pays cash-on-delivery (COD) mail; those are skipped and left for you.
-- Like the game's own mail, letters with no text disappear once they're emptied.
local _, ns = ...

local button, collector
local startMoney, items, cod
local waiting -- { index, money, itemCount, untilTime } after an action, until the server catches up

local function Header(index)
    local _, _, _, _, money, codAmount, _, itemCount = GetInboxHeaderInfo(index)
    return money or 0, codAmount or 0, itemCount or 0
end

local function Stop(reason)
    if collector then collector:Cancel() end
    collector, waiting = nil, nil
    if button then button:Enable() end
    local gold = math.max(GetMoney() - (startMoney or GetMoney()), 0)
    if gold > 0 then ns.Count("mailGold", gold) end
    local parts = {}
    if gold > 0 then parts[#parts + 1] = ns.Money(gold) end
    if items > 0 then parts[#parts + 1] = ("%d item%s"):format(items, items == 1 and "" or "s") end
    local got = #parts > 0 and ("Collected " .. table.concat(parts, " and ") .. " from your mail") or "Nothing to collect"
    local why = reason == "bags" and " Your bags are full." or reason == "closed" and " (mailbox closed)" or ""
    ns.Print(got .. "." .. why, true)
    if cod > 0 then
        ns.Print(("Skipped %d cash-on-delivery letter%s; they cost gold to open."):format(cod, cod == 1 and "" or "s"), true)
    end
end

local function CollectAll()
    if collector or not (GetInboxNumItems and TakeInboxMoney and TakeInboxItem) then return end
    local index = GetInboxNumItems() or 0
    startMoney, items, cod = GetMoney(), 0, 0
    for i = 1, index do
        local _, codAmount = Header(i)
        if codAmount > 0 then cod = cod + 1 end
    end
    if button then button:Disable() end

    -- One action at a time from the last letter up, so the server keeps up and earlier letters
    -- keep their place when emptied ones disappear.
    collector = C_Timer.NewTicker(0.3, function()
        if not (MailFrame and MailFrame:IsShown()) then return Stop("closed") end

        if waiting then
            local money, _, itemCount = Header(waiting.index)
            local unchanged = money == waiting.money and itemCount == waiting.itemCount
            if unchanged and GetTime() < waiting.untilTime then return end -- still waiting on the server
            waiting = nil
        end
        if index < 1 then return Stop("done") end

        local money, codAmount, itemCount = Header(index)
        if codAmount > 0 then
            index = index - 1
        elseif money > 0 then
            TakeInboxMoney(index)
            waiting = { index = index, money = money, itemCount = itemCount, untilTime = GetTime() + 3 }
        elseif itemCount > 0 then
            if ns.FreeSlots and ns.FreeSlots() == 0 then return Stop("bags") end
            for attachment = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
                if GetInboxItem(index, attachment) then
                    TakeInboxItem(index, attachment)
                    items = items + 1
                    waiting = { index = index, money = money, itemCount = itemCount, untilTime = GetTime() + 3 }
                    return
                end
            end
            index = index - 1
        else
            index = index - 1
        end
    end)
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
    if button then button:SetShown(ns.db.mailCollect) end
end)

ns.On("MAIL_CLOSED", function()
    if collector then Stop("closed") end
end)
