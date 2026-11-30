-- GHCLabs: Me, the first thing a raider sees, answering "where do I stand?": your spot in line and what changed
-- since last raid, the next raid and your group, what to bring, and the last raid. One question per card, the
-- detail in tooltips. (The page key stays "home".)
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
    local s = t - time()
    if s <= 0 then
        local ago = math.floor(-s / 60)
        return ago < 2 and L["starting now"] or string.format(L["started %d min ago"], ago)
    end
    local d, h, m = math.floor(s / 86400), math.floor((s % 86400) / 3600), math.floor((s % 3600) / 60)
    if d > 0 then return string.format(L["in %d d %d h"], d, h) end
    if h > 0 then return string.format(L["in %d h %d min"], h, m) end
    return string.format(L["in %d min"], m)
end

local function Card(p, title)
    local c = UI.Panel(p, "bg1", "line")
    c.title = UI.Text(c, 11, "muted")
    c.title:SetPoint("TOPLEFT", 16, -14)
    c.title:SetText(string.upper(title))
    return c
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
        if d > 0 then return string.format(L["Up %d since last raid."], d), "up" end
        if d < 0 then return string.format(L["Down %d since last raid."], -d), "down" end
        return L["Same as last raid."], "muted"
    end
    if won then return string.format(L["You won %s: back of the line."], FT.LinkText(won.link) or FT.ItemText(won.itemID)), "gold" end
    if not (s and s.place and place > 0 and s.role == role) then return L["Your first raid sets where you started."], "dim" end
    local d = s.place - place
    if d > 0 then return string.format(d == 1 and L["Up %d spot since last raid."] or L["Up %d spots since last raid."], d), "up" end
    if d < 0 then return string.format(L["Down %d since last raid."], -d), "down" end
    return L["Same spot as last raid: you kept it."], "muted"
end

function P.Build(p)
    P.hello = UI.Title(p, 20, "text")
    P.hello:SetPoint("TOPLEFT", PAD + 4, -PAD - 2)
    P.tonight = UI.Button(p, "", nil, 24, "primary", function() FT.Show("tonight") end)
    P.tonight:SetPoint("LEFT", P.hello, "RIGHT", 18, 0)
    P.tonight:Hide()

    P.place = Card(p, L["Your spot"])
    P.raid = Card(p, L["Next raid"])
    P.bring = Card(p, L["Bring"])
    P.last = Card(p, L["Last raid"])
    P.foot = UI.Text(p, 12, "dim")
    P.foot:SetPoint("BOTTOMLEFT", PAD + 4, PAD)
    P.foot:SetPoint("RIGHT", -PAD, 0)
    P.people = CreateFrame("Frame", nil, p) -- (kept for the tests)

    UI.OnSize(p, function(_, w, h)
        local cw = (w - PAD * 2 - GAP) / 2
        local top = PAD + UI.RowH(40)
        local bottom = PAD + UI.RowH(22)
        local rowH = (h - top - bottom - GAP) / 2
        P.place:ClearAllPoints(); P.place:SetPoint("TOPLEFT", PAD, -top); P.place:SetSize(cw, rowH)
        P.raid:ClearAllPoints(); P.raid:SetPoint("TOPLEFT", PAD + cw + GAP, -top); P.raid:SetSize(cw, rowH)
        P.bring:ClearAllPoints(); P.bring:SetPoint("TOPLEFT", PAD, -(top + rowH + GAP)); P.bring:SetSize(cw, rowH)
        P.last:ClearAllPoints(); P.last:SetPoint("TOPLEFT", PAD + cw + GAP, -(top + rowH + GAP)); P.last:SetSize(cw, rowH)
        if P.raid.when and P.raid:IsVisible() then P.Show() end
    end)

    -- your spot
    local c = P.place
    c.sample = Lab.SampleTag(c)
    c.sample:SetPoint("TOPRIGHT", -12, -10)
    c.big = UI.Title(c, 40, "accent")
    c.big:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -12)
    c.of = UI.Text(c, 15, "text")
    c.of:SetPoint("BOTTOMLEFT", c.big, "BOTTOMRIGHT", 10, 6)
    c.of:SetPoint("RIGHT", -16, 0)
    c.why = UI.Text(c, 14, "text")
    c.why:SetPoint("TOPLEFT", c.big, "BOTTOMLEFT", 0, -12)
    c.why:SetPoint("RIGHT", -16, 0)
    c.tip = CreateFrame("Frame", nil, c)
    c.tip:SetAllPoints(c.big)
    c.tip:EnableMouse(true)
    c.tip:SetScript("OnEnter", function(self)
        if FT.Feature("lines") then UI.TipText(self, L["Your spot"], L["A purple goes to whoever near the front of the line gains most from it. The winner goes to the back, and everyone behind moves up."])
        else UI.TipText(self, L["Your points"], L["Every purple is scored out of 100. These are the points you bring to every one. The rest comes from how much the item helps you."]) end
    end)
    c.tip:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- next raid
    c = P.raid
    c.when = UI.Title(c, 20, "text")
    c.when:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -12)
    c.when:SetPoint("RIGHT", -16, 0)
    c.what = Line(c, 14, "text", c.when, -8)
    c.roster = Line(c, 14, "text", c.what, -10)
    c.set = UI.Button(c, L["Set raid times"], nil, 24, "default", OpenEditor)
    c.set:FitText(28)
    c.set:SetPoint("BOTTOMLEFT", 16, 14)

    -- what to bring
    c = P.bring
    c.big = UI.Title(c, 20, "text")
    c.big:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -12)
    c.big:SetPoint("RIGHT", -16, 0)
    c.hit = Line(c, 14, "text", c.big, -10)
    c.missing = Line(c, 13, "muted", c.hit, -8)
    c.all = UI.Button(c, L["See the list"], nil, 24, "default", function() FT.Show("bring") end)
    c.all:FitText(28)
    c.all:SetPoint("BOTTOMLEFT", 16, 14)

    -- last raid
    c = P.last
    c.when = Line(c, 12, "muted", c.title, -6)
    c.rows = {}
    local prev = c.when
    for i = 1, 8 do
        local r = CreateFrame("Button", nil, c)
        r:SetHeight(UI.RowH(24))
        r:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -10 or -4)
        r:SetPoint("RIGHT", c, "RIGHT", -16, 0)
        r.star = Lab.Star(r, 18)
        r.star:SetPoint("LEFT")
        r.icon = UI.Icon(r, 20)
        r.icon:SetPoint("LEFT", 24, 0)
        r.who = UI.Text(r, 14, "text", "RIGHT")
        r.who:SetPoint("RIGHT")
        r.who:SetWidth(UI.Size(14) * 8)
        r.item = UI.Text(r, 14, "text")
        r.item:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.item:SetPoint("RIGHT", r.who, "LEFT", -8, 0)
        r:SetScript("OnEnter", function(self)
            if self.link then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            if self.link and HandleModifiedItemClick then HandleModifiedItemClick(self.link) end
        end)
        c.rows[i] = r
        prev = r
    end
    c.all = UI.Button(c, L["Every drop"], nil, 24, "default", function() FT.Show("history") end)
    c.all:FitText(28)
    c.all:SetPoint("BOTTOMLEFT", 16, 14)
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
    c.set:SetShown(Lab.Officer())
