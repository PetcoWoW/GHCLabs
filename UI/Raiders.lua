-- GHCLabs: Raiders. Four views:
--   Role lists: the four lists side by side, top first - the order gold goes in. A star marks someone who already
--   has a gold item (from anywhere); the right side says how long since their last item. Officers click a name to
--   move them. The lists keep themselves (Extra/Logic1, Logic3); sample until the first real list or star.
--   Everyone: every raider who has logged in with GHCLabs (real), with raid nights, items won, last seen, version.
--   Prep: what you bring to the next raid, ticked off from your bags; officers see everyone's (Extra/UI2).
--   This week (officers): the week on one page (Extra/UI2).
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D, Lab = FT.Data, FT.Lab

local P = {}
FT.Pages.raiders = P

local PAD, GAP = 14, 12
local view = "lists"

---------------------------------------------------------------------------
-- Role lists
---------------------------------------------------------------------------
local function Move(role, who, to)
    if D.live then
        if to == "off" then FT.Team.TakeOff(who) else FT.Team.Place(who, role, to) end
        return
    end
    if to == "off" then return end
    local list = D.lists[role]
    local from
    for i, n in ipairs(list) do if n == who then from = i end end
    if not from then return end
    to = math.max(1, math.min(#list, to))
    table.remove(list, from)
    table.insert(list, to, who)
    P.Show()
end

-- officers: a small menu by the name (up, down, to the bottom)
local menu
local function MoveMenu(anchor, role, who)
    if not menu then
        menu = CreateFrame("Frame", "GHCLabsMove", UIParent, UI.EdgeTemplate())
        menu:SetFrameStrata("DIALOG")
        menu:SetSize(150, 140)
        menu:EnableMouse(true)
        UI.Skin(menu, "popup", "bg2")
        menu.title = UI.Text(menu, 12, "muted")
        menu.title:SetPoint("TOPLEFT", 10, -8)
        menu.btns = {}
        local y = -26
        for _, b in ipairs({ { "up", L["Move up"] }, { "down", L["Move down"] }, { "bottom", L["To the bottom"] }, { "off", L["Off the lists"] } }) do
            local btn = UI.Button(menu, b[2], 130, 24, "default")
            btn:SetPoint("TOPLEFT", 10, y)
            y = y - 28
            menu.btns[b[1]] = btn
        end
        table.insert(UISpecialFrames, "GHCLabsMove")
    end
    local place = 0
    for i, n in ipairs(D.lists[role] or {}) do if n == who then place = i end end
    menu.title:SetText(who)
    menu.btns.up.onClick = function() menu:Hide(); Move(role, who, place - 1) end
    menu.btns.down.onClick = function() menu:Hide(); Move(role, who, place + 1) end
    menu.btns.bottom.onClick = function() menu:Hide(); Move(role, who, 999) end
    menu.btns.off.onClick = function() menu:Hide(); Move(role, who, "off") end
    menu.btns.off:SetShown(D.live and true or false)
    menu:SetHeight(D.live and 140 or 112)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
    menu:Show()
end
P.MoveMenu = MoveMenu

local function Column(parent, role)
    local col = UI.Panel(parent, "bg1", "line")
    col.role = role
    col.title = UI.Title(col, 15, "text")
    col.title:SetPoint("TOPLEFT", 14, -12)
    col.title:SetText(D.roleName[role])
    col.rows = {}
    return col
end

local function ColRow(col, i)
    local r = col.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, col)
    r:SetHeight(UI.RowH(26))
    r.hl = UI.RoundTex(r, "BACKGROUND", "bg3", 1)
    r.hl:SetAllPoints()
    r.num = UI.Text(r, 13, "muted")
    r.num:SetPoint("LEFT", 6, 0)
    r.num:SetWidth(18)
    r.right = UI.Text(r, 12, "dim", "RIGHT")
    r.right:SetPoint("RIGHT", -6, 0)
    r.right:SetWidth(UI.Size(12) * 5)
    r.star = Lab.Star(r, 14)
    r.star:SetPoint("RIGHT", r.right, "LEFT", -4, 0)
    r.who = UI.Text(r, 14, "text")
    r.who:SetPoint("LEFT", r.num, "RIGHT", 4, 0)
    r.who:SetPoint("RIGHT", r.star, "LEFT", -4, 0)
    r:SetScript("OnEnter", function(self) Lab.PlayerTip(self, self.name) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- your own name: your profile; officers: anyone's (Officer tab, Raiders); list moves live on the Officer tab
    r:SetScript("OnClick", function(self) FT.OpenProfile(self.name) end)
    col.rows[i] = r
    return r
end

local function FillColumn(col)
    local list = D.lists[col.role] or {}
    col.empty = col.empty or UI.Text(col, 12, "dim")
    col.empty:SetPoint("TOPLEFT", 14, -44)
    col.empty:SetPoint("RIGHT", -14, 0)
    if col.empty.SetWordWrap then col.empty:SetWordWrap(true) end
    col.empty:SetText(#list == 0 and L["Nobody yet."] or "")
    for i, who in ipairs(list) do
        local pl = D.players[who] or {}
        local r = ColRow(col, i)
        r.name = who
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 8, -40 - (i - 1) * (UI.RowH(26) + 4))
        r:SetPoint("RIGHT", -8, 0)
        r.num:SetText(i == 1 and FT.C("accent", "1") or tostring(i))
        r.who:SetText(Lab.Who(who) .. (who == D.me and FT.C("dim", " " .. L["(you)"]) or ""))
        local gold = pl.gold and pl.gold[1]
        r.star:SetStar(gold and "GOLD" or nil)
        if gold then
            local src = gold[2]:lower()
            r.right:SetText(src:find("pug") and L["pug"] or (src:match("week (%d+)") and ("wk " .. src:match("week (%d+)")) or L["has one"]))
        else
            r.right:SetText(pl.last and (pl.last[2] .. " d") or L["none"])
        end
        r.hl:SetShown(who == D.me)
        r:Show()
    end
    for i = #list + 1, #col.rows do col.rows[i]:Hide() end
end

---------------------------------------------------------------------------
-- Everyone (real)
---------------------------------------------------------------------------
local EVERY_COLS = {
    { key = "name", title = L["Raider"], width = 180 },
    { key = "level", title = L["Level"], width = 56, justify = "RIGHT" },
    { key = "nights", title = L["Raid nights"], width = 96, justify = "RIGHT",
        tip = L["Nights they were at a boss kill with GHCLabs running somewhere in the raid."] },
    { key = "won", title = L["Items won"], width = 86, justify = "RIGHT" },
    { key = "seen", title = L["Last seen"], width = "fill" },
    { key = "ver", title = L["Version"], width = 120, justify = "RIGHT" },
}

local function Newest()
    local best
    for _, r in pairs(FT.db.roster) do
        if r.ver and r.ver ~= "dev" and (not best or FT.Roster.Newer(r.ver, best)) then best = r.ver end
    end
    return best
end

local nightsCache, newestCache
local function MakeEveryone(parent)
    local wrap = UI.Panel(parent, "bg1", "line")
    wrap.header = UI.Header(wrap, EVERY_COLS)
    wrap.header:SetPoint("TOPLEFT", 6, -6)
    wrap.header:SetPoint("TOPRIGHT", -6, -6)
    wrap.list = UI.List(wrap, {
        rowHeight = UI.RowH(30), cols = EVERY_COLS,
        update = function(row, name)
            local r = FT.db.roster[name] or {}
            local c = row.cells
            c.name:SetText(Lab.ClassIcon(r.class) .. FT.Name(name, r.class) .. (r.how == "me" and FT.C("dim", " " .. L["(you)"]) or ""))
            c.level:SetText(r.level and tostring(r.level) or "")
            local n = nightsCache and nightsCache[name]
            c.nights:SetText(n and tostring(n) or FT.C("dim", "0"))
            local won = FT.Loot.Won(name)
            c.won:SetText(won > 0 and tostring(won) or FT.C("dim", "0"))
            c.seen:SetText(r.how == "me" and L["you, now"] or (FT.Officers.Online(name) and FT.C("up", L["online now"]) or FT.AgoTime(r.seen)))
            local old = newestCache and r.ver and r.ver ~= "dev" and FT.Roster.Newer(newestCache, r.ver)
            c.ver:SetText(old and FT.C("down", r.ver .. " " .. L["(old)"]) or FT.C("muted", r.ver or "?"))
        end,
        isSelected = function(name) return (FT.db.roster[name] or {}).how == "me" end,
    })
    wrap.list:SetPoint("TOPLEFT", wrap.header, "BOTTOMLEFT", 0, -2)
    wrap.list:SetPoint("BOTTOMRIGHT", -6, 6)
    wrap.list:SetEmptyText(L["Nobody yet: raiders show up here as soon as they log in with GHCLabs."])
    return wrap
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
local VIEWS = { lists = true, roster = true, everyone = true, board = true }
function P.Pick(v)
    view = VIEWS[v] and v or "lists"
    if view == "lists" and not FT.Feature("lines") then view = "roster" end
    P.Show()
end

function P.Build(p)
    P.title = UI.Title(p, 20, "text")
    P.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    P.sample = Lab.SampleTag(p)
    P.sample:SetPoint("LEFT", P.title, "RIGHT", 12, 0)
    P.seg = UI.Segmented(p, { { "lists", L["Lines"] }, { "roster", L["Roster"] } }, function(v) P.Pick(v) end, 24)
    P.seg:SetPoint("TOPRIGHT", -PAD, -PAD)
    P.lead = UI.Text(p, 13, "muted")
    P.lead:SetPoint("TOPLEFT", P.title, "BOTTOMLEFT", 0, -8)
    P.lead:SetPoint("RIGHT", -PAD, 0)

    P.cols = CreateFrame("Frame", nil, p)
    P.cols:SetPoint("TOPLEFT", P.lead, "BOTTOMLEFT", -2, -14)
    P.cols:SetPoint("BOTTOMRIGHT", -PAD, PAD + UI.RowH(22))
    P.columns = {}
    for i, r in ipairs(D.roles) do P.columns[i] = Column(P.cols, r.key) end
    UI.OnSize(P.cols, function(_, w, h)
        local cw = (w - GAP * 3) / 4
        for i, c in ipairs(P.columns) do
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", (i - 1) * (cw + GAP), 0)
            c:SetSize(cw, h)
        end
    end)
    P.key = UI.Text(p, 12, "dim")
    P.key:SetPoint("BOTTOMLEFT", PAD + 2, PAD)
    P.key:SetPoint("RIGHT", -PAD, 0)

    P.every = MakeEveryone(p)
    P.every:SetPoint("TOPLEFT", P.lead, "BOTTOMLEFT", -2, -14)
    P.every:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    -- the leaderboard (Extra/UI2.lua)
    P.board = FT.RaidersBoard.Build(p, P.lead)
    -- the roster, to read (Extra/UI6.lua; officers set it on the Officer tab)
    P.roster = FT.RosterView.Build(p, P.lead, false)
    -- (Update 9) Next raid and Last raid (they were on Me): a column on the right, beside the roster
    local H = FT.Pages.home
    P.next, P.lastRaid = H.BuildRaidCards(p)
    local side = CreateFrame("Frame", nil, p)
    side:SetPoint("TOPRIGHT", -PAD, -PAD)
    side:SetPoint("BOTTOM", 0, PAD)
    side:SetWidth(UI.RowH(330))
    P.side = side
    P.next:ClearAllPoints(); P.next:SetPoint("TOPLEFT", side, "TOPLEFT"); P.next:SetPoint("RIGHT", side, "RIGHT"); P.next:SetHeight(UI.RowH(152))
    P.lastRaid:ClearAllPoints(); P.lastRaid:SetPoint("TOPLEFT", P.next, "BOTTOMLEFT", 0, -GAP); P.lastRaid:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT")
    P.roster:SetPoint("BOTTOMRIGHT", side, "BOTTOMLEFT", -GAP, 0)
end

function P.Show()
    if view == "lists" and not FT.Feature("lines") then view = "roster" end
    P.seg:SetShown(FT.Feature("lines"))
    P.seg:SetValue(view)
    local lists = view == "lists"
    P.cols:SetShown(lists)
    P.key:SetShown(lists)
    P.every:SetShown(view == "everyone")
    P.board:SetShown(view == "board")
    P.roster:SetShown(view == "roster")
    P.sample:SetShown(lists or view == "roster")
    local rosterView = view == "roster"
    P.next:SetShown(rosterView); P.lastRaid:SetShown(rosterView)
    if rosterView then P.lead:SetPoint("RIGHT", P.side, "LEFT", -GAP, 0) else P.lead:SetPoint("RIGHT", P.side:GetParent(), "RIGHT", -PAD, 0) end
    if rosterView then
        P.title:SetText(L["Roster"])
        P.lead:SetText(L["Who's going, group by group."])
        FT.RosterView.Show(P.roster)
        FT.Pages.home.ShowRaidCards()
    elseif view == "board" then
        P.title:SetText(L["Leaderboard"])
        FT.RaidersBoard.Show(P.board, P.lead)
    elseif lists then
        P.title:SetText(L["The lines"])
        UI.FitBits(P.lead, L["Front of the line first. Win an epic: you go to the back."])
        UI.FitBits(P.key, L["right: days since their last item"])
        for _, c in ipairs(P.columns) do FillColumn(c) end
    else
        P.title:SetText(L["Everyone"])
        local names = FT.Roster.List()
        local online = 0
        for _, n in ipairs(names) do if FT.db.roster[n].how == "me" or FT.Officers.Online(n) then online = online + 1 end end
        local _, total = FT.Loot.Attendance()
        P.lead:SetText(string.format(L["%d raiders have GHCLabs, %d online now  ·  raid nights out of the %d we've had with it"], #names, online, total))
        nightsCache = {}
        for _, a in ipairs((FT.Loot.Attendance())) do nightsCache[a.name] = a.nights end
        newestCache = Newest()
        P.every.list:SetItems(names, true)
    end
end

function P.Dirty() if P.every then P.every.list:Refresh() end end

FT.On("FT_ROSTER_CHANGED", function()
    if P.every and P.every:IsVisible() then P.Show() end
end)
FT.On("FT_ROSTER_SET", function()
    if P.roster and P.roster:IsVisible() then FT.RosterView.Show(P.roster) end
end)

