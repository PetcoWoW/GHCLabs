-- GHCLabs: Me, the first thing a raider sees, answering "where do I stand?": your spec (picked, then locked in),
-- your points and what each part is made of, what to bring, the next raid and your group, your talents against
-- the sims' build, and the last raid. (The page key stays "home".)
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D, Lab = FT.Data, FT.Lab

local P = {}
FT.Pages.home = P

local PAD, GAP = 14, 12
local DAYS = { L["Sunday"], L["Monday"], L["Tuesday"], L["Wednesday"], L["Thursday"], L["Friday"], L["Saturday"] }
local SHORT_DAYS = { L["Sun"], L["Mon"], L["Tue"], L["Wed"], L["Thu"], L["Fri"], L["Sat"] }
local RAIDS = { { "Barrow Deeps", 10 }, { "Hyjal Summit", 20 }, { "Onyxia's Lair", 40 } }

local function Clock(h, m)
    local ampm = h < 12 and "am" or "pm"
    local hh = h % 12
    if hh == 0 then hh = 12 end
    return string.format("%d:%02d %s", hh, m, ampm)
end

local function Until(t)
    local s = t - FT.Time()
    if s <= 0 then
        local ago = math.floor(-s / 60)
        return ago < 2 and L["starting now"] or string.format(L["started %d min ago"], ago)
    end
    local d, h, m = math.floor(s / 86400), math.floor((s % 86400) / 3600), math.floor((s % 3600) / 60)
    if d > 0 then return string.format(L["in %d d %d h"], d, h) end
    if h > 0 then return string.format(L["in %d h %d min"], h, m) end
    return string.format(L["in %d min"], m)
end

local function Card(p, title, parch)
    -- (Update 4) Cozy classic: your standing is written on parchment
    if parch and UI.Parch() then
        local c = CreateFrame("Frame", nil, p)
        UI.Parchment(c)
        c.inked = true
        c.title = UI.Title(c, 14, "inkHead")
        c.title:SetShadowOffset(0, 0)
        c.title:SetPoint("TOPLEFT", 16, -12)
        c.title:SetText(title)
        return c
    end
    local c = UI.Panel(p, "bg1", "line")
    c.title = UI.Text(c, 11, "muted")
    c.title:SetPoint("TOPLEFT", 16, -14)
    c.title:SetText(string.upper(title))
    return c
end

-- on parchment: ink in place of the usual colours (green, red, gold and grey read badly on paper)
local INK_OF = { up = "inkUp", down = "inkDown", muted = "inkSoft", dim = "inkSoft", gold = "inkHead", accent = "inkHead", text = "ink" }
local function InkCol(c, col) return (c and c.inked and INK_OF[col]) or col end
-- text on a card: ink on parchment, else as it was
local function CardText(c, size, col, justify, style)
    if c.inked then return UI.Ink(c, size, InkCol(c, col), justify, style) end
    return UI.Text(c, size, col, justify)
end

local function Line(card, size, color, anchor, dy)
    local t = UI.Text(card, size, color)
    t:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, dy or -8)
    t:SetPoint("RIGHT", card, "RIGHT", -16, 0)
    return t
end

