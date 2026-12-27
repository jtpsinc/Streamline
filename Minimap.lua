-- Streamline: a button on the edge of the minimap. Click it for the options, right-click it for the
-- stats window, drag it to move it around the minimap. Switch: "Minimap button" (/sl off minimap).
local _, ns = ...

local ICON = "Interface\\Icons\\INV_Misc_Gear_01"
local DEFAULT_ANGLE = 165 -- degrees around the minimap: 0 is right, 90 is top, 180 is left
local atan2 = math.atan2 or math.atan

local button

-- Other addons can make the minimap square or partly square. For each shape, which quarters are round:
-- 1 bottom-right, 2 bottom-left, 3 top-right, 4 top-left.
local ROUND_QUARTERS = {
    ["ROUND"]                 = { true,  true,  true,  true  },
    ["SQUARE"]                = { false, false, false, false },
    ["CORNER-TOPLEFT"]        = { false, false, false, true  },
    ["CORNER-TOPRIGHT"]       = { false, false, true,  false },
    ["CORNER-BOTTOMLEFT"]     = { false, true,  false, false },
    ["CORNER-BOTTOMRIGHT"]    = { true,  false, false, false },
    ["SIDE-LEFT"]             = { false, true,  false, true  },
    ["SIDE-RIGHT"]            = { true,  false, true,  false },
    ["SIDE-TOP"]              = { false, false, true,  true  },
    ["SIDE-BOTTOM"]           = { true,  true,  false, false },
    ["TRICORNER-TOPLEFT"]     = { false, true,  true,  true  },
    ["TRICORNER-TOPRIGHT"]    = { true,  false, true,  true  },
    ["TRICORNER-BOTTOMLEFT"]  = { true,  true,  false, true  },
    ["TRICORNER-BOTTOMRIGHT"] = { true,  true,  true,  false },
}

-- Put the button on the minimap's edge at the saved angle.
local function Place()
    if not button then return end
    local angle = math.rad(ns.db.minimapAngle or DEFAULT_ANGLE)
    local x, y = math.cos(angle), math.sin(angle)
    local quarter = 1
    if x < 0 then quarter = quarter + 1 end
    if y > 0 then quarter = quarter + 2 end
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    local round = (ROUND_QUARTERS[shape] or ROUND_QUARTERS.ROUND)[quarter]

    local w, h = Minimap:GetWidth() / 2 + 5, Minimap:GetHeight() / 2 + 5
    if round then
        x, y = x * w, y * h
    else
        -- A square corner: follow the edge instead of the circle.
        local dw, dh = math.sqrt(2 * w * w) - 10, math.sqrt(2 * h * h) - 10
        x = math.max(-w, math.min(x * dw, w))
        y = math.max(-h, math.min(y * dh, h))
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- While dragging, the button follows the mouse around the minimap's edge.
local function FollowCursor()
    local mx, my = Minimap:GetCenter()
    if not mx then return end
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    ns.db.minimapAngle = math.deg(atan2(cy / scale - my, cx / scale - mx)) % 360
    Place()
end

local function OnClick(_, mouseButton)
    if mouseButton == "RightButton" then
        ns.ToggleStats()
    elseif ns.OptionsOpen() then
        -- Clicking again while Streamline's options show closes them.
        ns.CloseOptions()
    else
        ns.OpenOptions()
    end
end

-- Streamline's entry in the game's own addon menu on the minimap (named in Streamline.toc).
function Streamline_OnAddonCompartmentClick(_, mouseButton)
    OnClick(nil, mouseButton)
end

local function ShowTip(self)
    if self:GetScript("OnUpdate") then return end -- not while dragging
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Streamline " .. ns.Version(), 1, 1, 1)
    GameTooltip:AddLine("|cffffd100Click|r  open the options")
    GameTooltip:AddLine("|cffffd100Right-click|r  show or hide the stats window")
    GameTooltip:AddLine("|cffffd100Drag|r  move this button around the minimap")
    if ns.AllOff() then
        GameTooltip:AddLine("Everything is turned off. Click to open the options and turn it back on.", 1, 0.35, 0.35, true)
    end
    GameTooltip:AddLine("Hide this button with /sl off minimap.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function Update()
    if button then button:SetShown(ns.db.minimapButton and true or false) end
end

local function Build()
    if not Minimap then return end
    button = CreateFrame("Button", "StreamlineMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    if button.SetFixedFrameStrata then button:SetFixedFrameStrata(true) end
    if button.SetFixedFrameLevel then button:SetFixedFrameLevel(true) end
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    -- The same round look as the game's own minimap buttons.
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(24, 24)
    background:SetPoint("CENTER", 0, 1)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    if button.CreateMaskTexture then
        local mask = button:CreateMaskTexture()
        mask:SetAllPoints(icon)
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        icon:AddMaskTexture(mask)
    end

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(50, 50)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    -- The icon dips a little while the mouse button is held, like a real button.
    button:SetScript("OnMouseDown", function() icon:SetPoint("CENTER", 1, 0) end)
    button:SetScript("OnMouseUp", function() icon:SetPoint("CENTER", 0, 1) end)

    button:SetScript("OnClick", OnClick)
    button:SetScript("OnEnter", ShowTip)
    button:SetScript("OnLeave", GameTooltip_Hide)
    button:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:LockHighlight()
        self:SetScript("OnUpdate", FollowCursor)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
        icon:SetPoint("CENTER", 0, 1)
    end)

    -- Some addons resize the minimap; keep the button on its edge.
    Minimap:HookScript("OnSizeChanged", Place)

    Place()
    Update()
end
table.insert(ns.inits, Build)

ns.OnOptionChanged("minimapButton", Update)
