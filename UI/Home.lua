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
    c.title = UI.Text(c, 12, "muted")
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
-- The page
---------------------------------------------------------------------------
function P.Build(p)
    local top, bottom = {}, {}
    P.raid = Card(p, L["Next raid"])
    P.people = Card(p, L["Raiders with GHCLabs"])
    P.you = Card(p, L["You"])
    P.last = Card(p, L["Last raid"])
    UI.OnSize(p, function(_, w, h)
        local cw = (w - PAD * 2 - GAP) / 2
        local ch = (h - PAD * 2 - GAP) / 2
        P.raid:ClearAllPoints(); P.raid:SetPoint("TOPLEFT", PAD, -PAD); P.raid:SetSize(cw, ch)
        P.people:ClearAllPoints(); P.people:SetPoint("TOPLEFT", P.raid, "TOPRIGHT", GAP, 0); P.people:SetSize(cw, ch)
        P.you:ClearAllPoints(); P.you:SetPoint("TOPLEFT", P.raid, "BOTTOMLEFT", 0, -GAP); P.you:SetSize(cw, ch)
        P.last:ClearAllPoints(); P.last:SetPoint("TOPLEFT", P.you, "TOPRIGHT", GAP, 0); P.last:SetSize(cw, ch)
    end)

    -- next raid
    local c = P.raid
    c.when = Line(c, 22, "text", c.title, -14)
    c.what = Line(c, 14, "muted", c.when, -8)
    c.days = Line(c, 13, "dim", c.what, -10)
    c.set = UI.Button(c, L["Set raid times"], nil, 26, "default", OpenEditor)
    c.set:FitText(30)
    c.set:SetPoint("BOTTOMLEFT", 16, 16)

    -- raiders
    c = P.people
    c.count = Line(c, 16, "text", c.title, -12)
    c.names = Line(c, 13, "text", c.count, -10)
    if c.names.SetWordWrap then c.names:SetWordWrap(true) end
    c.names:SetJustifyV("TOP")
    c.names:SetPoint("BOTTOM", c, "BOTTOM", 0, 44)
    c.more = UI.Button(c, L["Everyone"], nil, 26, "default", function()
        FT.Show("lists")
        if FT.Pages.lists.Pick then FT.Pages.lists.Pick("everyone") end
    end)
    c.more:FitText(30)
    c.more:SetPoint("BOTTOMLEFT", 16, 16)

    -- you
    c = P.you
    c.name = Line(c, 16, "text", c.title, -12)
    c.nights = Line(c, 13, "text", c.name, -12)
    c.won = Line(c, 13, "text", c.nights, -8)
    c.lastItem = Line(c, 13, "text", c.won, -8)
    c.list = Line(c, 12, "dim", c.lastItem, -14)

    -- last raid
    c = P.last
    c.when = Line(c, 13, "muted", c.title, -10)
    c.rows = {}
    local prev = c.when
    for i = 1, 6 do
        local r = CreateFrame("Button", nil, c)
        r:SetHeight(UI.RowH(22))
        r:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -8 or -2)
        r:SetPoint("RIGHT", c, "RIGHT", -16, 0)
        r.icon = UI.Icon(r, 18)
        r.icon:SetPoint("LEFT")
        r.who = UI.Text(r, 13, "text", "RIGHT")
        r.who:SetPoint("RIGHT")
        r.who:SetWidth(120)
        r.item = UI.Text(r, 13, "text")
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
    c.all = UI.Button(c, L["All of it in History"], nil, 26, "default", function()
        FT.Show("history")
        if FT.Pages.history.Pick then FT.Pages.history.Pick("loot") end
    end)
    c.all:FitText(30)
    c.all:SetPoint("BOTTOMLEFT", 16, 16)
end

