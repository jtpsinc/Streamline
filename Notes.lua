-- Streamline: player notes. Tag players with a note that shows in their tooltip and when they join
-- your group. Saved account-wide in StreamlineDB.notes, by name and realm ("pat-area52").
--   /sl note Name great tank       (or /sl note target ...; someone on your own realm)
--   /sl note Name-Realm great tank (someone from another realm, with no spaces in the realm)
--   /sl note Name                  show the note
--   /sl unnote Name
--   /sl notes                      list all notes
--
-- Notes written before 1.9.2 are saved by name only, so nobody can tell which realm they were
-- about. They're kept, and shown as older notes that may be about someone else with that name.
local _, ns = ...

local announced = {} -- players already announced for the current group

local function Notes()
    ns.db.notes = ns.db.notes or {}
    return ns.db.notes
end

-- Every change to a note goes through here. The count tells whether a note is still the one you were
-- asked about, even if it was changed and then changed back.
local edits = {} -- key -> how often it changed since the game loaded
local function SetNote(key, text)
    Notes()[key] = text
    edits[key] = (edits[key] or 0) + 1
end

local function Pretty(name)
    return name:sub(1, 1):upper() .. name:sub(2):lower()
end

-- The game writes realms with and without spaces and hyphens, so compare them without.
local function CleanRealm(realm)
    return ((realm or ""):gsub("[%s%-]", ""):lower())
end

local function MyRealm()
    return CleanRealm((GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()))
end

-- "name-realm". Without a realm it's someone on yours.
local function Key(name, realm)
    realm = CleanRealm(realm)
    if realm == "" then realm = MyRealm() end
    return name:lower() .. (realm ~= "" and ("-" .. realm) or "")
end

local function NameOf(key) return key:match("^[^-]+") end

-- "Pat" on your realm, otherwise "Pat-Area52".
local function Label(key)
    local name, realm = key:match("^([^-]+)%-(.+)$")
    if not name then return Pretty(key) .. " (older note, realm not saved)" end
    return realm == MyRealm() and Pretty(name) or (Pretty(name) .. "-" .. Pretty(realm))
end

-- The note for this player: its text and the key it's saved under, which has no realm for an older note.
local function Find(key)
    local notes = Notes()
    if notes[key] then return notes[key], key end
    local old = NameOf(key)
    return notes[old], old
end

local function UnitKey(unit)
    local name, realm = UnitName(unit)
    if not name or (issecretvalue and (issecretvalue(name) or issecretvalue(realm))) then return nil end
    return Key(name, realm), name
end

-- "target", "Name" or "Name-Realm". Returns the key, and whether it names one particular realm.
local function ResolvePlayer(word)
    if not word or word == "" then return nil end
    if word:lower() == "target" then
        if not UnitIsPlayer("target") then return nil end
        return UnitKey("target"), true
    end
    local name, realm = word:match("^([^-]+)%-?(.*)$")
    if not name then return nil end
    return Key(name, realm), realm ~= ""
end

ns.OnUnitTooltip(function(tooltip, unit)
    if not ns.db.playerNotes or not UnitIsPlayer(unit) then return end
    local key, name = UnitKey(unit)
    if not key then return end
    local note, from = Find(key)
    if not note then return end
    local intro = from == key and "Note: " or ("Older note for a " .. name .. " (realm not saved): ")
    tooltip:AddLine(intro .. note, 1, 0.6, 0.2, true)
end)

local function CheckGroup()
    if not ns.db.groupNotes then return end
    local present = {}
    local raid = IsInRaid()
    local count = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
    for i = 1, count do
        local key, name = UnitKey((raid and "raid" or "party") .. i)
        if key then
            present[key] = true
            local note, from = Find(key)
            if note and not announced[key] then
                announced[key] = true
                ns.Print(("|cffffaa33%s|r is in your group. %s: %s"):format(name, from == key and "Your note"
                    or "You have an older note for someone with that name, realm not saved", note), true)
            end
        end
    end
    for key in pairs(announced) do
        if not present[key] then announced[key] = nil end
    end
end

ns.On("GROUP_ROSTER_UPDATE", function() pcall(CheckGroup) end)
ns.OnOptionChanged("groupNotes", function() pcall(CheckGroup) end)

