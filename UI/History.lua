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
    { key = "role", title = L["Role"], width = 120 },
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

local function Table(parent, cols, update, onClick, onEnter)
    local wrap = CreateFrame("Frame", nil, parent)
    wrap.header = UI.Header(wrap, cols)
    wrap.header:SetPoint("TOPLEFT")
    wrap.header:SetPoint("TOPRIGHT")
    wrap.list = UI.List(wrap, { rowHeight = UI.RowH(30), cols = cols, update = update, onClick = onClick, onEnter = onEnter })
    wrap.list:SetPoint("TOPLEFT", wrap.header, "BOTTOMLEFT", 0, -2)
    wrap.list:SetPoint("BOTTOMRIGHT")
    return wrap
end

local function AttRows()
    local out = {}
    for _, r in ipairs(D.roles) do
        for _, who in ipairs(D.lists[r.key]) do out[#out + 1] = who end
    end
    table.sort(out, function(a, b)
        local pa, pb = D.players[a].att, D.players[b].att
        if pa ~= pb then return pa > pb end
        return a < b
    end)
    return out
end

function P.Build(p)
    P.seg = UI.Segmented(p, { { "loot", L["Loot"] }, { "att", L["Attendance"] } }, function(v) view = v; P.Show() end, 24)
    P.seg:SetPoint("TOPLEFT", PAD, -PAD)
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
        c.when:SetText(FT.C("muted", h.when))
        c.boss:SetText(h.boss)
        c.item:SetText(FT.ItemText(h.id))
        c.who:SetText(FT.Name(h.who))
        UI.FitBits(c.how, (h.edited and FT.C("accent", L["Changed by an officer"]) .. "  ·  " or "") .. FT.C("muted", h.how))
    end, function(h)
        if not Lab.Officer() then return end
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
        Lab.ItemTip(row, h.id, Lab.Officer() and L["Click: fix who got it."] or nil)
    end)

    P.att = Table(box, ATT_COLS, function(row, who)
        local pl = D.players[who]
        local c = row.cells
        local pct = pl.att / D.raids
        c.name:SetText(FT.Name(who))
        c.role:SetText(D.roleName[pl.role])
        c.raids:SetText(string.format(L["%d of %d"], pl.att, D.raids))
        c.pct:SetText(FT.C(pct >= 0.75 and "text" or "muted", math.floor(pct * 100 + 0.5) .. "%"))
        c.bar.fill:SetWidth(math.max(1, (c.bar:GetWidth() or 160) * pct))
        UI.SetTexColor(c.bar.fill, pct >= 0.75 and "up" or "muted", 0.8)
        c.last:SetText(pl.last and (FT.ItemText(pl.last[1]) .. FT.C("dim", "  " .. FT.Ago(pl.last[2]))) or FT.C("dim", L["nothing yet"]))
    end, nil, function(row, who) Lab.PlayerTip(row, who) end)

    for _, t in ipairs({ P.loot, P.att }) do
        t:SetPoint("TOPLEFT", 6, -6)
        t:SetPoint("BOTTOMRIGHT", -6, 6)
    end
end

function P.Show()
    P.seg:SetValue(view)
    P.loot:SetShown(view == "loot")
    P.att:SetShown(view == "att")
    if view == "loot" then
        P.lead:SetText(string.format(L["%d items given out so far, newest first."], #D.history))
        P.note:SetText(Lab.Officer() and L["Officers: click an item to fix who got it. The fix is marked and the lists follow."]
            or L["Every item, who got it and how: a roll, the gold list, or an officer's call with the reason."])
        P.loot.list:SetItems(D.history, true)
    else
        P.lead:SetText(string.format(L["Attendance over our %d raids so far."], D.raids))
        P.note:SetText(L["Taken by itself on every boss kill: nobody has to write it down."])
        P.att.list:SetItems(AttRows(), true)
    end
end

function P.Dirty()
    if P.loot then P.loot.list:Refresh(); P.att.list:Refresh() end
end
