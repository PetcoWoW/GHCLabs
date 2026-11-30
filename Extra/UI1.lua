-- GHCLabs: How loot works (the page key stays "rules"): three steps, the six parts of the score in a line each,
-- one worked example, and the questions people ask. Then My loot (v1.5): every call you were in, and where you'd
-- stand on the purples our raids drop.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local Lab, D = FT.Lab, FT.Data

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


-- v1.5: How loot works
local STEPS = {
    L["A purple drops. The addon scores everyone in the raid who can use it, out of 100."],
    L["Highest score gets it. Two scores within 3 points: those two roll Need, everyone else passes."],
    L["Everyone in the running gets a private chat line saying why. Anything that isn't purple: main spec roll."],
}
-- the six parts: key, what it is in a line
local PARTS = {
    { "upgrade", L["How much the item beats what you wear, with your spec's sim stat weights."] },
    { "bis", L["It's the best-in-slot pick for your spec (wowtbc.gg or MythicSim)."] },
    { "wait", L["Raid nights since your last purple. Passing on one resets it; a small upgrade halves it."] },
    { "parse", L["Your DPS or healing against your role in similar gear. Tanks aren't graded."] },
    { "att", L["Raid nights you came, out of the last 8."] },
    { "prep", L["Boss pulls you came ready for: flask, food, the consumables on Me."] },
}
local QUESTIONS = {
    { L["Why didn't I get it?"], L["Read your private line, or Loot > My loot: the winner's score and what cost you most."] },
    { L["What if I pass?"], L["Your wait goes back to 0, like a win. Pass only if you don't want it."] },
    { L["Wrong person got it?"], L["They trade it to who it was for. Until they do, they're out of every purple."] },
    { L["Two purples in a night?"], L["One a night each, unless nobody else can use the second."] },
    { L["Who comes first?"], L["Regulars: 75% of the last 8 raid nights. Others when no regular can use it."] },
    { L["Pug raids?"], L["No scores: soft reserves (softres.it), then roll."] },
    { L["Can officers change it?"], L["Yes, any call. It's rare, and it shows in Past nights."] },
    { L["What does it send?"], L["Hidden addon messages. Officers' copies see your gear; nobody else does."] },
}

local function Card(p, title)
    local c = UI.Panel(p, "bg1", "line")
    c.title = UI.Text(c, 11, "muted")
    c.title:SetPoint("TOPLEFT", 16, -12)
    c.title:SetText(string.upper(title))
    return c
end