end

local function ShowBring()
    local c = P.bring
    local m = FT.Prep and FT.Prep.Mine()
    if not m or m.total == 0 then
        c.big:SetText(FT.C("dim", L["Pick your spec first"]))
        c.missing:SetText("")
    elseif m.done >= m.total then
        c.big:SetText(FT.C("up", L["All ready"]))
        c.missing:SetText("")
    else
        c.big:SetText(string.format(L["%d missing"], m.total - m.done))
        local names = {}
        for _, it in ipairs(m.items) do if it.have < it.need and #names < 3 then names[#names + 1] = FT.ItemText(it.id) end end
        UI.FitBits(c.missing, table.concat(names, ", ") .. ((m.total - m.done > #names) and " ..." or ""))
    end
    local hit = FT.Advisor.MyHit and FT.Advisor.MyHit()
    local role = FT.RaidRoster.RoleOf(D.me)
    if hit and role ~= "healer" then
        local cap = FT.Advisor.HitCap(D.me)
        UI.FitBits(c.hit, FT.C(hit >= cap and "up" or "gold", string.format(L["Hit %d%% of %d%%"], hit, cap)) .. (hit < cap and FT.C("muted", "  ·  " .. L["gear with hit counts extra for you"]) or ""))
    else
        c.hit:SetText("")
    end
end

-- the first time: pick your spec (it decides your BiS list, your prep list and the loot you're in line for)
local function SpecPrompt(c)
    local _, class = UnitClass("player")
    local need = not (FT.S and FT.S.mySpec) and class and not (FT.Test and FT.Test.on)
    if not c.specBtns then
        c.specBtns = {}
        c.specLead = UI.Text(c, 13, "muted")
        c.specLead:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -10)
        c.specLead:SetPoint("RIGHT", -16, 0)
        for i = 1, 5 do
            local b = UI.Button(c, "", 150, 30, i == 1 and "primary" or "default")
            c.specBtns[i] = b
        end
    end
    local list = {}
    for _, sp in ipairs(FT.BiSData and FT.BiSData.specs or {}) do if sp[2] == class then list[#list + 1] = sp end end
    for _, x in ipairs({ c.big, c.of, c.why }) do x:SetShown(not need) end
    c.specLead:SetShown(need and true or false)
    for i, b in ipairs(c.specBtns) do
        local sp = need and list[i]
        b:SetShown(sp ~= nil and sp ~= false)
        if sp then
            b:SetLabel(sp[3])
            b.onClick = function() FT.Team.SetMySpec(sp[1]); FT.Print(string.format(L["your spec is %s. Change it any time under Me, BiS."], sp[3])); P.Show() end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", c.specLead, "BOTTOMLEFT", ((i - 1) % 2) * 158, -10 - math.floor((i - 1) / 2) * 36)
        end
    end
    if need then
        UI.Wrap(c.specLead, L["Pick your spec once. It decides your loot, your BiS list and what to bring."], math.max(100, (c:GetWidth() or 300) - 32))
        c.title:SetText(string.upper(L["Your spec"]))
    else
        c.title:SetText(string.upper(FT.Feature("lines") and L["Your spot"] or L["Your points"]))
    end
    return need
end

local function N1(x) x = math.floor((x or 0) * 10 + 0.5) / 10; return x % 1 == 0 and string.format("%d", x) or string.format("%.1f", x) end
local function ShowPlace()
    local c = P.place
    c.sample:SetShown(not D.live)
    if SpecPrompt(c) then return end
    local function Why(t, col) UI.Wrap(c.why, col and FT.C(col, t) or t, math.max(100, (c:GetWidth() or 300) - 32)) end
    local pl = D.players[D.me] or {}
    if not FT.Feature("lines") then
        -- the score: what you bring to every purple, then each part out of 10, then what changed
        local m = FT.Factors.Mine(D.me)
        c.big:SetText(tostring(m.total))
        c.of:SetText(string.format(L["of %d, before the item"], m.max))
        local g = m.grades
        local bits = {
            string.format(L["Waiting %s"], N1(g.wait)), string.format(L["Attendance %s"], N1(g.att)),
            string.format(L["Prep %s"], N1(g.prep)), string.format(L["Parses %s"], N1(g.parse)),
        }
        local change, col = P.Change()
        local t = table.concat(bits, "  ·  ") .. FT.C("dim", "  " .. L["(out of 10)"]) .. "\n" .. FT.C(col, change)
        if not m.regular then t = t .. "\n" .. FT.C("down", string.format(L["Under %d%% attendance: regulars come first."], FT.Advisor.ScoreWeights().regular or 75)) end
        Why(t)
        return
    end
    local list = D.lists[pl.role or ""] or {}
    local place, n = Lab.Place(D.me), #list
    if place == 0 then
        c.big:SetText("-")
        c.of:SetText(L["not in a line yet"])
        Why(L["An officer's copy adds you by itself, at the back of your spec's line."])
        return
    end
    c.big:SetText("#" .. place)
    c.of:SetText(string.format(L["in the %s line, of %d"], D.roleName[pl.role] or "", n))
    Why(P.Change())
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
        c.title:SetText(string.upper(L["Last raid"] .. "  ·  " .. date("%A", first.time)))
        c.when:SetText((first.zone or "") .. "  ·  " .. string.format(L["%d drops"], #rows))
    else
        c.title:SetText(string.upper(L["Last raid"]))
        c.when:SetText(FT.C("dim", L["Your first raid shows here."]))
    end
    -- as many rows as the card has room for
    local n = math.max(1, math.min(#c.rows, math.floor(((c:GetHeight() or 200) - UI.RowH(44) - UI.RowH(48)) / (UI.RowH(24) + 4))))
    for i, r in ipairs(c.rows) do
        local d = rows[i]
        if i > n then
            r:Hide()
        elseif d and i == n and #rows > n then
            r:Show(); r.icon:Hide(); r.star:Hide(); r.link = nil
            r.item:SetText(FT.C("dim", string.format(L["and %d more"], #rows - n + 1)))
            r.who:SetText("")
        elseif d then
            r:Show(); r.icon:Show(); r.link = d.link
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

function P.Show()
    ShowTop()
    ShowPlace()
    ShowRaid()
    ShowBring()
    ShowLast()
end

-- the countdown, and new data while Me is open
C_Timer.NewTicker(30, function() if P.raid and P.raid:IsVisible() then ShowRaid() end end)
for _, ev in ipairs({ "FT_SHARED_CHANGED", "FT_ROSTER_CHANGED", "FT_LOOT_CHANGED", "FT_RANKS_CHANGED", "BAG_UPDATE_DELAYED" }) do
    FT.On(ev, function() if P.raid and P.raid:IsVisible() then P.Show() end end)
end
