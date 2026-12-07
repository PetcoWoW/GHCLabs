-- GHCLabs (Update 3): the night recap, for officers. After a raid (or any time: Officer › People, /ghc recap): one
-- Discord-ready summary of tonight's epics: who got each and how (the score's call, a roll-off, an officer's change,
-- someone passed, or it went elsewhere in the game's roll), plus items whose stats the game wouldn't give (week 1 in
-- Forever: new items) and whether GHCLabs was paused. Leaving the raid, officers get one chat line saying it's ready.
local ADDON, FT = ...
local L = FT.L

local RC = {}
FT.Recap = RC

local HOW = { advisor = "the score's call", default = "the score's call", roll = "roll-off", officer = "officers' call",
    afk = "the next one (AFK)", rule = "the list", nobody = "nobody could use it" }

-- tonight's epics (the last `hours` hours, raid drops only), newest last
function RC.Rows(hours)
    local since = FT.Time() - (hours or 12) * 3600
    local rows = {}
    for _, d in ipairs(FT.Loot.Drops()) do
        if (d.time or 0) >= since and not d.practice and d.itemID and FT.InLine(d.itemID, d.link) then
            local call
            for _, e in ipairs(FT.Calls.list) do
                if e.id == d.itemID and not e.practice and not e.test and math.abs((e.t or 0) - (d.time or 0)) < 1800 then call = e end
            end
            local passed = {}
            for who in pairs(FT.Factors.declined and FT.Factors.declined[d.itemID] or {}) do passed[#passed + 1] = who end
            table.sort(passed)
            local unknown = FT.Advisor.RolesFor and FT.Advisor.RolesFor(d.itemID) == nil
            rows[#rows + 1] = { d = d, call = call, passed = passed, unknown = unknown }
        end
    end
    table.sort(rows, function(a, b) return (a.d.time or 0) < (b.d.time or 0) end)
    return rows
end

function RC.Text(hours)
    local rows = RC.Rows(hours)
    local t = { "**" .. string.format(L["GHCLabs night recap, %s"], date("%a %b %d")) .. "**" }
    if FT.Pause and FT.Pause.On() then t[#t + 1] = string.format(L["Paused tonight by %s: plain rolls."], FT.Pause.By() or "?") end
    if #rows == 0 then t[#t + 1] = L["No raid epics recorded tonight."] return table.concat(t, "\n") end
    local rolls, changed, elsewhere, unknown = 0, 0, 0, {}
    for _, r in ipairs(rows) do
        local d, c = r.d, r.call
        local name = (d.link and d.link:match("%[(.-)%]")) or ("item " .. tostring(d.itemID))
        local how = c and c.status == "called" and (HOW[c.how or ""] or c.how) or nil
        local line = string.format("- %s: %s", name, d.winner or (c and c.who) or "?")
        if how then
            line = line .. " (" .. L[how] .. ((c.how == "officer" and c.by) and (", " .. c.by) or "") .. ")"
            if c.how == "roll" then rolls = rolls + 1 elseif c.how == "officer" then changed = changed + 1 end
        end
        if c and c.who and d.winner and not tostring(c.who):find(d.winner, 1, true) then
            elsewhere = elsewhere + 1
            line = line .. "  " .. string.format(L["(the call was %s)"], c.who)
        end
        if #r.passed > 0 then line = line .. "  " .. string.format(L["passed: %s"], table.concat(r.passed, ", ")) end
        if d.boss then line = line .. "  · " .. d.boss end
        t[#t + 1] = line
        if r.unknown then unknown[#unknown + 1] = name end
    end
    t[#t + 1] = ""
    t[#t + 1] = string.format(L["%d epics · %d roll-offs · %d changed by officers · %d went to someone other than the call"], #rows, rolls, changed, elsewhere)
    if #unknown > 0 then t[#t + 1] = string.format(L["Stats not readable yet (scored as neutral): %s"], table.concat(unknown, ", ")) end
    return table.concat(t, "\n")
end

function RC.Show()
    FT.Lab.ShowCopy(L["Night recap"], RC.Text(12), L["Copy it, then paste it in Discord."])
end

-- leaving a raid group: officers get one line (once a night) if anything dropped
FT.On("GROUP_ROSTER_UPDATE", function()
    local inRaid = IsInRaid and IsInRaid() or false
    if RC.wasInRaid and not inRaid and FT.Officers.IsMe() and FT.db and FT.db.recapSaid ~= date("%Y-%m-%d") then
        local ok, rows = pcall(RC.Rows, 12)
        if ok and #rows > 0 then
            FT.db.recapSaid = date("%Y-%m-%d")
            FT.Print(string.format(L["night recap ready (%d epics): /ghc recap, or Officer › People."], #rows))
        end
    end
    RC.wasInRaid = inRaid
end)

local slash = SlashCmdList["GHCLABS"]
SlashCmdList["GHCLABS"] = function(msg)
    local m = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if m == "recap" then RC.Show() return end
    return slash(msg)
end