function P.Build(p)
    P.title = UI.Title(p, 20, "text")
    P.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    P.title:SetText(L["How loot works"])
    P.lead = UI.Text(p, 13, "muted")
    P.lead:SetPoint("LEFT", P.title, "RIGHT", 14, -1)
    P.lead:SetPoint("RIGHT", -PAD, 0)
    P.lead:SetText(L["The addon decides, by numbers. Officers can change a call."])

    -- 1, 2, 3
    P.steps = Card(p, L["Every purple"])
    P.stepRows = {}
    for i, t in ipairs(STEPS) do
        local n = UI.Title(P.steps, 22, "accent")
        n:SetText(tostring(i))
        local tx = UI.Text(P.steps, 14, "text")
        P.stepRows[i] = { n = n, text = tx, words = t }
    end
    -- the score
    P.score = Card(p, L["The score, out of 100"])
    P.partRows = {}
    for i, part in ipairs(PARTS) do
        local name = UI.Title(P.score, 14, "text")
        name:SetText(L[FT.Score.NAMES[part[1]]])
        local pts = UI.Title(P.score, 14, "accent", "RIGHT")
        local tx = UI.Text(P.score, 13, "muted")
        P.partRows[i] = { key = part[1], name = name, pts = pts, text = tx, words = part[2] }
    end
    -- the example
    P.example = Card(p, L["An example"])
    P.exHead = UI.Text(P.example, 14, "text")
    P.exRows = {}
    for i = 1, 3 do
        local who = UI.Title(P.example, 14, "text")
        local tot = UI.Title(P.example, 18, "accent", "RIGHT")
        local why = UI.Text(P.example, 13, "muted")
        P.exRows[i] = { who = who, tot = tot, why = why }
    end
    P.exFoot = UI.Text(P.example, 13, "text")
    -- the questions
    P.faq = Card(p, L["Questions"])
    P.qRows = {}
    -- each question and its answer on one wrapped line
    for i, q in ipairs(QUESTIONS) do
        local a = UI.Text(P.faq, 13, "text")
        P.qRows[i] = { q = a, a = a, ask = q[1], words = q[2] }
    end
    -- (kept for the tests: the old rules' rows)
    P.rows, P.cards = {}, {}
    UI.OnSize(p, function() if P.shown then P.Layout() end end)
end

-- the made-up example: Felstriker, three rogues (the doc's worked example)
local EXAMPLE = {
    { "Vexx", "67.5", L["Big upgrade, 6 nights waiting"] },
    { "Shivv", "66", L["BiS for him, came to every raid"] },
    { "Nightshiv", "58", L["Upgrade, but won a purple last week"] },
}

function P.Layout()
    local p = P.steps:GetParent()
    local w = (p:GetWidth() or 1000) - PAD * 2
    local h = (p:GetHeight() or 600)
    local top = PAD + UI.RowH(40)
    local bottom = PAD + UI.RowH(18)
    local lw = math.floor((w - GAP) * 0.54)
    local rw = w - GAP - lw
    local ts = tonumber(FT.S and FT.S.textSize) or 0
    -- left: the steps, then the score
    local y = -UI.RowH(34)
    for _, r in ipairs(P.stepRows) do
        r.n:ClearAllPoints(); r.n:SetPoint("TOPLEFT", P.steps, "TOPLEFT", 16, y + 2)
        r.text:ClearAllPoints(); r.text:SetPoint("TOPLEFT", P.steps, "TOPLEFT", 48, y)
        local th = UI.Wrap(r.text, r.words, lw - 66)
        y = y - math.max(th, UI.Size(22)) - 10 + ts
    end
    local sh = -y + 6
    P.steps:ClearAllPoints(); P.steps:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -top); P.steps:SetSize(lw, sh)
    local wts = FT.Advisor.ScoreWeights()
    y = -UI.RowH(34)
    local nameW = UI.Size(14) * 7
    for _, r in ipairs(P.partRows) do
        r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", P.score, "TOPLEFT", 16, y)
        r.name:SetWidth(nameW)
        r.pts:ClearAllPoints(); r.pts:SetPoint("TOPLEFT", P.score, "TOPLEFT", 16 + nameW, y)
        r.pts:SetWidth(UI.Size(14) * 2.4)
        r.pts:SetText(tostring(wts[r.key] or 0))
        r.text:ClearAllPoints(); r.text:SetPoint("TOPLEFT", P.score, "TOPLEFT", 16 + nameW + UI.Size(14) * 2.4 + 14, y + 1)
        local th = UI.Wrap(r.text, r.words, lw - nameW - UI.Size(14) * 2.4 - 46)
        y = y - math.max(th, UI.Size(14) + 2) - 10 + ts
    end
    P.score:ClearAllPoints(); P.score:SetPoint("TOPLEFT", P.steps, "BOTTOMLEFT", 0, -GAP)
    P.score:SetSize(lw, math.max(-y + 6, h - top - bottom - sh - GAP))
    -- right: the example, then the questions
    y = -UI.RowH(34)
    P.exHead:ClearAllPoints(); P.exHead:SetPoint("TOPLEFT", P.example, "TOPLEFT", 16, y)
    y = y - UI.Wrap(P.exHead, L["Felstriker drops. Three rogues can use it:"], rw - 32) - 10
    for i, r in ipairs(P.exRows) do
        local e = EXAMPLE[i]
        r.who:ClearAllPoints(); r.who:SetPoint("TOPLEFT", P.example, "TOPLEFT", 16, y)
        r.who:SetText(FT.Name and FT.Name(e[1]) or e[1])
        r.tot:ClearAllPoints(); r.tot:SetPoint("TOPRIGHT", P.example, "TOPRIGHT", -16, y + 2)
        r.tot:SetText(e[2])
        r.why:ClearAllPoints(); r.why:SetPoint("TOPLEFT", P.example, "TOPLEFT", 16 + UI.Size(14) * 6, y + 1)
        r.why:SetPoint("RIGHT", r.tot, "LEFT", -10, 0)
        UI.FitBits(r.why, e[3])
        y = y - UI.Size(18) - 8
    end
    P.exFoot:ClearAllPoints(); P.exFoot:SetPoint("TOPLEFT", P.example, "TOPLEFT", 16, y - 2)
    y = y - 2 - UI.Wrap(P.exFoot, FT.C("gold", L["Vexx and Shivv are within 3 points: they roll Need."]) .. " " .. L["Nightshiv passes, and all three get a line saying why."], rw - 32)
    local eh = -y + 14
    P.example:ClearAllPoints(); P.example:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + lw + GAP, -top); P.example:SetSize(rw, eh)
    y = -UI.RowH(34)
    -- as many questions as there's room for (big text: the last ones go)
    local room = h - top - bottom - eh - GAP
    for _, r in ipairs(P.qRows) do
        r.a:ClearAllPoints(); r.a:SetPoint("TOPLEFT", P.faq, "TOPLEFT", 16, y)
        local th = UI.Wrap(r.a, FT.C("accent", r.ask) .. "  " .. r.words, rw - 32)
        r.a:SetShown(-y + th + 8 <= room)
        if r.a:IsShown() then y = y - th - 8 + ts end
    end
    P.faq:ClearAllPoints(); P.faq:SetPoint("TOPLEFT", P.example, "BOTTOMLEFT", 0, -GAP)
    P.faq:SetSize(rw, math.max(-y + 6, h - top - bottom - eh - GAP))
