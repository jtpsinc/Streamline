-- Streamline: spell rank warning. Tells you when a spell on your action bars is an old rank and the
-- highest rank you know isn't on any bar. It only tells you: it never changes your bars.
--   /sl ranks    list them any time
--
-- Keeping a low rank on purpose is fine, as long as the highest one is on a bar too.
local _, ns = ...

local Book, Bars = C_SpellBook, C_ActionBar
local SpellName = C_Spell and C_Spell.GetSpellName
local Subtext   = C_Spell and C_Spell.GetSpellSubtext -- "Rank 2"
local canRead = GetActionInfo and SpellName and Subtext and Book and Book.GetSpellBookItemInfo
    and Book.GetSpellBookSkillLineInfo and Book.GetNumSpellBookSkillLines and Book.IsSpellBookItemLowRank
    and Enum and Enum.SpellBookSpellBank and Enum.SpellBookItemType and true or false

function ns.CanReadRanks() return canRead end

-- Twelve buttons to a page. The bar numbers are the ones in the game's own action bar options.
local PAGES = {
    { page = 1,  name = "bar 1" },
    { page = 2,  name = "bar 1 (page 2)" },
    { page = 6,  name = "bar 2", frame = "MultiBarBottomLeft" },
    { page = 5,  name = "bar 3", frame = "MultiBarBottomRight" },
    { page = 3,  name = "bar 4", frame = "MultiBarRight" },
    { page = 4,  name = "bar 5", frame = "MultiBarLeft" },
    { page = 13, name = "bar 6", frame = "MultiBar5" },
    { page = 14, name = "bar 7", frame = "MultiBar6" },
    { page = 15, name = "bar 8", frame = "MultiBar7" },
    { page = 7,  name = "bar 1 (stance or form)" },
    { page = 8,  name = "bar 1 (stance or form)" },
    { page = 9,  name = "bar 1 (stance or form)" },
    { page = 10, name = "bar 1 (stance or form)" },
}

-- "Rank 2" and 2. The text is empty until the game has loaded it.
local function RankOf(spellID)
    local text = Subtext(spellID) or ""
    return text, tonumber(text:match("%d+"))
end

-- The highest rank you know of each spell in your spell book, by name.
local function ReadBook()
    local best = {}
    local bank, known = Enum.SpellBookSpellBank.Player, Enum.SpellBookItemType.Spell
    for line = 1, (Book.GetNumSpellBookSkillLines() or 0) do
        local info = Book.GetSpellBookSkillLineInfo(line)
        if info and not info.offSpecID then
            for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = Book.GetSpellBookItemInfo(slot, bank)
                if item and item.itemType == known and item.spellID and not item.isPassive and not item.isOffSpec
                    and not Book.IsSpellBookItemLowRank(slot, bank) then
                    local text, rank = RankOf(item.spellID)
                    local other = best[item.name]
                    if not other or (rank or 0) > (other.rank or 0) then
                        best[item.name] = { id = item.spellID, base = item.actionID, text = text, rank = rank }
                    end
                end
            end
        end
    end
    return best
end

