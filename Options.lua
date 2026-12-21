-- Streamline: the options panel (Esc > Options > AddOns > Streamline, /sl, or the minimap button).
-- Every feature has a checkbox here. The same switches work from chat: /sl status, /sl toggle 3,
-- /sl off 3, /sl on 3, and /sl off or /sl on for everything at once.
local _, ns = ...

local panel, category, allButton
local checks = {}
local PAGE_WIDTH = 610

local function UpdateAllButton()
    if allButton then
        allButton:SetText(ns.AllOff() and "Turn everything back on" or "Turn everything off")
    end
end

function ns.RefreshOptions()
    for _, cb in ipairs(checks) do
        cb:SetChecked(ns.db[cb.key] and true or false)
    end
    UpdateAllButton()
end

local function ShowTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.label, 1, 1, 1)
    GameTooltip:AddLine(self.tip, nil, nil, nil, true)
    if self.index then
        GameTooltip:AddLine(("In chat: /sl toggle %d"):format(self.index), 0.6, 0.6, 0.6)
    end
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

-- Close the options window (not during combat, when the game doesn't allow it).
function ns.CloseOptions()
    if InCombatLockdown() then return end
    if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
    if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
end

-- True while the options window is showing Streamline's page.
function ns.OptionsOpen()
    return panel ~= nil and panel:IsVisible()
end

local function Button(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetText(text)
    return b
end

local function Build()
    panel = CreateFrame("Frame")
    panel.name = "Streamline"
    local page = MakeScrollPage(panel)

    local title = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Streamline " .. ns.Version())

    local sub = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    sub:SetWidth(570)
    sub:SetJustifyH("LEFT")
    sub:SetText("Tick a feature to turn it on, untick it to turn it off; it changes right away. Hover one for "
        .. "details. Hold Shift while talking to an NPC or at a vendor to pause Streamline for that moment.")

    -- Two columns: sections listed here go on the right, the rest on the left.
    local RIGHT = { Inventory = true, Stats = true, Other = true }
    local colX = { left = 16, right = 320 }
    local colY = { left = -72, right = -72 }
    local lastSection
    for _, opt in ipairs(ns.options) do
        local col = RIGHT[opt.section] and "right" or "left"
        if opt.section ~= lastSection then
            lastSection = opt.section
            local header = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            header:SetPoint("TOPLEFT", colX[col], colY[col] - 6)
            header:SetText(opt.section)
            colY[col] = colY[col] - 22
        end

        local cb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
        cb:SetPoint("TOPLEFT", colX[col] + 6, colY[col])
        cb.key, cb.label, cb.tip, cb.index = opt.key, opt.label, opt.tip, opt.index

        local text = cb.Text or cb.text
        if not text then
            text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        end
        text:SetText(opt.label)

        cb:SetScript("OnClick", function(self)
            ns.SetOption(self.key, self:GetChecked())
        end)
        cb:SetScript("OnEnter", ShowTip)
        cb:SetScript("OnLeave", GameTooltip_Hide)

        checks[#checks + 1] = cb
        colY[col] = colY[col] - 22
    end

    -- Close the options window so what we open next isn't hidden behind it.
    local CloseOptions = ns.CloseOptions

    local y = math.min(colY.left, colY.right) - 14
    local statsButton = Button(page, "Open stats window", 170)
    statsButton:SetPoint("TOPLEFT", 22, y)
    statsButton:SetScript("OnClick", function()
        CloseOptions()
        ns.ToggleStats()
    end)

    local moveButton = Button(page, "Move quest item button", 190)
    moveButton:SetPoint("LEFT", statsButton, "RIGHT", 10, 0)
    moveButton:SetScript("OnClick", function()
        CloseOptions()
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

    panel:SetScript("OnShow", ns.RefreshOptions)

    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end
table.insert(ns.inits, Build)

function ns.OpenOptions()
    if InCombatLockdown() then
        ns.Print("Options can't open during combat. Try again after the fight, or use /sl status and /sl toggle.", true)
        return
    end
    if category and Settings and Settings.OpenToCategory then
        local id = category.GetID and category:GetID() or category.ID
        Settings.OpenToCategory(id)
    elseif InterfaceOptionsFrame_OpenToCategory and panel then
        -- Called twice on purpose: the first call sometimes only opens the window.
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel)
    else
        ns.Print("Couldn't open the options panel. Use /sl status and /sl toggle instead.", true)
    end
end
