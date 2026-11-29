-- GHCLabs: the Officer tab's pages (Now, Raiders, Bank), the roster view, and the test panel.
--   Now: everything that needs an officer, each with its buttons. Nothing there: nothing needs you.
--   Raiders: every raider by list, their place and standing in a word; click one to move them and see their
--   card (gear, bags). Roster: who's in Group 1, Group 2 or on the bench (one roster for a 20 or 40).
--   Bank: Raid mats (who has what, where it goes) and the guild bank.
--   The test panel: test mode's buttons (Extra/Logic10.lua).
local ADDON, FT = ...
local UI, L, D = FT.UI, FT.L, FT.Data
local Lab, Team = FT.Lab, FT.Team
local R, Mats, Bank, Test = FT.RaidRoster, FT.Mats, FT.Bank, FT.Test

local PAD, GAP = 14, 12
local function TS() return tonumber(FT.S and FT.S.textSize) or 0 end

local function Head(p, title)
    local t = UI.Title(p, 20, "text")
    t:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    t:SetText(title)
    local lead = UI.Text(p, 13, "muted")
    lead:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
    lead:SetPoint("RIGHT", -PAD, 0)
    return t, lead
end

---------------------------------------------------------------------------
-- Now
---------------------------------------------------------------------------
local N = {}
FT.Pages.now = N

