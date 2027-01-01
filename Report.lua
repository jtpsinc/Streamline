-- Streamline: Report a problem. Notes the last few errors in Streamline, and puts them with the version
-- and your switches in a report you can copy to GitHub. Addons can't send anything, so nothing leaves your
-- computer unless you paste it somewhere yourself. Names of characters, realms and guilds are kept out.
--   /sl report
local _, ns = ...

local PAGE = "https://github.com/jtpsinc/Streamline/issues/new"
local KEEP, LONGEST = 5, 300 -- how many errors, and the most bytes of each

---------------------------------------------------------------------------
-- Keeping names out
---------------------------------------------------------------------------
-- Every name Streamline knows or can see right now, the longest first.
local function Names()
    local names = {}
    local function Add(name)
        name = ns.Clean(name)
        if type(name) == "string" and #name > 1 then names[#names + 1] = name end
    end
    local units = { "player", "pet", "target", "focus", "mouseover", "npc" }
    for i = 1, 4 do units[#units + 1] = "party" .. i end
    for i = 1, (ns.Try(IsInRaid) and 40 or 0) do units[#units + 1] = "raid" .. i end
    for _, unit in ipairs(units) do
        local name, realm = ns.Try(UnitName, unit)
        Add(name)
        Add(realm)
    end
    Add(ns.Try(GetRealmName))
    Add(ns.Try(GetNormalizedRealmName))
    Add(ns.Try(GetGuildInfo, "player"))
    for realm, characters in pairs(StreamlineAltsDB or {}) do
        Add(realm)
        for name in pairs(characters) do Add(name) end
    end
    for key in pairs(ns.db and ns.db.notes or {}) do -- "name-realm", or just a name
        Add(key:match("^[^-]+"))
        Add(key:match("%-(.+)$"))
    end
    table.sort(names, function(a, b) return #a > #b end)
    return names
end

local function InWord(char) return char:find("^[%w_\128-\255]") ~= nil end

local function HideNames(text)
    for _, name in ipairs(Names()) do
        local want, from = name:lower(), 1
        while true do
            local first, last = text:lower():find(want, from, true)
            if not first then break end
            if InWord(text:sub(first - 1, first - 1)) or InWord(text:sub(last + 1, last + 1)) then
                from = first + 1 -- part of a longer word
            else
                text = text:sub(1, first - 1) .. "[name]" .. text:sub(last + 1)
                from = first + #"[name]"
            end
        end
    end
    return text
end

-- One line, without colors, links, folders on your computer or names.
local function Tidy(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
        :gsub("|[TA].-|[ta]", ""):gsub("|", "/"):gsub("%f[%a]%a:[\\/]%S*", "[folder]"):gsub("%s+", " ")
    text = HideNames(text)
    if #text > LONGEST then
        text = text:sub(1, LONGEST):gsub("[\192-\255][\128-\191]*$", "") .. "..." -- no half letters
    end
    return text
end

---------------------------------------------------------------------------
-- Noting errors
---------------------------------------------------------------------------
local early = {}         -- errors from before the saved settings are there
local known = {}         -- the game's own words for an error -> what was noted, so a repeat costs nothing
local told = false

-- { where = "Core.lua:12", what, from = "Loot.lua:300, Core.lua:858", count, at, version }, newest first.
local function Problems()
    if not ns.db then return early end
    local list, version = {}, ns.Version()
    for _, p in ipairs(ns.db.problems or {}) do
        if p.version == version then list[#list + 1] = p end -- an update may have fixed the others
    end
    ns.db.problems = list
    return list
end

local function Tell()
    if told or not ns.db.problemNotice then return end
    told = true
    C_Timer.After(2, function()
        ns.Print("Something in Streamline didn't work just now. " .. ns.Link("report", 0, "Report a problem")
            .. " makes a report you can copy to GitHub. Nothing is sent by itself.", true)
    end)
end

-- The places in Streamline that led to it, closest first.
local function CalledFrom(stack, where)
    local from = {}
    stack = (ns.Clean(stack) or ""):gsub("<[^>\n]*>", "")
    for file, line in stack:gmatch("Streamline[\\/](%w+%.lua)[^%w\n]*(%d+)") do
        local place = file .. ":" .. line
        if place ~= where and place ~= from[#from] and #from < 4 then from[#from + 1] = place end
    end
    return #from > 0 and table.concat(from, ", ") or nil
end

function ns.RecordProblem(message, stack)
    message = ns.Clean(message)
    if type(message) ~= "string" then message = "an error the game doesn't let addons read" end
    local p = known[message]
    if not p then
        local file, line, what = message:match("Streamline[\\/](%w+%.lua)[^%w\n]*(%d+): (.*)$")
        local where = file and (file .. ":" .. line) or nil
        what = Tidy(what or message)
        local list = Problems()
        for _, old in ipairs(list) do if old.where == where and old.what == what then p = old end end
        if not p then
            p = { where = where, what = what, from = CalledFrom(stack, where), count = 0, version = ns.Version() }
            table.insert(list, 1, p)
            list[KEEP + 1] = nil
        end
        known[message] = p
    end
    p.count, p.at = p.count + 1, time()
    if ns.db then Tell() end
end

-- Errors the game catches itself, such as from clicking a button, go to its own error window.
local listening = false
local function Listen()
    if listening or not (ScriptErrorsFrame and ScriptErrorsFrame.DisplayMessageInternal) then return end
    listening = pcall(hooksecurefunc, ScriptErrorsFrame, "DisplayMessageInternal", function(_, message, kind, stack)
        local ERROR = 0 -- 1 is a warning
        if ns.passingOn or kind ~= ERROR then return end
        message = ns.Clean(message)
        if type(message) == "string" and message:find("^[^\n]-AddOns[\\/]Streamline[\\/]") then ns.Noted(message, stack) end
    end)
end
Listen()
ns.On("PLAYER_LOGIN", Listen)

for _, event in ipairs({ "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED" }) do
    ns.On(event, function(_, addon, action)
        if addon == ns.name then ns.Noted(("The game blocked %s (%s)"):format(tostring(ns.Clean(action)), event)) end
    end)
end

table.insert(ns.inits, 1, function()
    if #early == 0 then return end
    local list = Problems()
    for i = #early, 1, -1 do table.insert(list, 1, early[i]) end
    for i = #list, KEEP + 1, -1 do list[i] = nil end
    Tell()
end)

---------------------------------------------------------------------------
-- The report
---------------------------------------------------------------------------
local function OtherAddons()
    local A = C_AddOns
    if not (A and A.GetNumAddOns and A.IsAddOnLoaded) then return nil end
    local count = 0
    for i = 1, A.GetNumAddOns() do if A.IsAddOnLoaded(i) then count = count + 1 end end
    return math.max(0, count - 1)
end

local SIZES = { { "arrowSize", "arrow" }, { "textSize", "messages" }, { "barSize", "bars" }, { "cardSize", "card" } }

function ns.ReportText()
    local lines = {}
    local function Add(text) if text then lines[#lines + 1] = text end end

    local version, build, _, interface = ns.Try(GetBuildInfo)
    Add(("Streamline %s, game %s (%s, %s), language %s"):format(ns.Version(), tostring(version or "?"),
        tostring(build or "?"), tostring(interface or "?"), tostring(ns.Try(GetLocale) or "?")))
    local class = ns.Try(UnitClass, "player")
    local others = ns.Try(OtherAddons)
    Add(("Level %s %s%s"):format(tostring(ns.Clean(UnitLevel("player")) or "?"), tostring(ns.Clean(class) or "?"),
        others and (", %d other addon%s on"):format(others, others == 1 and "" or "s") or ""))

    if ns.AllOff() then
        Add("Everything is turned off.")
    else
        local off, on = {}, {}
        for _, opt in ipairs(ns.options) do
            local usual, now = ns.defaults[opt.key], ns.db[opt.key]
            if usual and not now then off[#off + 1] = opt.label elseif now and not usual then on[#on + 1] = opt.label end
        end
        Add("Turned off: " .. (#off > 0 and table.concat(off, "; ") or "nothing"))
        Add(#on > 0 and ("Turned on: " .. table.concat(on, "; ")) or nil)
    end
    local sizes = {}
    for _, s in ipairs(SIZES) do
        if ns.Scale(s[1]) ~= 1 then sizes[#sizes + 1] = ("%s %d%%"):format(s[2], ns.db[s[1]]) end
    end
    Add(#sizes > 0 and ("Sizes: " .. table.concat(sizes, ", ")) or nil)

    Add("")
    local problems = Problems()
    Add(#problems > 0 and "Errors Streamline noticed, newest first:" or "Streamline hasn't noticed any errors.")
    for i, p in ipairs(problems) do
        Add(("%d. %s%s (%s, %s)"):format(i, p.where and (p.where .. ": ") or "", p.what,
            p.count == 1 and "once" or (p.count .. " times"), ns.Ago(p.at)))
        Add(p.from and ("   from " .. p.from) or nil)
    end
    return table.concat(lines, "\n")
end

local function Encode(text)
    return (text:gsub("[^%w%-_%.~ ]", function(char) return ("%%%02X"):format(char:byte()) end):gsub(" ", "+"))
end

-- Opens GitHub's page for a new issue with the report filled in.
function ns.ReportLink()
    local newest = Problems()[1]
    local title = ("Streamline %s: %s"):format(ns.Version(), newest and newest.where and ("error in " .. newest.where)
        or newest and "error" or "problem")
    return PAGE .. "?title=" .. Encode(title) .. "&body="
        .. Encode("What were you doing, and what went wrong?\n\n\n\n---\n" .. ns.ReportText())
end

---------------------------------------------------------------------------
-- Its window
---------------------------------------------------------------------------
local window, reportBox, linkBox

-- A box to copy from: typing in it changes nothing.
local function CopyBox(edit)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(0)
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    edit:SetScript("OnEditFocusGained", function() edit:HighlightText() end)
    edit:SetScript("OnTextChanged", function(_, byHand)
        if byHand then
            edit:SetText(edit.full)
            edit:HighlightText()
        end
    end)
    function edit.Fill(text)
        edit.full = text
        edit:SetText(text)
        edit:SetCursorPosition(0)
    end
    function edit.Select()
        edit:SetFocus()
        edit:HighlightText()
    end
    return edit
end

local function Words(parent, y, text)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", 12, y)
    label:SetWidth(510)
    label:SetJustifyH("LEFT")
    label:SetSpacing(3)
    label:SetText(text)
end

local function Build()
    local f, body = ns.MakeWindow("StreamlineReportFrame", "Report a problem", 560, 440, "reportPos")
    f:SetFrameStrata("DIALOG") -- above the Streamline window
    Words(body, -10, "This is the whole report. Names of characters, realms and guilds are left out, and nothing is sent by "
        .. "itself. Look it over first:")

    local frame = CreateFrame("Frame", nil, body)
    frame:SetPoint("TOPLEFT", 8, -40)
    frame:SetPoint("TOPRIGHT", -8, -40)
    frame:SetHeight(210)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.5)
    local page = ns.MakeScrollPage(frame)
    page:SetWidth(500)
    reportBox = CreateFrame("EditBox", nil, page)
    reportBox:SetMultiLine(true)
    reportBox:SetFontObject(GameFontHighlightSmall)
    reportBox:SetPoint("TOPLEFT", 8, -4)
    reportBox:SetWidth(484)
    reportBox:SetScript("OnSizeChanged", function(_, _, height) page:SetHeight((height or 0) + 12) end)
    CopyBox(reportBox)

    Words(body, -262, "|cffffd1001.|r Click |cffffd100Select the link|r and press |cffffd100Ctrl+C|r.\n"
        .. "|cffffd1002.|r Paste it in your web browser's address bar. GitHub opens with this report filled in, and you add what "
        .. "happened. Posting it there needs a free GitHub account, and everyone can read it.")
    linkBox = CreateFrame("EditBox", nil, body, "InputBoxTemplate")
    linkBox:SetSize(508, 22)
    linkBox:SetPoint("TOPLEFT", 18, -326)
    CopyBox(linkBox)

    local copyLink = ns.MakeButton(body, "Select the link", 160)
    copyLink:SetPoint("TOPLEFT", 12, -358)
    copyLink:SetScript("OnClick", linkBox.Select)
    local copyReport = ns.MakeButton(body, "Select the report", 160)
    copyReport:SetPoint("LEFT", copyLink, "RIGHT", 10, 0)
    copyReport:SetScript("OnClick", reportBox.Select)
    window = f
end

function ns.OpenReport()
    local ok, err = pcall(function()
        if not window then Build() end
        reportBox.Fill(ns.ReportText())
        linkBox.Fill(ns.ReportLink())
        window:Show()
    end)
    if not ok then
        ns.Noted(err)
        ns.Print("The report couldn't be shown. You can still write about it on github.com/jtpsinc/Streamline/issues", true)
    end
end
ns.OnLink("report", function() ns.OpenReport() end)