local function ShowRaid()
    local c = P.raid
    local t, raid, size = FT.Share.NextRaid()
    if t then
        local d = date("*t", t)
        c.when:SetText(DAYS[d.wday] .. "  " .. Clock(d.hour, d.min))
        c.what:SetText((raid or L["Raid"]) .. (size and ("  ·  " .. size) or "") .. "  ·  " .. FT.C("text", Until(t)))
        local parts = {}
        for _, slot in ipairs(FT.Share.Schedule().slots) do
            local wd, h, m = FT.Share.ToLocal(slot)
            parts[#parts + 1] = SHORT_DAYS[wd] .. " " .. Clock(h, m)
        end
        c.days:SetText(L["Every week:"] .. " " .. table.concat(parts, ",  "))
    else
        c.when:SetText(FT.C("dim", L["No raid time yet"]))
        c.what:SetText(Lab.Officer() and L["Set it once: everyone with GHCLabs gets it, in their own time."] or L["An officer sets it in GHCLabs, and it shows up here."])
        c.days:SetText("")
    end
    c.set:SetShown(Lab.Officer())
end

local function ShowPeople()
    local c = P.people
    local names = FT.Roster.List()
    local online = {}
    for _, n in ipairs(names) do
        local r = FT.db.roster[n]
        if r.how == "me" or FT.Officers.Online(n) then online[#online + 1] = FT.Name(n, r.class) end
    end
    c.count:SetText(string.format(L["%d have it  ·  %d online now"], #names, #online))
    c.names:SetText(#online > 0 and table.concat(online, ",  ") or FT.C("dim", L["Nobody else online with GHCLabs right now."]))
end

local function ShowYou()
    local c = P.you
    local me = UnitName("player")
    local _, class = UnitClass("player")
    c.name:SetText(FT.Name(me, class))
    local nights, total = 0, 0
    local att, t = FT.Loot.Attendance()
    total = t
    for _, a in ipairs(att) do if a.name == me then nights = a.nights end end
    c.nights:SetText(string.format(L["Raid nights:  %d of %d"], nights, total))
    c.won:SetText(string.format(L["Items won:  %d"], FT.Loot.Won(me)))
    local last
    local drops = FT.Loot.Drops()
    for i = #drops, 1, -1 do if drops[i].winner == me then last = drops[i]; break end end
    c.lastItem:SetText(L["Last item:"] .. "  " .. (last and (FT.LinkText(last.link) .. FT.C("dim", "  " .. FT.AgoTime(last.time))) or FT.C("dim", L["nothing yet"])))
    c.list:SetText(L["Your place on your role list shows here once the star system starts."])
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
        c.when:SetText(date("%A %b %d", first.time) .. "  ·  " .. (first.zone or "") .. "  ·  " .. string.format(L["%d drops"], #rows))
    else
        c.when:SetText(FT.C("dim", L["Your first raid with GHCLabs shows here."]))
    end
    local n = #c.rows
    for i, r in ipairs(c.rows) do
        local d = rows[i]
        -- the last row says how many more when there are more than fit
        if d and i == n and #rows > n then
            r:Show(); r.icon:Hide(); r.link = nil
            r.item:SetText(FT.C("dim", string.format(L["and %d more"], #rows - n + 1)))
            r.who:SetText("")
        elseif d then
            r:Show(); r.icon:Show(); r.link = d.link
            r.icon:SetItem(d.itemID)
            Lab.Glow(r.icon, (Lab.StarOf(d.itemID)))
            r.item:SetText(FT.LinkText(d.link))
            r.who:SetText(d.winner and FT.Name(d.winner) or FT.C("dim", d.allPassed and L["all passed"] or "-"))
        else
            r:Hide()
        end
    end
    c.all:SetShown(lastDay ~= nil)
end

function P.Show()
    ShowRaid()
    ShowPeople()
    ShowYou()
    ShowLast()
end

-- the countdown, and new data while Home is open
C_Timer.NewTicker(30, function() if P.raid and P.raid:IsVisible() then ShowRaid() end end)
for _, ev in ipairs({ "FT_SHARED_CHANGED", "FT_ROSTER_CHANGED", "FT_LOOT_CHANGED", "FT_RANKS_CHANGED" }) do
    FT.On(ev, function() if P.raid and P.raid:IsVisible() then P.Show() end end)
end
