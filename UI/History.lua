-- GHCLabs: History. Every item given out, newest first, and how (a roll, the gold list, an officer's call with its
-- reason); and attendance, taken by itself on every boss kill. As an officer: click a past item to fix who got it.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D, Lab = FT.Data, FT.Lab

local P = {}
FT.Pages.history = P

local PAD = 14
local view = "loot"

local LOOT_COLS = {
    { key = "when", title = L["When"], width = 96 },
    { key = "boss", title = L["Boss"], width = 170 },
    { key = "item", title = L["Item"], width = "fill" },
    { key = "who", title = L["Went to"], width = 110 },
    { key = "how", title = L["How"], width = 260 },
}
local ATT_COLS = {
    { key = "name", title = L["Raider"], width = 130 },
    { key = "role", title = L["Class"], width = 120 },
    { key = "raids", title = L["Raids"], width = 80, justify = "RIGHT" },
    { key = "pct", title = "", width = 60, justify = "RIGHT" },
    { key = "bar", title = "", width = 160, make = function(row)
        local f = CreateFrame("Frame", nil, row)
        f:SetHeight(8)
        f.bg = UI.Tex(f, "BACKGROUND", "line", 0.5)
        f.bg:SetAllPoints()
        f.fill = UI.Tex(f, "ARTWORK", "up", 0.8)
        f.fill:SetPoint("TOPLEFT")
        f.fill:SetPoint("BOTTOMLEFT")
        return f
    end },
    { key = "last", title = L["Last item"], width = "fill" },
}

-- the real drops (newest first) once there are any; the samples until then
local CLASS_NAME = { WARRIOR = L["Warrior"], PALADIN = L["Paladin"], HUNTER = L["Hunter"], ROGUE = L["Rogue"], PRIEST = L["Priest"],
    SHAMAN = L["Shaman"], MAGE = L["Mage"], WARLOCK = L["Warlock"], DRUID = L["Druid"] }
local STATE_WORD = { MS = L["Need (main spec)"], OS = L["Greed (off spec)"], XMOG = L["Transmog"], PASS = L["Pass"], WAIT = L["no answer"] }

local function Live() return FT.Loot.Has() end