-- castable: every spell your bars can cast, including through macros and flyouts.
-- placed: the spells put on a bar you can see, and where.
local function ReadBars()
    local castable, placed = {}, {}
    for _, bar in ipairs(PAGES) do
        local frame = bar.frame and _G[bar.frame]
        local hidden = frame and not frame:IsShown() -- turned off in the game's options
        for button = 1, 12 do
            local kind, id, sub = GetActionInfo((bar.page - 1) * 12 + button)
            if kind == "spell" and id then
                castable[id] = true
                if not hidden then
                    placed[#placed + 1] = { id = id, where = ("%s, button %d"):format(bar.name, button) }
                end
            elseif kind == "macro" and sub == "spell" and id then
                castable[id] = true
            elseif kind == "flyout" and id and GetFlyoutInfo and GetFlyoutSlotInfo then
                for i = 1, (select(3, GetFlyoutInfo(id)) or 0) do
                    local spellID = GetFlyoutSlotInfo(id, i)
                    if spellID then castable[spellID] = true end
                end
            end
        end
    end
    return castable, placed
end

-- Every spell whose highest rank isn't on a bar while a lower one is, in the order of your bars:
-- { name, top, text, rank, id, spots }. Also returns true if some rank texts are still loading.
local function Outdated()
    local best = ReadBook()
    local castable, placed = ReadBars()
    local byName, order = {}, {}
    for _, spot in ipairs(placed) do
        local name = SpellName(spot.id)
        local top = name and best[name]
        if top and not (castable[top.id] or castable[top.base]) then
            local text, rank = RankOf(spot.id)
            local e = byName[name]
            if not e then
                e = { name = name, top = top }
                byName[name], order[#order + 1] = e, e
            end
            -- With several old ranks on your bars, the best of them is the one to replace.
            if not e.spots or (rank or 0) > (e.rank or 0) then
                e.id, e.text, e.rank, e.spots = spot.id, text, rank, {}
            end
            if spot.id == e.id then e.spots[#e.spots + 1] = spot.where end
        end
    end

    local found, loading = {}, false
    for _, e in ipairs(order) do
        local lower = false
        if e.rank and e.top.rank then
            lower = e.rank < e.top.rank
        elseif e.text == "" or e.top.text == "" then
            loading = true
            if C_Spell.RequestLoadSpellData then
                C_Spell.RequestLoadSpellData(e.id)
                C_Spell.RequestLoadSpellData(e.top.id)
            end
            lower = Bars and Bars.IsHighestSpellRank and Bars.IsHighestSpellRank(e.id) == false
        end
        if lower then found[#found + 1] = e end
    end
    return found, loading
end

local function List(found)
    for _, e in ipairs(found) do
        DEFAULT_CHAT_FRAME:AddMessage(("   |cffffd100%s|r: %s is on %s. You know %s."):format(e.name,
            e.text ~= "" and e.text or "a lower rank", table.concat(e.spots, " and "),
            e.top.text ~= "" and e.top.text or "a higher one"))
    end
    DEFAULT_CHAT_FRAME:AddMessage("   To update one, drag the higher rank from your spell book onto it.")
end

---------------------------------------------------------------------------
-- When to check
---------------------------------------------------------------------------
local DELAY = 2       -- seconds, so learning or moving several spells is one check
local warned = {}     -- name -> the rank you've already been told about
local pending, waiting, training = false, false, false
local tries = 0       -- how often the rank texts were still loading

local Check
local function Later()
    if pending or not canRead or not ns.db.rankWarn then return end
    pending = true
    C_Timer.After(DELAY, Check)
end

function Check()
    pending = false
    if not ns.db.rankWarn then return end
    if InCombatLockdown() or training then waiting = true return end
    if GetCursorInfo and GetCursorInfo() then return Later() end -- you're moving something right now
    local ok, found, loading = pcall(Outdated)
    if not ok then return end
    if loading and tries < 5 then
        tries = tries + 1
        return Later()
    end
    tries = 0

    local new, still = {}, {}
    for _, e in ipairs(found) do
        still[e.name] = e.top.id
        if warned[e.name] ~= e.top.id then new[#new + 1] = e end
    end
    warned = still
    if #new == 0 then return end
    ns.Notice(#new == 1 and ("You know a higher rank of %s than the one on your action bar."):format(new[1].name)
        or ("You know a higher rank of %d spells than the ones on your action bars."):format(#new))
    List(new)
end

local function Resume()
    if waiting then waiting = false Later() end
end

if canRead then
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "ACTIONBAR_SLOT_CHANGED" }) do
        ns.On(event, Later)
    end
    ns.On("PLAYER_REGEN_ENABLED", Resume)
    -- At a trainer, wait until you're done, so it's one message and not one per spell.
    ns.On("TRAINER_SHOW", function() training = true end)
    ns.On("TRAINER_CLOSED", function() training = false Resume() end)
end

-- Switched back on: check now, and mention everything again.
ns.OnOptionChanged("rankWarn", function()
    warned = {}
    Later()
end)

function ns.RanksCommand()
    local ok, found = false, nil
    if canRead then ok, found = pcall(Outdated) end
    if not ok then
        ns.Print("Couldn't read your spell book and action bars right now.", true)
    elseif #found == 0 then
        ns.Print("No old spell ranks on your action bars. The highest rank you know of each one is there.", true)
    else
        ns.Print("spells with a higher rank that isn't on your action bars:", true)
        List(found)
    end
end