---------------------------------------------------------------------------
-- Officers: set the raid times
---------------------------------------------------------------------------
local editor
local function OpenEditor()
    if not editor then
        local e = CreateFrame("Frame", "GHCLabsTimes", UIParent, UI.EdgeTemplate())
        e:SetSize(470, 286)
        e:SetPoint("CENTER", 0, 80)
        e:SetFrameStrata("DIALOG")
        e:EnableMouse(true)
        UI.Skin(e, "popup", "bg1")
        table.insert(UISpecialFrames, "GHCLabsTimes")
        e.title = UI.Text(e, 15, "accent")
        e.title:SetPoint("TOPLEFT", 18, -16)
        e.title:SetText(L["Set raid times"])
        local x = UI.CloseButton(e, function() e:Hide() end, 26)
        x:SetPoint("TOPRIGHT", -4, -4)
        e.hint = UI.Text(e, 12, "muted")
        e.hint:SetPoint("TOPLEFT", e.title, "BOTTOMLEFT", 0, -6)
        e.hint:SetPoint("RIGHT", -18, 0)
        e.hint:SetText(L["In your own time. Everyone sees it in theirs."])

        e.dayLabel = UI.Text(e, 12, "text")
        e.dayLabel:SetPoint("TOPLEFT", e.hint, "BOTTOMLEFT", 0, -16)
        e.dayLabel:SetText(L["Days"])
        e.days = {}
        local prev
        for i = 1, 7 do
            local d = (i % 7) + 1 -- Monday first
            local c = UI.Check(e, SHORT_DAYS[d])
            c.wday = d
            if prev then c:SetPoint("LEFT", prev, "RIGHT", 10, 0) else c:SetPoint("TOPLEFT", e.dayLabel, "BOTTOMLEFT", 0, -8) end
            prev = c
            e.days[#e.days + 1] = c
        end

        e.timeLabel = UI.Text(e, 12, "text")
        e.timeLabel:SetPoint("TOPLEFT", e.days[1], "BOTTOMLEFT", 0, -16)
        e.timeLabel:SetText(L["Start"])
        local hours, mins = {}, {}
        for h = 1, 12 do hours[#hours + 1] = { h, tostring(h) } end
        for _, m in ipairs({ 0, 15, 30, 45 }) do mins[#mins + 1] = { m, string.format(":%02d", m) } end
        e.hour = UI.Dropdown(e, 64, hours)
        e.hour:SetPoint("TOPLEFT", e.timeLabel, "BOTTOMLEFT", 0, -8)
        e.min = UI.Dropdown(e, 64, mins)
        e.min:SetPoint("LEFT", e.hour, "RIGHT", 6, 0)
        e.ampm = UI.Segmented(e, { { "am", "am" }, { "pm", "pm" } }, nil, 24)
        e.ampm:SetPoint("LEFT", e.min, "RIGHT", 8, 0)

        e.raidLabel = UI.Text(e, 12, "text")
        e.raidLabel:SetPoint("LEFT", e.timeLabel, "LEFT", 250, 0)
        e.raidLabel:SetText(L["Raid"])
        local ropts = {}
        for i, r in ipairs(RAIDS) do ropts[i] = { i, r[1] .. " (" .. r[2] .. ")" } end
        e.raid = UI.Dropdown(e, 190, ropts)
        e.raid:SetPoint("TOPLEFT", e.raidLabel, "BOTTOMLEFT", 0, -8)

        e.save = UI.Button(e, L["Save and share"], nil, 26, "primary", function()
            local days = {}
            for _, c in ipairs(e.days) do if c.checked then days[#days + 1] = c.wday end end
            local h = (e.hour.value or 7) % 12 + ((e.ampm.value == "pm") and 12 or 0)
            local r = RAIDS[e.raid.value or 1]
            if FT.Share.SetSchedule(days, h, e.min.value or 0, r[1], r[2]) then
                FT.Print(#days > 0 and L["raid times saved and sent to the guild."] or L["raid times cleared."])
            end
            e:Hide()
        end)
        e.save:FitText(30)
        e.save:SetPoint("BOTTOMRIGHT", -18, 16)
        e.cancel = UI.Button(e, L["Cancel"], nil, 26, "default", function() e:Hide() end)
        e.cancel:FitText(30)
        e.cancel:SetPoint("RIGHT", e.save, "LEFT", -8, 0)
        editor = e
    end
    -- what's set now
    local sc = FT.Share.Schedule()
    local on, h, m = {}, 19, 0
    for _, slot in ipairs(sc and sc.slots or {}) do
        local wd, hh, mm = FT.Share.ToLocal(slot)
        on[wd] = true
        h, m = hh, mm
    end
    for _, c in ipairs(editor.days) do c:SetChecked(on[c.wday] or false) end
    local h12 = h % 12
    editor.hour:SetValue(h12 == 0 and 12 or h12)
    editor.min:SetValue(m - m % 15)
    editor.ampm:SetValue(h < 12 and "am" or "pm")
    local ri = 1
    for i, r in ipairs(RAIDS) do if sc and sc.raid == r[1] then ri = i end end
    editor.raid:SetValue(ri)
    editor:Show()
end
P.OpenEditor = OpenEditor

---------------------------------------------------------------------------
-- The page: your spot and the next raid on top, what to bring and the last raid under them
---------------------------------------------------------------------------
local function Greeting()
    local h = tonumber(date("%H")) or 12
    if h < 12 then return L["Good morning"] end
    if h < 18 then return L["Good afternoon"] end
    return L["Good evening"]
end
local function TS() return tonumber(FT.S and FT.S.textSize) or 0 end

-- your spot when you walked into each raid, so Me can say what changed since ("Up 2 spots")
local function Spot()
    local pl = D.players[D.me] or {}
    if not FT.Feature("lines") then return FT.Factors.Mine(D.me).total, "points" end
    return Lab.Place(D.me), pl.role
end
local function Snapshot()
    if not (FT.db and IsInRaid and IsInRaid()) then return end
    local _, kind = GetInstanceInfo()
    if kind ~= "raid" then return end
    FT.Team.Sync()
    local day = date("%Y-%m-%d")
    local s = FT.db.spot or {}
    if s.day == day then return end
    local place, role = Spot()
    if place == 0 and role ~= "points" then return end
    FT.db.spot = { day = day, place = place, role = role }
end
FT.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(3, Snapshot) end)
FT.On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(3, Snapshot) end)
P.Snapshot = Snapshot

-- what changed since you walked into the last raid: words and a colour
function P.Change()
    local place, role = Spot()
    local s = FT.db and FT.db.spot
    -- your last item from a raid, if it was in line
    local won
    local drops = FT.Loot.Drops()
    for i = #drops, 1, -1 do
        local d = drops[i]
        if d.kind == "raid" and d.winner == D.me then
            if Lab.StarOf(d.itemID) == "GOLD" and s and date("%Y-%m-%d", d.time) >= s.day then won = d end
            break
        end
    end
    if role == "points" then
        if won then return string.format(L["You won %s. Your wait starts again."], FT.LinkText(won.link) or FT.ItemText(won.itemID)), "gold" end
        if not (s and s.place and s.role == role) then return L["Your first raid sets where you started."], "dim" end
        local d = place - s.place
        if d > 0 then return string.format(L["Up %d points since last raid."], d), "up" end
        if d < 0 then return string.format(L["Down %d points since last raid."], -d), "down" end
        return L["Same as last raid."], "muted"
    end
    if won then return string.format(L["You won %s: back of the line."], FT.LinkText(won.link) or FT.ItemText(won.itemID)), "gold" end
    if not (s and s.place and place > 0 and s.role == role) then return L["Your first raid sets where you started."], "dim" end
    local d = s.place - place
    if d > 0 then return string.format(d == 1 and L["Up %d spot since last raid."] or L["Up %d spots since last raid."], d), "up" end
    if d < 0 then return string.format(L["Down %d since last raid."], -d), "down" end
    return L["Same spot as last raid: you kept it."], "muted"
end

-- a bar of a grade out of 10
local function Bar(parent, inked)
    local b = CreateFrame("Frame", nil, parent)
    b.ink = true
    b:SetHeight(8)
    b.bg = inked and UI.Tex(b, "BACKGROUND", "ink", 0.12) or UI.Tex(b, "BACKGROUND", "bg2", 1)
    b.bg:SetAllPoints()
    b.fill = UI.Tex(b, "ARTWORK", "accent", 0.9)
    b.fill:SetPoint("TOPLEFT")
    b.fill:SetPoint("BOTTOMLEFT")
    function b:SetValue(v, col)
        local w = math.max(1, (self:GetWidth() or 100) * math.max(0, math.min(1, (v or 0) / 10)))
        self.fill:SetWidth(w)
        -- (Update 4) pen hatching on parchment
        if inked then UI.Hatch(self.fill, INK_OF[col or "accent"] or "inkHead", 1)
        else self.fill:SetColorTexture(UI.RGB(col or "accent")) end
    end
    return b
end

-- the four parts of your points that are about you
local FACTORS = { { "wait", L["Waiting"] }, { "att", L["Attendance"] }, { "prep", L["Prep"] }, { "parse", L["Parses"] } }

function P.Build(p)
    P.hello = UI.Title(p, 20, "text")
    P.hello:SetPoint("TOPLEFT", PAD + 4, -PAD - 2)
    P.tonight = UI.Button(p, "", nil, 24, "primary", function() FT.Show("history") end)
    P.tonight:SetPoint("LEFT", P.hello, "RIGHT", 18, 0)
    P.tonight:Hide()

    -- your spec: pick it, then lock it in (an officer unlocks it)
    P.lock = UI.Button(p, L["Lock in"], nil, 26, "primary", function()
        if FT.Team.LockSpec() then FT.Print(string.format(L["%s locked in. An officer can unlock it if you change."], FT.Team.SpecName(FT.Team.MySpec()) or "")) end
        P.Show()
    end)
    P.lock:FitText(28)
    P.lock:SetPoint("TOPRIGHT", -PAD, -PAD)
    P.spec = UI.Dropdown(p, 190, {}, function(v)
        FT.Team.SetMySpec(v)
        P.Show()
    end)
    P.spec:SetPoint("RIGHT", P.lock, "LEFT", -8, 0)
    P.specNote = UI.Text(p, 12, "muted", "RIGHT")
    P.specNote:SetPoint("RIGHT", P.spec, "LEFT", -10, 0)

    P.place = Card(p, L["Your points"], true)
    P.raid = Card(p, L["Next raid"])
    P.bring = Card(p, L["Bring"])
    P.talents = Card(p, L["Talents"])
    P.last = Card(p, L["Last raid"])
    P.calls = Card(p, L["Your last calls"])
    P.foot = UI.Text(p, 12, "dim")
    P.foot:SetPoint("BOTTOMLEFT", PAD + 4, PAD)
    P.foot:SetPoint("RIGHT", -PAD, 0)
    P.people = CreateFrame("Frame", nil, p) -- (kept for the tests)

    -- two columns: you (points, bring) on the left, the raid (next, talents, last) on the right; heights follow
    -- what's in them, the last card in each column takes what's left
    UI.OnSize(p, function(_, w, h)
        local lw = math.floor((w - PAD * 2 - GAP) * 0.56)
        local rw = w - PAD * 2 - GAP - lw
        local top = PAD + UI.RowH(42)
        local bottom = PAD + UI.RowH(26)
        local m0 = FT.Factors and FT.Factors.Mine(D.me)
        local ph = UI.RowH(40) + UI.Size(40) + 12 + 22 + 4 * (UI.RowH(22) + 4) + 14 + ((m0 and not m0.regular) and (UI.Size(13) + 10) or 0)
        local rh, th = UI.RowH(152), UI.RowH(118)
        -- bring: as tall as its items (two to a row)
        local m = FT.Prep and FT.Prep.Mine()
        local brows = math.max(1, math.ceil(#(m and m.items or {}) / 2))
        local bh = UI.RowH(40) + brows * (UI.RowH(26) + 4) + 8
        P.place:ClearAllPoints(); P.place:SetPoint("TOPLEFT", PAD, -top); P.place:SetSize(lw, ph)
        P.bring:ClearAllPoints(); P.bring:SetPoint("TOPLEFT", P.place, "BOTTOMLEFT", 0, -GAP); P.bring:SetSize(lw, bh)
        P.calls:ClearAllPoints(); P.calls:SetPoint("TOPLEFT", P.bring, "BOTTOMLEFT", 0, -GAP)
        local ch = h - top - bottom - ph - bh - GAP * 2
        P.calls:SetSize(lw, math.max(10, ch))
        P.calls:SetShown(ch >= UI.RowH(64))
        P.raid:ClearAllPoints(); P.raid:SetPoint("TOPLEFT", PAD + lw + GAP, -top); P.raid:SetSize(rw, rh)
        P.talents:ClearAllPoints(); P.talents:SetPoint("TOPLEFT", P.raid, "BOTTOMLEFT", 0, -GAP); P.talents:SetSize(rw, th)
        P.last:ClearAllPoints(); P.last:SetPoint("TOPLEFT", P.talents, "BOTTOMLEFT", 0, -GAP); P.last:SetPoint("BOTTOMRIGHT", P.talents, "BOTTOMRIGHT", 0, -(h - top - bottom - rh - th - GAP))
        if P.raid.when and P.raid:IsVisible() then P.Show() end
    end)

    -- your points: the total, then each part with a bar and what it's made of
    local c = P.place
    c.sample = Lab.SampleTag(c)
    c.sample:SetPoint("TOPRIGHT", -12, -10)
    c.big = c.inked and UI.Ink(c, 40, "ink", nil, "bold") or UI.Title(c, 40, "accent")
    c.big:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -8)
    c.of = CardText(c, 15, "text")
    c.of:SetPoint("BOTTOMLEFT", c.big, "BOTTOMRIGHT", 10, 6)
    c.of:SetPoint("RIGHT", -16, 0)
    c.tip = CreateFrame("Frame", nil, c)
    c.tip:SetAllPoints(c.big)
    c.tip:EnableMouse(true)
    c.tip:SetScript("OnEnter", function(self)
        if FT.Feature("lines") then UI.TipText(self, L["Your spot"], L["An epic goes to whoever near the front of the line gains most from it. The winner goes to the back, and everyone behind moves up."])
        else UI.TipText(self, L["Your next epic"], L["It fills as you wait, show up and come ready. When an epic drops, the rest comes from how much it helps you. Winning one empties the wait."]) end
    end)
    c.tip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- (v1.7) the meter toward your next epic: what you bring to every epic, before the item itself
    c.meter = Bar(c, c.inked)
    c.meter:SetHeight(12)
    c.meter:SetPoint("TOPLEFT", c.big, "BOTTOMLEFT", 0, -10)
    c.meter:SetPoint("RIGHT", c, "RIGHT", -16, 0)
    c.rows = {}
    local prev = c.meter
    for i, f in ipairs(FACTORS) do
        local r = CreateFrame("Frame", nil, c)
        r:SetHeight(UI.RowH(22))
        r:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -12 or -4)
        r:SetPoint("RIGHT", c, "RIGHT", -16, 0)
        r.inked = c.inked
        r.name = CardText(r, 13, "text")
        r.name:SetPoint("LEFT")
        r.name:SetWidth(UI.Size(13) * 6.5)
        r.name:SetText(f[2])
        r.val = CardText(r, 13, "accent", "RIGHT", "bold")
        r.val:SetPoint("LEFT", r.name, "RIGHT", 0, 0)
        r.val:SetWidth(UI.Size(13) * 2.4)
        r.bar = Bar(r, c.inked)
        r.bar:SetPoint("LEFT", r.val, "RIGHT", 10, 0)
        r.bar:SetWidth(UI.Size(13) * 9)
        r.note = CardText(r, 12, "muted", nil, "italic")
        r.note:SetPoint("LEFT", r.bar, "RIGHT", 12, 0)
        r.note:SetPoint("RIGHT")
        -- (v1.11) the Gear row opens your gear points: what each slot and enchant adds
        r:EnableMouse(true)
        r:SetScript("OnMouseUp", function(self) if self.key == "geared" and FT.Pages.bis and FT.Pages.bis.OpenGearPoints then FT.Pages.bis.OpenGearPoints() end end)
        r:SetScript("OnEnter", function(self) if self.key == "geared" then UI.TipText(self, L["Gear and enchants"], L["Click to see what each of your slots and enchants adds."]) end end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        c.rows[i] = r
        prev = r
    end
    -- (the change since last raid and the regulars line; "why" keeps its name for the tests)
    c.why = CardText(c, 13, "text")
    c.why:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -10)
    c.why:SetPoint("RIGHT", -16, 0)
    -- the first time: pick your spec
    c.prompt = CardText(c, 14, "text")
    c.prompt:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -12)
    c.prompt:SetPoint("RIGHT", -16, 0)

    -- next raid
    c = P.raid
    c.when = UI.Title(c, 20, "text")
    c.when:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -8)
    c.when:SetPoint("RIGHT", -16, 0)
    c.what = Line(c, 14, "text", c.when, -6)
    c.roster = Line(c, 14, "text", c.what, -6)
    -- (v1.11) what's left before your first raid: spec locked, gear seen, enchants, up to date
    c.ready = Line(c, 13, "text", c.roster, -8)
    c.set = UI.Button(c, L["Set raid times"], nil, 24, "default", OpenEditor)
    c.set:FitText(28)
    c.set:SetPoint("TOPRIGHT", -12, -10)

    -- what to bring: every item, with what you have
    c = P.bring
    c.big = UI.Text(c, 13, "text")
    c.big:SetPoint("LEFT", c.title, "RIGHT", 10, 0)
    c.hit = UI.Text(c, 13, "text", "RIGHT")
    c.hit:SetPoint("TOPRIGHT", -16, -12)
    c.hit:SetPoint("LEFT", c.big, "RIGHT", 10, 0)
    c.missing = UI.Text(c, 12, "muted") -- (kept for the tests)
    c.missing:Hide()
    c.tiles = {}
    for i = 1, 12 do
        local t = CreateFrame("Button", nil, c)
        t:SetHeight(UI.RowH(26))
        t.icon = UI.Icon(t, 20)
        t.icon:SetPoint("LEFT")
        t.icon.ink = true
        t.count = UI.Text(t, 13, "text", "RIGHT")
        t.count:SetPoint("RIGHT", -4, 0)
        t.count:SetWidth(UI.Size(13) * 3.4)
        t.name = UI.Text(t, 13, "text")
        t.name:SetPoint("LEFT", t.icon, "RIGHT", 8, 0)
        t.name:SetPoint("RIGHT", t.count, "LEFT", -6, 0)
        t:EnableMouse(true)
        t:SetScript("OnEnter", function(self)
            if not self.id then return end
            Lab.ItemTip(self, self.id, nil, self.need and string.format(L["Bring %d. You have %d."], self.need, self.have or 0),
                (self.have or 0) < (self.need or 0) and L["Buy or craft it before the raid: the prep check at each pull counts it."] or nil)
        end)
        t:SetScript("OnLeave", function() GameTooltip:Hide() end)
        c.tiles[i] = t
    end
    c.all = UI.Button(c, L["See the list"], nil, 24, "default", function() FT.Show("bring") end) -- (parked page)
    c.all:Hide()

    -- your last purple calls (all of them: Loot > My loot)
    c = P.calls
    c.all = UI.Button(c, L["My loot"], nil, 22, "default", function() FT.Show("mine") end)
    c.all:FitText(24)
    c.all:SetPoint("TOPRIGHT", -12, -8)
    c.rows = {}
    for i = 1, 8 do
        local r = CreateFrame("Button", nil, c)
        r:SetHeight(UI.RowH(22))
        r.icon = UI.Icon(r, 18)
        r.icon:SetPoint("LEFT")
        r.text = UI.Text(r, 13, "text")
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.text:SetPoint("RIGHT")
        r:SetScript("OnClick", function() FT.Show("mine") end)
        r:SetScript("OnEnter", function(self) if self.x then Lab.ItemTip(self, self.x.id, self.x.link, FT.Calls.ExplainText(self.x).line, L["Click: every call on My loot."]) end end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        c.rows[i] = r
    end
    c.empty = UI.Text(c, 13, "dim")
    c.empty:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -10)
    c.empty:SetPoint("RIGHT", -16, 0)

    -- talents: the build MythicSim's sims run for your spec, and yours against it
    c = P.talents
    c.split = UI.Title(c, 28, "accent")
    c.split:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -6)
    c.mine = UI.Text(c, 13, "text")
    c.mine:SetPoint("BOTTOMLEFT", c.split, "BOTTOMRIGHT", 12, 4)
    c.mine:SetPoint("RIGHT", -16, 0)
    c.key = Line(c, 12, "text", c.split, -6)
    c.wants = Line(c, 12, "muted", c.key, -4)
    c.all = UI.Button(c, L["See the builds"], nil, 22, "default", function() FT.Pages.talents.spec = nil; FT.Show("talents") end)
    c.all:FitText(24)
    c.all:SetPoint("TOPRIGHT", -12, -8)

    -- last raid
    c = P.last
    c.when = UI.Text(c, 12, "muted")
    c.when:SetPoint("LEFT", c.title, "RIGHT", 10, 0)
    c.when:SetPoint("RIGHT", -16, 0)
    c.rows = {}
    prev = c.title
    for i = 1, 12 do
        local r = CreateFrame("Button", nil, c)
        r:SetHeight(UI.RowH(22))
        r:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -8 or -2)
        r:SetPoint("RIGHT", c, "RIGHT", -16, 0)
        r.star = Lab.Star(r, 16)
        r.star:SetPoint("LEFT")
        r.icon = UI.Icon(r, 18)
        r.icon:SetPoint("LEFT", 20, 0)
        r.who = UI.Text(r, 13, "text", "RIGHT")
        r.who:SetPoint("RIGHT")
        r.who:SetWidth(UI.Size(13) * 8)
        r.item = UI.Text(r, 13, "text")
        r.item:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.item:SetPoint("RIGHT", r.who, "LEFT", -8, 0)
        r:SetScript("OnEnter", function(self)
            if self.link or self.id then Lab.ItemTip(self, self.id, self.link, self.winner and string.format(L["Went to %s."], self.winner) or nil) end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            if self.link and HandleModifiedItemClick then HandleModifiedItemClick(self.link) end
            if not self.link and self.more then FT.Show("history") end
        end)
        c.rows[i] = r
        prev = r
    end
    c.all = UI.Button(c, L["Every drop"], nil, 22, "default", function() FT.Show("history") end)
    c.all:FitText(24)
    c.all:SetPoint("TOPRIGHT", -12, -8)
