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
local role = "phys"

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
    local opts = {}
    for _, r in ipairs(D.roles) do opts[#opts + 1] = { r.key, r.name } end
    P.seg = UI.Segmented(p, opts, function(v) role = v; P.Show() end, 24)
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
    P.raider = MakeTable(box, false)
    P.officer = MakeTable(box, true)
    for _, t in ipairs({ P.raider, P.officer }) do
        t:SetPoint("TOPLEFT", 6, -6)
        t:SetPoint("BOTTOMRIGHT", -6, 6)
    end
end

function P.Show()
    P.seg:SetValue(role)
    local r
    for _, x in ipairs(D.roles) do if x.key == role then r = x end end
    P.lead:SetText(string.format(L["%s: %d raiders, top of the list first. Take a gold item and you drop to the bottom."], r.name, #D.lists[role]))
    local note = r.note and (r.note .. "  ") or ""
    if Lab.Officer() then
        P.note:SetText(note .. L["Officers: move anyone up, down or to the bottom. Every move is logged."])
    else
        P.note:SetText(note .. L["Hover a name for their gold items, last item and raids."])
    end
    local officer = Lab.Officer()
    P.raider:SetShown(not officer)
    P.officer:SetShown(officer)
    local t = officer and P.officer or P.raider
    t.list:SetItems(D.lists[role], true)
end

function P.Dirty()
    if P.raider then P.raider.list:Refresh(); P.officer.list:Refresh() end
end
