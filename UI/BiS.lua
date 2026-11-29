-- GHCLabs: BiS. The best item per slot for a spec, the next best, and where the best comes from, so nobody guesses
-- what's good for whom. The real lists come from wowtbc.gg with each update; officers can change any slot, and
-- their changes are marked. As an officer: click a slot to change it.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D, Lab = FT.Data, FT.Lab

local P = {}
FT.Pages.bis = P

local PAD = 14
local spec = "rogue-combat"

local function Quality(name, q) return "|c" .. FT.QualityHex(q) .. name .. "|r" end

local COLS = {
    { key = "slot", title = L["Slot"], width = 90 },
    { key = "best", title = L["Best"], width = "fill" },
    { key = "from", title = L["Where it's from"], width = 250 },
    { key = "next", title = L["Next best"], width = 220 },
    { key = "src", title = L["List"], width = 100, justify = "RIGHT" },
}

function P.Build(p)
    P.pick = UI.Dropdown(p, 220, D.specs, function(v) spec = v; P.Show() end)
    P.pick:SetPoint("TOPLEFT", PAD, -PAD)

    P.lead = UI.Text(p, 14, "text")
    P.lead:SetPoint("TOPLEFT", P.pick, "BOTTOMLEFT", 2, -14)
    P.lead:SetPoint("RIGHT", -PAD, 0)
    P.note = UI.Text(p, 13, "muted")
    P.note:SetPoint("TOPLEFT", P.lead, "BOTTOMLEFT", 0, -5)
    P.note:SetPoint("RIGHT", -PAD, 0)

    local box = UI.Panel(p, "bg1", "line")
    box:SetPoint("TOPLEFT", P.note, "BOTTOMLEFT", -2, -12)
    box:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    P.header = UI.Header(box, COLS)
    P.header:SetPoint("TOPLEFT", 6, -6)
    P.header:SetPoint("TOPRIGHT", -6, -6)
    P.list = UI.List(box, {
        rowHeight = UI.RowH(30), cols = COLS,
        update = function(row, r)
            local c = row.cells
            c.slot:SetText(FT.C("muted", r.slot))
            c.best:SetText(Quality(r.best, r.bq))
            c.from:SetText(r.from)
            c.next:SetText(Quality(r.next, r.nq))
            c.src:SetText(r.edited and FT.C("accent", L["Officer edit"]) or FT.C("dim", "wowtbc.gg"))
        end,
        onClick = function(r)
            if not Lab.Officer() then return end
            UI.Confirm({
                title = string.format(L["Change the best %s"], r.slot:lower()),
                text = L["Type the item. The old one becomes the next best, and the slot is marked as an officer edit."],
                input = r.best,
                ok = L["Save"],
                onOK = function(typed)
                    if typed and typed ~= "" and typed ~= r.best then
                        r.next, r.nq = r.best, r.bq
                        r.best, r.edited = typed, true
                    end
                    P.list:Refresh()
                end,
            })
        end,
        onEnter = function(row, r)
            UI.TipText(row, r.slot, (r.edited and L["An officer changed this slot."] or L["From wowtbc.gg's list."]) ..
                (Lab.Officer() and ("\n" .. L["Click: change it."]) or ""))
        end,
    })
    P.list:SetPoint("TOPLEFT", P.header, "BOTTOMLEFT", 0, -2)
    P.list:SetPoint("BOTTOMRIGHT", -6, 6)
end

function P.Show()
    P.pick:SetValue(spec)
    local rows = D.bis[spec] or {}
    local edits = 0
    for _, r in ipairs(rows) do if r.edited then edits = edits + 1 end end
    local name
    for _, s in ipairs(D.specs) do if s[1] == spec then name = s[2] end end
    P.lead:SetText(string.format(L["%s: the best item for each slot, and the next best."], name))
    if Lab.Officer() then
        P.note:SetText(L["Officers: click a slot to change it. Raid lists arrive from wowtbc.gg once they publish them."])
    else
        P.note:SetText(string.format(L["From wowtbc.gg, with %d slot(s) changed by officers. Sample items for now."], edits))
    end
    P.list:SetItems(rows)
end

function P.Dirty() if P.list then P.list:Refresh() end end