end

local function ShowRaid()
    local c = P.raid
    local t, raid, size = FT.Share.NextRaid()
    local w = math.max(100, (c:GetWidth() or 300) - 32)
    if t then
        local d = date("*t", t)
        c.when:SetText(DAYS[d.wday] .. ", " .. Clock(d.hour, d.min))
        UI.FitBits(c.what, (raid or L["Raid"]) .. "  ·  " .. FT.C("accent", Until(t)))
    else
        c.when:SetText(FT.C("dim", L["No raid time yet"]))
        c.what.fitText = nil
        UI.Wrap(c.what, Lab.Officer() and L["Set it once: everyone gets it, in their own time."] or L["An officer sets it, and it shows up here."], w)
    end
    local line = FT.RaidRoster.MyLine()
    UI.FitBits(c.roster, line and (FT.C("accent", L["You:"]) .. " " .. line) or "")
    UI.FitBits(c.ready, (D.live and FT.Ready) and (FT.C("muted", L["Ready:"]) .. " " .. FT.Ready.MyLine()) or "")
    c.set:SetShown(Lab.Officer())
end

local function ShowBring()
    local c = P.bring
    local m = FT.Prep and FT.Prep.Mine()
    if not m or m.total == 0 then
        c.big:SetText(FT.C("dim", L["Pick your spec first"]))
    elseif m.done >= m.total then
        c.big:SetText(FT.C("up", L["All ready"]))
    else
        c.big:SetText(string.format(L["%d missing"], m.total - m.done))
    end
    -- (just the consumables here: your hit against the cap is on Talents)
    UI.FitBits(c.hit, "")
    -- the items, two columns, missing ones first
    local items = {}
    for _, it in ipairs(m and m.items or {}) do if it.have < it.need then items[#items + 1] = it end end
    for _, it in ipairs(m and m.items or {}) do if it.have >= it.need then items[#items + 1] = it end end
    local w = math.max(200, (c:GetWidth() or 400) - 32)
    local cw = (w - 16) / 2
    local rowH = UI.RowH(26)
    local fit = math.max(1, math.floor(((c:GetHeight() or 200) - UI.RowH(44)) / (rowH + 4)))
    for i, t in ipairs(c.tiles) do
        local it = items[i]
        local row = math.floor((i - 1) / 2)
        if it and row < fit then
            t:Show()
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", c, "TOPLEFT", 16 + ((i - 1) % 2) * (cw + 16), -(UI.RowH(40) + row * (rowH + 4)))
            t:SetWidth(cw)
            t.id, t.have, t.need = it.id, it.have, it.need
            t.icon:SetItem(it.id)
            local ok = it.have >= it.need
            UI.FitBits(t.name, FT.C(ok and "muted" or "text", FT.ItemText(it.id)))
            t.count:SetText(FT.C(ok and "up" or "gold", string.format("%d/%d", it.have, it.need)))
        else
            t:Hide()
        end
    end
end

-- your spec, top right: pick it, then lock it in; locked, it says so
local function ShowSpec()
    local _, class = UnitClass("player")
    local opts = {}
    for _, sp in ipairs(FT.BiSData and FT.BiSData.specs or {}) do if sp[2] == class then opts[#opts + 1] = { sp[1], sp[3] } end end
    P.spec:SetOptions(opts)
    local picked = FT.S and FT.S.mySpec
    local locked = FT.Team.MyLock() ~= nil
    if picked then P.spec:SetValue(FT.Team.MySpec()) else P.spec.label:SetText(L["Pick your spec"]) end
    P.spec:SetUsable(not locked and #opts > 0)
    P.lock:SetShown(picked ~= nil and not locked)
    if locked then
        P.spec:ClearAllPoints(); P.spec:SetPoint("TOPRIGHT", -PAD, -PAD)
        P.specNote:SetText(FT.C("up", L["Locked in"]) .. FT.C("dim", "  ·  " .. L["an officer can unlock it"]))
    else
        P.spec:ClearAllPoints()
        if picked then P.spec:SetPoint("RIGHT", P.lock, "LEFT", -8, 0) else P.spec:SetPoint("TOPRIGHT", -PAD, -PAD) end
        P.specNote:SetText(picked and FT.C("muted", L["Lock it in when you're sure"]) or FT.C("gold", L["Your spec:"]))
    end
    return picked ~= nil
end

local function N1(x) x = math.floor((x or 0) * 10 + 0.5) / 10; return x % 1 == 0 and string.format("%d", x) or string.format("%.1f", x) end
-- what each part is made of, in a few words
local function Note(k, c, g)
    if k == "wait" then
        return string.format((c.wait or 0) == 1 and L["%d night since your last epic"] or L["%d nights since your last epic"], c.wait or 0)
    elseif k == "att" then
        local denom = math.max(FT.Score.ATT_MIN, math.min(FT.Score.ATT_WINDOW, c.nights or FT.Score.ATT_WINDOW))
        return string.format(L["%d of the last %d raid nights"], c.attended or 0, denom)
    elseif k == "geared" then
        local eh, eo = FT.Factors.EnchantCount(D.me)
        local t = c.gearedOf and string.format(L["%d/%d gear"], c.gearedHave or 0, c.gearedOf) or L["gear not seen yet"]
        if eh and eo and eo > 0 then t = t .. ", " .. string.format(L["%s/%d enchants"], (eh == math.floor(eh)) and tostring(eh) or string.format("%.1f", eh), eo) end
        return t
    elseif k == "prep" then
        return c.prep and string.format(L["ready for %d%% of pulls"], math.floor(c.prep * 100 + 0.5)) or L["no pulls yet"]
    else
        if (c.kills or 0) < 3 then return L["after 3 kills"] end
        if c.healer then return string.format(L["healer duty: %s of 10"], N1((c.parse or 0) / 10)) end
        if c.tank then return string.format(L["%d percentile among tanks"], math.floor((c.parse or 0) + 0.5)) end
        return string.format(L["%d percentile for your role"], math.floor((c.parse or 0) + 0.5))
    end
end
local function ShowPlace()
    local c = P.place
    c.sample:SetShown(not D.live)
    local picked = ShowSpec()
    local need = not picked and not (FT.Test and FT.Test.on)
    c.prompt:SetShown(need)
    for _, x in ipairs({ c.big, c.of, c.why }) do x:SetShown(not need) end
    c.meter:SetShown(not need and not FT.Feature("lines"))
    for _, r in ipairs(c.rows) do r:SetShown(not need and not FT.Feature("lines")) end
    if need then
        c.title:SetText(c.inked and L["Your spec"] or string.upper(L["Your spec"]))
        UI.Wrap(c.prompt, L["Pick your spec at the top right, then lock it in. It decides your loot, your BiS list, your talents and what to bring."], math.max(100, (c:GetWidth() or 300) - 32))
        return
    end
    local head = FT.Feature("lines") and L["Your spot"] or L["Your next epic"]
    c.title:SetText(c.inked and head or string.upper(head))
    local function Why(t, col) UI.Wrap(c.why, col and FT.C(InkCol(c, col), t) or t, math.max(100, (c:GetWidth() or 300) - 32)) end
    local pl = D.players[D.me] or {}
    if not FT.Feature("lines") then
        -- the score: what you bring to every purple, then each part out of 10 with what it's made of
        local m = FT.Factors.Mine(D.me)
        local pct = math.floor(100 * m.total / math.max(1, m.max) + 0.5)
        c.big:SetText(pct .. "%")
        c.meter:SetValue(pct / 10, pct >= 70 and "up" or "accent")
        -- (v1.8) the first raid weeks: Gear and enchants in Waiting's row (nobody has waited yet). (v1.11) after them, in
        -- Prep's row when your gear and enchants are what's short, else Waiting/Attendance/Prep/Parses as before
        local launch = (FT.Score.LAUNCH[FT.Factors.LaunchWeek()] or 0) > 0
        for i, f in ipairs(FACTORS) do
            local r = c.rows[i]
            if launch and f[1] == "wait" then f = { "geared", L["Gear"] } end
            if not launch and f[1] == "prep" and (m.grades.geared or 10) < (m.grades.prep or 0) and (m.grades.geared or 10) < 8 then f = { "geared", L["Gear"] } end
            r.name:SetText(f[2])
            r.key = f[1]
            local g = m.grades[f[1]] or 0
            r.val:SetText(N1(g))
            r.bar:SetValue(g, g >= 7 and "up" or g >= 4 and "accent" or "gold")
            UI.FitBits(r.note, Note(f[1], m.c, g))
        end
        local change, col = P.Change()
        UI.FitBits(c.of, L["of the way, before the item"] .. "   " .. FT.C(InkCol(c, col), change))
        local t = ""
        if not m.regular then t = FT.C(InkCol(c, "down"), string.format(L["Under %d%% attendance: regulars come first."], FT.Advisor.ScoreWeights().regular or 75)) end
        c.why:SetText(t)
        return
    end
    local list = D.lists[pl.role or ""] or {}
    local place, n = Lab.Place(D.me), #list
    if place == 0 then
        c.big:SetText("-")
        UI.FitBits(c.of, L["not in a line yet"])
        Why(L["An officer's copy adds you by itself, at the back of your spec's line."])
        return
    end
    c.big:SetText("#" .. place)
    UI.FitBits(c.of, string.format(L["in the %s line, of %d"], D.roleName[pl.role] or "", n))
    Why(P.Change())
end

local function ShowTalents()
    local c = P.talents
    local slug = FT.Team.MySpec()
    local t = FT.SimData and FT.SimData.talents and FT.SimData.talents[slug or ""]
    local w = math.max(100, (c:GetWidth() or 300) - 32)
    c.title:SetText(string.upper(L["Talents"] .. (slug and ("  ·  " .. (FT.Team.SpecName(slug) or slug)) or "")))
    if not t then
        c.split:SetText(FT.C("dim", "-"))
        UI.FitBits(c.mine, "")
        UI.FitBits(c.key, FT.C("dim", L["No sim build for this spec yet."]))
        UI.FitBits(c.wants, "")
        return
    end
    c.split:SetText(t.split)
    local mine, total = FT.Pages.talents and FT.Pages.talents.MySplit and FT.Pages.talents.MySplit()
    if not mine or (total or 0) == 0 then
        UI.FitBits(c.mine, FT.C("dim", L["You: no points yet."]))
    elseif mine == t.split then
        UI.FitBits(c.mine, FT.C("up", string.format(L["You: %s, the same."], mine)))
    else
        UI.FitBits(c.mine, FT.C("gold", string.format(L["You: %s, different."], mine)))
    end
    UI.FitBits(c.key, (#(t.key or {}) > 0) and table.concat(t.key, "  ·  ") or FT.C("dim", L["Key talents not listed for this spec."]))
    UI.FitBits(c.wants, (#(t.priority or {}) > 0) and (L["Wants:"] .. " " .. table.concat(t.priority, "  ·  ")) or L["Healers: no sim weights yet."])
end

local function ShowTop()
    P.hello:SetText(Greeting() .. ", " .. UnitName("player"))
    local tn = FT.Team.Tonight()
    local live = tn and tn.live and not tn.empty
    P.tonight:SetShown(live and true or false)
    if live then
        local n = 0
        for _ in pairs(tn.drops or {}) do n = n + 1 end
        P.tonight:SetLabel(string.format(L["Raid night: %d drops so far"], n))
        P.tonight:FitText(28)
    end
    local names = FT.Roster.List()
    local online = 0
    for _, nm in ipairs(names) do
        local r = FT.db.roster[nm]
        if r.how == "me" or FT.Officers.Online(nm) then online = online + 1 end
    end
    P.foot:SetText(string.format(L["%d raiders have GHCLabs  ·  %d online now"], #names, online))
end

local function ShowLast()
    local c = P.last
    local drops = FT.Loot.Drops()
    local lastDay
    for i = #drops, 1, -1 do
        if drops[i].kind == "raid" then lastDay = date("%Y-%m-%d", drops[i].time); break end
    end
    local rows = {}
    if lastDay then
        for i = #drops, 1, -1 do
            local d = drops[i]
            if d.kind == "raid" and date("%Y-%m-%d", d.time) == lastDay then rows[#rows + 1] = d end
        end
    end
    if lastDay then
        local first = rows[1]
        c.title:SetText(string.upper(L["Last raid"]))
        UI.FitBits(c.when, date("%A", first.time) .. "  ·  " .. (first.zone or "") .. "  ·  " .. string.format(L["%d drops"], #rows))
    else
        c.title:SetText(string.upper(L["Last raid"]))
        c.when:SetText(FT.C("dim", L["Your first raid shows here."]))
    end
    -- as many rows as the card has room for
    local n = math.max(1, math.min(#c.rows, math.floor(((c:GetHeight() or 200) - UI.RowH(40)) / (UI.RowH(22) + 2))))
    for i, r in ipairs(c.rows) do
        local d = rows[i]
        if i > n then
            r:Hide()
        elseif d and i == n and #rows > n then
            r:Show(); r.icon:Hide(); r.star:Hide(); r.link = nil; r.more = true; r.id = nil; r.winner = nil
            r.item:SetText(FT.C("dim", string.format(L["and %d more"], #rows - n + 1)))
            r.who:SetText("")
        elseif d then
            r:Show(); r.icon:Show(); r.link = d.link; r.more = nil; r.id = d.itemID; r.winner = d.winner
            r.icon:SetItem(d.itemID)
            local kind = Lab.StarOf(d.itemID)
            r.star:SetStar(kind)
            Lab.Glow(r.icon, kind)
            r.item:SetText(FT.LinkText(d.link))
            r.who:SetText(d.winner and FT.Name(d.winner) or FT.C("dim", d.allPassed and L["all passed"] or "-"))
        else
            r:Hide()
        end
    end
    c.all:SetShown(lastDay ~= nil)
end

local function ShowCalls()
    local c = P.calls
    local calls = FT.Pages.mine and FT.Pages.mine.Calls and FT.Pages.mine.Calls() or {}
    local fit = math.max(1, math.floor(((c:GetHeight() or 100) - UI.RowH(40)) / (UI.RowH(22) + 3)))
    local y = -UI.RowH(36)
    for i, r in ipairs(c.rows) do
        local x = calls[i]
        if x and i <= fit then
            r:Show()
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", c, "TOPLEFT", 16, y)
            r:SetPoint("RIGHT", c, "RIGHT", -16, 0)
            y = y - UI.RowH(22) - 3
            r.icon:SetItem(x.id)
            r.x = x
            local name = x.link and FT.LinkText(x.link) or FT.ItemText(x.id)
            -- short: who got it and the two scores
            local short
            if x.out then short = FT.C("dim", string.format(L["out: %s"], x.out))
            elseif x.winner == D.me then
                short = FT.C("up", string.format(L["you got it, %s"], tostring(x.myTotal)))
                if FT.Festive and FT.Festive.On() then short = short .. "  " .. FT.Festive.Present(12) .. " " .. FT.C("up", L["Merry loot!"]) end
            else short = FT.C("muted", string.format(L["%s %s, you %s"], x.winner or "?", tostring(x.winTotal or "-"), tostring(x.myTotal or "-"))) end
            UI.FitBits(r.text, short .. "  " .. FT.C("dim", "·") .. "  " .. name)
        else
            r:Hide()
        end
    end
    c.empty:SetShown(#calls == 0)
    UI.FitBits(c.empty, L["Your epic calls show here: who got it, their score and yours."])
end

function P.Show()
    ShowCalls()
    ShowTop()
    ShowPlace()
    ShowRaid()
    ShowBring()
    ShowTalents()
    ShowLast()
end

-- the countdown, and new data while Me is open
C_Timer.NewTicker(30, function() if P.raid and P.raid:IsVisible() then ShowRaid() end end)
for _, ev in ipairs({ "FT_SHARED_CHANGED", "FT_ROSTER_CHANGED", "FT_LOOT_CHANGED", "FT_RANKS_CHANGED", "BAG_UPDATE_DELAYED", "FT_SPEC_LOCK", "FT_ITEMS_LOADED" }) do
    FT.On(ev, function() if P.raid and P.raid:IsVisible() then P.Show() end end)
end