end

function P.Show()
    P.shown = true
    P.Layout()
end

---------------------------------------------------------------------------
-- My loot (v1.5): the raider's own corner. Every call you were in (the line you got, kept), and the purples our
-- raids drop that you could use, with your score on each (and, for officers and test mode, where you'd stand)
---------------------------------------------------------------------------
local M = {}
FT.Pages.mine = M

local function Row(parent, h, detail)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(h)
    if detail then
        r.detail = UI.Text(r, 11, "dim")
    end
    r.icon = UI.Icon(r, 20)
    r.icon:SetPoint("TOPLEFT", 0, -2)
    r.right = UI.Title(r, 15, "accent", "RIGHT")
    r.right:SetPoint("TOPRIGHT", 0, -2)
    r.right:SetWidth(UI.Size(15) * 5)
    r.name = UI.Text(r, 13, "text")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
    r.name:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
    r.sub = UI.Text(r, 12, "muted")
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r.sub:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    if r.detail then
        r.detail:SetPoint("TOPLEFT", r.sub, "BOTTOMLEFT", 0, -3)
        r.detail:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    end
    r:SetScript("OnEnter", function(self)
        if self.link or self.id then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.link then pcall(GameTooltip.SetHyperlink, GameTooltip, self.link) else pcall(GameTooltip.SetItemByID, GameTooltip, self.id) end
            GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

function M.Build(p)
    M.title = UI.Title(p, 20, "text")
    M.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    M.title:SetText(L["My loot"])
    M.lead = UI.Text(p, 13, "muted")
    M.lead:SetPoint("LEFT", M.title, "RIGHT", 14, -1)
    M.lead:SetPoint("RIGHT", -PAD, 0)
    M.calls = Card(p, L["Your calls"])
    M.chances = Card(p, L["If these drop again"])
    M.callRows, M.chanceRows = {}, {}
    for i = 1, 12 do M.callRows[i] = Row(M.calls, UI.RowH(58), true) end
    for i = 1, 12 do M.chanceRows[i] = Row(M.chances, UI.RowH(42)) end
    M.empty = UI.Text(M.calls, 13, "dim")
    M.empty:SetPoint("TOPLEFT", 16, -UI.RowH(36))
    M.empty:SetPoint("RIGHT", -16, 0)
    M.empty2 = UI.Text(M.chances, 13, "dim")
    M.empty2:SetPoint("TOPLEFT", 16, -UI.RowH(36))
    M.empty2:SetPoint("RIGHT", -16, 0)
    -- what you bring to every purple: the four parts about you, each out of 10
    M.stand = Card(p, L["What you bring to every purple"])
    M.points = UI.Title(M.stand, 26, "accent")
    M.points:SetPoint("TOPLEFT", 16, -UI.RowH(32))
    M.pointsOf = UI.Text(M.stand, 13, "text")
    M.pointsOf:SetPoint("BOTTOMLEFT", M.points, "BOTTOMRIGHT", 8, 4)
    M.pointsOf:SetPoint("RIGHT", -16, 0)
    M.factors = {}
    for i, k in ipairs({ "wait", "att", "prep", "parse" }) do
        local r = CreateFrame("Frame", nil, M.stand)
        r:SetHeight(UI.RowH(20))
        r.name = UI.Text(r, 13, "text")
        r.name:SetPoint("LEFT")
        r.name:SetWidth(UI.Size(13) * 6.5)
        r.name:SetText(L[FT.Score.NAMES[k]])
        r.val = UI.Text(r, 13, "accent", "RIGHT")
        r.val:SetPoint("LEFT", r.name, "RIGHT")
        r.val:SetWidth(UI.Size(13) * 2.4)
        r.bar = CreateFrame("Frame", nil, r)
        r.bar.ink = true
        r.bar:SetHeight(8)
        r.bar:SetPoint("LEFT", r.val, "RIGHT", 10, 0)
        r.bar:SetPoint("RIGHT")
        r.bar.bg = UI.Tex(r.bar, "BACKGROUND", "bg2", 1)
        r.bar.bg:SetAllPoints()
        r.bar.fill = UI.Tex(r.bar, "ARTWORK", "accent", 0.9)
        r.bar.fill:SetPoint("TOPLEFT"); r.bar.fill:SetPoint("BOTTOMLEFT")
        r.key = k
        M.factors[i] = r
    end
    M.tip = UI.Text(M.stand, 12, "muted")
    M.me = UI.Button(M.stand, L["Open Me"], nil, 22, "default", function() FT.Show("home") end)
    M.me:FitText(24)
    M.me:SetPoint("TOPRIGHT", -12, -8)
    UI.OnSize(p, function() if M.shown then M.Show() end end)
end

-- every call you were in, newest first
function M.Calls()
    local out = {}
    for id, x in pairs(FT.db and FT.db.explain or {}) do out[#out + 1] = x end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end
-- the purples our raids dropped that you could use: your score on each, and your place among the raid
function M.Chances()
    local seen, out = {}, {}
    -- the purples seen dropping in our raids (and, with made-up raiders, the made-up raids' loot)
    local items = {}
    local drops = FT.Loot.Drops()
    for i = #drops, 1, -1 do
        local d = drops[i]
        if d.kind == "raid" and d.itemID then items[#items + 1] = { itemID = d.itemID, link = d.link } end
    end
    if not D.live then
        for _, key in ipairs(D.raidOrder) do
            for _, boss in ipairs(FT.Sample.raidInfo[key].bosses or {}) do
                for _, id in ipairs(boss[2]) do items[#items + 1] = { itemID = id } end
            end
        end
    end
    for _, d in ipairs(items) do
        if d.itemID and not seen[d.itemID] and Lab.StarOf(d.itemID) == "GOLD" then
            seen[d.itemID] = true
            local ok, rank = pcall(FT.Advisor.Rank, d.itemID)
            if ok and rank then
                local mine, place, inPlay
                inPlay = 0
                for _, r in ipairs(rank) do
                    if not r.excluded then inPlay = inPlay + 1 end
                    if r.who == D.me then mine = r; if not r.excluded then place = inPlay end end
                end
                if mine and not (mine.excluded and (mine.excluded == L["can't use it"] or mine.excluded == L["not for their spec"] or mine.excluded == L["not an upgrade"])) then
                    out[#out + 1] = { id = d.itemID, link = d.link, mine = mine, place = place, of = inPlay, top = rank[1] }
                end
            end
        end
    end
    table.sort(out, function(a, b) return (a.mine.total or -1) > (b.mine.total or -1) end)
    return out
end

local function Place(card, rows, n, top, rh)
    rh = rh or UI.RowH(42)
    local y = -UI.RowH(34)
    local fit = math.max(1, math.floor(((card:GetHeight() or 300) - UI.RowH(34) - (top or 12)) / (rh + 4)))
    for i, r in ipairs(rows) do
        r:ClearAllPoints()
        if i <= math.min(n, fit) then
            r:Show()
            r:SetPoint("TOPLEFT", card, "TOPLEFT", 16, y)
            r:SetPoint("RIGHT", card, "RIGHT", -16, 0)
            y = y - rh - 4
        else
            r:Hide()
        end
    end
end

function M.Show()
    M.shown = true
    local p = M.calls:GetParent()
    local w = (p:GetWidth() or 1000) - PAD * 2
    local h = (p:GetHeight() or 600)
    local top, bottom = PAD + UI.RowH(40), PAD
    local lw = math.floor((w - GAP) / 2)
    local rw = w - GAP - lw
    -- right: where you'd stand (as tall as it needs, up to half), then what you bring (the rest)
    local standH = UI.RowH(32) + UI.Size(26) + 14 + 4 * (UI.RowH(20) + 4) + UI.Size(12) * 2 + 18
    local ch0 = M.Chances()
    local chanceH = math.max(UI.RowH(90), math.min(h - top - bottom - standH - GAP, UI.RowH(40) + #ch0 * (UI.RowH(42) + 4)))
    M.calls:ClearAllPoints(); M.calls:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -top); M.calls:SetSize(lw, h - top - bottom)
    M.chances:ClearAllPoints(); M.chances:SetPoint("TOPLEFT", M.calls, "TOPRIGHT", GAP, 0); M.chances:SetSize(rw, chanceH)
    M.stand:ClearAllPoints(); M.stand:SetPoint("TOPLEFT", M.chances, "BOTTOMLEFT", 0, -GAP); M.stand:SetSize(rw, h - top - bottom - chanceH - GAP)
    UI.FitBits(M.lead, L["Every call you were in, and where you'd stand on our raids' purples."])
    -- your calls
    local calls = M.Calls()
    Place(M.calls, M.callRows, #calls, nil, UI.RowH(58))
    for i, r in ipairs(M.callRows) do
        local x = calls[i]
        if x and r:IsShown() then
            r.link, r.id = x.link, x.id
            r.icon:SetItem(x.id)
            UI.FitBits(r.name, x.link and FT.LinkText(x.link) or FT.ItemText(x.id))
            -- how it went, short: the detail line under it has the parts
            local line
            if x.out then line = FT.C("dim", string.format(L["You were out: %s."], x.out))
            elseif x.winner == D.me then line = FT.C("up", string.format(L["You got it, %s."], tostring(x.myTotal)))
            elseif FT.Calls.RollOf(x.winner) then line = FT.C("gold", string.format(L["Roll-off: %s to your %s."], tostring(x.winTotal), tostring(x.myTotal)))
            else line = string.format(L["%s got it, %s to your %s."], x.winner or "?", tostring(x.winTotal or "-"), tostring(x.myTotal or "-")) end
            UI.FitBits(r.sub, line .. "  ·  " .. FT.C("dim", date("%a %d %b", x.t or time())))
            local won = x.winner == D.me
            r.right:SetText(x.out and FT.C("dim", "-") or FT.C(won and "up" or "accent", tostring(x.myTotal or "-")))
            -- your six parts (and the winner's, when it wasn't you)
            local bits = {}
            for _, k in ipairs(FT.Score.FACTORS) do
                local mine = x.myPoints and x.myPoints[k]
                local theirs = (not won) and x.winPoints and x.winPoints[k]
                if mine then
                    local t = string.format("%s %s", L[FT.Score.NAMES[k]], string.format("%g", math.floor(mine * 10 + 0.5) / 10))
                    if theirs then t = t .. FT.C("dim", "/" .. string.format("%g", math.floor(theirs * 10 + 0.5) / 10)) end
                    bits[#bits + 1] = t
                end
            end
            UI.FitBits(r.detail, #bits > 0 and ((won and "" or (FT.C("muted", L["you/them:"]) .. " ")) .. table.concat(bits, "  ·  ")) or "")
        end
    end
    M.empty:SetShown(#calls == 0)
    M.empty:SetText(L["After your first purple call you'll see each one here: who got it, their score, yours, and why."])
    -- if these drop again
    local ch = M.Chances()
    Place(M.chances, M.chanceRows, #ch, UI.RowH(48))
    local showPlace = (not D.live) or (FT.Officers and FT.Officers.IsMe())
    for i, r in ipairs(M.chanceRows) do
        local c = ch[i]
        if c and r:IsShown() then
            r.link, r.id = c.link, c.id
            r.icon:SetItem(c.id)
            UI.FitBits(r.name, c.link and FT.LinkText(c.link) or FT.ItemText(c.id))
            local sub
            if c.mine.excluded then sub = FT.C("dim", string.format(L["Out: %s"], c.mine.excluded))
            elseif showPlace and c.place then
                sub = FT.C(c.place == 1 and "up" or "muted", string.format(L["You'd be #%d of %d"], c.place, c.of))
                if c.top and c.top.who ~= D.me and c.top.total then sub = sub .. FT.C("dim", "  ·  " .. string.format(L["top score %s"], tostring(c.top.total))) end
            else sub = FT.C("muted", L["Your score if it dropped now"]) end
            UI.FitBits(r.sub, sub)
            r.right:SetText(c.mine.total and tostring(c.mine.total) or FT.C("dim", "-"))
        end
    end
    M.empty2:SetShown(#ch == 0)
    M.empty2:SetText(L["The purples our raids drop show up here once they've dropped, with your score on each."])
    local m = FT.Factors.Mine(D.me)
    M.points:SetText(tostring(m.total))
    UI.FitBits(M.pointsOf, string.format(L["of %d. The other %d come from how much the item helps you."], m.max, 100 - m.max))
    local y = -(UI.RowH(32) + UI.Size(26) + 14)
    for _, r in ipairs(M.factors) do
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", M.stand, "TOPLEFT", 16, y)
        r:SetPoint("RIGHT", M.stand, "RIGHT", -16, 0)
        y = y - UI.RowH(20) - 4
        local g = m.grades[r.key] or 0
        r.val:SetText((g % 1 == 0) and string.format("%d", g) or string.format("%.1f", g))
        r.bar.fill:SetWidth(math.max(1, (r.bar:GetWidth() or 100) * math.min(1, g / 10)))
    end
    M.tip:ClearAllPoints()
    M.tip:SetPoint("TOPLEFT", M.stand, "TOPLEFT", 16, y - 6)
    UI.Wrap(M.tip, L["Come to raids, come ready, and wait your turn: those are the parts you control. Me shows what each is made of."], rw - 32)
end
for _, ev in ipairs({ "FT_EXPLAIN", "FT_LOOT_CHANGED", "FT_SPEC_LOCK", "FT_ITEMS_LOADED" }) do
    FT.On(ev, function() if M.calls and M.calls:IsVisible() then M.Show() end end)
end
