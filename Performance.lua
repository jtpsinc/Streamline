-- Streamline: performance numbers for the stats window and /sl perf.
-- Addons can't see your PC's CPU load, graphics card load or total memory; the game doesn't share
-- them. What it does share: frame rate, CPU time used by addons, addon memory, and the card's name.
local ADDON, ns = ...

local Perf = {}
ns.Perf = Perf

---------------------------------------------------------------------------
-- Frame rate: one sample a second, skipping the first seconds after a loading screen
---------------------------------------------------------------------------
local ignoreUntil, ticker

local function Sample()
    if GetTime() < ignoreUntil then return end
    local s = ns.SessionStats() -- kept with the session, so /sl stats session restarts the average
    s.fpsSum = (s.fpsSum or 0) + GetFramerate()
    s.fpsSamples = (s.fpsSamples or 0) + 1
end

ns.On("PLAYER_ENTERING_WORLD", function()
    ignoreUntil = GetTime() + 5
    if not ticker then ticker = C_Timer.NewTicker(1, Sample) end
end)

function Perf.FrameRate()
    local s = ns.SessionStats()
    local now = ("%d"):format(GetFramerate() + 0.5)
    if (s.fpsSamples or 0) == 0 then return now end
    return ("%s (avg %d)"):format(now, s.fpsSum / s.fpsSamples + 0.5)
end

---------------------------------------------------------------------------
-- CPU: the game's own addon profiler, averaged over the last 60 updates, in milliseconds
---------------------------------------------------------------------------
local Profiler = C_AddOnProfiler
local RECENT = Enum and Enum.AddOnProfilerMetric and Enum.AddOnProfilerMetric.RecentAverageTime

local function Metric(name, ...)
    if not (Profiler and Profiler[name] and RECENT) then return nil end
    local ok, value
    if ... then
        ok, value = pcall(Profiler[name], ..., RECENT)
    else
        ok, value = pcall(Profiler[name], RECENT)
    end
    return ok and value or nil
end

local function WithShare(ms)
    if not ms then return "-" end
    local game = Metric("GetApplicationMetric")
    if not game or game <= 0 then return ("%.2f ms"):format(ms) end
    return ("%.2f ms (%.1f%%)"):format(ms, ms / game * 100)
end

function Perf.GameTime()
    local ms = Metric("GetApplicationMetric")
    return ms and ("%.1f ms"):format(ms) or "-"
end

function Perf.AddonsCPU() return WithShare(Metric("GetOverallMetric")) end
function Perf.OwnCPU() return WithShare(Metric("GetAddOnMetric", ADDON)) end

---------------------------------------------------------------------------
-- Memory: measuring it takes the game a moment, so at most every 10 seconds and never in a fight
---------------------------------------------------------------------------
local memoryAt, allKB, ownKB

local function ReadMemory()
    if not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) or InCombatLockdown() then return end
    if memoryAt and GetTime() - memoryAt < 10 then return end
    memoryAt = GetTime()
    UpdateAddOnMemoryUsage()
    ownKB = GetAddOnMemoryUsage(ADDON)
    allKB = 0
    local Count = (C_AddOns and C_AddOns.GetNumAddOns) or GetNumAddOns
    for i = 1, (Count and Count() or 0) do
        local ok, kb = pcall(GetAddOnMemoryUsage, i)
        if ok and kb then allKB = allKB + kb end
    end
end

local function Size(kb)
    if not kb then return "-" end
    if kb >= 1024 then return ("%.1f MB"):format(kb / 1024) end
    return ("%d KB"):format(kb)
end

function Perf.AddonsMemory() ReadMemory(); return Size(allKB) end
function Perf.OwnMemory() ReadMemory(); return Size(ownKB) end

---------------------------------------------------------------------------
-- Graphics card: name only
---------------------------------------------------------------------------
local cards
local function Cards()
    if cards then return cards end
    cards = {}
    local listed = {}
    local function Add(name)
        if name and name ~= "" and not listed[name] then
            listed[name] = true
            cards[#cards + 1] = name
        end
    end
    -- The game doesn't say which card it's using, unless you picked one in its graphics settings.
    if C_CVar and C_CVar.GetCVar then Add(C_CVar.GetCVar("gxAdapter")) end
    if C_VideoOptions and C_VideoOptions.GetGxAdapterInfo then
        local ok, adapters = pcall(C_VideoOptions.GetGxAdapterInfo)
        for _, a in ipairs(ok and adapters or {}) do Add(a.name) end
    end
    return cards
end

-- Short form for the stats window, where a long list wouldn't fit.
function Perf.Card()
    local list = Cards()
    if #list == 0 then return "-" end
    return list[1] .. (#list > 1 and (" (+%d more)"):format(#list - 1) or "")
end

---------------------------------------------------------------------------
-- /sl perf
---------------------------------------------------------------------------
function ns.PerfCommand()
    local function Line(text) DEFAULT_CHAT_FRAME:AddMessage("   " .. text) end
    ns.Print("performance right now:", true)
    Line("Frames per second: " .. Perf.FrameRate())
    Line("Time per frame, whole game: " .. Perf.GameTime())
    Line("CPU used by all your addons: " .. Perf.AddonsCPU())
    Line("CPU used by Streamline: " .. Perf.OwnCPU())
    Line("Memory used by all your addons: " .. Perf.AddonsMemory())
    Line("Memory used by Streamline: " .. Perf.OwnMemory())
    local api = GetCurrentGraphicsAPI and GetCurrentGraphicsAPI()
    Line("Graphics card: " .. (#Cards() > 0 and table.concat(Cards(), ", ") or "-") .. (api and (" (" .. tostring(api) .. ")") or ""))
    Line("The game doesn't share your PC's total CPU, graphics card or memory use with addons. "
        .. "To see those, press Windows+G and open the Performance widget.")
end
