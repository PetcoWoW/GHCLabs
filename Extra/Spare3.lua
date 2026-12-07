-- GHCLabs (Update 3): raid-night safety.
--   Pause: any officer can switch GHCLabs to plain rolls for the rest of the night (Officer › Calls, or /ghc pause):
--   no calls, no winner lines, no AFK nudges; drops are still recorded, and the loot window says "plain rolls
--   tonight". It ends by itself at the night's end (6am server time), or with Resume (/ghc resume). Every copy gets it.
--   "PZ" until, by   (RAID and GUILD; 0 = resumed)
local ADDON, FT = ...
local L, Comm = FT.L, FT.Comm

local PZ = {}
FT.Pause = PZ

-- the end of tonight: the next 6am, server time (the raid-night line the rest of the addon uses)
local function NightEnd()
    local now = FT.Time()
    local base = math.floor((now - 6 * 3600) / 86400) * 86400 + 6 * 3600
    return base + 86400
end

function PZ.On()
    local s = FT.db and FT.db.pause
    return s and (s.untilT or 0) > FT.Time() or false
end
function PZ.By() return FT.db and FT.db.pause and FT.db.pause.by end

local function Apply(untilT, by, quiet)
    if not FT.db then return end
    local was = PZ.On()
    FT.db.pause = { untilT = untilT, by = by }
    local now = PZ.On()
    if now ~= was then
        if not quiet then
            FT.Print(now and string.format(L["%s paused GHCLabs: plain rolls for the rest of tonight. Drops are still recorded."], FT.Name(by or "?"))
                or string.format(L["%s turned GHCLabs back on: it calls loot again."], FT.Name(by or "?")))
        end
        FT.Fire("FT_PAUSE")
        FT.Fire("FT_LOOTWIN")
        FT.Fire("FT_CALLS_CHANGED")
    end
end

local function Send(untilT)
    local text = "PZ\t" .. tostring(untilT) .. "\t" .. FT.Me()
    if IsInRaid and IsInRaid() then Comm.Send(text, "RAID") end
    if IsInGuild and IsInGuild() then Comm.Send(text, "GUILD") end
end

-- officers only
function PZ.Set(on)
    if not FT.Officers.IsMe() then FT.Print(L["only officers can pause GHCLabs."]) return false end
    local untilT = on and NightEnd() or 0
    Apply(untilT, FT.Me())
    Send(untilT)
    -- the raid hears it once, from the officer who did it
    if on and IsInRaid and IsInRaid() and FT.Auto and FT.Auto.Say then
        FT.Auto.Say(L["GHC: plain rolls for the rest of tonight (main spec over off spec)."])
    end
    return true
end

Comm.On("PZ", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local untilT = tonumber(f[2])
    if not untilT then return end
    local who = FT.Roster.Short(sender)
    if who == FT.Me() then return end
    Apply(untilT, who)
end)

local slash = SlashCmdList["GHCLABS"]
SlashCmdList["GHCLABS"] = function(msg)
    local m = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if m == "pause" then PZ.Set(true) return end
    if m == "resume" or m == "unpause" then PZ.Set(false) return end
    return slash(msg)
end
