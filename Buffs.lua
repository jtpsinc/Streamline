-- Streamline: buff and pet reminder. Out of combat, shows a line near the top of the screen when
-- you're missing a long-lasting self-buff your class knows, or (warlocks and hunters) your pet.
local _, ns = ...

-- Each entry is a group: any one of these spells counts. Spell IDs are rank 1; the game gives us the
-- name in your language, and any rank of a spell has the same name.
local BUFFS = {
    MAGE    = { { 1459 }, { 168, 7302, 6117, 30482 } },   -- Arcane Intellect; Frost/Ice/Mage/Molten Armor
    PRIEST  = { { 1243 }, { 588 } },                       -- Power Word: Fortitude; Inner Fire
    DRUID   = { { 1126 } },                                -- Mark of the Wild
    WARLOCK = { { 687, 706, 28176 } },                     -- Demon Skin/Demon Armor/Fel Armor
    PALADIN = { { 19740, 19742, 20217 } },                 -- Blessing of Might/Wisdom/Kings
    SHAMAN  = { { 324, 24398, 52127 } },                   -- Lightning Shield/Water Shield
    HUNTER  = { { 13165, 13163, 5118, 13159, 34074, 61846 } }, -- any Aspect
}
local PET_SPELL = { WARLOCK = 688, HUNTER = 883 } -- Summon Imp, Call Pet

local SpellName = (C_Spell and C_Spell.GetSpellName) or function(id) return (GetSpellInfo(id)) end

local frame, text
local pending = false

local function Knows(id)
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    if IsSpellKnown and IsSpellKnown(id) then return true end
    return false
end

local function HasBuff(name)
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        return C_UnitAuras.GetAuraDataBySpellName("player", name, "HELPFUL") ~= nil
    end
    if AuraUtil and AuraUtil.FindAuraByName then
        return AuraUtil.FindAuraByName(name, "player", "HELPFUL") ~= nil
    end
    for i = 1, 40 do
        local auraName = UnitBuff("player", i)
        if not auraName then break end
        if auraName == name then return true end
    end
    return false
end

local function Missing()
    local _, class = UnitClass("player")
    local missing = {}
    for _, group in ipairs(ns.db.buffReminder and BUFFS[class] or {}) do
        local knownName, active = nil, false
        for _, id in ipairs(group) do
            local name = SpellName(id)
            if name then
                if HasBuff(name) then active = true break end
                if not knownName and Knows(id) then knownName = name end
            end
        end
        if knownName and not active then missing[#missing + 1] = knownName end
    end
    local petSpell = ns.db.petReminder and PET_SPELL[class]
    if petSpell and Knows(petSpell) and not UnitExists("pet") and not IsMounted() then
        missing[#missing + 1] = "your pet"
    end
    return missing
end

local function Update()
    pending = false
    if not frame then return end
    local show = (ns.db.buffReminder or ns.db.petReminder) and not InCombatLockdown() and not UnitIsDeadOrGhost("player")
        and not UnitOnTaxi("player") and not (UnitInVehicle and UnitInVehicle("player"))
    local missing = show and select(2, pcall(Missing))
    if type(missing) == "table" and #missing > 0 then
        text:SetText("Missing: " .. table.concat(missing, ", "))
        frame:Show()
    else
        frame:Hide()
    end
end

local function Later()
    if pending then return end
    pending = true
    C_Timer.After(0.5, Update)
end

table.insert(ns.inits, function()
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(400, 20)
    frame:SetPoint("TOP", ns.TopAnchor(), "TOP", 0, -36)
    text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    text:SetPoint("CENTER")
    text:SetTextColor(1, 0.55, 0.1)
    frame:Hide()
end)

ns.On("UNIT_AURA", function(_, unit) if unit == "player" then Later() end end)
ns.On("UNIT_PET", function(_, unit) if unit == "player" then Later() end end)
ns.On("PLAYER_REGEN_DISABLED", function() if frame then frame:Hide() end end)
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED", "PLAYER_ALIVE",
    "PLAYER_UNGHOST", "PLAYER_CONTROL_GAINED", "PLAYER_MOUNT_DISPLAY_CHANGED" }) do
    ns.On(event, Later)
end
ns.OnOptionChanged("buffReminder", Update)
ns.OnOptionChanged("petReminder", Update)
