-- GHCLabs: Lists. One list per role (Tank, Physical DPS, Caster DPS, Healer), top first. A gold item goes to the
-- highest raider on its role's list who wants it, and they drop to the bottom. Each row shows the gold items they
-- already have (from anywhere: the addon finds them in each raider's own gear and bags), what they've marked,
-- their last item and their raids. As an officer: move people up and down, or to the bottom.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D, Lab = FT.Data, FT.Lab

local P = {}
FT.Pages.lists = P

local PAD = 14
local role = "everyone"

local function Marked(who)
    local out = {}
    for _, id in ipairs(D.wants[who] or {}) do out[#out + 1] = FT.ItemText(id) end
    return table.concat(out, "  ·  ")
end

local function Move(who, to)
    local list = D.lists[role]
    local from
    for i, n in ipairs(list) do if n == who then from = i end end
    if not from then return end
    to = math.max(1, math.min(#list, to))
    table.remove(list, from)
    table.insert(list, to, who)
    P.Show()
end

local function Cols(officer)
    local cols = {
        { key = "place", title = "#", width = 34 },
        { key = "name", title = L["Raider"], width = 130 },
        { key = "spec", title = L["Spec"], width = 120 },
        { key = "gold", title = L["Gold they have"], width = "fill",
            tip = L["Gold-list items they already own, wherever they got them: a raid, a soft-res, a pug. The addon finds them in each raider's own gear and bags."] },
        { key = "marked", title = L["Going for"], width = 200 },
        { key = "last", title = L["Last item"], width = 96, justify = "RIGHT" },
        { key = "att", title = L["Raids"], width = 56, justify = "RIGHT" },
    }
    if officer then
        -- room for the buttons: the spec moves to the name's tooltip
        table.remove(cols, 3)
        cols[#cols + 1] = { key = "move", title = "", width = 150, make = function(row)
            local f = CreateFrame("Frame", nil, row)
            f:SetHeight(22)
            f.up = UI.Button(f, L["Up"], 40, 22, "default", function() Move(row.item, Lab.Place(row.item) - 1) end)
            f.up:SetPoint("LEFT")
            f.down = UI.Button(f, L["Down"], 48, 22, "default", function() Move(row.item, Lab.Place(row.item) + 1) end)
            f.down:SetPoint("LEFT", f.up, "RIGHT", 4, 0)
            f.bottom = UI.Button(f, L["Bottom"], 54, 22, "default", function() Move(row.item, 999) end)
            f.bottom:SetPoint("LEFT", f.down, "RIGHT", 4, 0)
            return f
        end }
    end
    return cols
end

local function Update(row, who, idx)
    local pl = D.players[who]
    local c = row.cells
    c.place:SetText(tostring(idx))
    c.name:SetText(FT.Name(who) .. (who == D.me and FT.C("dim", " " .. L["(you)"]) or ""))
    if c.spec then c.spec:SetText(pl.spec) end
    local gold = pl.gold or {}
    if #gold == 0 then
        c.gold.fitText = nil
        c.gold:SetText(FT.C("dim", L["none"]))
    else
        UI.FitBits(c.gold, FT.ItemText(gold[1][1]) .. FT.C("dim", "  ·  " .. gold[1][2]))
    end
    local m = Marked(who)
    if m ~= "" then UI.FitBits(c.marked, m) else c.marked.fitText = nil; c.marked:SetText(FT.C("dim", L["nothing marked"])) end
    c.last:SetText(pl.last and FT.Ago(pl.last[2]) or FT.C("dim", L["nothing yet"]))
    local pct = math.floor(pl.att / D.raids * 100 + 0.5)
    c.att:SetText(FT.C(pct >= 75 and "text" or "muted", pct .. "%"))
end

---------------------------------------------------------------------------
-- Everyone: the real raider list - everyone who has logged in with GHCLabs (Live/Roster.lua)
---------------------------------------------------------------------------
local EVERY_COLS = {
    { key = "name", title = L["Raider"], width = 160 },
    { key = "level", title = L["Level"], width = 56, justify = "RIGHT" },
    { key = "nights", title = L["Raid nights"], width = 96, justify = "RIGHT",
        tip = L["Nights they were at a boss kill with GHCLabs running somewhere in the raid."] },
    { key = "won", title = L["Items won"], width = 86, justify = "RIGHT" },
    { key = "seen", title = L["Last seen"], width = "fill" },
    { key = "ver", title = L["Version"], width = 120, justify = "RIGHT" },
}

local function Newest()
    local best
    for _, r in pairs(FT.db.roster) do
        if r.ver and r.ver ~= "dev" and (not best or FT.Roster.Newer(r.ver, best)) then best = r.ver end
    end
    return best
end

local nightsCache
local function MakeEveryone(parent)
    local wrap = CreateFrame("Frame", nil, parent)
    wrap.header = UI.Header(wrap, EVERY_COLS)
    wrap.header:SetPoint("TOPLEFT")
    wrap.header:SetPoint("TOPRIGHT")
    wrap.list = UI.List(wrap, {
        rowHeight = UI.RowH(30), cols = EVERY_COLS,
        update = function(row, name)
            local r = FT.db.roster[name] or {}
            local c = row.cells
            c.name:SetText(FT.Name(name, r.class) .. (r.how == "me" and FT.C("dim", " " .. L["(you)"]) or ""))
            c.level:SetText(r.level and tostring(r.level) or "")
            local n = nightsCache and nightsCache[name]
            c.nights:SetText(n and tostring(n) or FT.C("dim", "0"))
            local won = FT.Loot.Won(name)
            c.won:SetText(won > 0 and tostring(won) or FT.C("dim", "0"))
            c.seen:SetText(r.how == "me" and L["you, now"] or FT.AgoTime(r.seen))
            local newest = Newest()
            local old = newest and r.ver and r.ver ~= "dev" and FT.Roster.Newer(newest, r.ver)
            c.ver:SetText(old and FT.C("down", r.ver .. " " .. L["(old)"]) or FT.C("muted", r.ver or "?"))
        end,
        isSelected = function(name) return (FT.db.roster[name] or {}).how == "me" end,
    })
    wrap.list:SetPoint("TOPLEFT", wrap.header, "BOTTOMLEFT", 0, -2)
    wrap.list:SetPoint("BOTTOMRIGHT")
    wrap.list:SetEmptyText(L["Nobody yet: raiders show up here as soon as they log in with GHCLabs."])
    return wrap
end

local function MakeTable(parent, officer)
    local cols = Cols(officer)
    local wrap = CreateFrame("Frame", nil, parent)
    wrap.header = UI.Header(wrap, cols)
    wrap.header:SetPoint("TOPLEFT")
    wrap.header:SetPoint("TOPRIGHT")
    wrap.list = UI.List(wrap, {
        rowHeight = UI.RowH(34), cols = cols, update = Update,
        onEnter = function(row, who) Lab.PlayerTip(row, who) end,
        isSelected = function(who) return who == D.me end,
    })
    wrap.list:SetPoint("TOPLEFT", wrap.header, "BOTTOMLEFT", 0, -2)
    wrap.list:SetPoint("BOTTOMRIGHT")
    return wrap
end

function P.Build(p)
    local opts = { { "everyone", L["Everyone"] } }
    for _, r in ipairs(D.roles) do opts[#opts + 1] = { r.key, r.name } end
    P.seg = UI.Segmented(p, opts, function(v) role = v; P.Show() end, 24)
    P.seg:SetPoint("TOPLEFT", PAD, -PAD)
    P.sample = Lab.SampleTag(p)
    P.sample:SetPoint("TOPRIGHT", -PAD, -PAD - 2)

    P.lead = UI.Text(p, 14, "text")
    P.lead:SetPoint("TOPLEFT", P.seg, "BOTTOMLEFT", 2, -14)
    P.lead:SetPoint("RIGHT", -PAD, 0)
    P.note = UI.Text(p, 13, "muted")
    P.note:SetPoint("TOPLEFT", P.lead, "BOTTOMLEFT", 0, -5)
    P.note:SetPoint("RIGHT", -PAD, 0)

    local box = UI.Panel(p, "bg1", "line")
    box:SetPoint("TOPLEFT", P.note, "BOTTOMLEFT", -2, -12)
    box:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    P.raider = MakeTable(box, false)
    P.officer = MakeTable(box, true)
    P.every = MakeEveryone(box)
    for _, t in ipairs({ P.raider, P.officer, P.every }) do
        t:SetPoint("TOPLEFT", 6, -6)
        t:SetPoint("BOTTOMRIGHT", -6, 6)
    end
end

function P.Pick(v) role = v; P.Show() end

function P.Show()
    P.seg:SetValue(role)
    P.sample:SetShown(role ~= "everyone")
    if role == "everyone" then
        P.raider:Hide(); P.officer:Hide(); P.every:Show()
        local n = FT.Roster.Count()
        P.lead:SetText(string.format(L["%d raider(s) run GHCLabs. Everyone who logs in with it shows up here by itself."], n))
        local _, total = FT.Loot.Attendance()
        P.note.fitText = nil
        P.note:SetText(string.format(L["Raid nights: of the %d we've had with GHCLabs. Items won: from group loot, main spec over off spec."], total))
        nightsCache = {}
        for _, a in ipairs((FT.Loot.Attendance())) do nightsCache[a.name] = a.nights end
        P.every.list:SetItems(FT.Roster.List(), true)
        return
    end
    P.every:Hide()
    local r
    for _, x in ipairs(D.roles) do if x.key == role then r = x end end
    P.lead:SetText(string.format(L["%s: %d raiders, top of the list first. Take a gold item and you drop to the bottom."], r.name, #D.lists[role]))
    local note = r.note and (r.note .. "  ·  ") or ""
    if Lab.Officer() then
        UI.FitBits(P.note, note .. L["Officers: move anyone up, down or to the bottom. Every move is logged."])
    else
        UI.FitBits(P.note, note .. L["Hover a name for their gold items, last item and raids."])
    end
    local officer = Lab.Officer()
    P.raider:SetShown(not officer)
    P.officer:SetShown(officer)
    local t = officer and P.officer or P.raider
    t.list:SetItems(D.lists[role], true)
end

function P.Dirty()
    if P.raider then P.raider.list:Refresh(); P.officer.list:Refresh(); P.every.list:Refresh() end
end

-- someone new logs in: the list follows if it's open
FT.On("FT_ROSTER_CHANGED", function()
    if P.every and P.every:IsVisible() then P.Show() end
end)
