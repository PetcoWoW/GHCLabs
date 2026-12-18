-- GHCLabs (Update 3): the night recap, for officers. After a raid (or any time: Officer › People, /ghc recap): one
-- Discord-ready summary of tonight's epics: who got each and how (the roll card's roll and who gave it, Update 20),
-- plus items whose stats the game wouldn't give (week 1 in Forever: new items). Leaving the raid, officers get one
-- chat line saying it's ready.
local ADDON, FT = ...
local L = FT.L

local RC = {}
FT.Recap = RC


-- tonight's epics (the last `hours` hours, raid drops only), newest last, with the roll when the card gave it
function RC.Rows(hours)
    local since = FT.Time() - (hours or 12) * 3600
    local rows = {}
    local gives = {}
    for _, e in ipairs(FT.LootLog and FT.LootLog.List() or {}) do
        if e.kind == "give" and (e.t or 0) >= since then gives[#gives + 1] = e end
    end
    for _, d in ipairs(FT.Loot.Drops()) do
        if (d.time or 0) >= since and not d.practice and d.itemID and FT.InLine(d.itemID, d.link) then
            local give
            for _, e in ipairs(gives) do
                if e.id == d.itemID and math.abs((e.t or 0) - (d.time or 0)) < 1800 then give = e end
            end
            local unknown = FT.Advisor.RolesFor and FT.Advisor.RolesFor(d.itemID) == nil
            rows[#rows + 1] = { d = d, give = give, unknown = unknown }
        end
    end
    table.sort(rows, function(a, b) return (a.d.time or 0) < (b.d.time or 0) end)
    return rows
end

function RC.Text(hours)
    local rows = RC.Rows(hours)
    local t = { "**" .. string.format(L["GHCLabs night recap, %s"], date("%a %b %d")) .. "**" }
    if #rows == 0 then t[#t + 1] = L["No raid epics recorded tonight."] return table.concat(t, "\n") end
    local rolled, unknown = 0, {}
    for _, r in ipairs(rows) do
        local d, g = r.d, r.give
        local name = (d.link and d.link:match("%[(.-)%]")) or ("item " .. tostring(d.itemID))
        local line = string.format("- %s: %s", name, d.winner or (g and g.who) or "?")
        if g then
            rolled = rolled + 1
            line = line .. " (" .. (g.roll and string.format(L["roll %s"], g.roll) or L["given"]) .. (g.by and (", " .. g.by) or "") .. ")"
        end
        if d.boss then line = line .. "  · " .. d.boss end
        t[#t + 1] = line
        if r.unknown then unknown[#unknown + 1] = name end
    end
    t[#t + 1] = ""
    t[#t + 1] = string.format(L["%d epics · %d handed out from the roll card"], #rows, rolled)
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