local function LootRows()
    if not Live() then return D.history end
    -- newest first, under a line for each raid week (weeks start at the weekly reset)
    local out = {}
    local drops = FT.Loot.Drops()
    local week, head
    for i = #drops, 1, -1 do
        local d = drops[i]
        local w = d.week or FT.Loot.Week(d.time)
        if w ~= week then
            week = w
            head = { head = true, week = w, n = 0 }
            out[#out + 1] = head
        end
        head.n = head.n + 1
        out[#out + 1] = { live = d }
    end
    return out
end

local function WinRoll(d)
    for _, r in ipairs(d.rolls or {}) do
        if r.name == d.winner then return r end
    end
end

local function LiveHow(d)
    if d.allPassed then return L["Everyone passed"] end
    if not d.winner then return L["Rolling..."] end
    if d.mistake then return FT.C("down", string.format(L["for %s: trade it"], d.mistake)) end
    if d.tradedFrom then return string.format(L["traded from %s"], d.tradedFrom) end
    if d.how == "master" then return L["given by the master looter"] end
    local r = WinRoll(d)
    if not r then return L["Won"] end
    return (STATE_WORD[r.state] or r.state or "") .. (r.roll and ("  " .. r.roll) or "")
end

local function LiveTip(row, d)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(FT.LinkText(d.link))
    GameTooltip:AddLine((d.zone or "?") .. (d.size and ("  ·  " .. d.size) or "") .. (d.boss and ("  ·  " .. d.boss) or ""), 1, 1, 1)
    GameTooltip:AddLine(" ")
    local rolls = {}
    for _, r in ipairs(d.rolls or {}) do rolls[#rolls + 1] = r end
    table.sort(rolls, function(a, b)
        local o = { MS = 1, OS = 2, XMOG = 3, PASS = 4, WAIT = 5 }
        if (o[a.state] or 9) ~= (o[b.state] or 9) then return (o[a.state] or 9) < (o[b.state] or 9) end
        return (a.roll or 0) > (b.roll or 0)
    end)
    for _, r in ipairs(rolls) do
        GameTooltip:AddDoubleLine(FT.Name(r.name, r.class) .. (r.winner and FT.C("up", "  " .. L["won"]) or ""),
            (STATE_WORD[r.state] or "") .. (r.roll and ("  " .. r.roll) or ""), 1, 1, 1, 0.8, 0.8, 0.8)
    end
    if #rolls == 0 then GameTooltip:AddLine(L["No rolls seen."], 0.6, 0.6, 0.6) end
    if Lab.Officer() then GameTooltip:AddLine(L["Click: fix who got it."], 0.58, 0.55, 0.5) end
    GameTooltip:Show()
end

local function LastWon(name)
    local drops = FT.Loot.Drops()
    for i = #drops, 1, -1 do
        if drops[i].winner == name then return drops[i] end
    end
end

local function Table(parent, cols, update, onClick, onEnter)
    local wrap = CreateFrame("Frame", nil, parent)
    wrap.header = UI.Header(wrap, cols)
    wrap.header:SetPoint("TOPLEFT")
    wrap.header:SetPoint("TOPRIGHT")
    wrap.list = UI.List(wrap, { rowHeight = UI.RowH(30), cols = cols, onClick = onClick, onEnter = onEnter,
        setup = function(row)
            row.head = UI.Text(row, 12, "accent")
            row.head:SetPoint("LEFT", 10, -3)
            row.head:SetPoint("RIGHT", -10, 0)
            row.head:Hide()
        end,
        update = function(row, h, idx)
            local isHead = type(h) == "table" and h.head == true
            for _, c in pairs(row.cells) do c:SetShown(not isHead) end
            row.head:SetShown(isHead)
            if isHead then
                row.head:SetText(string.upper(string.format(L["Raid week of %s  ·  %d drops"], date("%b %d", h.week), h.n)))
                return
            end
            update(row, h, idx)
        end })
    wrap.list:SetPoint("TOPLEFT", wrap.header, "BOTTOMLEFT", 0, -2)
    wrap.list:SetPoint("BOTTOMRIGHT")
    return wrap
end

local function AttRows()
    local out = {}
    for _, r in ipairs(D.roles) do
        for _, who in ipairs(D.lists[r.key] or {}) do out[#out + 1] = who end
    end
    table.sort(out, function(a, b)
        local pa, pb = (D.players[a] or {}).att or 0, (D.players[b] or {}).att or 0
        if pa ~= pb then return pa > pb end
        return a < b
    end)
    return out
end

function P.Build(p)
    P.seg = UI.Segmented(p, { { "loot", L["Loot"] }, { "log", L["Loot log"] }, { "att", L["Attendance"] } }, function(v) view = v; P.Show() end, 24)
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

    P.loot = Table(box, LOOT_COLS, function(row, h)
        local c = row.cells
        if h.live then
            local d = h.live
            c.when:SetText(FT.C("muted", date("%a %H:%M", d.time)))
            c.boss:SetText(d.boss or d.zone or "?")
            c.item:SetText(FT.LinkText(d.link))
            c.who:SetText(d.winner and FT.Name(d.winner) or FT.C("dim", "-"))
            UI.FitBits(c.how, (d.edited and FT.C("accent", L["Changed by an officer"]) .. "  ·  " or "") .. FT.C("muted", LiveHow(d)))
            return
        end
        c.when:SetText(FT.C("muted", h.when))
        c.boss:SetText(h.boss)
        c.item:SetText(FT.ItemText(h.id))
        c.who:SetText(FT.Name(h.who))
        UI.FitBits(c.how, (h.edited and FT.C("accent", L["Changed by an officer"]) .. "  ·  " or "") .. FT.C("muted", h.how))
    end, function(h)
        if not Lab.Officer() or h.head == true then return end
        if h.live then
            local d = h.live
            UI.Confirm({
                title = L["Fix who got it"],
                text = string.format(L["%s went to %s. Type who really has it."], FT.LinkText(d.link), d.winner or "-"),
                input = d.winner or "",
                ok = L["Save"],
                onOK = function(typed)
                    typed = (typed or ""):gsub("^%s+", ""):gsub("%s+$", "")
                    if typed ~= "" and typed ~= d.winner then
                        d.winner, d.edited, d.mistake, d.settled = typed, true, nil, nil
                        FT.Loot.Changed(d)
                    end
                    P.loot.list:Refresh()
                end,
            })
            return
        end
        UI.Confirm({
            title = L["Fix who got it"],
            text = string.format(L["%s went to %s. Type who really has it: their lists and last item follow."], FT.ItemText(h.id), h.who),
            input = h.who,
            ok = L["Save"],
            onOK = function(typed)
                typed = (typed or ""):gsub("^%s+", ""):gsub("%s+$", "")
                if typed ~= "" and typed ~= h.who then h.who, h.edited = typed, true end
                P.loot.list:Refresh()
            end,
        })
    end, function(row, h)
        if h.head == true then return end
        if h.live then LiveTip(row, h.live) return end
        Lab.ItemTip(row, h.id, Lab.Officer() and L["Click: fix who got it."] or nil)
    end)

    P.att = Table(box, ATT_COLS, function(row, who)
        local c = row.cells
        if type(who) == "table" then
            local a = who
            local r = FT.db.roster[a.name] or {}
            local pct = a.total > 0 and a.nights / a.total or 0
            c.name:SetText(FT.Name(a.name, r.class))
            c.role:SetText(CLASS_NAME[r.class or ""] or FT.C("dim", L["no GHCLabs"]))
            c.raids:SetText(string.format(L["%d of %d"], a.nights, a.total))
            c.pct:SetText(FT.C(pct >= 0.75 and "text" or "muted", math.floor(pct * 100 + 0.5) .. "%"))
            c.bar.fill:SetWidth(math.max(1, (c.bar:GetWidth() or 160) * pct))
            UI.SetTexColor(c.bar.fill, pct >= 0.75 and "up" or "muted", 0.8)
            local d = LastWon(a.name)
            c.last:SetText(d and (FT.LinkText(d.link) .. FT.C("dim", "  " .. FT.AgoTime(d.time))) or FT.C("dim", L["nothing yet"]))
            return
        end
        local pl = D.players[who] or { att = 0 }
        local pct = pl.att / math.max(1, D.raids or 1)
        c.name:SetText(FT.Name(who))
        c.role:SetText(CLASS_NAME[pl.class or ""] or pl.class or "")
        c.raids:SetText(string.format(L["%d of %d"], pl.att, D.raids))
        c.pct:SetText(FT.C(pct >= 0.75 and "text" or "muted", math.floor(pct * 100 + 0.5) .. "%"))
        c.bar.fill:SetWidth(math.max(1, (c.bar:GetWidth() or 160) * pct))
        UI.SetTexColor(c.bar.fill, pct >= 0.75 and "up" or "muted", 0.8)
        c.last:SetText(pl.last and (FT.ItemText(pl.last[1]) .. FT.C("dim", "  " .. FT.Ago(pl.last[2]))) or FT.C("dim", L["nothing yet"]))
    end, nil, function(row, who) if type(who) ~= "table" then Lab.PlayerTip(row, who) end end)

    for _, t in ipairs({ P.loot, P.att }) do
        t:SetPoint("TOPLEFT", 6, -6)
        t:SetPoint("BOTTOMRIGHT", -6, 6)
    end
    -- the loot log: every decision, trade, list move and disenchant
    P.log = UI.List(box, {
        rowHeight = UI.RowH(42) + 2 * (tonumber(FT.S and FT.S.textSize) or 0),
        setup = function(row)
            row.when = UI.Text(row, 12, "muted")
            row.when:SetPoint("TOPLEFT", 12, -6)
            row.when:SetWidth(UI.Size(12) * 7)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("TOPLEFT", row.when, "TOPRIGHT", 8, 0)
            row.text:SetPoint("RIGHT", -12, 0)
            row.sub = UI.Text(row, 12, "dim")
            row.sub:SetPoint("BOTTOMLEFT", row.text, "BOTTOMLEFT", 0, -16 - (tonumber(FT.S and FT.S.textSize) or 0))
            row.sub:SetPoint("RIGHT", -12, 0)
        end,
        update = function(row, e)
            row.when:SetText(date("%a %H:%M", e.t or FT.Time()))
            local t, sub = FT.LootLog.Text(e, Lab.Officer())
            UI.FitBits(row.text, t or "")
            UI.FitBits(row.sub, sub or "")
        end,
        onEnter = function(row, e) if e.id then Lab.ItemTip(row, e.id) end end,
        -- (Update 20) an epic handed out from the roll card: click for Why (who rolled and why, to copy)
        onClick = function(e)
            if not (e and e.kind == "give" and e.pack and FT.Why) then return end
            local f = {}
            for v in (e.pack .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = v end
            local id, who, rank, roll = FT.Why.Unpack(f)
            if id and rank then Lab.ShowCopy(L["Why it went how it did"], FT.Why.Discord({ id = id, who = e.who, roll = roll or e.roll }, rank), L["Copy it, then paste it in Discord."]) end
        end,
    })
    P.log:SetPoint("TOPLEFT", 6, -6)
    P.log:SetPoint("BOTTOMRIGHT", -6, 6)
end

-- the sample raid's log: made up
local sampleLog
local function SampleLog()
    if sampleLog then return sampleLog end
    local t = FT.Time() - 2 * 86400
    sampleLog = {
        { t = t, kind = "give", id = 12590, who = "Shivv", by = "Brakk", roll = "88 + 10", next = "Shivv +10, Kragg +25" },
        { t = t + 1500, kind = "give", id = 19019, who = "Kragg", by = "Mendi", roll = "73 + 15", next = "Kragg +15, Bladewyn +5" },
        { t = t + 2400, kind = "disenchant", id = 13340, who = "Hexxa" },
        { t = t + 3000, kind = "trade", id = 22403, from = "Umbra", who = "Moonfyre" },
    }
    return sampleLog
end

function P.Pick(v) view = v; P.Show() end

function P.Show()
    P.seg:SetValue(view)
    P.sample:SetShown((view == "loot" and not Live()) or (view == "att" and select(2, FT.Loot.Attendance()) == 0))
    P.loot:SetShown(view == "loot")
    P.att:SetShown(view == "att")
    P.log:SetShown(view == "log")
    if view == "log" then
        local list = FT.LootLog.List()
        local rows = {}
        local test = FT.Test and FT.Test.on
        for i = #list, 1, -1 do
            local e = list[i]
            -- old "went to the bottom" lines (the role lines, gone in Update 20): hidden
            if (test or not e.practice) and e.kind ~= "move" then rows[#rows + 1] = e end
        end
        if #rows == 0 and not Live() then rows = {} for i = #SampleLog(), 1, -1 do rows[#rows + 1] = SampleLog()[i] end end
        P.sample:SetShown(#FT.LootLog.List() == 0 and not Live())
        P.lead:SetText(L["Every epic handed out, trade and disenchant, newest first."])
        P.note:SetText(L["Click an epic from a roll for Why: who rolled, with what, to copy for Discord."])
        P.log:SetEmptyText(L["Nothing yet: the first raid night fills it."])
        P.log:SetItems(rows, true)
        return
    end
    if view == "loot" then
        local rows = LootRows()
        if Live() then
            P.lead:SetText(string.format(L["%d drops seen in our runs, newest first."], #rows))
            P.note:SetText(Lab.Officer() and L["Officers: click an item to fix who got it. Hover an item for every roll."]
                or L["Read from group loot as it happens: Need is main spec, Greed is off spec. Hover an item for every roll."])
        else
            P.lead:SetText(string.format(L["Sample: %d items. Your first run with GHCLabs replaces it."], #rows))
            P.note:SetText(L["Every item, who got it and how: a roll, the gold list, or an officer's call with the reason."])
        end
        P.loot.list:SetItems(rows, true)
    else
        local live, total = FT.Loot.Attendance()
        if total > 0 then
            P.lead:SetText(string.format(L["Attendance over our %d raid night(s) with GHCLabs."], total))
            P.note:SetText(L["Taken by itself on every boss kill: nobody has to write it down."])
            P.att.list:SetItems(live, true)
        else
            P.lead:SetText(string.format(L["Sample: attendance over %d raids. Your first boss kill replaces it."], D.raids))
            P.note:SetText(L["Taken by itself on every boss kill: nobody has to write it down."])
            P.att.list:SetItems(AttRows(), true)
        end
    end
end

function P.Dirty()
    if P.loot then P.loot.list:Refresh(); P.att.list:Refresh() end
end

-- new loot or a kill: the page follows if it's open
for _, ev in ipairs({ "FT_LOOT_CHANGED", "FT_LOG_CHANGED" }) do
    FT.On(ev, function()
        if P.loot and P.loot:GetParent():IsVisible() then P.Show() end
    end)
end
