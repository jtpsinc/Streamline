-- Streamline: its window. It opens with the gear button on the minimap, the game's addon menu on the
-- minimap, or /sl, and is also listed in the game's options under AddOns. It has two pages:
--   Tools      a button for everything you can ask Streamline to do (Tools.lua)
--   Switches   a checkbox for every feature
-- Everything here works from chat too: see /sl help.
local _, ns = ...

local window    -- Streamline's own options window
local gamePage  -- the page in the game's options
local content   -- both pages; shown in whichever of the two is open
local tabs = {} -- "tools" and "switches" -> { page, button }
local allButton, mineButton
local checks = {}
local PAGE_WIDTH = 610
local ROW = 24 -- also the size of a checkbox, so one never covers the one below it

local function UpdateAllButton()
    if allButton then
        allButton:SetText(ns.AllOff() and "Turn everything back on" or "Turn everything off")
    end
    if mineButton then mineButton:SetEnabled(ns.db.mySetup ~= nil) end
end

function ns.RefreshOptions()
    for _, cb in ipairs(checks) do
        cb:SetChecked(ns.db[cb.opt.key] and true or false)
        -- Gray: does nothing until another option is on (the tooltip says which).
        cb.caption:SetFontObject(ns.OptionNeeds(cb.opt) and GameFontDisableSmall or GameFontHighlightSmall)
    end
    UpdateAllButton()
    if tabs.tools and ns.RefreshTools then ns.RefreshTools() end
end

local function ShowTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local opt = self.opt
    GameTooltip:SetText(opt.label, 1, 1, 1)
    GameTooltip:AddLine(opt.tip, nil, nil, nil, true)
    local needs = ns.OptionNeeds(opt)
    local why = needs or (ns.db[opt.key] and ns.OptionIdle(opt))
    if why then GameTooltip:AddLine(why, 1, 0.5, 0.25, true) end
    GameTooltip:Show()
end

-- A page that scrolls, so everything fits however tall the window is.
function ns.MakeScrollPage(parent)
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
    return page, scroll
end

local function Button(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetText(text)
    return b
end
ns.MakeButton = Button

-- For something you can't take back: it takes a second click within 5 seconds. (A plain button instead
-- of the game's pop-up dialog, which addons can spoil for the game's own pop-ups.)
function ns.ConfirmClick(button, text, fn)
    local confirmUntil = 0
    button:SetScript("OnClick", function(self)
        if GetTime() < confirmUntil then
            confirmUntil = 0
            self:SetText(text)
            fn()
        else
            confirmUntil = GetTime() + 5
            self:SetText("Click to confirm")
            C_Timer.After(5, function()
                if GetTime() >= confirmUntil then self:SetText(text) end
            end)
        end
    end)
end

local function BuildSwitches(parent)
    local page = ns.MakeScrollPage(parent)

    local sub = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 16, -8)
    sub:SetWidth(570)
    sub:SetJustifyH("LEFT")
    sub:SetText("Click a feature to turn it on or off; it changes right away. Hover one for details. Gray ones "
        .. "need another feature turned on first. Hold Shift at an NPC or vendor to pause Streamline for that moment.")

    -- One click for a few features or all of them.
    for i, setup in ipairs({
        { "Just the basics", "basics", "Turns on only quests, the arrow, selling junk, repairs and the main warnings." },
        { "Everything", "everything", "Turns on every helper. Leaves Decline duel requests, Include gray junk in loot advice and "
            .. "Fewer chat messages as you have them." },
        { "Back to my choices", "mine", "Puts every switch back the way it was before you used one of these two buttons. Switches you've changed by hand since stay as they are." },
    }) do
        local button = Button(page, setup[1], 180)
        button:SetPoint("TOPLEFT", 16 + (i - 1) * 190, -42)
        button:SetScript("OnClick", function() ns.SetupCommand(setup[2]) end)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(setup[1], 1, 1, 1)
            GameTooltip:AddLine(setup[3], nil, nil, nil, true)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", GameTooltip_Hide)
        if setup[2] == "mine" then mineButton = button end
    end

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
    -- Everything off remembers your choices; the same button puts them back.
    allButton = Button(page, "Turn everything off", 200)
    allButton:SetPoint("TOPLEFT", 22, y)
    allButton:SetScript("OnClick", function()
        if ns.AllOff() then
            ns.SetAll(true)
            ns.Print("Your features are back on.", true)
        else
            ns.SetAll(false)
            ns.Print("Everything is turned off. Click the button again to turn it back on the way you had it.", true)
        end
    end)

    local defaultsButton = Button(page, "Put back defaults", 175)
    defaultsButton:SetPoint("LEFT", allButton, "RIGHT", 10, 0)
    ns.ConfirmClick(defaultsButton, "Put back defaults", function()
        ns.ResetOptions()
        ns.Print("Every option is back to its default.", true)
    end)

    page:SetHeight(-y + 24 + 20)
