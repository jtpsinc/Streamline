-- Streamline: the options. They open in Streamline's own window (/sl, the gear button on the minimap, or
-- the game's addon menu on the minimap), and are also listed in the game's options under AddOns.
-- Every feature has a checkbox here. The same switches work from chat: /sl status, /sl toggle 3,
-- /sl off 3, /sl on 3, and /sl off or /sl on for everything at once.
local _, ns = ...

local window    -- Streamline's own options window
local gamePage  -- the page in the game's options
local content   -- the switches; shown in whichever of the two is open
local allButton
local checks = {}
local PAGE_WIDTH = 610
local ROW = 24 -- also the size of a checkbox, so one never covers the one below it

local function UpdateAllButton()
    if allButton then
        allButton:SetText(ns.AllOff() and "Turn everything back on" or "Turn everything off")
    end
end

function ns.RefreshOptions()
    for _, cb in ipairs(checks) do
        cb:SetChecked(ns.db[cb.opt.key] and true or false)
        -- Gray: does nothing until another option is on (the tooltip says which).
        cb.caption:SetFontObject(ns.OptionNeeds(cb.opt) and GameFontDisableSmall or GameFontHighlightSmall)
    end
    UpdateAllButton()
end

local function ShowTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local opt = self.opt
    GameTooltip:SetText(opt.label, 1, 1, 1)
    GameTooltip:AddLine(opt.tip, nil, nil, nil, true)
    local needs = ns.OptionNeeds(opt)
    local why = needs or (ns.db[opt.key] and ns.OptionIdle(opt))
    if why then GameTooltip:AddLine(why, 1, 0.5, 0.25, true) end
    GameTooltip:AddLine(("In chat: /sl toggle %d"):format(opt.index), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- A page that scrolls, so every option fits however tall the options window is.
local function MakeScrollPage(parent)
    local scroll
    for _, template in ipairs({ "UIPanelScrollFrameTemplate", "ScrollFrameTemplate" }) do
        local ok, f = pcall(CreateFrame, "ScrollFrame", nil, parent, template)
        if ok and f then scroll = f; break end
    end
    scroll = scroll or CreateFrame("ScrollFrame", nil, parent)
    scroll:SetPoint("TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", -30, 4)

    local page = CreateFrame("Frame", nil, scroll)
    page:SetSize(PAGE_WIDTH, 600)
    scroll:SetScrollChild(page)

    if not scroll.ScrollBar then
        -- No scroll bar in this game version: scroll with the mouse wheel instead.
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local range = math.max(0, self:GetVerticalScrollRange())
            self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * 40)))
        end)
    end
    return page
end

