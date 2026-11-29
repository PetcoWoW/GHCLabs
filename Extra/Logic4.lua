-- GHCLabs: the officers' helpers.
--   Star suggestions: from what really dropped and what raiders wished for. An item three or more raiders want
--   that has dropped once or twice is a gold candidate; two or more, silver. Officers accept them in one click,
--   change them, or ignore them: officers decide.
--   The week: one page for this raid week - who came, who's ready for the next raid, who doesn't have GHCLabs
--   (or has an old one), and anything that needs an officer (a gold item that wasn't traded on, a gold winner
--   who didn't drop to the bottom, a spec that plays on another list).
local ADDON, FT = ...
local L, D = FT.L, FT.Data
local Team, Loot = FT.Team, FT.Loot

local Week = {}
FT.Week = Week

---------------------------------------------------------------------------
-- Star suggestions
---------------------------------------------------------------------------
local function Wanters(id)
    local out = {}
    for name, w in pairs(FT.db and FT.db.wants or {}) do
        for _, x in ipairs(w.ids or {}) do if x == id then out[#out + 1] = name end end
    end
    if not D.live then
        out = {}
        for name, ids in pairs(D.wants) do for _, x in ipairs(ids) do if x == id then out[#out + 1] = name end end end
    end
    table.sort(out)
    return out
end
Week.Wanters = Wanters

-- kind, role, how many want it; nil when there's nothing to suggest (or it already has a star)
function Week.Suggest(id)
    if FT.Share.Star(id) then return nil end
    local it = D.items[id]
    local seen = it and it.seen or 0
    local w = Wanters(id)
    local kind
    if #w >= 3 and seen <= 2 then kind = "GOLD" elseif #w >= 2 then kind = "SILVER" else return nil end
    -- a gold item goes down the list most of its wanters are on
    local count, role, best = {}, nil, 0
    for _, name in ipairs(w) do
        local r = Team.RoleOf(name) or (D.players[name] and D.players[name].role)
        if r then
            count[r] = (count[r] or 0) + 1
            if count[r] > best then role, best = r, count[r] end
        end
    end
    return kind, role, #w
end

-- every suggestion at once (officers): returns how many stars were set
function Week.AcceptAll(ids)
    if not FT.Officers.IsMe() then return 0 end
    local n = 0
    for _, id in ipairs(ids) do
        local kind, role = Week.Suggest(id)
        if kind and FT.Share.SetStar(id, kind, role) then n = n + 1 end
    end
    return n
end

---------------------------------------------------------------------------
-- The week
---------------------------------------------------------------------------
-- rows: { head = "..." } or { text = "...", sub = "...", fix = { label, fn } }
function Week.Rows()
    local rows = {}
    local function Head(t) rows[#rows + 1] = { head = t } end
    local function Row(t, sub, fix) rows[#rows + 1] = { text = t, sub = sub, fix = fix } end
    local start = Loot.Week()
    local names = {}
    for _, r in ipairs(Team.ROLES) do for _, n in ipairs(Team.LiveList(r)) do names[#names + 1] = n end end
    table.sort(names)

    -- needs an officer
    Head(L["Needs an officer"])
    local any = false
    for _, d in ipairs(Loot.Drops()) do
        if (d.week or Loot.Week(d.time)) == start and d.itemID then
            if d.mistake then
                any = true
                Row(string.format(L["%s has %s, but it's %s's (gold list)."], FT.Name(d.winner), FT.ItemText(d.itemID), FT.Name(d.mistake)),
                    L["Not traded yet. Give it to them yourself, or keep it where it is."],
                    { L["Count it for them"], function() d.winner, d.mistake, d.tradedFrom, d.settled = d.mistake, nil, d.winner, nil; Loot.Changed(d) end })
            elseif FT.Share.Star(d.itemID) == "GOLD" and d.winner and not d.mistake then
                local role, place = Team.RoleOf(d.winner)
                if role and place < #Team.LiveList(role) and not d.moved and d.time > (FT.db.shared.lists[role] and FT.db.shared.lists[role].ts or 0) then
                    any = true
                    Row(string.format(L["%s won %s and isn't at the bottom of %s yet."], FT.Name(d.winner), FT.ItemText(d.itemID), D.roleName[role]),
                        L["No officer's copy was in the raid to move them."],
                        { L["To the bottom"], function() Team.Place(d.winner, role, 999); d.moved = true end })
                end
            end
        end
    end
    for _, n in ipairs(names) do
        local r = FT.db.roster[n]
        local specRole = r and r.spec and Team.SpecRole(r.spec)
        local on = Team.RoleOf(n)
        if specRole and on and specRole ~= on then
            any = true
            Row(string.format(L["%s plays %s now, but is on the %s list."], FT.Name(n), Team.SpecName(r.spec) or r.spec, D.roleName[on]),
                L["Move them if they changed for good."],
                { string.format(L["Move to %s"], D.roleName[specRole]), function() Team.Place(n, specRole, 999) end })
        end
    end
    if not any then Row(FT.C("dim", L["Nothing. The addon handled the week."])) end

    -- who came
    Head(L["Raid nights this week"])
    local nights, came = {}, {}
    for _, k in ipairs(Loot.Kills()) do
        if k.time >= start then
            local day = date("%Y-%m-%d", k.time)
            nights[day] = true
            for _, n in ipairs(k.names or {}) do came[n] = came[n] or {}; came[n][day] = true end
        end
    end
    local total = 0
    for _ in pairs(nights) do total = total + 1 end
    if total == 0 then
        Row(FT.C("dim", L["No raid boss killed this week yet."]))
    else
        local missed = {}
        for _, n in ipairs(names) do
            local c = 0
            for _ in pairs(came[n] or {}) do c = c + 1 end
            if c < total then missed[#missed + 1] = FT.Name(n) .. FT.C("dim", string.format(" (%d of %d)", c, total)) end
        end
        Row(string.format(L["%d raid nights."], total), #missed > 0 and (L["Missed some:"] .. " " .. table.concat(missed, ", ")) or L["Everyone on the lists came to every one."])
    end

    -- ready for the next raid
    Head(L["Ready for the next raid"])
    local board, key = FT.Prep.Board()
    if not key then
        Row(FT.C("dim", L["No raid time set yet: set one on Home."]))
    else
        local ready, notYet, noWord = 0, {}, {}
        for _, b in ipairs(board) do
            if not b.r then noWord[#noWord + 1] = FT.Name(b.name)
            elseif b.r.done >= b.r.total then ready = ready + 1
            else notYet[#notYet + 1] = FT.Name(b.name) .. FT.C("dim", string.format(" (%d of %d)", b.r.done, b.r.total)) end
        end
        Row(string.format(L["%d ready."], ready), #notYet > 0 and (L["Not yet:"] .. " " .. table.concat(notYet, ", ")) or nil,
            { L["Everyone's prep"], function() FT.Show("prep") end })
        if #noWord > 0 then Row(FT.C("dim", L["No word yet:"]) .. " " .. table.concat(noWord, ", ")) end
    end

    -- GHCLabs itself
    Head(L["GHCLabs"])
    local newest = FT.VERSION
    for _, r in pairs(FT.db.roster) do if r.ver and FT.Roster.Newer(r.ver, newest) then newest = r.ver end end
    local old, without = {}, {}
    for _, n in ipairs(names) do
        local r = FT.db.roster[n]
        if not r or not r.ver then without[#without + 1] = FT.Name(n)
        elseif FT.Roster.Newer(newest, r.ver) then old[#old + 1] = FT.Name(n) end
    end
    if #without == 0 and #old == 0 then
        Row(FT.C("dim", L["Everyone on the lists has the newest GHCLabs."]))
    else
        if #old > 0 then Row(L["On an old version:"] .. " " .. table.concat(old, ", "), L["They update in WowUp."]) end
        if #without > 0 then Row(L["Not seen with GHCLabs:"] .. " " .. table.concat(without, ", ")) end
    end
    return rows
end
