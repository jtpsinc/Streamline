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
    sub:SetText("Quality-of-life helpers for questing and inventory. Hold Shift while talking to an NPC "
        .. "or opening a vendor to pause Streamline for that moment. Type /sl help for commands.")

    local y = -64
    local lastSection
    for _, opt in ipairs(ns.options) do
        if opt.section ~= lastSection then
            lastSection = opt.section
            local header = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            header:SetPoint("TOPLEFT", 16, y - 6)
            header:SetText(opt.section)
            y = y - 24
        end

        local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        cb:SetPoint("TOPLEFT", 22, y)
        cb.key, cb.label, cb.tip = opt.key, opt.label, opt.tip

        local text = cb.Text or cb.text
        if not text then
            text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        end
        text:SetText(opt.label)

        cb:SetScript("OnClick", function(self)
            ns.db[self.key] = self:GetChecked() and true or false
        end)
        cb:SetScript("OnEnter", ShowTip)
        cb:SetScript("OnLeave", GameTooltip_Hide)

        checks[#checks + 1] = cb
        y = y - 24
    end

    local statsButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    statsButton:SetSize(160, 24)
    statsButton:SetPoint("TOPLEFT", 22, y - 12)
    statsButton:SetText("Open stats window")
    statsButton:SetScript("OnClick", function()
        -- Close the options window so the stats window isn't hidden behind it.
        if not InCombatLockdown() then
            if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
            if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
        end
        ns.ToggleStats()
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