local function Button(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetText(text)
    return b
end

local function Build(parent)
    local page = MakeScrollPage(parent)

    local title = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Streamline " .. ns.Version())

    local sub = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    sub:SetWidth(570)
    sub:SetJustifyH("LEFT")
    sub:SetText("Click a feature to turn it on or off; it changes right away. Hover one for details. Gray ones "
        .. "need another feature turned on first. Hold Shift at an NPC or vendor to pause Streamline for that moment.")

    -- Two columns: sections listed here go on the right, the rest on the left.
    local RIGHT = { ["On your screen"] = true, Tooltips = true, Alerts = true, Other = true }
    local colX = { left = 16, right = 320 }
    local colY = { left = -72, right = -72 }
    local lastSection
    for _, opt in ipairs(ns.options) do
        local col = RIGHT[opt.section] and "right" or "left"
        if opt.section ~= lastSection then
            lastSection = opt.section
            local header = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            header:SetPoint("TOPLEFT", colX[col], colY[col] - 8)
            header:SetText(opt.section)
            colY[col] = colY[col] - ROW - 2
        end

        local cb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
        cb:SetSize(ROW, ROW)
        cb:SetPoint("TOPLEFT", colX[col] + 6, colY[col])
        cb.opt = opt

        local text = cb.Text or cb.text
        if not text then
            text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        end
        text:SetFontObject(GameFontHighlightSmall)
        text:SetText(opt.label)
        cb.caption = text
        -- Clicking or hovering the name works too, not just the box.
        cb:SetHitRectInsets(0, -math.min(text:GetStringWidth() + 6, 264), 0, 0)

        cb:SetScript("OnClick", function(self)
            ns.SetOption(self.opt.key, self:GetChecked())
            ShowTip(self) -- the reason it does nothing may have changed
        end)
        cb:SetScript("OnEnter", ShowTip)
        cb:SetScript("OnLeave", GameTooltip_Hide)

        checks[#checks + 1] = cb
        colY[col] = colY[col] - ROW
    end

    local y = math.min(colY.left, colY.right) - 14
    local statsButton = Button(page, "Open stats window", 170)
    statsButton:SetPoint("TOPLEFT", 22, y)
    statsButton:SetScript("OnClick", function()
        ns.CloseOptions() -- so what opens next isn't hidden behind it
        ns.ToggleStats()
    end)

    local moveButton = Button(page, "Move quest item button", 190)
    moveButton:SetPoint("LEFT", statsButton, "RIGHT", 10, 0)
    moveButton:SetScript("OnClick", function()
        ns.CloseOptions() -- so what opens next isn't hidden behind it
        ns.ToggleMover()
    end)

    -- Everything off remembers your choices; the same button puts them back.
    allButton = Button(page, "Turn everything off", 200)
    allButton:SetPoint("TOPLEFT", statsButton, "BOTTOMLEFT", 0, -8)
    allButton:SetScript("OnClick", function()
        if ns.AllOff() then
            ns.SetAll(true)
            ns.Print("Your features are back on.", true)
        else
            ns.SetAll(false)
            ns.Print("Everything is turned off. Click the button again, or type /sl on, to turn it back on.", true)
        end
    end)

    local defaultsButton = Button(page, "Put back defaults", 175)
    defaultsButton:SetPoint("LEFT", allButton, "RIGHT", 10, 0)
    -- It undoes every choice, so it takes a second click within 5 seconds. (A plain button instead of
    -- the game's pop-up dialog, which addons can spoil for the game's own pop-ups.)
    local confirmUntil = 0
    defaultsButton:SetScript("OnClick", function(self)
        if GetTime() < confirmUntil then
            confirmUntil = 0
            self:SetText("Put back defaults")
            ns.ResetOptions()
            ns.Print("Every option is back to its default.", true)
        else
            confirmUntil = GetTime() + 5
            self:SetText("Click again to confirm")
            C_Timer.After(5, function()
                if GetTime() >= confirmUntil then self:SetText("Put back defaults") end
            end)
        end
    end)

    local chatTip = page:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    chatTip:SetPoint("TOPLEFT", allButton, "BOTTOMLEFT", 0, -10)
    chatTip:SetWidth(570)
    chatTip:SetJustifyH("LEFT")
    chatTip:SetText("From chat: /sl status lists every option with its number. /sl toggle 3 switches option 3, "
        .. "/sl off 3 and /sl on 3 turn it off or on, and /sl off or /sl on turns everything off or back on.")

    page:SetHeight(-y + 24 + 8 + 24 + 50)
end

---------------------------------------------------------------------------
-- Showing the switches: in Streamline's own window, or on the page in the game's options
---------------------------------------------------------------------------
local function ShowIn(host)
    if not content then
        content = CreateFrame("Frame")
        content:Hide()
        -- The game hides addon errors by default, so say it in chat if something goes wrong.
        local ok, err = pcall(Build, content)
        ns.db.optionsError = not ok and tostring(err) or nil
        if not ok then
            ns.Print("Part of the options couldn't be shown: " .. tostring(err), true)
            ns.Print("Every switch also works from chat. Type /sl status to see them.", true)
        end
    end
    content:SetParent(host)
    content:ClearAllPoints()
    content:SetAllPoints(host)
    content:Show()
    ns.RefreshOptions()
end

local function BuildWindow()
    local ok, f = pcall(CreateFrame, "Frame", "StreamlineOptionsFrame", UIParent, "BasicFrameTemplateWithInset")
    if not ok then
        f = CreateFrame("Frame", "StreamlineOptionsFrame", UIParent)
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.9)
        f.CloseButton = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        f.CloseButton:SetPoint("TOPRIGHT", 2, 2)
    end
    window = f
    f:Hide()
    f:SetSize(PAGE_WIDTH + 52, math.min(660, UIParent:GetHeight() - 60))
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.db.optionsPos = { point, relPoint, x, y }
    end)
    local pos = ns.db.optionsPos
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end
    tinsert(UISpecialFrames, "StreamlineOptionsFrame") -- Esc closes it
    if f.CloseButton then f.CloseButton:SetScript("OnClick", function() f:Hide() end) end

    local title = f.TitleText or f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if not f.TitleText then title:SetPoint("TOP", 0, -5) end
    title:SetText("Streamline options")

    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", 8, -26)
    body:SetPoint("BOTTOMRIGHT", -10, 8)
    f:SetScript("OnShow", function() ShowIn(body) end)
end

function ns.OptionsOpen()
    return (window ~= nil and window:IsShown()) or (gamePage ~= nil and gamePage:IsVisible())
end

function ns.OpenOptions()
    if ns.OptionsOpen() then return end
    if not window then BuildWindow() end
    window:Show()
end

function ns.CloseOptions()
    if window then window:Hide() end
    -- The game's own options window can't be closed by an addon during combat.
    if gamePage and gamePage:IsVisible() and SettingsPanel and not InCombatLockdown() then
        HideUIPanel(SettingsPanel)
    end
end

-- List Streamline in the game's options too (Esc > Options > AddOns).
table.insert(ns.inits, function()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    gamePage = CreateFrame("Frame")
    gamePage:Hide() -- a new frame counts as visible until it's hidden, even though nothing shows it yet
    gamePage:SetScript("OnShow", function(self)
        if window then window:Hide() end
        ShowIn(self)
    end)
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(gamePage, "Streamline"))
end)
