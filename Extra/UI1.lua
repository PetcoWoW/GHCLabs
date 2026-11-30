-- GHCLabs: Rules. How loot works in Get Some Help, short: the three kinds of item on three cards, then the rest
-- one line each. (Hovering any star anywhere says what it means, too.)
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local Lab = FT.Lab

local P = {}
FT.Pages.rules = P

local PAD, GAP = 14, 12
-- inside Loot (How it works): the title sits under the tab's row of buttons

local CARDS = {
    { "GOLD", L["Gold"], L["The officers decide, with the addon's help: the top of its list, the biggest upgrade, how you raid. The winner drops to the bottom."] },
    { "SILVER", L["Silver"], L["A roll, main spec first. Officers may give it to whoever has waited longest."] },
    { nil, L["No star"], L["Main spec over off spec, then the highest roll."] },
}

local LINES = {
    { L["Your standing"], L["Attendance, coming prepared, performance and time waiting for loot, out of 100 (My gear, Profile). It counts for gold."] },
    { L["The lists"], L["Tank, Physical DPS, Caster DPS, Healer, shared by every raid group. New raiders start at the bottom."] },
    { L["Your wishlist"], L["Mark I want it under Loot. Everyone sees it; officers decide."] },
    { L["Loot night"], L["For gold, wait: the officers decide and raid chat says who it goes to. Won someone else's gold? Trade it to them."] },
    { L["Gold you own"], L["A gold item from anywhere (a pug, a soft-res) counts."] },
    { L["Roster and mats"], L["Raiders, Roster: your group for each raid. Raid mats go where the officers say (your profile shows it)."] },
    { L["Pug raids"], L["With players from outside the guild: no gold calls, soft reserves (softres.it) plus our hard reserves."] },
    { L["Prep"], L["My gear, Profile: what to bring. It ticks itself off from your bags."] },
    { L["Officers"], L["The top two guild ranks. They can change any call, and their call is final."] },
    { L["What it sends"], L["Hidden messages only: hello, wishlist, prep, gear and boss numbers. Officers see your gear and bags."] },
}

function P.Build(p)
    P.title = UI.Title(p, 20, "text")
    P.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    P.title:SetText(L["Rules"])
    P.lead = UI.Text(p, 13, "muted")
    P.lead:SetPoint("LEFT", P.title, "RIGHT", 14, -1)
    P.lead:SetPoint("RIGHT", -PAD, 0)
    P.lead:SetText(L["Hover any star in the addon for the short version."])

    -- the three kinds of item
    P.cards = {}
    for i, c in ipairs(CARDS) do
        local b = UI.Panel(p, "bg1", "line")
        b.star = Lab.Star(b, 30)
        b.star:SetPoint("TOPLEFT", 14, -14)
        b.star:SetStar(c[1])
        b.head = UI.Title(b, 18, c[1] == "GOLD" and "gold" or (c[1] == "SILVER" and "silver" or "text"))
        b.head:SetPoint("LEFT", b.star, "RIGHT", 10, 0)
        if not c[1] then b.head:ClearAllPoints(); b.head:SetPoint("TOPLEFT", 16, -20) end
        b.head:SetText(c[2])
        b.body = UI.Text(b, 14, "text")
        b.body:SetPoint("TOPLEFT", 16, -56)
        b.text = c[3]
        P.cards[i] = b
    end

    -- the rest, one line each
    P.box = UI.Panel(p, "bg1", "line")
    P.rows = {}
    for i, l in ipairs(LINES) do
        local label = UI.Title(P.box, 14, "accent")
        label:SetText(l[1])
        local text = UI.Text(P.box, 14, "text")
        P.rows[i] = { label = label, text = text, words = l[2] }
    end
    UI.OnSize(p, function() if P.shown then P.Layout() end end)
end

function P.Layout()
    local p = P.box:GetParent()
    local w = (p:GetWidth() or 1000) - PAD * 2
    local top = PAD + UI.RowH(40)
    -- cards: three across, as tall as the tallest
    local cw = math.floor((w - GAP * 2) / 3)
    local ch = 0
    for _, b in ipairs(P.cards) do ch = math.max(ch, UI.Wrap(b.body, b.text, cw - 32)) end
    ch = ch + UI.RowH(72)
    for i, b in ipairs(P.cards) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (i - 1) * (cw + GAP), -top)
        b:SetSize(cw, ch)
    end
    -- the lines: a label column, then the words
    local lw = UI.Size(14) * 9
    local y = -16
    for _, r in ipairs(P.rows) do
        r.label:ClearAllPoints()
        r.label:SetPoint("TOPLEFT", P.box, "TOPLEFT", 18, y)
        r.label:SetWidth(lw)
        r.text:ClearAllPoints()
        r.text:SetPoint("TOPLEFT", P.box, "TOPLEFT", 18 + lw + 12, y)
        local h = UI.Wrap(r.text, r.words, w - lw - 54)
        y = y - math.max(h, UI.Size(14) + 3) - (12 - 2 * (tonumber(FT.S and FT.S.textSize) or 0))
    end
    P.box:ClearAllPoints()
    P.box:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -(top + ch + GAP))
    P.box:SetSize(w, -y + 4)
end

function P.Show()
    P.shown = true
    P.Layout()
end
