-- Streamline: player notes. Tag players with a note that shows in their tooltip and when they join
-- your group. Saved account-wide in StreamlineDB.notes.
--   /sl note Name great tank       (or /sl note target ...)
--   /sl note Name                  show the note
--   /sl unnote Name
--   /sl notes                      list all notes
local _, ns = ...

local announced = {} -- names already announced for the current group

local function Notes()
    ns.db.notes = ns.db.notes or {}
    return ns.db.notes
end

local function Pretty(name)
    return name:sub(1, 1):upper() .. name:sub(2):lower()
end

-- "target" means your current target; strips any "-Realm" part.
local function ResolveName(word)
    if not word or word == "" then return nil end
    if word:lower() == "target" then
        if not UnitIsPlayer("target") then return nil end
        word = UnitName("target")
    end
    return word and word:match("^[^-]+")
end

ns.OnUnitTooltip(function(tooltip, unit)
    if not ns.db.playerNotes or not UnitIsPlayer(unit) then return end
    local name = UnitName(unit)
    local note = name and Notes()[name:lower()]
    if note then tooltip:AddLine("Note: " .. note, 1, 0.6, 0.2, true) end
end)

local function CheckGroup()
    if not ns.db.groupNotes then return end
    local notes = Notes()
    local present = {}
    local raid = IsInRaid()
    local count = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
    for i = 1, count do
        local name = UnitName((raid and "raid" or "party") .. i)
        if name then
            local key = name:lower()
            present[key] = true
            if notes[key] and not announced[key] then
                announced[key] = true
                ns.Print(("|cffffaa33%s|r is in your group. Your note: %s"):format(name, notes[key]), true)
            end
        end
    end
    for key in pairs(announced) do
        if not present[key] then announced[key] = nil end
    end
end

ns.On("GROUP_ROSTER_UPDATE", function() pcall(CheckGroup) end)
ns.OnOptionChanged("groupNotes", function() pcall(CheckGroup) end)

function ns.NoteCommand(rest)
    local who, text = (rest or ""):match("^(%S*)%s*(.-)$")
    local name = ResolveName(who)
    if not name then
        ns.Print("Usage: /sl note Name your note, /sl note Name (show it), or use 'target' for your target.", true)
        return
    end
    local notes = Notes()
    if text == "" then
        local note = notes[name:lower()]
        ns.Print(note and (Pretty(name) .. ": " .. note) or ("No note for " .. Pretty(name) .. "."), true)
    else
        notes[name:lower()] = text
        ns.Print(("Note saved for %s: %s"):format(Pretty(name), text), true)
    end
end

function ns.UnnoteCommand(rest)
    local name = ResolveName((rest or ""):match("^(%S*)"))
    local notes = Notes()
    if name and notes[name:lower()] then
        notes[name:lower()] = nil
        ns.Print("Removed your note for " .. Pretty(name) .. ".", true)
    else
        ns.Print("No note found for that player.", true)
    end
end

function ns.NotesCommand()
    local notes = Notes()
    local names = {}
    for key in pairs(notes) do names[#names + 1] = key end
    if #names == 0 then
        ns.Print("You haven't written any player notes yet. Try /sl note target great healer", true)
        return
    end
    table.sort(names)
    ns.Print("your player notes:", true)
    for _, key in ipairs(names) do
        DEFAULT_CHAT_FRAME:AddMessage(("   %s: %s"):format(Pretty(key), notes[key]))
    end
end
