-- GHCLabs: Rules. How loot works in Get Some Help in a few words: three cards, then five lines.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local Lab = FT.Lab

local P = {}
FT.Pages.rules = P

local PAD, GAP = 14, 12
-- inside Loot (How it works): the title sits under the tab's row of buttons

local CARDS = {
    { "GOLD", L["Purple items"], L["The addon scores everyone out of 100. Highest score gets it."] },
    { "SILVER", L["Too close?"], L["Within 3 points: those two roll Need. Everyone else passes."] },
    { nil, L["Everything else"], L["Main spec roll."] },
}
-- v1.3 and before: the lines
local CARDS_LINES = {
    { "GOLD", L["Purple items"], L["Whoever near the front gains most gets it. Then they go to the back."] },
    { "SILVER", L["Too close?"], L["The two closest roll Need. Everyone else passes."] },
    { nil, L["Everything else"], L["Main spec roll."] },
}

local LINES = {
    { L["The score"], "", "score" },
    { L["Your points"], L["On Me. After each call you see why."] },
    { L["Fair share"], L["One purple a night. Regulars first."] },
    { L["Wrong winner?"], L["Trade it to who it was for."] },
    { L["Pug raids"], L["Soft reserves (softres.it)."] },
    { L["Officers"], L["Can change any call."] },
    { L["What it sends"], L["Hidden messages only. Officers see your gear."] },
}
local LINES_OLD = {
    { L["Your spot"], L["On Me. When someone ahead wins, you move up."] },
    { L["Wrong winner?"], L["Trade it to who it was for."] },
    { L["Pug raids"], L["Soft reserves (softres.it)."] },
    { L["Officers"], L["Can change any call."] },
    { L["What it sends"], L["Hidden messages only. Officers see your gear."] },
}

function P.Build(p)
    P.title = UI.Title(p, 20, "text")
    P.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    P.title:SetText(L["Rules"])
    P.lead = UI.Text(p, 13, "muted")
    P.lead:SetPoint("LEFT", P.title, "RIGHT", 14, -1)
    P.lead:SetPoint("RIGHT", -PAD, 0)
    P.lead:SetText(L["The addon decides. Officers can change it."])

    if FT.Feature("lines") then CARDS, LINES = CARDS_LINES, LINES_OLD end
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
        P.rows[i] = { label = label, text = text, words = l[2], key = l[3] }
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
        if r.key == "score" then
            -- the weights officers set, so the rule never goes stale
            local w = FT.Advisor.ScoreWeights()
            r.words = string.format(L["Upgrade %d, BiS %d, waiting %d, parses %d, attendance %d, prep %d."], w.upgrade or 0, w.bis or 0, w.wait or 0, w.parse or 0, w.att or 0, w.prep or 0)
        end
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
