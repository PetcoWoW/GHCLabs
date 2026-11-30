-- GHCLabs: two views inside Raiders.
--   Prep: your list for the next raid (your spec's consumables, and the raid's resistance when officers set one),
--   ticked off from your bags. Officers also get everyone's prep and the raid's resistance setting.
--   This week (officers): the week on one page (Extra/Logic4: FT.Week.Rows).
local ADDON, FT = ...
local UI, L, D = FT.UI, FT.L, FT.Data
local Lab = FT.Lab

local PAD, GAP = 14, 12
local KIND = { flask = L["Flask"], elixir = L["Elixir"], potion = L["Potion"], food = L["Food"], protection = L["Protection potion"] }
local SCHOOL = { fire = L["Fire"], nature = L["Nature"], frost = L["Frost"], shadow = L["Shadow"], arcane = L["Arcane"] }
local SCHOOL_ICON = { fire = "Spell_Fire_FireArmor", nature = "Spell_Nature_ResistNature", frost = "Spell_Frost_FrostWard",
    shadow = "Spell_Shadow_AntiShadow", arcane = "Spell_Nature_StarFall" }

---------------------------------------------------------------------------
-- Prep
---------------------------------------------------------------------------
local Prep = {}
FT.RaidersPrep = Prep

function Prep.Build(p, lead)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", lead, "BOTTOMLEFT", -2, -14)
    f:SetPoint("BOTTOMRIGHT", -PAD, PAD)

    -- yours
    f.mine = UI.Panel(f, "bg1", "line")
    f.mineTitle = UI.Title(f.mine, 15, "text")
    f.mineTitle:SetPoint("TOPLEFT", 14, -12)
    f.mineTitle:SetPoint("RIGHT", -14, 0)
    f.list = UI.List(f.mine, {
        rowHeight = UI.RowH(42) + 2 * (tonumber(FT.S and FT.S.textSize) or 0),
        setup = function(row)
            row.icon = UI.Icon(row, 24)
            row.icon:SetPoint("LEFT", 8, 0)
            row.right = UI.Text(row, 13, "text", "RIGHT")
            row.right:SetPoint("RIGHT", -10, 0)
            row.right:SetWidth(UI.Size(13) * 8)
            row.name = UI.Text(row, 14, "text")
            row.name:SetPoint("TOPLEFT", 42, -2)
            row.name:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
            row.sub = UI.Text(row, 12, "muted")
            row.sub:SetPoint("BOTTOMLEFT", 42, 3)
            row.sub:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
        end,
        update = function(row, it)
            if it.resist then
                local r = it.resist
                row.icon:SetIcon("Interface\\Icons\\" .. SCHOOL_ICON[r.school])
                row.name:SetText(string.format(L["%s resistance"], SCHOOL[r.school]))
                UI.FitBits(row.sub, L["Resist gear"] .. "  ·  " .. L["your total, from the game"])
                local ok = r.have >= r.target
                row.right:SetText(FT.C(ok and "up" or "down", string.format("%d / %d", r.have, r.target)))
                return
            end
            row.icon:SetItem(it.id)
            row.name:SetText(FT.ItemText(it.id))
            row.sub.fitText = nil
            row.sub:SetText(KIND[it.kind] or "")
            local ok = it.have >= it.need
            row.right:SetText(FT.C(ok and "up" or "down", string.format(L["%d of %d"], math.min(it.have, 99), it.need)))
        end,
        onEnter = function(row, it)
            if it.id then
                GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetItemByID, GameTooltip, it.id)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(string.format(L["Bring %d for a raid night. In your bags: %d."], it.need, it.have), 0.92, 0.9, 0.85, true)
                GameTooltip:Show()
            end
        end,
    })
    f.list:SetPoint("TOPLEFT", f.mineTitle, "BOTTOMLEFT", -6, -10)
    f.list:SetPoint("BOTTOMRIGHT", f.mine, "BOTTOMRIGHT", -8, UI.RowH(44))
    f.foot = UI.Text(f.mine, 12, "dim")
    f.foot:SetPoint("BOTTOMLEFT", 14, 12)
    f.foot:SetPoint("RIGHT", -14, 0)
    if f.foot.SetWordWrap then f.foot:SetWordWrap(true) end
    f.foot:SetHeight(UI.RowH(28))
    f.foot:SetJustifyV("BOTTOM")

    -- everyone's (officers)
    f.all = UI.Panel(f, "bg1", "line")
    f.allTitle = UI.Title(f.all, 15, "text")
    f.allTitle:SetPoint("TOPLEFT", 14, -12)
    f.allTitle:SetText(L["Everyone's prep"])
    -- the raid's resistance
    f.resLabel = UI.Text(f.all, 12, "muted")
    f.resLabel:SetPoint("TOPLEFT", f.allTitle, "BOTTOMLEFT", 0, -12)
    local opts = { { "none", L["No resistance"] } }
    for _, s in ipairs(FT.PREP.schools) do opts[#opts + 1] = { s, SCHOOL[s] } end
    f.school = UI.Dropdown(f.all, 130, opts)
    f.school:SetPoint("TOPLEFT", f.resLabel, "BOTTOMLEFT", 0, -6)
    f.target = UI.Input(f.all, 70, 24, L["target"])
    f.target:SetPoint("LEFT", f.school, "RIGHT", 8, 0)
    f.save = UI.Button(f.all, L["Save and share"], nil, 24, "primary", function()
        local v = f.school.value
        FT.Prep.SetResist(f.key, v ~= "none" and v or nil, tonumber(f.target:GetText() or ""))
        Prep.Show(f, lead)
    end)
    f.save:FitText(28)
    f.save:SetPoint("LEFT", f.target, "RIGHT", 8, 0)
    f.board = UI.List(f.all, {
        rowHeight = UI.RowH(42) + 2 * (tonumber(FT.S and FT.S.textSize) or 0),
        setup = function(row)
            row.right = UI.Text(row, 13, "text", "RIGHT")
            row.right:SetPoint("RIGHT", -10, 0)
            row.right:SetWidth(UI.Size(13) * 6)
            row.name = UI.Text(row, 14, "text")
            row.name:SetPoint("TOPLEFT", 10, -2)
            row.name:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
            row.sub = UI.Text(row, 12, "muted")
            row.sub:SetPoint("BOTTOMLEFT", 10, 3)
            row.sub:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
        end,
        update = function(row, b)
            row.name:SetText(Lab.Who(b.name))
            local r = b.r
            if not r then
                row.right:SetText(FT.C("dim", L["no word"]))
                row.sub:SetText(FT.C("dim", L["Their copy hasn't said yet (offline, or an old GHCLabs)."]))
                return
            end
            local ok = r.done >= r.total
            row.right:SetText(FT.C(ok and "up" or "down", string.format(L["%d of %d"], r.done, r.total)))
            local miss = {}
            for i, m in ipairs(r.missing or {}) do
                if i <= 3 then miss[#miss + 1] = FT.ItemText(m[1]) .. FT.C("dim", " x" .. m[2]) end
            end
            local t = ok and FT.C("dim", L["Ready."]) or (L["Missing:"] .. " " .. table.concat(miss, ", ") .. ((#(r.missing or {}) > 3) and FT.C("dim", " +" .. (#r.missing - 3)) or ""))
            if r.resist then t = t .. FT.C("dim", "  ·  " .. string.format(L["resist %d"], r.resist)) end
            UI.FitBits(row.sub, t)
        end,
        onEnter = function(row, b) Lab.PlayerTip(row, b.name) end,
    })
    f.board:SetPoint("TOPLEFT", f.school, "BOTTOMLEFT", -6, -14)
    f.board:SetPoint("BOTTOMRIGHT", f.all, "BOTTOMRIGHT", -8, 8)
    f.board:SetEmptyText(L["Nobody yet."])

    UI.OnSize(f, function(_, w, h)
        local officer = Lab.Officer()
        local mw = officer and math.floor((w - GAP) * 0.48) or w
        f.mine:ClearAllPoints()
        f.mine:SetPoint("TOPLEFT")
        f.mine:SetSize(mw, h)
        f.all:ClearAllPoints()
        f.all:SetPoint("TOPLEFT", mw + GAP, 0)
        f.all:SetSize(w - mw - GAP, h)
        f.all:SetShown(officer)
    end)
    return f
end

local DAYS = { L["Sunday"], L["Monday"], L["Tuesday"], L["Wednesday"], L["Thursday"], L["Friday"], L["Saturday"] }

function Prep.Show(f, lead)
    local key, t = FT.Prep.NextKey()
    key = key or "bd"
    f.key = key
    local info = D.raidInfo[key] or FT.Sample.raidInfo[key]
    if t then
        local d = date("*t", t)
        lead:SetText(string.format(L["For the next raid, %s on %s: it ticks itself off from your bags."], info.name, DAYS[d.wday]))
    else
        lead:SetText(string.format(L["No raid time yet (an officer sets it on Home). Your list for %s, ticked off from your bags."], info.name))
    end
    local m = FT.Prep.Mine(key)
    local rows = {}
    if m.resist then rows[#rows + 1] = { resist = m.resist } end
    for _, it in ipairs(m.items) do rows[#rows + 1] = it end
    f.mineTitle:SetText(string.format(L["Your list: %d of %d ready"], m.done, m.total))
    f.list:SetItems(rows)
    local spec = FT.Team.SpecName(FT.Team.MySpec()) or "?"
    f.foot:SetText(string.format(L["For %s (pick your own spec under BiS to change it). Consumables from Wolf's pre-raid study; officers set the raid's resistance."], spec))
    -- officers
    local officer = Lab.Officer()
    f.all:SetShown(officer)
    local w, h = f:GetWidth(), f:GetHeight()
    if w and w > 0 then
        local mw = officer and math.floor((w - GAP) * 0.48) or w
        f.mine:SetSize(mw, h)
        f.all:ClearAllPoints()
        f.all:SetPoint("TOPLEFT", mw + GAP, 0)
        f.all:SetSize(w - mw - GAP, h)
    end
    if officer then
        local st = FT.Prep.Settings(key)
        f.resLabel:SetText(string.format(L["%s's resistance (resist gear and protection potions)"], info.name))
        f.school:SetValue(st.school or "none")
        f.target:SetText(st.target and tostring(st.target) or "")
        f.board:SetItems((FT.Prep.Board()))
    end
end

---------------------------------------------------------------------------
-- This week (officers)
---------------------------------------------------------------------------
local Wk = {}
FT.RaidersWeek = Wk

function Wk.Build(p, lead)
    local f = UI.Panel(p, "bg1", "line")
    f:SetPoint("TOPLEFT", lead, "BOTTOMLEFT", -2, -14)
    f:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    f.list = UI.List(f, {
        rowHeight = UI.RowH(44) + 2 * (tonumber(FT.S and FT.S.textSize) or 0),
        setup = function(row)
            row.fix = UI.Button(row, "", nil, 24, "default", function(self)
                local d = row.data
                if d and d.fix then d.fix[2](); FT.Show("week") end
            end)
            row.fix:SetPoint("RIGHT", -10, 0)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("TOPLEFT", 12, -3)
            row.text:SetPoint("RIGHT", row.fix, "LEFT", -10, 0)
            row.sub = UI.Text(row, 12, "muted")
            row.sub:SetPoint("BOTTOMLEFT", 12, 4)
            row.sub:SetPoint("RIGHT", row.fix, "LEFT", -10, 0)
            row.head = UI.Text(row, 12, "accent")
            row.head:SetPoint("BOTTOMLEFT", 12, 6)
            row.head:SetPoint("RIGHT", -12, 0)
        end,
        update = function(row, r)
            row.data = r
            local head = r.head ~= nil
            row.head:SetShown(head)
            row.text:SetShown(not head)
            row.sub:SetShown(not head)
            row.fix:SetShown(not head and r.fix ~= nil)
            if head then row.head:SetText(string.upper(r.head)) return end
            if r.fix then row.fix:SetLabel(r.fix[1]); row.fix:FitText(24) end
            UI.FitBits(row.text, r.text or "")
            UI.FitBits(row.sub, r.sub or "")
        end,
    })
    f.list:SetPoint("TOPLEFT", 6, -6)
    f.list:SetPoint("BOTTOMRIGHT", -6, 6)
    return f
end

function Wk.Show(f, lead)
    lead:SetText(L["This raid week on one page: what needs you, who came, who's ready, and who needs to update."])
    f.list:SetItems(FT.Week.Rows())
end

---------------------------------------------------------------------------
-- Leaderboard (a mock with made-up parses for now): the best damage and healing parses, per raid, overall or
-- for one boss
---------------------------------------------------------------------------
local Lb = {}
FT.RaidersBoard = Lb

local function Board(parent, title)
    local f = UI.Panel(parent, "bg1", "line")
    f.title = UI.Title(f, 15, "text")
    f.title:SetPoint("TOPLEFT", 14, -12)
    f.title:SetText(title)
    f.cols = UI.Text(f, 11, "dim", "RIGHT")
    f.cols:SetPoint("TOPRIGHT", -16, -16)
    f.list = UI.List(f, {
        rowHeight = UI.RowH(40) + 2 * (tonumber(FT.S and FT.S.textSize) or 0),
        setup = function(row)
            row.num = UI.Text(row, 14, "muted")
            row.num:SetPoint("LEFT", 8, 0)
            row.num:SetWidth(24)
            row.amount = UI.Text(row, 12, "muted", "RIGHT")
            row.amount:SetPoint("RIGHT", -8, 0)
            row.amount:SetWidth(UI.Size(12) * 6)
            row.avg = UI.Text(row, 14, "text", "RIGHT")
            row.avg:SetPoint("RIGHT", row.amount, "LEFT", -6, 0)
            row.avg:SetWidth(UI.Size(14) * 3)
            row.parse = UI.Title(row, 20, "text", "RIGHT")
            row.parse:SetPoint("RIGHT", row.avg, "LEFT", -6, 0)
            row.parse:SetWidth(UI.Size(20) * 2.4)
            row.name = UI.Text(row, 14, "text")
            row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 36, -2)
            row.name:SetPoint("RIGHT", row.parse, "LEFT", -8, 0)
            row.sub = UI.Text(row, 12, "muted")
            row.sub:SetPoint("BOTTOMLEFT", 36, 3)
            row.sub:SetPoint("RIGHT", row.parse, "LEFT", -8, 0)
        end,
        update = function(row, r, idx)
            row.num:SetText(idx <= 3 and FT.C("accent", tostring(idx)) or tostring(idx))
            row.name:SetText(Lab.Who(r.name) .. (r.name == D.me and FT.C("dim", " " .. L["(you)"]) or ""))
            UI.FitBits(row.sub, (r.spec ~= "" and r.spec or "") .. (r.boss and ("  ·  " .. string.format(L["best on %s"], r.boss)) or ""))
            row.parse:SetText(FT.Board.Text(r.parse))
            row.avg:SetText(FT.Board.Text(r.avg))
            row.amount:SetText(FT.C("muted", tostring(r.amount)))
        end,
        onEnter = function(row, r)
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            GameTooltip:AddLine(Lab.Who(r.name))
            GameTooltip:AddLine(r.real and L["Guild parses: against the guild's best on each boss."] or L["Made-up parses: how the leaderboard will look."], 0.75, 0.78, 0.82, true)
            GameTooltip:AddLine(" ")
            for _, x in ipairs(r.parses) do
                GameTooltip:AddDoubleLine(x.boss, FT.Board.Text(x.parse) .. FT.C("dim", "  " .. x.amount), 0.87, 0.75, 0.42, 1, 1, 1)
            end
            GameTooltip:Show()
        end,
    })
    f.list:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", -6, -10)
    f.list:SetPoint("BOTTOMRIGHT", -8, 8)
    return f
end

function Lb.Build(p, lead)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", lead, "BOTTOMLEFT", -2, -14)
    f:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    f.raid = "bd"
    local opts = {}
    for _, key in ipairs(D.raidOrder) do opts[#opts + 1] = { key, FT.Sample.raidInfo[key].name } end
    f.raidSeg = UI.Segmented(f, opts, function(v) f.raid = v; f.boss = nil; Lb.Show(f, lead) end, 24)
    f.raidSeg:SetPoint("TOPLEFT")
    f.bossDD = UI.Dropdown(f, 240, {}, function(v) f.boss = (v ~= "all") and v or nil; Lb.Show(f, lead) end)
    f.bossDD:SetPoint("LEFT", f.raidSeg, "RIGHT", 12, 0)
    f.sample = Lab.SampleTag(f)
    f.sample:SetPoint("TOPRIGHT", 0, -2)
    f.sample:SetScript("OnEnter", function(self) UI.TipText(self, L["Made-up parses"], L["How the leaderboard will look. The real parses come from Warcraft Logs once it ranks Forever's raids."]) end)
    f.dps = Board(f, L["Damage"])
    f.hps = Board(f, L["Healing"])
    UI.OnSize(f, function(_, w, h)
        local cw = math.floor((w - GAP) / 2)
        local top = UI.RowH(24) + 12
        f.dps:ClearAllPoints(); f.dps:SetPoint("TOPLEFT", 0, -top); f.dps:SetSize(cw, h - top)
        f.hps:ClearAllPoints(); f.hps:SetPoint("TOPLEFT", cw + GAP, -top); f.hps:SetSize(w - cw - GAP, h - top)
    end)
    return f
end

-- this week's highlights, on the lead line: something new every week
function Lb.Highlights()
    local bits = {}
    local bestPrep, bestPrepN, mostRaids, mostN
    for n, p in pairs(D.players or {}) do
        local st = FT.Memory.Standing(n)
        if st.prepN and st.prepN > 0 and (not bestPrepN or st.prep > bestPrepN) then bestPrep, bestPrepN = n, st.prep end
        if (p.att or 0) > 0 and (not mostN or p.att > mostN) then mostRaids, mostN = n, p.att end
    end
    if bestPrep then bits[#bits + 1] = L["Most prepared:"] .. " " .. Lab.Who(bestPrep) end
    if mostRaids then bits[#bits + 1] = string.format(L["Most raids: %s (%d)"], Lab.Who(mostRaids), mostN) end
    local up
    for _, u in ipairs(FT.db and FT.db.ups or {}) do
        if time() - (u.t or 0) < 7 * 86400 and (not up or u.up > up.up) then up = u end
    end
    if up then bits[#bits + 1] = string.format(L["Biggest upgrade: %s (+%d%%)"], Lab.Who(up.who), up.up) end
    return #bits > 0 and (FT.C("accent", L["This week"]) .. "  ·  " .. table.concat(bits, "  ·  ")) or nil
end

function Lb.Show(f, lead)
    local real = FT.Memory.HasPerf(f.raid)
    UI.FitBits(lead, Lb.Highlights() or (real and L["Guild parses: 100 is the guild's best on that boss."]
        or L["No kills here yet: these parses are made up."]))
    f.raidSeg:SetValue(f.raid)
    local info = D.raidInfo[f.raid]
    local bopts = { { "all", L["Every boss"] } }
    for _, b in ipairs(info and info.bosses or {}) do bopts[#bopts + 1] = { b[1], b[1] } end
    f.bossDD:SetOptions(bopts)
    f.bossDD:SetValue(f.boss or "all")
    f.sample:SetShown(not real)
    for _, b in ipairs({ { f.dps, "dps", L["best  ·  avg  ·  dps"] }, { f.hps, "hps", L["best  ·  avg  ·  hps"] } }) do
        b[1].cols:SetText(b[3])
        b[1].list:SetEmptyText(L["Nobody to rank yet."])
        b[1].list:SetItems(FT.Board.Rows(f.raid, b[2], f.boss))
    end
end

---------------------------------------------------------------------------
-- Prep and Leaderboard: tabs of their own
---------------------------------------------------------------------------
local function TabPage(key, title, view)
    local P = {}
    FT.Pages[key] = P
    function P.Build(p)
        P.title = UI.Title(p, 20, "text")
        P.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
        P.title:SetText(title)
        P.lead = UI.Text(p, 13, "muted")
        P.lead:SetPoint("TOPLEFT", P.title, "BOTTOMLEFT", 0, -8)
        P.lead:SetPoint("RIGHT", -PAD, 0)
        P.f = view.Build(p, P.lead)
    end
    function P.Show() view.Show(P.f, P.lead) end
    return P
end
local prepPage = TabPage("prep", L["Raid prep"], FT.RaidersPrep)
TabPage("board", L["Leaderboard"], FT.RaidersBoard)
FT.On("FT_READY_CHANGED", function() if prepPage.f and prepPage.f:IsVisible() then prepPage.Show() end end)
