-- Streamline: quest item button. When a quest item in your bags can be used, a button for it
-- appears on screen. Bind a key to it in Key Bindings > AddOns > Streamline.
-- Secure buttons can't change during combat, so updates wait until the fight ends.
local _, ns = ...

BINDING_HEADER_STREAMLINE = "Streamline"
_G["BINDING_NAME_CLICK StreamlineQuestItemButton1:LeftButton"] = "Use quest item (first button)"
_G["BINDING_NAME_CLICK StreamlineQuestItemButton2:LeftButton"] = "Use quest item (second button)"

local MAX_BUTTONS, SIZE, GAP = 4, 40, 6

local C = C_Container
local GetNumSlots     = (C and C.GetContainerNumSlots) or GetContainerNumSlots
local GetQuestInfo    = (C and C.GetContainerItemQuestInfo) or GetContainerItemQuestInfo
local GetItemCooldown = (C and C.GetItemCooldown) or GetItemCooldown
local GetItemSpell    = (C_Item and C_Item.GetItemSpell) or GetItemSpell
local GetItemCount    = (C_Item and C_Item.GetItemCount) or GetItemCount
local GetItemIcon     = (C_Item and C_Item.GetItemIconByID) or GetItemIcon

local anchor, mover
local buttons = {}
local pending, scheduled = false, false

local function IsQuestItem(bag, slot)
    if not GetQuestInfo then return false end
    local a, b = GetQuestInfo(bag, slot)
    if type(a) == "table" then return a.isQuestItem or a.questID ~= nil end
    return a or b -- older clients: isQuestItem, questID, isActive
end

-- Usable quest items in your bags, in bag order.
local function FindQuestItems()
    local found, seen = {}, {}
    for bag = 0, (ns.NUM_BAGS or 4) do
        for slot = 1, (GetNumSlots(bag) or 0) do
            local link = ns.ItemAt and ns.ItemAt(bag, slot)
            if link and IsQuestItem(bag, slot) then
                local itemID = tonumber(link:match("item:(%d+)"))
                if itemID and not seen[itemID] and GetItemSpell(itemID) then
                    seen[itemID] = true
                    found[#found + 1] = itemID
                end
            end
        end
    end
    return found
end

-- Icons, counts, cooldowns and key labels. Safe to call in combat.
local function RefreshVisuals()
    for i, b in ipairs(buttons) do
        local id = b.itemID
        if id then
            local count = GetItemCount(id) or 0
            b.count:SetText(count > 1 and count or "")
            local start, duration = GetItemCooldown(id)
            if start and duration and duration > 0 then
                b.cooldown:SetCooldown(start, duration)
            else
                b.cooldown:SetCooldown(0, 0)
            end
        end
        local key = GetBindingKey("CLICK StreamlineQuestItemButton" .. i .. ":LeftButton")
        b.hotkey:SetText(key or "")
    end
end

local function Update()
    if not anchor then return end
    if InCombatLockdown() then pending = true return end
    pending = false
    local items = ns.db.questItemButton and FindQuestItems() or {}
    for i, b in ipairs(buttons) do
        local id = items[i]
        b.itemID = id
        if id then
            b:SetAttribute("item", "item:" .. id)
            b.icon:SetTexture(GetItemIcon(id))
            b:Show()
        else
            b:SetAttribute("item", nil)
            b:Hide()
        end
    end
    RefreshVisuals()
end

local function Schedule()
    if scheduled then return end
    scheduled = true
    C_Timer.After(0.3, function() scheduled = false; Update() end)
end

local function CreateButton(i)
    local b = CreateFrame("Button", "StreamlineQuestItemButton" .. i, anchor, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    if i == 1 then
        b:SetPoint("LEFT", anchor, "LEFT", 0, 0)
    else
        b:SetPoint("LEFT", buttons[i - 1], "RIGHT", GAP, 0)
    end
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "item")

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    border:SetPoint("CENTER")
    border:SetSize(SIZE * 1.7, SIZE * 1.7)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")

    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints()
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.hotkey = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
    b.hotkey:SetPoint("TOPRIGHT", -2, -3)

    b:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:Hide()
    return b
end

table.insert(ns.inits, function()
    anchor = CreateFrame("Frame", "StreamlineQuestItemAnchor", UIParent)
    anchor:SetSize(MAX_BUTTONS * SIZE + (MAX_BUTTONS - 1) * GAP, SIZE)
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    local pos = ns.db.questButtonPos
    if pos then
        anchor:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        anchor:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 230)
    end

    -- Shown only while unlocked with /sl move.
    mover = CreateFrame("Frame", nil, anchor)
    mover:SetAllPoints()
    mover:SetFrameStrata("DIALOG")
    local bg = mover:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.1, 0.8, 0.3, 0.4)
    local label = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER")
    label:SetText("Quest item button: drag me, right-click when done")
    mover:EnableMouse(true)
    mover:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "RightButton" then ns.ToggleMover() end
    end)
    mover:RegisterForDrag("LeftButton")
    mover:SetScript("OnDragStart", function()
        if not InCombatLockdown() then anchor:StartMoving() end
    end)
    mover:SetScript("OnDragStop", function()
        anchor:StopMovingOrSizing()
        local point, _, relPoint, x, y = anchor:GetPoint()
        ns.db.questButtonPos = { point, relPoint, x, y }
    end)
    mover:Hide()

    for i = 1, MAX_BUTTONS do buttons[i] = CreateButton(i) end
end)

function ns.ToggleMover()
    if not mover then return end
    if InCombatLockdown() then
        ns.Print("Can't move the quest item button during combat.", true)
        return
    end
    if mover:IsShown() then
        mover:Hide()
        ns.Print("Quest item button locked.", true)
    else
        mover:Show()
        ns.Print("Drag the green box to move the quest item button. Right-click it when you're done.", true)
    end
end

ns.OnOptionChanged("questItemButton", Schedule)

ns.On("PLAYER_ENTERING_WORLD", Schedule)
ns.On("BAG_UPDATE_DELAYED", Schedule)
ns.On("QUEST_LOG_UPDATE", Schedule)
ns.On("PLAYER_REGEN_ENABLED", function() if pending then Update() end end)
ns.On("BAG_UPDATE_COOLDOWN", RefreshVisuals)
ns.On("UPDATE_BINDINGS", RefreshVisuals)
