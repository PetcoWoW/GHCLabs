-- GHCLabs: Home, the first thing a raider sees. Four cards: the next raid (officers set the times; everyone sees
-- them in their own time), the raiders who have GHCLabs and who's online, you (raid nights, items won, your last
-- item), and the last raid's loot. All of it real.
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
-- The page: two columns. Left: hello, the next raid, the last raid. Right: your place on your list and what
-- you're going for (sample until the star system starts).
---------------------------------------------------------------------------
local function Greeting()
    local h = tonumber(date("%H")) or 12
    if h < 12 then return L["Good morning"] end
    if h < 18 then return L["Good afternoon"] end
    return L["Good evening"]
end

function P.Build(p)
    P.hello = UI.Title(p, 22, "text")
    P.hello:SetPoint("TOPLEFT", PAD + 4, -PAD - 4)
    P.who = UI.Text(p, 14, "muted")
    P.who:SetPoint("TOPLEFT", P.hello, "BOTTOMLEFT", 0, -6)
    -- your standing, one click to your profile; officers: what needs them
    P.needs = UI.Button(p, "", nil, 24, "primary", function() FT.Show("officer") end)
    P.needs:SetPoint("LEFT", P.hello, "RIGHT", 18, 2)

    -- three tiles (your place, the next raid, your wishlist) and the last raid under them
    P.place = Card(p, L["Your place"])
    P.raid = Card(p, L["Next raid"])
    P.going = Card(p, L["Your wishlist"])
    P.last = Card(p, L["Last raid"])
    P.people = CreateFrame("Frame", nil, p) -- (kept for the tests: the online count lives in the foot line)
    P.foot = UI.Text(p, 12, "dim")
    P.foot:SetPoint("BOTTOMLEFT", PAD + 4, PAD)
    P.foot:SetPoint("RIGHT", -PAD, 0)

    UI.OnSize(p, function(_, w, h)
        local cw = (w - PAD * 2 - GAP * 2) / 3
        local top = PAD + UI.RowH(58)
        local bottom = PAD + UI.RowH(22)
        local tileH = UI.RowH(236) + 12 * (FT.S and tonumber(FT.S.textSize) or 0)
        for i, c in ipairs({ P.place, P.raid, P.going }) do
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", PAD + (i - 1) * (cw + GAP), -top)
            c:SetSize(cw, tileH)
        end
        P.last:ClearAllPoints(); P.last:SetPoint("TOPLEFT", PAD, -(top + tileH + GAP))
        P.last:SetSize(w - PAD * 2, h - top - tileH - GAP - bottom)
        if P.raid.when and P.raid:IsVisible() then P.Show() end
    end)

    -- next raid
    local c = P.raid
    c.when = UI.Title(c, 22, "text")
    c.when:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -12)
    c.when:SetPoint("RIGHT", -16, 0)
    c.what = Line(c, 15, "text", c.when, -8)
    c.days = Line(c, 12, "dim", c.what, -8)
    -- where you're rostered (Extra/Logic8)
    c.roster = Line(c, 13, "text", c.days, -10)
    c.set = UI.Button(c, L["Set raid times"], nil, 24, "default", OpenEditor)
    c.set:FitText(28)
    c.set:SetPoint("TOPRIGHT", -14, -10)
    -- your prep for it, ticked off from your bags (Raiders, Prep)
    c.prep = UI.Button(c, "", nil, 24, "default", function() FT.Show("profile") end)
    c.prep:SetPoint("BOTTOMLEFT", 16, 14)
    -- your standing, one click to your profile (in Your place)
    P.me = UI.Button(P.place, "", nil, 24, "default", function() FT.Show("profile") end)
    P.me:SetPoint("BOTTOMLEFT", 16, 14)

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
        r.who:SetWidth(UI.Size(14) * 12)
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
    c.all = UI.Button(c, L["Every drop and every roll"], nil, 24, "default", function() FT.Show("history") end)
    c.all:FitText(28)
    c.all:SetPoint("BOTTOMLEFT", 16, 14)

    -- your place (sample)
    c = P.place
    c.sample = Lab.SampleTag(c)
    c.sample:SetPoint("TOPRIGHT", -12, -10)
    c.big = UI.Title(c, 36, "accent")
    c.big:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -12)
    c.of = UI.Text(c, 15, "text")
    c.of:SetPoint("BOTTOMLEFT", c.big, "BOTTOMRIGHT", 10, 4)
    c.of:SetPoint("RIGHT", -16, 0)
    c.why = UI.Text(c, 13, "muted")
    c.why:SetPoint("TOPLEFT", c.big, "BOTTOMLEFT", 0, -10)
    c.why:SetPoint("RIGHT", -16, 0)
    if c.why.SetWordWrap then c.why:SetWordWrap(true) end
    c.why:SetJustifyV("TOP")
    c.why:SetHeight(UI.RowH(36))

    -- what you're going for (sample)
    c = P.going
    c.sample = Lab.SampleTag(c)
    c.sample:SetPoint("TOPRIGHT", -12, -10)
    c.rows = {}
    for i = 1, 3 do
        local r = CreateFrame("Button", nil, c)
        r:SetHeight(UI.RowH(40) + 2 * (FT.S and tonumber(FT.S.textSize) or 0))
        r:SetPoint("TOPLEFT", 16, -40 - (i - 1) * (UI.RowH(40) + 2 * (FT.S and tonumber(FT.S.textSize) or 0) + 8))
        r:SetPoint("RIGHT", -16, 0)
        r.star = Lab.Star(r, 22)
        r.star:SetPoint("LEFT")
        r.pill = UI.Badge(r, 96, 24)
        r.pill:SetPoint("RIGHT")
        r.name = UI.Text(r, 14, "text")
        r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 32, -1)
        r.name:SetPoint("RIGHT", r.pill, "LEFT", -8, 0)
        r.boss = UI.Text(r, 12, "muted")
        r.boss:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 32, 1)
        r.boss:SetPoint("RIGHT", r.pill, "LEFT", -8, 0)
        r:SetScript("OnEnter", function(self) if self.id then Lab.ItemTip(self, self.id) end end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        c.rows[i] = r
    end
    c.none = UI.Text(c, 14, "muted")
    c.none:SetPoint("TOPLEFT", 16, -44)
    c.none:SetPoint("RIGHT", -16, 0)
    if c.none.SetWordWrap then c.none:SetWordWrap(true) end
    c.none:SetJustifyV("TOP")
    c.none:SetHeight(UI.RowH(60))
    c.more = UI.Button(c, L["Who's next for every item"], nil, 24, "default", function() FT.Show("next") end)
    c.more:FitText(28)
    c.more:SetPoint("BOTTOMLEFT", 16, 14)
end

local function ShowRaid()
    local c = P.raid
    local t, raid, size = FT.Share.NextRaid()
    if t then
        local d = date("*t", t)
        c.when:SetText(DAYS[d.wday] .. ", " .. Clock(d.hour, d.min))
        UI.FitBits(c.what, (raid or L["Raid"]) .. "  ·  " .. FT.C("accent", Until(t)) .. (size and ("  ·  " .. size .. " " .. L["players"]) or ""))
        local parts = {}
        for _, slot in ipairs(FT.Share.Schedule().slots) do
            local wd, h, m = FT.Share.ToLocal(slot)
            parts[#parts + 1] = SHORT_DAYS[wd] .. " " .. Clock(h, m)
        end
        UI.FitBits(c.days, L["Every week:"] .. " " .. table.concat(parts, "  ·  ") .. "  ·  " .. L["in your time"])
    else
        c.when:SetText(FT.C("dim", L["No raid time yet"]))
        c.what.fitText = nil
        UI.Wrap(c.what, Lab.Officer() and L["Set it once: everyone with GHCLabs gets it, in their own time."] or L["An officer sets it, and it shows up here."], math.max(100, (c:GetWidth() or 300) - 32))
        c.days.fitText = nil
        c.days:SetText("")
    end
    local line = FT.RaidRoster.MyLine()
    UI.FitBits(c.roster, line and (FT.C("accent", L["You:"]) .. " " .. line) or "")
    c.set:SetShown(Lab.Officer())
    local m = FT.Prep and FT.Prep.Mine()
    if m and t then
        c.prep:SetLabel((m.done >= m.total and FT.C("up", L["Your prep: ready"]) or string.format(L["Your prep: %d of %d ready"], m.done, m.total)))
        c.prep:FitText(28)
        c.prep:Show()
    else
        c.prep:Hide()
    end
end

local function ShowHello()
    local me = UnitName("player")
    local _, class = UnitClass("player")
    local level = UnitLevel("player")
    P.hello:SetText(Greeting() .. ", " .. me)
    local cname = class and (class:sub(1, 1) .. class:sub(2):lower()) or ""
    P.who:SetText(FT.Name(cname, class) .. (level and FT.C("muted", "  ·  " .. L["level"] .. " " .. level) or ""))
    local names = FT.Roster.List()
    local online = 0
    for _, n in ipairs(names) do
        local r = FT.db.roster[n]
        if r.how == "me" or FT.Officers.Online(n) then online = online + 1 end
    end
    P.foot:SetText(string.format(L["%d raiders have GHCLabs  ·  %d online now"], #names, online))
end

local function ShowTop()
    local st = FT.Memory.Standing(D.me)
    P.me:SetLabel(string.format(L["Your standing: %d  ·  %s"], st.score, st.word))
    P.me:FitText(28)
    -- officers: close calls waiting, and the week's flags
    local waiting = 0
    for _, e in ipairs(FT.Calls.list) do if e.status == "waiting" then waiting = waiting + 1 end end
    local flags = 0
    if Lab.Officer() and D.live then
        local inNeeds = false
        for _, r in ipairs(FT.Week.Rows()) do
            if r.head then inNeeds = r.head == L["Needs an officer"] elseif inNeeds and r.fix then flags = flags + 1 end
        end
    end
    local n = 0
    P.needs:SetShown(false)
    if n > 0 then
        P.needs:SetLabel(string.format(n == 1 and L["%d thing needs you"] or L["%d things need you"], n))
        P.needs:FitText(28)
        P.needs.onClick = function() FT.Show("officer") end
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
    for _, x in ipairs({ c.big, c.of, c.why, P.me }) do x:SetShown(not need) end
    c.specLead:SetShown(need and true or false)
    for i, b in ipairs(c.specBtns) do
        local sp = need and list[i]
        b:SetShown(sp ~= nil and sp ~= false)
        if sp then
            b:SetLabel(sp[3])
            b.onClick = function() FT.Team.SetMySpec(sp[1]); FT.Print(string.format(L["your spec is %s. Change it any time under My gear, BiS."], sp[3])); P.Show() end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", c.specLead, "BOTTOMLEFT", ((i - 1) % 2) * 158, -10 - math.floor((i - 1) / 2) * 36)
        end
    end
    if need then
        UI.Wrap(c.specLead, L["Pick your spec once. It decides your BiS list, your raid prep and the loot you're in line for."], math.max(100, (c:GetWidth() or 300) - 32))
        c.title:SetText(string.upper(L["Your spec"]))
    else
        c.title:SetText(string.upper(L["Your place"]))
    end
    return need
end

local function ShowPlace()
    local c = P.place
    if SpecPrompt(c) then return end
    local function Why(t) UI.Wrap(c.why, t, math.max(100, (c:GetWidth() or 300) - 32)) end
    local pl = D.players[D.me] or {}
    local list = D.lists[pl.role or ""] or {}
    local place, n = Lab.Place(D.me), #list
    if place == 0 then
        c.big:SetText("-")
        c.of:SetText(string.format(L["not on the %s list yet"], D.roleName[pl.role or ""] or L["role"]))
        Why(L["An officer's copy adds you by itself, at the bottom of your spec's list. Pick your own spec under My gear, BiS."])
        return
    end
    c.big:SetText("#" .. place)
    c.of:SetText(string.format(L["of %d on the %s list"], n, D.roleName[pl.role]))
    local bottom = list[n]
    if place == n then
        Why(L["You're at the bottom: you're the newest, or you took a gold item last. Everyone above you goes first."])
    else
        Why(string.format(L["%d ahead of you. Taking a gold item sends you to the bottom, after %s."], place - 1, bottom))
    end
end

local function ShowGoing()
    local c = P.going
    local mine = {}
    for _, id in ipairs(D.wants[D.me] or {}) do
        local spot
        local kind = Lab.StarOf(id)
        for i, o in ipairs(Lab.GoldOrder(id)) do if o.who == D.me then spot = i end end
        local boss = ""
        for _, key in ipairs(D.raidOrder) do
            for _, b in ipairs(D.raidInfo[key].bosses) do
                for _, x in ipairs(b[2]) do if x == id then boss = b[1] end end
            end
        end
        mine[#mine + 1] = { id = id, spot = spot, boss = boss, kind = kind }
    end
    UI.Wrap(c.none, #mine == 0 and L["Nothing marked yet. Mark what you're going for with I want it under Loot: everyone sees it, officers decide."] or "", math.max(100, (c:GetWidth() or 300) - 32))
    local tn, dropped = FT.Team.Tonight(), 0
    for _, m in ipairs(mine) do if tn and tn.live and tn.drops and tn.drops[m.id] then dropped = dropped + 1 end end
    c.title:SetText(string.upper(L["Your wishlist"] .. (dropped > 0 and ("  ·  " .. string.format(L["%d dropped tonight"], dropped)) or (#mine > 0 and ("  ·  " .. string.format(L["%d items"], #mine)) or ""))))
    for i, r in ipairs(c.rows) do
        local m = mine[i]
        r.id = m and m.id
        r:SetShown(m ~= nil)
        if m then
            r.star:SetStar(m.kind)
            r.name:SetText(FT.ItemText(m.id))
            r.boss:SetText(m.boss ~= "" and m.boss or (m.kind and L["not seen dropping yet"] or L["no star yet: main spec roll"]))
            r.pill:Set("NONE", m.spot and string.format(L["%s in line"], FT.Pages.next.Ord(m.spot)) or "")
            UI.SetTexColor(r.pill.bg, "bg3", 1)
            UI.SetTextColor(r.pill.text, m.spot == 1 and "accent" or "text")
        end
    end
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
        c.when:SetText(FT.C("dim", L["Your first raid with GHCLabs shows here."]))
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
    ShowHello()
    ShowTop()
    ShowRaid()
    ShowPlace()
    ShowGoing()
    ShowLast()
end

-- the countdown, and new data while Home is open
C_Timer.NewTicker(30, function() if P.raid and P.raid:IsVisible() then ShowRaid() end end)
for _, ev in ipairs({ "FT_SHARED_CHANGED", "FT_ROSTER_CHANGED", "FT_LOOT_CHANGED", "FT_RANKS_CHANGED" }) do
    FT.On(ev, function() if P.raid and P.raid:IsVisible() then P.Show() end end)
end