-- Returns true if a note was saved.
function ns.NoteCommand(rest)
    local who, text = (rest or ""):match("^(%S*)%s*(.-)$")
    local key = ResolvePlayer(who)
    if not key then
        ns.Print("Usage: /sl note Name your note, /sl note Name (show it), or use 'target' for your target. "
            .. "For someone from another realm: Name-Realm, with no spaces in the realm.", true)
        return
    end
    if text == "" then
        local note, from = Find(key)
        ns.Print(note and (Label(from) .. ": " .. note) or ("No note for " .. Label(key) .. "."), true)
    else
        SetNote(key, text)
        ns.Print(("Note saved for %s: %s"):format(Label(key), text), true)
        return true
    end
end

-- The parts of a note between the commas
local function Tags(text)
    local tags = {}
    for tag in text:gmatch("[^,]+") do
        tag = tag:match("^%s*(.-)%s*$")
        if tag ~= "" then tags[#tags + 1] = tag end
    end
    return tags
end

-- The quick-note buttons in the Streamline window. They add to a note you already have, never replace it.
-- Tags it already has are left out. Returns true if the note was saved.
function ns.AddToNote(text)
    local key = ResolvePlayer("target")
    if not key then
        ns.Print("Click another player first, so they're your target.", true)
        return
    end
    local note = Notes()[key]
    if note then
        local have, new, all = {}, {}, Tags(text)
        for _, tag in ipairs(Tags(note)) do have[tag:lower()] = true end
        for _, tag in ipairs(all) do if not have[tag:lower()] then new[#new + 1] = tag end end
        if #new == 0 then
            text = note
        else
            text = note .. ", " .. (#new == #all and text or table.concat(new, ", "))
        end
    end
    return ns.NoteCommand("target " .. text)
end

function ns.AskToRemoveNote()
    local key = ResolvePlayer("target")
    local note, from
    if key then note, from = Find(key) end
    if not key then
        ns.Print("Click another player first, so they're your target.", true)
    elseif not note then
        ns.Print("You have no note for " .. Label(key) .. ".", true)
    else
        ns.Print(("%s: %s  %s"):format(Label(from), note, ns.Link("unnote", from, "Remove this note", "ff5555")), true)
    end
end

-- "Yes, remove" is only for the note as it is now.
local function AskToRemove(key, intro)
    ns.Print(("%sRemove your note for %s (%s)? %s"):format(intro or "", Label(key), Notes()[key],
        ns.Link("unnoteyes", ns.NewTicket({ key = key, edit = edits[key] }), "Yes, remove", "ff5555")), true)
end

ns.OnLink("unnote", function(key)
    if not Notes()[key] then return true end
    AskToRemove(key)
end)
ns.OnLink("unnoteyes", function(what)
    local ticket = ns.Ticket(what)
    if not ticket then
        ns.Print("That link is from before the game last loaded, so nothing was removed.", true)
    elseif not Notes()[ticket.key] then
        ns.Print("You have no note for " .. Label(ticket.key) .. " anymore.", true)
    elseif edits[ticket.key] ~= ticket.edit then
        AskToRemove(ticket.key, "That note has changed since, so nothing was removed. ")
    else
        SetNote(ticket.key, nil)
        ns.Print("Removed your note for " .. Label(ticket.key) .. ".", true)
    end
    return true
end)

function ns.UnnoteCommand(rest)
    local key, oneRealm = ResolvePlayer((rest or ""):match("^(%S*)"))
    if not key then
        ns.Print("No note found for that player.", true)
        return
    end
    local notes, old = Notes(), NameOf(key)
    local remove = notes[key] and key or (not oneRealm and notes[old] and old)
    if remove then
        SetNote(remove, nil)
        ns.Print("Removed your note for " .. Label(remove) .. ".", true)
    else
        ns.Print("No note found for " .. Label(key) .. ".", true)
    end
    if notes[old] and old ~= key then
        ns.Print(("You still have an older note for a %s, realm not saved. To remove it, type /sl unnote %s"):format(
            Pretty(old), Pretty(old)), true)
    end
end

function ns.NotesCommand()
    local notes = Notes()
    local keys = {}
    for key in pairs(notes) do keys[#keys + 1] = key end
    if #keys == 0 then
        ns.Print("You haven't written any player notes yet. Click a player, then use the note buttons on the Tools "
            .. "page of the Streamline window.", true)
        return
    end
    table.sort(keys)
    ns.Print("your player notes:", true)
    for _, key in ipairs(keys) do
        ns.Line(("   %s: %s%s"):format(Label(key), notes[key],
            ns.InWindow() and ("  " .. ns.Link("unnote", key, "Remove", "ff5555")) or ""))
    end
end
