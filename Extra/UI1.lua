-- GHCLabs: How loot works (the page key stays "rules"): five steps (Update 20: master loot through the mug), a card
-- per rule (Update 21: one system, the roll; the 100-point score went) with where you stand, the rules around them and
-- worked examples. Then My loot (v1.5): every epic handed out from the roll card you were in line for, and where
-- you'd stand on our raids' purples.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local Lab, D = FT.Lab, FT.Data

local P = {}
FT.Pages.rules = P

local PAD, GAP = 14, 12
-- inside Loot (How it works): the title sits under the tab's row of buttons

-- v1.7: what a raider does, start to finish
local PIPE = {
    { L["An epic drops"], L["The officers' mug lights up. Nothing to click yet."] },
    { L["The shortlist"], L["Who it's a real upgrade for (half the biggest or more), or BiS."] },
    { L["Roll"], L["One raid warning names who rolls. Named: type /roll."] },
    { L["The bonus"], L["+20 prepared tonight, up to +20 for your gear."] },
    { L["Grats"], L["One raid line. Past nights: Why it went how it did."] },
}
-- (Update 21) What decides it: one card per rule, the words exactly what Data/Extra4.lua does, and where you stand
local PARTS = {
    { "line", L["Who's in line"], L["For your spec and an upgrade by your sim weights (from pre-raid BiS if you wear worse), or its worth is an effect. One epic a night while someone else can use it."] },
    { "list", L["Who rolls"], L["Everyone in line whose upgrade is at least half the biggest one; BiS alone doesn't put you on. Won an epic tonight or last raid night: you sit out while someone else on the list hasn't won."] },
    { "roll", L["The roll"], L["/roll 1-100, plus your prep and gear bonus: 40 at most. No nights of waiting and no attendance: travel, alts and roster swaps don't hold anyone back."] },
    { "prep", L["Come prepared"], L["Ready at the first boss pull, or for half the pulls: a flask, an elixir, food, a Blasted Lands buff and a stone or oil. Prepared: +20 on your rolls that night."] },
    { "call", L["Officer's call"], L["When GHCLabs can't tell who it's for (unreadable, an effect it can't measure, or nobody gets a real 5% upgrade by its stats, even a BiS piece), it names its best guess and the officers pick."] },
    { "gear", L["Your gear"], L["Up to +20: half for your recommended enchants, half for your slots at pre-raid BiS or better. Dungeon and crafted pre-raid BiS gets you all of it."] },
    { "core", L["Core raiders"], L["The officers tag who the raid is built around: core raiders roll first, the rest when no core raider is on the list. An officer can also take someone off a roll, with a reason everyone sees in the Why."] },
}
-- the same, in a few words, for big text on a small window
local SHORT = {
    line = L["For your spec, an upgrade (or an effect)."],
    list = L["Half the biggest upgrade or more. Recent winners sit out."],
    roll = L["/roll + prep + gear. No waiting."],
    prep = L["Prepared tonight: +20."],
    call = L["Not sure who it's for: the officers pick."],
    gear = L["Enchants and pre-raid BiS: up to +20."],
    core = L["Core raiders roll first."],
}
-- the tag on each card's corner
local TAGS = { roll = L["max 40"], prep = L["+20"], gear = L["max 20"], call = L["no list"], core = L["officers"] }
-- the rules around the score, one line each
local RULES = {
    -- (Update 15) the fit engine
    { L["Who it's for"], L["Specs whose BiS gear carries its stats. Nobody: disenchant."] },
    -- (Update 20) the mug's rules
    { L["Group loot"], L["The game rolls; the mug just advises."] },
    { L["Off spec"], L["Set one on Me. It's in when no main spec gains 5%."] },
    { L["Officers"], L["Start every roll; can give it elsewhere."] },
    -- (Update 16) parses out of the score; (Update 15) no pug raids in GHCLabs (Onyxia runs its own loot)
    { L["Parses"], L["Don't count. Logs can't judge healers or see raid jobs."] },
    { L["Why"], L["After every epic, Past nights shows who rolled, with what."] },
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
    P.lead:SetText(L["Fixed math, not AI: the addon finds who an epic really helps; they roll, plus prep and gear."])
    -- (v1.11) the rules with this week's numbers, ready for Discord
    P.discord = UI.Button(p, L["Copy for Discord"], nil, 24, "default", function()
        Lab.ShowCopy(L["How loot works, for Discord"], FT.RulesText.Discord(), L["Copy it, then paste it in Discord."])
    end)
    P.discord:FitText(24)
    P.discord:SetPoint("TOPRIGHT", -PAD, -PAD)
    P.lead:SetPoint("RIGHT", P.discord, "LEFT", -12, 0)

    -- v1.7: on your end, five steps across
    P.pipe = Card(p, L["On your end"])
    P.pipeRows = {}
    for i, st in ipairs(PIPE) do
        local n = UI.Title(P.pipe, 20, "accent")
        n:SetText(tostring(i))
        local t = UI.Title(P.pipe, 14, "text")
        t:SetText(st[1])
        local x = UI.Text(P.pipe, 12, "muted")
        local arrow = i < #PIPE and UI.Title(P.pipe, 18, "dim") or nil
        if arrow then arrow:SetText(">") end
        P.pipeRows[i] = { n = n, t = t, x = x, words = st[2], arrow = arrow }
    end
    P.stepRows = P.pipeRows
    -- what decides it: a card per part
    P.score = Card(p, L["What decides it"])
    P.partRows = {}
    for i, part in ipairs(PARTS) do
        local c = UI.Panel(P.score, "bg2", "line")
        c.name = UI.Title(c, 14, "text")
        c.name:SetText(part[2])
        c.pts = UI.Title(c, 14, "accent", "RIGHT")
        c.text = UI.Text(c, 12, "muted")
        c.you = UI.Text(c, 12, "text")
        P.partRows[i] = { key = part[1], card = c, name = c.name, pts = c.pts, text = c.text, you = c.you, words = part[3], short = SHORT[part[1]] }
    end
    -- the rules around it
    P.rules = Card(p, L["Around it"])
    P.ruleRows = {}
    for i, r in ipairs(RULES) do P.ruleRows[i] = { fs = UI.Text(P.rules, 13, "text"), ask = r[1], words = r[2] } end
    -- the example
    P.example = Card(p, L["Examples"])
    P.exIndex = 1
    P.exNext = UI.Button(P.example, L["Next example"], nil, 22, "default", function()
        P.exIndex = P.exIndex % #FT.RulesText.EXAMPLES + 1
        P.Layout()
    end)
    P.exNext:FitText(20)
    P.exNext:SetPoint("TOPRIGHT", -12, -8)
    P.exHead = UI.Text(P.example, 14, "text")
    P.exRows = {}
    for i = 1, 3 do
        local who = UI.Title(P.example, 14, "text")
        local tot = UI.Title(P.example, 14, "accent", "RIGHT")
        local why = UI.Text(P.example, 13, "muted")
        P.exRows[i] = { who = who, tot = tot, why = why }
    end
    P.exFoot = UI.Text(P.example, 13, "text")
    -- (kept for the tests: the old rules' rows)
    P.rows, P.cards, P.qRows = {}, {}, {}
    UI.OnSize(p, function() if P.shown then P.Layout() end end)
end

local function Num(x) return (x == math.floor(x)) and tostring(math.floor(x)) or string.format("%.1f", x) end

-- where you stand on one rule, in words (nil: nothing to say)
function P.You(key, mine)
    if key == "list" then return FT.C("dim", L["Depends on the item: Raid > Loot table shows yours."]) end
    if not mine then return nil end
    local c = mine.c or {}
    local what
    if key == "roll" then
        what = FT.C("accent", "+" .. tostring(mine.bonus or 0)) .. " " .. string.format(L["tonight (prep +%d, gear +%d)"], mine.prep or 0, mine.gear or 0)
    elseif key == "prep" then
        if c.prepped == true then what = FT.C("up", L["prepared tonight"]) .. ": +" .. tostring(FT.Score.PREP)
        elseif c.prepped == false then what = FT.C("down", L["not prepared tonight"]) .. ": +0"
        else what = c.prep and string.format(L["no check tonight yet; ready for %d%% of pulls lately"], math.floor(c.prep * 100 + 0.5)) or L["no check tonight yet"] end
    elseif key == "gear" then
        local gp = c.gearParts
        if not gp then return FT.C("accent", L["You"]) .. "  " .. FT.C("dim", L["gear not seen yet"]) end
        what = FT.C("accent", "+" .. tostring(mine.gear or 0)) .. " " .. (gp.enchOf and string.format(L["(%d of %d slots, %s of %d enchants)"], gp.ready, gp.slots, Num(gp.ench or 0), gp.enchOf)
            or string.format(L["(%d of %d slots)"], gp.ready, gp.slots))
    elseif key == "core" then
        if not (FT.Team.AnyCore and FT.Team.AnyCore()) then return nil end
        what = FT.Team.IsCore(FT.Me()) and FT.C("up", L["you're core"]) or FT.C("muted", L["not tagged core"])
    else return nil end
    return FT.C("accent", L["You"]) .. "  " .. what
end

function P.Layout()
    local p = P.pipe:GetParent()
    local w = (p:GetWidth() or 1000) - PAD * 2
    local h = (p:GetHeight() or 600)
    local top = PAD + UI.RowH(40)
    local bottom = PAD + UI.RowH(18)
    local ts = tonumber(FT.S and FT.S.textSize) or 0
    -- on your end: five columns with an arrow between
    local aw = UI.Size(18) * 1.2
    local cw = math.floor((w - 32 - aw * (#P.pipeRows - 1)) / #P.pipeRows)
    local y0 = -UI.RowH(34)
    local deepest = 0
    for i, r in ipairs(P.pipeRows) do
        local x = 16 + (i - 1) * (cw + aw)
        local nw = UI.Size(20) * 1.1
        r.n:ClearAllPoints(); r.n:SetPoint("TOPLEFT", P.pipe, "TOPLEFT", x, y0 + 2)
        r.t:ClearAllPoints(); r.t:SetPoint("TOPLEFT", P.pipe, "TOPLEFT", x + nw, y0)
        r.t:SetWidth(cw - nw)
        UI.FitBits(r.t, r.t:GetText())
        r.x:ClearAllPoints(); r.x:SetPoint("TOPLEFT", P.pipe, "TOPLEFT", x + nw, y0 - UI.Size(14) - 6)
        local th = UI.Wrap(r.x, r.words, cw - nw - 6)
        deepest = math.max(deepest, UI.Size(14) + 6 + th)
        if r.arrow then
            r.arrow:ClearAllPoints(); r.arrow:SetPoint("TOPLEFT", P.pipe, "TOPLEFT", x + cw + aw * 0.2, y0)
        end
    end
    local ph = -y0 + deepest + 16
    P.pipe:ClearAllPoints(); P.pipe:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -top); P.pipe:SetSize(w, ph)
    local below = h - top - bottom - ph - GAP

    -- what decides it: the parts that count now (Came geared shows outside the first weeks too, marked)
    local ok, mine = pcall(FT.Factors.Mine, FT.Data.me)
    if not ok then mine = nil end
    local gap = 10
    local cols, cardW, rowTop, rowH, col, placed
    -- the grid, in `cols` columns; short = the short words (big text on a small window)
    local function Grid(nc, short)
        cols = nc
        cardW = math.floor((w - 32 - gap * (cols - 1)) / cols)
        rowTop, rowH, col, placed = -UI.RowH(34), 0, 0, {}
        for _, r in ipairs(P.partRows) do
            local c = r.card
            r.pts:SetText(TAGS[r.key] or "")
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", P.score, "TOPLEFT", 16 + col * (cardW + gap), rowTop)
            c:SetWidth(cardW)
            r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -10)
            r.pts:ClearAllPoints(); r.pts:SetPoint("TOPRIGHT", c, "TOPRIGHT", -12, -10)
            r.pts:SetWidth(UI.Size(14) * 5)
            local cy = 10 + UI.Size(14) + 8
            r.text:ClearAllPoints(); r.text:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -cy)
            cy = cy + UI.Wrap(r.text, short and r.short or r.words, cardW - 24) + 8
            local you = P.You(r.key, mine)
            r.you:ClearAllPoints(); r.you:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -cy)
            if you then cy = cy + UI.Wrap(r.you, you, cardW - 24) + 10 else r.you:SetText(""); cy = cy + 2 end
            placed[#placed + 1] = { c = c, h = cy, row = rowTop }
            rowH = math.max(rowH, cy)
            col = col + 1
            if col >= cols then
                for _, x in ipairs(placed) do if x.row == rowTop then x.c:SetHeight(rowH) end end
                rowTop, rowH, col = rowTop - rowH - gap, 0, 0
            end
        end
        -- how tall it comes out (with the last row, if it's not full)
        return -rowTop + (col > 0 and rowH + gap or 0) + 6
    end
    -- 4 across, else 3 when the window is narrow (the rules fill a short last row); the short words when it would run
    -- off the bottom
    local nc = w < 900 and 3 or 4
    if Grid(nc, false) > below then
        if nc == 3 and Grid(4, false) <= below then nc = 4 end
        if Grid(nc, false) > below then Grid(nc, true) end
    end
    -- the rules around it: in the row's empty cells when there are some, else under the parts
    -- (the ones that don't fit in maxH go, the least important last in the list)
    local function Rules(width, maxH)
        local ry = -UI.RowH(30)
        for _, r in ipairs(P.ruleRows) do
            r.fs:ClearAllPoints(); r.fs:SetPoint("TOPLEFT", P.rules, "TOPLEFT", 12, ry)
            local th = UI.Wrap(r.fs, FT.C("accent", r.ask) .. "  " .. r.words, width - 24)
            local fits = not maxH or (-ry + th + 6) <= maxH
            r.fs:SetShown(fits)
            if fits then ry = ry - th - 6 + ts end
        end
        return -ry + 4
    end
    P.rules:SetParent(col > 0 and P.score or p)
    P.rules:Show()
    P.rules:ClearAllPoints()
    if col > 0 then
        local rw0 = cols * (cardW + gap) - gap - col * (cardW + gap)
        local need = Rules(rw0, math.max(rowH, below + rowTop - 6))
        rowH = math.max(rowH, need)
        for _, x in ipairs(placed) do if x.row == rowTop then x.c:SetHeight(rowH) end end
        P.rules:SetPoint("TOPLEFT", P.score, "TOPLEFT", 16 + col * (cardW + gap), rowTop)
        P.rules:SetSize(rw0, rowH)
        rowTop = rowTop - rowH - gap
    end
    local sh = -rowTop + 6
    P.score:ClearAllPoints(); P.score:SetPoint("TOPLEFT", P.pipe, "BOTTOMLEFT", 0, -GAP); P.score:SetSize(w, sh)

    -- under it: the rules (when they didn't fit in a row) and the example, if there's room
    local room = below - sh - GAP
    local lw, rw = 0, w
    if col == 0 then
        lw = math.floor((w - GAP) * 0.55)
        rw = w - GAP - lw
        local need = Rules(lw, room)
        P.rules:SetShown(room >= UI.RowH(80))
        P.rules:SetPoint("TOPLEFT", P.score, "BOTTOMLEFT", 0, -GAP)
        P.rules:SetSize(lw, math.max(need, room))
    end
    -- (v1.11) the examples: made-up raiders through the real rules (FT.RulesText.Example), one at a time
    local ex = FT.RulesText.Example(P.exIndex)
    local y = -UI.RowH(34)
    P.example.title:SetText(string.upper(L["Examples"]) .. "  " .. P.exIndex .. "/" .. #FT.RulesText.EXAMPLES .. "  ·  " .. string.upper(ex.title))
    P.exHead:ClearAllPoints(); P.exHead:SetPoint("TOPLEFT", P.example, "TOPLEFT", 16, y)
    y = y - UI.Wrap(P.exHead, ex.item, rw - 32) - 10
    for i, r in ipairs(P.exRows) do
        local e = ex.rows[i]
        r.who:SetShown(e ~= nil); r.tot:SetShown(e ~= nil); r.why:SetShown(e ~= nil)
        if e then
            r.who:ClearAllPoints(); r.who:SetPoint("TOPLEFT", P.example, "TOPLEFT", 16, y)
            r.who:SetText(FT.Name and FT.Name(e.who) or e.who)
            r.tot:ClearAllPoints(); r.tot:SetPoint("TOPRIGHT", P.example, "TOPRIGHT", -16, y)
            r.tot:SetText(e.onList and FT.C("up", e.line) or e.guess and FT.C("gold", e.line) or FT.C("dim", e.line))
            r.tot:SetWidth(UI.Size(14) * 7)
            r.why:ClearAllPoints(); r.why:SetPoint("TOPLEFT", P.example, "TOPLEFT", 16 + UI.Size(14) * 6, y + 1)
            r.why:SetPoint("RIGHT", r.tot, "LEFT", -10, 0)
            UI.FitBits(r.why, e.note)
            y = y - UI.Size(14) - 10
        end
    end
    local rolling = {}
    for _, e in ipairs(ex.rows) do if e.onList then rolling[#rolling + 1] = e.who end end
    local call = ex.officer and FT.C("gold", string.format(L["Officer's call: best guess %s."], ex.guess or "?"))
        or #rolling == 1 and FT.C("up", string.format(L["%s takes it."], rolling[1]))
        or FT.C("up", string.format(L["%s roll."], table.concat(rolling, L[" and "])))
    P.exFoot:ClearAllPoints(); P.exFoot:SetPoint("TOPLEFT", P.example, "TOPLEFT", 16, y - 2)
    y = y - 2 - UI.Wrap(P.exFoot, call .. " " .. ex.foot, rw - 32)
    local eh = -y + 14
    P.example:SetShown(room >= eh)
    P.example:ClearAllPoints()
    if col == 0 then P.example:SetPoint("TOPLEFT", P.rules, "TOPRIGHT", GAP, 0)
    else P.example:SetPoint("TOPLEFT", P.score, "BOTTOMLEFT", 0, -GAP) end
    P.example:SetSize(rw, math.max(eh, room))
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
        if self.link or self.id then Lab.ItemTip(self, self.id, self.link) end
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
    M.calls = Card(p, L["Your epic rolls"])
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
    -- (Update 21) what you bring to every roll: your bonus tonight, and the three things it comes from
    M.stand = Card(p, L["What you bring to every roll"])
    M.points = UI.Title(M.stand, 26, "accent")
    M.points:SetPoint("TOPLEFT", 16, -UI.RowH(32))
    M.pointsOf = UI.Text(M.stand, 13, "text")
    M.pointsOf:SetPoint("BOTTOMLEFT", M.points, "BOTTOMRIGHT", 8, 4)
    M.pointsOf:SetPoint("RIGHT", -16, 0)
    M.factors = {}
    local NAMES = { prep = L["Prep"], pre = L["Pre-BiS"], ench = L["Enchants"] }
    for i, k in ipairs({ "prep", "pre", "ench" }) do
        local r = CreateFrame("Frame", nil, M.stand)
        r:SetHeight(UI.RowH(20))
        r.name = UI.Text(r, 13, "text")
        r.name:SetPoint("LEFT")
        r.name:SetWidth(UI.Size(13) * 6.5)
        r.name:SetText(NAMES[k])
        r.val = UI.Text(r, 13, "accent", "RIGHT")
        r.val:SetPoint("LEFT", r.name, "RIGHT")
        r.val:SetWidth(UI.Size(13) * 3.2)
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

-- (Update 20) every epic handed out from the roll card that you were in line for, newest first: the loot log's
-- "give" lines carry the ranking it was picked from (Extra/Logic19.lua)
local NOT_MINE = { [L["can't use it"]] = true, [L["not for their spec"]] = true, [L["not in this raid"]] = true }
local unpacked = setmetatable({}, { __mode = "k" })
function M.Calls()
    local out = {}
    for _, e in ipairs(FT.LootLog and FT.LootLog.List() or {}) do
        if e.kind == "give" and e.pack and FT.Why then
            local rank = unpacked[e]
            if rank == nil then
                local f = {}
                for v in (e.pack .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = v end
                local _, _, r = FT.Why.Unpack(f)
                rank = r or false
                unpacked[e] = rank
            end
            local mine, win
            for _, r in ipairs(rank or {}) do
                if r.who == D.me then mine = r end
                if r.who == e.who then win = r end
            end
            if mine and not NOT_MINE[mine.excluded or ""] then
                out[#out + 1] = { id = e.id, t = e.t, winner = e.who, roll = e.roll, out = mine.excluded, mine = mine, win = win,
                    officer = rank.officer, onList = mine.onList, sitting = mine.sitting, bonus = mine.bonus, legacy = rank.legacy }
            end
        end
    end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end
-- the purples our raids dropped that you could use: would you roll on it, and with what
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
                    out[#out + 1] = { id = d.itemID, link = d.link, mine = mine, place = place, of = inPlay, top = rank[1], rank = rank }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        local x, y = a.mine.onList and 1 or 0, b.mine.onList and 1 or 0
        if x ~= y then return x > y end
        return (a.mine.up or -99) > (b.mine.up or -99)
    end)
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
    UI.FitBits(M.lead, L["Every epic you were in line for, and where you'd stand on our raids' epics."])
    -- your calls
    local calls = M.Calls()
    Place(M.calls, M.callRows, #calls, nil, UI.RowH(58))
    for i, r in ipairs(M.callRows) do
        local x = calls[i]
        if x and r:IsShown() then
            r.link, r.id = x.link, x.id
            r.icon:SetItem(x.id)
            UI.FitBits(r.name, x.link and FT.LinkText(x.link) or FT.ItemText(x.id))
            -- how it went, short: the detail line under it has the numbers
            local line
            local won = x.winner == D.me
            if x.out then line = FT.C("dim", string.format(L["You were out: %s."], x.out))
            elseif x.mine.legacy and not won then line = string.format(L["You were in line; %s got it (before Update 21)."], x.winner or "?")
            elseif won then line = FT.C("up", x.roll and string.format(L["You won it (%s)."], x.roll) or L["You got it."])
            elseif x.officer then line = string.format(L["Officer's call; the officers gave it to %s."], x.winner or "?")
            elseif x.onList then line = string.format(L["You rolled; %s won%s."], x.winner or "?", x.roll and (" (" .. x.roll .. ")") or "")
            elseif x.sitting then line = FT.C("gold", L["You sat out: you'd won an epic tonight or last raid night."])
            else line = string.format(L["Not on the roll: a smaller upgrade than the list's. %s got it."], x.winner or "?") end
            UI.FitBits(r.sub, line .. "  ·  " .. FT.C("dim", date("%a %d %b", x.t or FT.Time())))
            r.right:SetText(x.onList and FT.C(won and "up" or "accent", "+" .. tostring(x.bonus or 0)) or FT.C("dim", "-"))
            UI.FitBits(r.detail, x.out and "" or FT.Advisor.Why(x.mine))
        end
    end
    M.empty:SetShown(#calls == 0)
    M.empty:SetText(L["After your first epic roll: who got it, and where you stood."])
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
            local m = c.mine
            if m.excluded then sub = FT.C("dim", string.format(L["Out: %s"], m.excluded))
            elseif c.rank and c.rank.officer then sub = FT.C("gold", L["Officer's call"]) .. FT.C("dim", "  ·  " .. FT.Advisor.Why(m))
            elseif m.onList then sub = FT.C("up", showPlace and c.rank and #(c.rank.list or {}) > 1 and string.format(L["You'd roll, with %d others"], #c.rank.list - 1) or L["You'd roll"]) .. FT.C("dim", "  ·  " .. FT.Advisor.Why(m))
            elseif m.sitting then sub = FT.C("gold", L["You'd sit out: a recent win"])
            else sub = FT.C("muted", L["Not on the roll: others gain more"]) .. FT.C("dim", "  ·  " .. FT.Advisor.Why(m)) end
            UI.FitBits(r.sub, sub)
            r.right:SetText(m.onList and ("+" .. tostring(m.bonus or 0)) or FT.C("dim", "-"))
        end
    end
    M.empty2:SetShown(#ch == 0)
    M.empty2:SetText(L["The epics our raids drop show up here once they've dropped: whether you'd roll, and with what."])
    local m = FT.Factors.Mine(D.me)
    local c = m.c or {}
    M.points:SetText("+" .. tostring(m.bonus or 0))
    UI.FitBits(M.pointsOf, c.prepped == false and string.format(L["tonight, not prepared (+%d prepared)"], m.full or 0)
        or L["on your rolls tonight"])
    local y = -(UI.RowH(32) + UI.Size(26) + 14)
    for _, r in ipairs(M.factors) do
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", M.stand, "TOPLEFT", 16, y)
        r:SetPoint("RIGHT", M.stand, "RIGHT", -16, 0)
        y = y - UI.RowH(20) - 4
        local share, txt
        local gp = c.gearParts
        if r.key == "pre" then share, txt = gp and gp.ready / math.max(1, gp.slots) or 0, gp and string.format("%d/%d", gp.ready, gp.slots) or "-"
        elseif r.key == "ench" then
            share = gp and gp.enchOf and gp.enchOf > 0 and math.min(1, (gp.ench or 0) / gp.enchOf) or 0
            txt = gp and gp.enchOf and string.format("%s/%d", Num(gp.ench or 0), gp.enchOf) or "-"
        else share = c.prepped == true and 1 or 0; txt = c.prepped == true and ("+" .. FT.Score.PREP) or c.prepped == false and "+0" or "-" end
        r.val:SetText(txt)
        r.bar.fill:SetWidth(math.max(1, (r.bar:GetWidth() or 100) * share))
    end
    M.tip:ClearAllPoints()
    M.tip:SetPoint("TOPLEFT", M.stand, "TOPLEFT", 16, y - 6)
    UI.Wrap(M.tip, L["Come prepared (+20), chase your pre-raid BiS and enchant it (up to +20): the parts you control."], rw - 32)
end
for _, ev in ipairs({ "FT_EXPLAIN", "FT_LOOT_CHANGED", "FT_SPEC_LOCK", "FT_ITEMS_LOADED" }) do
    FT.On(ev, function() if M.calls and M.calls:IsVisible() then M.Show() end end)
end
