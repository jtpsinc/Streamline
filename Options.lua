-- Streamline: the options panel (Esc > Options > AddOns > Streamline, or /sl).
local _, ns = ...

local panel, category
local checks = {}

function ns.RefreshOptions()
    for _, cb in ipairs(checks) do
        cb:SetChecked(ns.db[cb.key] and true or false)
    end
end

local function ShowTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.label, 1, 1, 1)
    GameTooltip:AddLine(self.tip, nil, nil, nil, true)
    GameTooltip:Show()
end

local function Build()
    panel = CreateFrame("Frame")
    panel.name = "Streamline"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Streamline")

    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    sub:SetWidth(560)
    sub:SetJustifyH("LEFT")
    sub:SetText("Quality-of-life helpers for questing, inventory, loot and travel. Hold Shift while talking to an NPC "
        .. "or opening a vendor to pause Streamline for that moment. Hover an option for details. "
        .. "Type /sl help for commands.")

    -- Two columns so everything fits: sections listed here go on the right, the rest on the left.
    local RIGHT = { Inventory = true, Alerts = true, Other = true }
    local colX = { left = 16, right = 320 }
    local colY = { left = -72, right = -72 }
    local lastSection
    for _, opt in ipairs(ns.options) do
        local col = RIGHT[opt.section] and "right" or "left"
        if opt.section ~= lastSection then
            lastSection = opt.section
            local header = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            header:SetPoint("TOPLEFT", colX[col], colY[col] - 6)
            header:SetText(opt.section)
            colY[col] = colY[col] - 22
        end

        local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        cb:SetPoint("TOPLEFT", colX[col] + 6, colY[col])
        cb.key, cb.label, cb.tip = opt.key, opt.label, opt.tip

        local text = cb.Text or cb.text
        if not text then
            text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        end
        text:SetText(opt.label)

        cb:SetScript("OnClick", function(self)
            ns.db[self.key] = self:GetChecked() and true or false
            ns.FireOptionChanged(self.key)
        end)
        cb:SetScript("OnEnter", ShowTip)
        cb:SetScript("OnLeave", GameTooltip_Hide)

        checks[#checks + 1] = cb
        colY[col] = colY[col] - 22
    end

    local function CloseOptions()
        -- Close the options window so what we open next isn't hidden behind it.
        if InCombatLockdown() then return end
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
    end

    local buttonY = math.min(colY.left, colY.right) - 14
    local statsButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    statsButton:SetSize(170, 24)
    statsButton:SetPoint("TOPLEFT", 22, buttonY)
    statsButton:SetText("Open stats window")
    statsButton:SetScript("OnClick", function()
        CloseOptions()
        ns.ToggleStats()
    end)

    local moveButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    moveButton:SetSize(190, 24)
    moveButton:SetPoint("LEFT", statsButton, "RIGHT", 10, 0)
    moveButton:SetText("Move quest item button")
    moveButton:SetScript("OnClick", function()
        CloseOptions()
        ns.ToggleMover()
    end)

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
        ns.Print("Options can't open during combat. Try again after the fight.", true)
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