function N.Build(p)
    N.title, N.lead = Head(p, L["Now"])
    N.test = UI.Button(p, L["Test mode"], nil, 26, "default", function() FT.TestPanel.Show() end)
    N.test:FitText(30)
    N.test:SetPoint("TOPRIGHT", -PAD, -PAD)
    N.list = UI.List(p, {
        rowHeight = UI.RowH(54) + 2 * TS(),
        setup = function(row)
            row.icon = UI.Icon(row, 30)
            row.icon:SetPoint("LEFT", 10, 0)
            row.star = Lab.Star(row, 18)
            row.star:SetPoint("CENTER", row.icon, "TOPRIGHT", -2, -2)
            row.btns = {}
            for i = 1, 3 do
                local b = UI.Button(row, "", 88, 28, "default")
                row.btns[i] = b
            end
            row.btns[3]:SetPoint("RIGHT", -10, 0)
            row.btns[2]:SetPoint("RIGHT", row.btns[3], "LEFT", -6, 0)
            row.btns[1]:SetPoint("RIGHT", row.btns[2], "LEFT", -6, 0)
            row.head = UI.Text(row, 12, "accent")
            row.head:SetPoint("BOTTOMLEFT", 10, 6)
            row.head:SetPoint("RIGHT", -10, 0)
            row.text = UI.Text(row, 14, "text")
            row.sub = UI.Text(row, 12, "muted")
        end,
        update = function(row, r)
            local head = r.head ~= nil
            row.head:SetShown(head)
            row.text:SetShown(not head)
            row.sub:SetShown(not head)
            if head then
                row.icon:Hide(); row.star:Hide()
                for _, b in ipairs(row.btns) do b:Hide() end
                row.head:SetText(string.upper(r.head))
                return
            end
            row.icon:SetShown(r.id ~= nil)
            if r.id then row.icon:SetItem(r.id) end
            row.star:SetStar(r.id and Lab.StarOf(r.id) or nil)
            -- the buttons, right to left
            local list = {}
            for _, b in ipairs(r.btns or {}) do if b then list[#list + 1] = b end end
            local shown = {}
            for i = 1, 3 do
                local spec = list[i - (3 - #list)]
                local b = row.btns[i]
                b:SetShown(spec ~= nil)
                if spec then
                    b:SetLabel(spec[1])
                    b:FitText(24)
                    if b:GetWidth() < 70 then b:SetWidth(70) end
                    b.onClick = function(self) spec[2](self); if N.list:IsVisible() then N.Show() end end
                    shown[#shown + 1] = b
                end
            end
            local left = r.id and 50 or 12
            local rightOf = shown[1]
            row.text:ClearAllPoints()
            row.text:SetPoint("TOPLEFT", left, -8)
            if rightOf then row.text:SetPoint("RIGHT", rightOf, "LEFT", -10, 0) else row.text:SetPoint("RIGHT", -10, 0) end
            row.sub:ClearAllPoints()
            row.sub:SetPoint("BOTTOMLEFT", left, 8)
            if rightOf then row.sub:SetPoint("RIGHT", rightOf, "LEFT", -10, 0) else row.sub:SetPoint("RIGHT", -10, 0) end
            UI.FitBits(row.text, r.text or "")
            UI.FitBits(row.sub, r.sub or "")
            if not r.sub then
                row.text:ClearAllPoints()
                row.text:SetPoint("LEFT", left, 0)
                row.text:SetPoint("RIGHT", rightOf or row, rightOf and "LEFT" or "RIGHT", -10, 0)
            end
        end,
        onEnter = function(row, r)
            if r.id then Lab.ItemTip(row, r.id) end
            if r.who then Lab.PlayerTip(row, r.who) end
        end,
    })
    N.list:SetPoint("TOPLEFT", N.lead, "BOTTOMLEFT", -2, -14)
    N.list:SetPoint("BOTTOMRIGHT", -PAD, PAD)
end

function N.Show()
    N.lead:SetText(L["What needs an officer right now, with its buttons on it. Everything else runs by itself."])
    local rows, n = FT.Now.Rows()
    N.list:SetItems(rows, true)
    FT.Pages.officer.SetCount(n)
end
FT.On("FT_NOW_CHANGED", function()
    if N.list and N.list:IsVisible() then N.Show()
    elseif FT.Pages.officer.SetCount then FT.Pages.officer.SetCount(FT.Now.Count()) end
end)
C_Timer.NewTicker(1, function()
    if not (N.list and N.list:IsVisible()) then return end
    for _, e in ipairs(FT.Calls.list) do if e.status == "waiting" then N.Show() return end end
end)

---------------------------------------------------------------------------
-- The roster view (officers set it; raiders read it)
---------------------------------------------------------------------------
local RV = {}
FT.RosterView = RV

local function Column(parent, f)
    local c = UI.Panel(parent, "bg1", "line")
    c.title = UI.Title(c, 15, "text")
    c.title:SetPoint("TOPLEFT", 14, -12)
    c.title:SetPoint("RIGHT", -14, 0)
    c.mix = UI.Text(c, 12, "muted")
    c.mix:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -4)
    c.mix:SetPoint("RIGHT", -14, 0)
    c.list = UI.List(c, {
        rowHeight = UI.RowH(28),
        setup = function(row)
            row.role = UI.Text(row, 12, "dim", "RIGHT")
            row.role:SetPoint("RIGHT", -10, 0)
            row.role:SetWidth(UI.Size(12) * 7)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("LEFT", 10, 0)
            row.text:SetPoint("RIGHT", row.role, "LEFT", -6, 0)
        end,
        update = function(row, name)
            local me = name == D.me
            row.text:SetText(Lab.Who(name) .. (R.IsOfficer(name) and FT.C("gold", "  " .. L["officer"]) or "") .. (me and FT.C("dim", "  " .. L["(you)"]) or ""))
            row.role:SetText(D.roleName[R.RoleOf(name) or ""] and FT.C("dim", D.roleName[R.RoleOf(name)]) or "")
        end,
        onClick = function(name) if f.editable then f.selected = name; RV.Show(f) end end,
        isSelected = function(name) return name == f.selected or (not f.editable and name == D.me) end,
        onEnter = function(row, name) Lab.PlayerTip(row, name) end,
    })
    c.list:SetPoint("TOPLEFT", c.mix, "BOTTOMLEFT", -4, -10)
    c.list:SetPoint("BOTTOMRIGHT", -6, 6)
    return c
end

-- editable: officers' copy
function RV.Build(p, top, editable)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", -2, -12)
    f:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    f.editable = editable
    f.info = UI.Text(f, 13, "text")
    f.info:SetPoint("TOPLEFT", 2, 0)
    if editable then
        f.suggest = UI.Button(f, L["Suggest groups"], nil, 26, "primary", function()
            R.SetAll(R.Suggest(), R.Size())
            FT.Print(L["groups suggested: an officer, tanks and healers in each, raiders who need the same drops split up. Swap anyone you like."])
            RV.Show(f)
        end)
        f.suggest:FitText(30)
        f.suggest:SetPoint("TOPRIGHT", 0, 4)
        f.clear = UI.Button(f, L["Clear"], nil, 26, "default", function() R.Clear(); f.selected = nil; RV.Show(f) end)
        f.clear:FitText(30)
        f.clear:SetPoint("RIGHT", f.suggest, "LEFT", -8, 0)
        f.info:SetPoint("RIGHT", f.clear, "LEFT", -12, 0)
        -- the move bar: the chosen raider, then where they go
        f.bar = UI.Panel(f, "bg2", "line")
        f.bar:SetPoint("BOTTOMLEFT", 0, 0)
        f.bar:SetPoint("BOTTOMRIGHT", 0, 0)
        f.bar:SetHeight(UI.RowH(46))
        f.who = UI.Text(f.bar, 14, "text")
        f.who:SetPoint("LEFT", 14, 0)
        f.moves = {}
        local moves = { { 1, L["Group 1"] }, { 2, L["Group 2"] }, { 0, L["Bench"] }, { false, L["Off the roster"] } }
        local prev
        for i = #moves, 1, -1 do
            local m = moves[i]
            local b = UI.Button(f.bar, m[2], nil, 30, "default", function()
                if not f.selected then return end
                R.Set(f.selected, m[1] ~= false and m[1] or nil)
                RV.Show(f)
            end)
            b:FitText(28)
            if b:GetWidth() < 96 then b:SetWidth(96) end
            if prev then b:SetPoint("RIGHT", prev, "LEFT", -8, 0) else b:SetPoint("RIGHT", -10, 0) end
            b.k = m[1]
            f.moves[i] = b
            prev = b
        end
        f.who:SetPoint("RIGHT", prev, "LEFT", -12, 0)
    else
        f.info:SetPoint("RIGHT", 0, 0)
    end
    f.cols = {}
    for i = 1, 3 do f.cols[i] = Column(f, f) end
    UI.OnSize(f, function(_, w, h)
        local n = f.n or 3
        local cw = (w - GAP * (n - 1)) / n
        local top = UI.RowH(30)
        local bottom = editable and (UI.RowH(46) + GAP) or 0
        for i, c in ipairs(f.cols) do
            c:ClearAllPoints()
            c:SetShown(i <= n)
            c:SetPoint("TOPLEFT", (i - 1) * (cw + GAP), -top)
            c:SetSize(cw, math.max(60, h - top - bottom))
        end
    end)
    return f
end

function RV.Show(f)
    local size = R.Size()
    local groups = R.Groups(size)
    local n = groups + 1
    if f.n ~= n then
        f.n = n
        local w, h = f:GetWidth() or 0, f:GetHeight() or 0
        if w > 0 then
            local cw = (w - GAP * (n - 1)) / n
            local top = UI.RowH(30)
            local bottom = f.editable and (UI.RowH(46) + GAP) or 0
            for i, c in ipairs(f.cols) do
                c:ClearAllPoints()
                c:SetShown(i <= n)
                c:SetPoint("TOPLEFT", (i - 1) * (cw + GAP), -top)
                c:SetSize(cw, math.max(60, h - top - bottom))
            end
        end
    end
    local r = R.Get()
    local has = r and r.g and next(r.g) ~= nil
    local raid = select(2, FT.Share.NextRaid())
    local what = (raid or (D.live and L["The next raid"] or L["Barrow Deeps"])) .. "  ·  " .. string.format(L["%d players"], size)
    if f.editable then
        UI.FitBits(f.info, what .. "  ·  " .. (has and L["Click a raider, then where they go. Everyone sees it."] or L["No roster yet: Suggest groups fills it in one click."]))
    else
        UI.FitBits(f.info, what .. "  ·  " .. (has and (FT.C("accent", L["You:"]) .. " " .. (R.MyLine() or "")) or L["The officers haven't made the roster yet."]))
    end
    for i = 1, n do
        local c = f.cols[i]
        local k = i <= groups and (groups == 2 and i or 1) or 0
        local names = R.Members(k)
        if k == 0 and f.editable then
            -- everyone on a list who isn't placed yet goes with the bench
            for _, name in ipairs(R.Pool()) do if r == nil or r.g == nil or r.g[name] == nil then names[#names + 1] = name end end
        end
        c:Show()
        c.title:SetText(k == 0 and L["Bench"] or (groups == 2 and string.format(L["Group %d"], k) or L["Roster"]))
        local leads = k > 0 and R.Leads(k) or {}
        UI.FitBits(c.mix, k == 0 and string.format(L["%d raiders"], #names)
            or (R.Mix(k) .. (#leads > 0 and ("  ·  " .. L["led by"] .. " " .. table.concat(leads, ", ")) or ("  ·  " .. FT.C("down", L["no officer"])))))
        c.list:SetItems(names, true)
        c.list:SetEmptyText(k == 0 and L["Nobody on the bench."] or L["Nobody here yet."])
    end
    for i = n + 1, #f.cols do f.cols[i]:Hide() end
    if f.editable then
        local sel = f.selected
        f.who:SetText(sel and (Lab.Who(sel) .. FT.C("muted", "  ·  " .. (R.Where(sel) == nil and L["not placed"] or (R.Where(sel) == 0 and L["bench"] or string.format(L["Group %d"], R.Where(sel)))))) or FT.C("dim", L["Pick a raider"]))
        for _, b in ipairs(f.moves) do
            local show = not (groups == 1 and b.k == 2)
            b:SetShown(show)
            b:SetUsable(sel ~= nil)
            b:SetActive(sel ~= nil and R.Where(sel) == (b.k ~= false and b.k or nil))
            if b.k == 1 then b:SetLabel(groups == 2 and L["Group 1"] or L["Roster"]) end
        end
        f.suggest:SetShown(Lab.Officer())
        f.clear:SetShown(Lab.Officer() and has)
    end
end

---------------------------------------------------------------------------
-- Officer: Raiders (lists and cards, or the roster)
---------------------------------------------------------------------------
local OR = {}
FT.Pages.oraiders = OR
local orView = "lists"

function OR.Build(p)
    OR.title, OR.lead = Head(p, L["Raiders"])
    OR.seg = UI.Segmented(p, { { "lists", L["Lists and cards"] }, { "roster", L["Roster"] } }, function(v) orView = v; OR.Show() end, 26)
    OR.seg:SetPoint("TOPRIGHT", -PAD, -PAD)

    OR.left = CreateFrame("Frame", nil, p)
    OR.left:SetPoint("TOPLEFT", OR.lead, "BOTTOMLEFT", -2, -14)
    OR.left:SetPoint("BOTTOMLEFT", PAD, PAD)
    OR.left:SetWidth(330)
    OR.box = UI.Panel(OR.left, "bg2", "line")
    OR.box:SetPoint("BOTTOMLEFT")
    OR.box:SetPoint("BOTTOMRIGHT")
    OR.box:SetHeight(UI.RowH(152) + 6 * TS())
    OR.list = UI.List(OR.left, {
        rowHeight = UI.RowH(28),
        setup = function(row)
            row.word = UI.Text(row, 12, "muted", "RIGHT")
            row.word:SetPoint("RIGHT", -10, 0)
            row.word:SetWidth(UI.Size(12) * 6)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("LEFT", 10, 0)
            row.text:SetPoint("RIGHT", row.word, "LEFT", -6, 0)
        end,
        update = function(row, r)
            if r.head then
                row.word:SetText("")
                row.text:SetText(FT.C("accent", string.upper(r.head)))
                return
            end
            row.text:SetText((r.place and FT.C("muted", r.place .. ".  ") or "") .. Lab.Who(r.name))
            local word = (r.word or ""):gsub(" " .. L["standing"] .. "$", "")
            row.word:SetText(word)
        end,
        onClick = function(r) if r.name then OR.selected = r.name; OR.Show() end end,
        isSelected = function(r) return r.name ~= nil and r.name == OR.selected end,
        onEnter = function(row, r) if r.name then Lab.PlayerTip(row, r.name) end end,
    })
    OR.list:SetPoint("TOPLEFT")
    OR.list:SetPoint("BOTTOMRIGHT", OR.box, "TOPRIGHT", 0, GAP)

    OR.who = UI.Text(OR.box, 14, "text")
    OR.who:SetPoint("TOPLEFT", 12, -12)
    OR.who:SetPoint("RIGHT", -12, 0)
    OR.moves = {}
    local moves = { { "up", L["Up one"] }, { "down", L["Down one"] }, { "bottom", L["To the bottom"] }, { "off", L["Off the lists"] } }
    for i, m in ipairs(moves) do
        local b = UI.Button(OR.box, m[2], 147, 30, "default", function()
            local name = OR.selected
            if not name then return end
            local role, place = R.RoleOf(name), nil
            for j, n in ipairs(D.lists[role or ""] or {}) do if n == name then place = j end end
            local Move = FT.Pages.olists.Move
            if m[1] == "off" then Move(name, "off")
            elseif role and place then Move(name, role, m[1] == "up" and place - 1 or m[1] == "down" and place + 1 or 999) end
            OR.Show()
        end)
        b:SetPoint("TOPLEFT", OR.who, "BOTTOMLEFT", ((i - 1) % 2) * 155, -10 - math.floor((i - 1) / 2) * 36)
        OR.moves[i] = b
    end
    local opts = {}
    for _, r in ipairs(D.roles) do opts[#opts + 1] = { r.key, D.roleName[r.key] } end
    OR.listLabel = UI.Text(OR.box, 12, "muted")
    OR.listLabel:SetPoint("TOPLEFT", OR.moves[3], "BOTTOMLEFT", 0, -12)
    OR.listLabel:SetText(L["Their list:"])
    function OR.PickList(v)
        if OR.selected then FT.Pages.olists.Move(OR.selected, v, 999); OR.Show() end
    end
    OR.role = UI.Dropdown(OR.box, 190, opts, function(v) OR.PickList(v) end)
    OR.role:SetPoint("LEFT", OR.listLabel, "RIGHT", 10, 0)

    OR.card = FT.Profile.New(p)
    OR.card:SetPoint("TOPLEFT", OR.left, "TOPRIGHT", GAP, 0)
    OR.card:SetPoint("BOTTOMRIGHT", -PAD, PAD)

    OR.roster = RV.Build(p, OR.lead, true)
end

function OR.Show()
    OR.seg:SetValue(orView)
    local lists = orView == "lists"
    OR.left:SetShown(lists)
    OR.card:SetShown(lists)
    OR.roster:SetShown(not lists)
    if not lists then
        OR.lead:SetText(L["Who's in each group for the next raid. Gold won in any group sends you to the bottom of the shared list."])
        RV.Show(OR.roster)
        return
    end
    OR.lead:SetText(L["Every raider by their list. Click one: move them, and see their card, gear and bags."])
    local rows, placed = {}, {}
    for _, r in ipairs(D.roles) do
        rows[#rows + 1] = { head = D.roleName[r.key] }
        for i, n in ipairs(D.lists[r.key] or {}) do
            placed[n] = true
            rows[#rows + 1] = { name = n, place = i, role = r.key, word = FT.Memory.Standing(n).word }
        end
    end
    local loose = {}
    for name in pairs(D.players) do if not placed[name] then loose[#loose + 1] = name end end
    table.sort(loose)
    if #loose > 0 then
        rows[#rows + 1] = { head = L["Not on a list"] }
        for _, n in ipairs(loose) do rows[#rows + 1] = { name = n, word = FT.Memory.Standing(n).word } end
    end
    OR.list:SetItems(rows, true)
    if not OR.selected or not D.players[OR.selected] then
        for _, r in ipairs(rows) do if r.name then OR.selected = r.name break end end
    end
    local name = OR.selected
    local role, place
    for _, r in ipairs(rows) do if r.name == name then role, place = r.role, r.place end end
    UI.FitBits(OR.who, name and (Lab.Who(name) .. FT.C("muted", "  ·  " .. (role and string.format(L["#%d of %d on %s"], place, #D.lists[role], D.roleName[role]) or L["not on a list"]))) or FT.C("dim", L["Pick a raider"]))
    for i, b in ipairs(OR.moves) do b:SetUsable(name ~= nil and (role ~= nil or i == 4)) end
    OR.role:SetValue(role)
    if name then FT.Profile.Fill(OR.card, name, name ~= D.me) end
end
FT.On("FT_BAGS_CHANGED", function() if OR.card and OR.card:IsVisible() then OR.Show() end end)
FT.On("FT_ROSTER_SET", function() if OR.roster and OR.roster:IsVisible() then RV.Show(OR.roster) end end)

-- a raider's card, from anywhere (officers)
function FT.OpenRaider(who)
    OR.selected = who
    orView = "lists"
    FT.Show("oraiders")
end

---------------------------------------------------------------------------
-- Officer: Bank (raid mats and the guild bank)
---------------------------------------------------------------------------
local BK = {}
FT.Pages.bank = BK
local bkView = "mats"

local function ToMenu(anchor, id)
    UI.Confirm({
        title = string.format(L["Where %s goes"], FT.ItemText(id)),
        text = L["A crafter's name, or bank for the guild bank. Every raider holding it sees it on their profile."],
        input = Mats.Where(id) or "",
        ok = L["Save and share"],
        onOK = function(text)
            text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
            if text:lower() == "bank" or text:lower() == "guild bank" then text = "bank" end
            Mats.SetTo(id, text)
            BK.Show()
        end,
    })
end

function BK.Build(p)
    BK.title, BK.lead = Head(p, L["Bank"])
    BK.seg = UI.Segmented(p, { { "mats", L["Raid mats"] }, { "bank", L["Guild bank"] } }, function(v) bkView = v; BK.Show() end, 26)
    BK.seg:SetPoint("TOPRIGHT", -PAD, -PAD)
    BK.sample = Lab.SampleTag(p)
    BK.sample:SetPoint("RIGHT", BK.seg, "LEFT", -12, 0)
    BK.list = UI.List(p, {
        rowHeight = UI.RowH(46) + 2 * TS(),
        setup = function(row)
            row.icon = UI.Icon(row, 28)
            row.icon:SetPoint("LEFT", 10, 0)
            row.given = UI.Button(row, L["Given"], 84, 28, "default")
            row.given:SetPoint("RIGHT", -10, 0)
            row.to = UI.Button(row, L["Goes to..."], 104, 28, "default")
            row.to:SetPoint("RIGHT", row.given, "LEFT", -6, 0)
            row.right = UI.Text(row, 14, "text", "RIGHT")
            row.right:SetPoint("RIGHT", -12, 0)
            row.right:SetWidth(UI.Size(14) * 5)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("TOPLEFT", 48, -6)
            row.sub = UI.Text(row, 12, "muted")
            row.sub:SetPoint("BOTTOMLEFT", 48, 6)
        end,
        update = function(row, r)
            row.icon:SetItem(r.id)
            local mats = r.who ~= nil
            row.given:SetShown(mats and Lab.Officer() and r.owed > 0)
            row.to:SetShown(mats and Lab.Officer())
            row.right:SetShown(not mats)
            local anchor = mats and (Lab.Officer() and row.to or nil) or row.right
            for _, t in ipairs({ row.text, row.sub }) do
                t:SetPoint("RIGHT", anchor or row, anchor and "LEFT" or "RIGHT", -10, 0)
            end
            if mats then
                UI.FitBits(row.text, Lab.Who(r.who) .. "  ·  " .. r.n .. " " .. FT.ItemText(r.id))
                local state = r.owed > 0 and FT.C("gold", string.format(L["still has %d"], r.owed)) or FT.C("up", L["all handed over"])
                UI.FitBits(row.sub, L["Goes to"] .. " " .. Mats.ToText(r.to) .. "  ·  " .. state .. "  ·  " .. FT.AgoTime(r.last))
                row.given.onClick = function() Mats.MarkGiven(r.who, r.id); BK.Show() end
                row.to.onClick = function(self) ToMenu(self, r.id) end
            else
                UI.FitBits(row.text, FT.ItemText(r.id))
                UI.FitBits(row.sub, r.tab or "")
                row.right:SetText(tostring(r.n))
            end
        end,
        onEnter = function(row, r)
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetItemByID, GameTooltip, r.id)
            GameTooltip:Show()
        end,
    })
    BK.list:SetPoint("TOPLEFT", BK.lead, "BOTTOMLEFT", -2, -14)
    BK.list:SetPoint("BOTTOMRIGHT", -PAD, PAD)
end

function BK.Show()
    BK.seg:SetValue(bkView)
    BK.sample:SetShown(true)
    if bkView == "mats" then
        BK.lead:SetText(L["Every crafting material looted in a raid, by who has it. Say once where each kind goes; a trade to them (or a deposit in the guild bank) marks it given."])
        BK.list:SetEmptyText(L["No raid mats looted yet."])
        BK.list:SetItems(Mats.Rows(), true)
    else
        local b = Bank.Get()
        if b then
            local g = math.floor((b.money or 0) / 10000)
            BK.lead:SetText(string.format(L["Last read by %s, %s  ·  %s gold  ·  %d tabs. Officers' copies read it each time one opens the guild bank."], FT.Name(b.by or "?"), FT.AgoTime(b.ts), BreakUpLargeNumbers and BreakUpLargeNumbers(g) or tostring(g), #(b.tabs or {})))
        else
            BK.lead:SetText(L["Not read yet: open the guild bank once and your copy reads every tab you can see, for the other officers too."])
        end
        BK.list:SetEmptyText(L["Nothing to show yet."])
        BK.list:SetItems(Bank.Rows(), true)
    end
end
FT.On("FT_MATS_CHANGED", function() if BK.list and BK.list:IsVisible() then BK.Show() end end)
FT.On("FT_BANK_CHANGED", function() if BK.list and BK.list:IsVisible() then BK.Show() end end)

---------------------------------------------------------------------------
-- The test panel
---------------------------------------------------------------------------
local TP = {}
FT.TestPanel = TP
local panel

local SCENES = {
    { "gold", L["Gold drop"] }, { "close", L["Close call"] }, { "new", L["New item"] }, { "three", L["3 drops at once"] },
    { "silver", L["Silver drop"] }, { "ready", L["Ready check"] }, { "boss", L["Boss kill"] }, { "newraider", L["New raider"] },
    { "split", L["Two 10-man groups"] }, { "mats", L["Raid mats"] },
}

local function BuildPanel()
    panel = CreateFrame("Frame", "GHCLabsTest", UIParent, UI.EdgeTemplate())
    panel:SetFrameStrata("HIGH")
    panel:SetToplevel(true)
    panel:SetSize(330, 100)
    panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -40, -160)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    panel:SetScale(FT.S.scale or 1)
    UI.Skin(panel, "popup", "bg1")
    table.insert(UISpecialFrames, "GHCLabsTest")
    panel.title = UI.Title(panel, 16, "text")
    panel.title:SetPoint("TOPLEFT", 16, -14)
    panel.title:SetText(L["Test"])
    panel.x = UI.CloseButton(panel, function() panel:Hide() end, 24)
    panel.x:SetPoint("TOPRIGHT", -4, -4)
    panel.tag = UI.Text(panel, 11, "orange", "RIGHT")
    panel.tag:SetPoint("RIGHT", panel.x, "LEFT", -6, 0)
    panel.tag:SetText(L["Only you see this"])
    panel.view = UI.Segmented(panel, { { "officer", L["See as officer"] }, { "raider", L["See as raider"] } }, function(v) Test.SetView(v) end, 28)
    panel.night = UI.Button(panel, L["Play a full raid night"], 298, 34, "primary", function() Test.Night() end)
    panel.btns = {}
    for i, s in ipairs(SCENES) do
        panel.btns[i] = UI.Button(panel, s[2], 145, 30, "default", function() Test.Play(s[1]) end)
    end
    panel.note = UI.Text(panel, 11, "dim")
    panel.stop = UI.Button(panel, L["End test"], 298, 30, "default", function() Test.Stop(); TP.Draw() end)
end

function TP.Draw()
    if not panel then return end
    local y = 14 + UI.Size(16) + 14
    local officer = FT.Officers.IsMe()
    panel.view:SetShown(officer)
    if officer then
        panel.view:ClearAllPoints()
        panel.view:SetPoint("TOPLEFT", 16, -y)
        panel.view:SetValue(FT.state.tools ~= false and "officer" or "raider")
        y = y + 28 + 10
    end
    panel.night:ClearAllPoints()
    panel.night:SetPoint("TOPLEFT", 16, -y)
    y = y + 34 + 10
    for i, b in ipairs(panel.btns) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 16 + ((i - 1) % 2) * 153, -(y + math.floor((i - 1) / 2) * 36))
    end
    y = y + math.ceil(#panel.btns / 2) * 36 + 6
    panel.note:ClearAllPoints()
    panel.note:SetPoint("TOPLEFT", 16, -y)
    local h = UI.Wrap(panel.note, Test.on and L["Test mode is on: made-up raiders on every screen. Nothing reaches the guild or the raid."]
        or L["Any button starts test mode: made-up raiders on every screen, nothing reaches anyone."], 298)
    y = y + h + 10
    panel.stop:ClearAllPoints()
    panel.stop:SetPoint("TOPLEFT", 16, -y)
    panel.stop:SetShown(Test.on)
    if Test.on then y = y + 30 end
    panel:SetHeight(y + 16)
end

function TP.Show()
    if not panel then BuildPanel() end
    if not Test.on then Test.Start() end
    TP.Draw()
    panel:Show()
    panel:Raise()
end
function TP.Frame() return panel end
FT.On("FT_TEST_CHANGED", function() if panel and panel:IsShown() then TP.Draw() end end)