end

---------------------------------------------------------------------------
-- The two pages
---------------------------------------------------------------------------
local function ShowTab(name)
    if not tabs[name] then name = "tools" end
    ns.db.windowTab = name
    for key, tab in pairs(tabs) do
        tab.page:SetShown(key == name)
        if key == name then tab.button:LockHighlight() else tab.button:UnlockHighlight() end
    end
end

local function BuildTab(key, label, x, build)
    local page = CreateFrame("Frame", nil, content)
    page:SetPoint("TOPLEFT", 0, -32)
    page:SetPoint("BOTTOMRIGHT")
    local button = Button(content, label, 130)
    button:SetPoint("TOPLEFT", x, -4)
    button:SetScript("OnClick", function() ShowTab(key) end)
    tabs[key] = { page = page, button = button }
    -- The game hides addon errors by default, so say it in chat if something goes wrong.
    local ok, err = pcall(build, page)
    if not ok then
        ns.db.optionsError = tostring(err)
        ns.Noted(err)
        ns.Print(("Part of the %s page couldn't be shown: %s"):format(label, tostring(err)), true)
        ns.Print("Everything on it also works from chat. Type /sl help to see how.", true)
    end
end

---------------------------------------------------------------------------
-- Showing them: in Streamline's own window, or on the page in the game's options
---------------------------------------------------------------------------
local function ShowIn(host)
    if not content then
        content = CreateFrame("Frame")
        content:Hide()
        ns.db.optionsError = nil
        BuildTab("tools", "Tools", 16, ns.BuildTools)
        BuildTab("switches", "Switches", 152, BuildSwitches)
        ShowTab(ns.db.windowTab)
    end
    content:SetParent(host)
    content:ClearAllPoints()
    content:SetAllPoints(host)
    content:Show()
    ns.RefreshOptions()
end

-- A window with a title and a close button that you can drag, and that Esc closes. posKey: where its
-- position is saved. Returns the window and the space inside it.
function ns.MakeWindow(name, titleText, width, height, posKey)
    local ok, f = pcall(CreateFrame, "Frame", name, UIParent, "BasicFrameTemplateWithInset")
    if not ok then
        f = CreateFrame("Frame", name, UIParent)
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.9)
        f.CloseButton = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        f.CloseButton:SetPoint("TOPRIGHT", 2, 2)
    end
    f:Hide()
    f:SetSize(width, height)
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
        ns.db[posKey] = { point, relPoint, x, y }
    end)
    local pos = ns.db[posKey]
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end
    tinsert(UISpecialFrames, name) -- Esc closes it
    if f.CloseButton then f.CloseButton:SetScript("OnClick", function() f:Hide() end) end

    local title = f.TitleText or f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if not f.TitleText then title:SetPoint("TOP", 0, -5) end
    title:SetText(titleText)

    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", 8, -26)
    body:SetPoint("BOTTOMRIGHT", -10, 8)
    return f, body
end

local function BuildWindow()
    local f, body = ns.MakeWindow("StreamlineOptionsFrame", "Streamline " .. ns.Version(), PAGE_WIDTH + 52,
        math.min(660, UIParent:GetHeight() - 60), "optionsPos")
    window = f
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
