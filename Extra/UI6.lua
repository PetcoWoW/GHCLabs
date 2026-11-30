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
-- The roster view (officers set it on Officer, Roster; raiders read it on Raiders, Roster)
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
    c.miss = UI.Text(c, 12, "gold")
    c.miss:SetPoint("TOPLEFT", c.mix, "BOTTOMLEFT", 0, -3)
    c.miss:SetPoint("RIGHT", -14, 0)
    c.list = UI.List(c, {
        rowHeight = UI.RowH(28),
        setup = function(row)
            row.role = UI.Text(row, 12, "dim", "RIGHT")
            row.role:SetPoint("RIGHT", -10, 0)
            row.role:SetWidth(UI.Size(12) * 8)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("LEFT", 10, 0)
            row.text:SetPoint("RIGHT", row.role, "LEFT", -6, 0)
        end,
        update = function(row, name)
            local me = name == D.me
            UI.FitBits(row.text, Lab.Who(name) .. (R.IsOfficer(name) and FT.C("gold", "  " .. L["officer"]) or "") .. (me and FT.C("dim", "  " .. L["(you)"]) or ""))
            local roles = R.RoleWords(name)
            row.role:SetText(roles ~= "" and FT.C("blue", roles) or (D.roleName[R.RoleOf(name) or ""] and FT.C("dim", D.roleName[R.RoleOf(name)]) or ""))
        end,
        onClick = function(name) if f.editable then f.selected = name; RV.Show(f) end end,
        isSelected = function(name) return name == f.selected or (not f.editable and name == D.me) end,
        onEnter = function(row, name) Lab.PlayerTip(row, name) end,
    })
    c.list:SetPoint("TOPLEFT", c.miss, "BOTTOMLEFT", -4, -8)
    c.list:SetPoint("BOTTOMRIGHT", -6, 6)
    return c
end

-- editable: officers' copy
function RV.Build(p, top, editable)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", -2, -12)
    f:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    f.editable = editable
    local opts = {}
    for _, k in ipairs(D.raidOrder) do opts[#opts + 1] = { k, FT.Sample.raidInfo[k].name .. " (" .. FT.Sample.raidInfo[k].size .. ")" } end
    f.raid = UI.Segmented(f, opts, function(v) R.key = v; f.selected = nil; RV.Show(f) end, 24)
    f.raid:SetPoint("TOPLEFT", 0, 0)
    f.info = UI.Text(f, 12, "muted")
    f.info:SetPoint("TOPLEFT", f.raid, "BOTTOMLEFT", 2, -8)
    f.info:SetPoint("RIGHT", 0, 0)
    -- the comp: tanks, healers, DPS and the raid's buffs (raid-wide in Forever)
    f.buffs = UI.Text(f, 12, "text")
    f.buffs:SetPoint("TOPLEFT", f.info, "BOTTOMLEFT", 0, -8)
    f.buffs:SetPoint("RIGHT", 0, 0)
    if editable then
        f.suggest = UI.Button(f, L["Suggest groups"], nil, 26, "primary", function()
            R.SetAll(R.Suggest(), R.Key())
            FT.Print(L["groups suggested: an officer, tanks and healers in each, the raid buffs covered, raiders who need the same drops split up. Swap anyone you like."])
            RV.Show(f)
        end)
        f.suggest:FitText(30)
        f.suggest:SetPoint("TOPRIGHT", 0, 2)
        f.clear = UI.Button(f, L["Clear"], nil, 26, "default", function() R.Clear(R.Key()); f.selected = nil; RV.Show(f) end)
        f.clear:FitText(30)
        f.clear:SetPoint("RIGHT", f.suggest, "LEFT", -8, 0)
        -- presets: save this roster by name, apply one later (shared with officers)
        f.save = UI.Button(f, L["Save as preset"], nil, 24, "default", function()
            if f.nameBox:IsShown() then
                local name = f.nameBox:GetText()
                if R.SavePreset(name, R.Key()) then FT.Print(string.format(L["preset saved: %s"], name)) end
                f.nameBox:SetText(""); f.nameBox:Hide(); f.nameBox:ClearFocus()
                RV.Show(f)
            else
                f.nameBox:Show(); f.nameBox:SetFocus()
                f.save:SetLabel(L["Save"])
            end
        end)
        f.save:FitText(24)
        f.save:SetPoint("TOPRIGHT", f.suggest, "BOTTOMRIGHT", 0, -6)
        f.nameBox = UI.Input(f, 160, 24, L["Preset name"], nil, function() f.save.onClick(f.save) end)
        f.nameBox:SetPoint("RIGHT", f.save, "LEFT", -8, 0)
        f.nameBox:Hide()
        f.presets = UI.Dropdown(f, 170, {}, function(v)
            local what, name = v:match("^(%a+):(.*)$")
            if what == "apply" then
                local gone = R.ApplyPreset(name, R.Key()) or {}
                FT.Print(string.format(L["preset applied: %s"], name) .. (#gone > 0 and ("  " .. string.format(L["not around: %s"], table.concat(gone, ", "))) or ""))
            elseif what == "del" then
                R.DeletePreset(name, R.Key())
            end
            RV.Show(f)
        end)
        f.presets:SetPoint("RIGHT", f.save, "LEFT", -8, 0)
        -- the move bar: the chosen raider, where they go, and their raid role
        f.bar = UI.Panel(f, "bg2", "line")
        f.bar:SetPoint("BOTTOMLEFT", 0, 0)
        f.bar:SetPoint("BOTTOMRIGHT", 0, 0)
        f.bar:SetHeight(UI.RowH(84))
        f.who = UI.Text(f.bar, 14, "text")
        f.who:SetPoint("TOPLEFT", 14, -12)
        f.moves = {}
        local moves = { { 1, L["Group 1"] }, { 2, L["Group 2"] }, { 0, L["Bench"] }, { false, L["Off the roster"] } }
        local prev
        for i = #moves, 1, -1 do
            local m = moves[i]
            local b = UI.Button(f.bar, m[2], nil, 30, "default", function()
                if not f.selected then return end
                R.Set(f.selected, m[1] ~= false and m[1] or nil, R.Key())
                RV.Show(f)
            end)
            b:FitText(28)
            if b:GetWidth() < 96 then b:SetWidth(96) end
            if prev then b:SetPoint("RIGHT", prev, "LEFT", -8, 0) else b:SetPoint("TOPRIGHT", -10, -8) end
            b.k = m[1]
            f.moves[i] = b
            prev = b
        end
        f.who:SetPoint("RIGHT", prev, "LEFT", -12, 0)
        f.roleLabel = UI.Text(f.bar, 12, "muted")
        f.roleLabel:SetPoint("BOTTOMLEFT", 14, 14)
        f.roleLabel:SetText(L["Raid role:"])
        f.roles = {}
        local rprev = f.roleLabel
        for i, r in ipairs(R.ROLES) do
            local b = UI.Button(f.bar, r[2], nil, 26, "default", function()
                if not f.selected then return end
                R.SetRole(f.selected, r[1], not R.Roles(f.selected)[r[1]])
                RV.Show(f)
            end)
            b:FitText(24)
            b:SetPoint("LEFT", rprev, "RIGHT", 10, 0)
            b.role = r[1]
            f.roles[i] = b
            rprev = b
        end
    end
    f.cols = {}
    for i = 1, 3 do f.cols[i] = Column(f, f) end
    local function Layout(w, h)
        local n = f.n or 3
        local cw = (w - GAP * (n - 1)) / n
        local top = UI.RowH(editable and 84 or 56)
        local bottom = editable and (UI.RowH(84) + GAP) or 0
        for i, c in ipairs(f.cols) do
            c:ClearAllPoints()
            c:SetShown(i <= n)
            c:SetPoint("TOPLEFT", (i - 1) * (cw + GAP), -top)
            c:SetSize(cw, math.max(60, h - top - bottom))
        end
    end
    f.Layout = Layout
    UI.OnSize(f, function(_, w, h) Layout(w, h) end)
    return f
end

function RV.Show(f)
    local key = R.Key()
    f.raid:SetValue(key)
    local size, groups = R.Size(key), R.Groups(key)
    local n = groups + 1
    if f.n ~= n then f.n = n; local w, h = f:GetWidth() or 0, f:GetHeight() or 0; if w > 0 then f.Layout(w, h) end end
    local r = R.Get(key)
    local has = r and r.g and next(r.g) ~= nil
    local line
    if f.editable then
        local mode = FT.S.raidMode or "auto"
        line = has and L["Click a raider, then where they go. Everyone sees it."] or L["No roster yet: Suggest groups fills it in one click."]
        if key == "ony" then line = L["Pug raid: no loot calls, soft reserves."] end
    else
        line = has and (FT.C("accent", L["You:"]) .. " " .. (R.MyLine(D.me, key) or "")) or L["The officers haven't made this roster yet."]
    end
    UI.FitBits(f.info, line)
    for i = 1, n do
        local c = f.cols[i]
        local k = i <= groups and (groups == 2 and i or 1) or 0
        local names = R.Members(k, key)
        if k == 0 and f.editable then
            for _, name in ipairs(R.Pool()) do if r == nil or r.g == nil or r.g[name] == nil then names[#names + 1] = name end end
        end
        c:Show()
        c.title:SetText(k == 0 and L["Bench"] or (groups == 2 and string.format(L["Group %d"], k) or L["In the raid"]))
        local leads = k > 0 and R.Leads(k, key) or {}
        UI.FitBits(c.mix, k == 0 and string.format(L["%d raiders"], #names)
            or (R.Mix(k, key) .. (#leads > 0 and ("  ·  " .. L["led by"] .. " " .. table.concat(leads, ", ")) or ("  ·  " .. FT.C("down", L["no officer"])))))
        c.miss:SetText("")
        c.list:SetItems(names, true)
        c.list:SetEmptyText(k == 0 and L["Nobody on the bench."] or L["Nobody here yet."])
    end
    for i = n + 1, #f.cols do f.cols[i]:Hide() end
    -- the comp line (officers): counts, then each raid buff ticked or missing
    if f.editable then
        local t, h, d = R.Counts(key)
        local bits = { string.format(L["%d tanks · %d healers · %d DPS"], t, h, d) }
        for _, b in ipairs(R.RaidBuffs(key)) do
            local label = b.need > 1 and string.format("%s %d/%d", b.label, math.min(b.have, b.need), b.need) or b.label
            bits[#bits + 1] = FT.C(b.ok and "up" or "down", (b.ok and "+" or "-") .. " " .. label)
        end
        UI.FitBits(f.buffs, has and table.concat(bits, "  ·  ") or "")
        -- the presets for this raid
        local opts = {}
        for _, n in ipairs(R.Presets(key)) do opts[#opts + 1] = { "apply:" .. n, string.format(L["Apply: %s"], n) } end
        for _, n in ipairs(R.Presets(key)) do opts[#opts + 1] = { "del:" .. n, FT.C("dim", string.format(L["Delete: %s"], n)) } end
        f.presets:SetOptions(opts)
        f.presets.label:SetText(#opts > 0 and string.format(L["Presets (%d)"], #opts / 2) or L["No presets yet"])
        f.presets:SetUsable(#opts > 0)
        if not f.nameBox:IsShown() then f.save:SetLabel(L["Save as preset"]) end
        f.save:SetShown(Lab.Officer() and has)
        f.presets:SetShown(Lab.Officer())
        f.info:SetPoint("RIGHT", f.presets, "LEFT", -8, 0)
    else
        f.buffs:SetText("")
    end
    if f.editable then
        local sel = f.selected
        local where = sel and R.Where(sel, key)
        UI.FitBits(f.who, sel and (Lab.Who(sel) .. FT.C("muted", "  ·  " .. (where == nil and L["not placed"] or (where == 0 and L["bench"] or (groups == 2 and string.format(L["Group %d"], where) or L["in the raid"]))))) or FT.C("dim", L["Pick a raider"]))
        for _, b in ipairs(f.moves) do
            b:SetShown(not (groups == 1 and b.k == 2))
            b:SetUsable(sel ~= nil)
            b:SetActive(sel ~= nil and where == (b.k ~= false and b.k or nil))
            if b.k == 1 then b:SetLabel(groups == 2 and L["Group 1"] or L["In the raid"]) end
        end
        if f.roleLabel then f.roleLabel:SetShown(FT.Feature("raidRoles")) end
        for _, b in ipairs(f.roles) do
            b:SetShown(FT.Feature("raidRoles"))
            b:SetUsable(sel ~= nil)
            b:SetActive(sel ~= nil and R.Roles(sel)[b.role] == true)
        end
        f.suggest:SetShown(Lab.Officer())
        f.clear:SetShown(Lab.Officer() and has)
    end
end

---------------------------------------------------------------------------
-- Officer: Roster (first: set it up before the raid)
---------------------------------------------------------------------------
local RO = {}
FT.Pages.oroster = RO
function RO.Build(p)
    RO.title, RO.lead = Head(p, L["Roster"])
    RO.test = UI.Button(p, L["Test mode"], nil, 26, "default", function() FT.TestPanel.Show() end)
    RO.test:FitText(30)
    RO.test:SetPoint("TOPRIGHT", -PAD, -PAD)
    RO.sr = UI.Button(p, L["Soft reserves"], nil, 26, "default", function() FT.OpenSoftRes() end)
    RO.sr:FitText(30)
    RO.sr:SetPoint("RIGHT", RO.test, "LEFT", -8, 0)
    RO.view = RV.Build(p, RO.lead, true)
end
function RO.Show()
    -- the resistance line before a raid that needs it (from everyone's prep)
    local line = L["Who's in each group, and what the raid brings. Everyone sees the groups."]
    local board, key = FT.Prep.Board()
    local st = key and FT.Prep.Settings(key)
    if st and st.target and st.school then
        local ok, n = 0, 0
        for _, b in ipairs(board) do if b.r then n = n + 1; if (b.r.resist or 0) >= st.target then ok = ok + 1 end end end
        line = string.format(L["%s resistance: %d of %d raiders have %d."], st.school:sub(1, 1):upper() .. st.school:sub(2), ok, n, st.target)
    end
    RO.lead:SetText(line)
    RO.sr:SetShown(R.Key() == "ony" and FT.Feature("softres"))
    if R.Key() == "ony" then RO.sr:SetLabel(string.format(L["Soft reserves (%d)"], FT.SoftRes.Count())); RO.sr:FitText(30) end
    RV.Show(RO.view)
end
FT.On("FT_SOFTRES_CHANGED", function() if RO.view and RO.view:IsVisible() then RO.Show() end end)

-- the soft reserve paste box (softres.it: Export, then paste here)
local srBox
function FT.OpenSoftRes()
    if not srBox then
        srBox = CreateFrame("Frame", "GHCLabsSoftRes", UIParent, UI.EdgeTemplate())
        srBox:SetSize(560, 330)
        srBox:SetPoint("CENTER", 0, 60)
        srBox:SetFrameStrata("DIALOG")
        srBox:EnableMouse(true)
        UI.Skin(srBox, "popup", "bg1")
        table.insert(UISpecialFrames, "GHCLabsSoftRes")
        srBox.title = UI.Title(srBox, 16, "text")
        srBox.title:SetPoint("TOPLEFT", 16, -14)
        srBox.title:SetText(L["Soft reserves"])
        local x = UI.CloseButton(srBox, function() srBox:Hide() end, 26)
        x:SetPoint("TOPRIGHT", -4, -4)
        srBox.hint = UI.Text(srBox, 12, "muted")
        srBox.hint:SetPoint("TOPLEFT", srBox.title, "BOTTOMLEFT", 0, -6)
        srBox.hint:SetPoint("RIGHT", -16, 0)
        srBox.hint:SetText(L["On softres.it: Export, copy it all, then paste it here (Ctrl+V)."])
        srBox.area = UI.Panel(srBox, "bg2", "line")
        srBox.area:SetPoint("TOPLEFT", srBox.hint, "BOTTOMLEFT", 0, -10)
        srBox.area:SetPoint("BOTTOMRIGHT", -16, 56)
        srBox.edit = CreateFrame("EditBox", nil, srBox.area)
        if srBox.edit.SetMultiLine then pcall(srBox.edit.SetMultiLine, srBox.edit, true) end
        srBox.edit:SetPoint("TOPLEFT", 8, -8)
        srBox.edit:SetPoint("BOTTOMRIGHT", -8, 8)
        srBox.edit:SetFont(UI.FONT, UI.Size(12), "")
        srBox.edit:SetAutoFocus(false)
        srBox.edit:SetScript("OnEscapePressed", function() srBox:Hide() end)
        srBox.count = UI.Text(srBox, 12, "text")
        srBox.count:SetPoint("BOTTOMLEFT", 16, 22)
        srBox.save = UI.Button(srBox, L["Save and share"], nil, 28, "primary", function()
            local list, n = FT.SoftRes.Parse(srBox.edit:GetText())
            FT.SoftRes.Set(list)
            FT.Print(string.format(L["%d soft reserves saved and sent to the raid."], n))
            srBox:Hide()
        end)
        srBox.save:FitText(30)
        srBox.save:SetPoint("BOTTOMRIGHT", -16, 14)
        srBox.clear = UI.Button(srBox, L["Clear them"], nil, 28, "default", function() FT.SoftRes.Clear(); srBox:Hide() end)
        srBox.clear:FitText(30)
        srBox.clear:SetPoint("RIGHT", srBox.save, "LEFT", -8, 0)
    end
    srBox.edit:SetText("")
    srBox.count:SetText(string.format(L["Now: %d soft reserves"], FT.SoftRes.Count()))
    srBox:Show()
    srBox.edit:SetFocus()
end
FT.On("FT_ROSTER_SET", function() if RO.view and RO.view:IsVisible() then RV.Show(RO.view) end end)

---------------------------------------------------------------------------
-- Officer: Raiders (lists and cards, or the roster)
---------------------------------------------------------------------------
local OR = {}
FT.Pages.oraiders = OR
local orView = "lists"

function OR.Build(p)
    OR.title, OR.lead = Head(p, L["Raiders"])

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

end

function OR.Show()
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

-- a raider's card, from anywhere (officers)
function FT.OpenRaider(who)
    OR.selected = who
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
    { "gold", L["A purple drops"] }, { "close", L["Too close: roll-off"] }, { "three", L["3 drops at once"] }, { "silver", L["A blue drops"] },
    { "pass", L["Everyone passes"] },
    { "ready", L["Ready check"] }, { "boss", L["Boss kill"] }, { "split", L["Two 10-man groups"] }, { "pugs", L["Pug raid (2SR)"] },
    { "fix", L["Something to fix"] }, { "mats", L["Raid mats"] },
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
    panel.tour = UI.Button(panel, L["Show me every screen"], 298, 30, "default", function() Test.Tour() end)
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
    y = y + 34 + 8
    panel.tour:ClearAllPoints()
    panel.tour:SetPoint("TOPLEFT", 16, -y)
    y = y + 30 + 10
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

---------------------------------------------------------------------------
-- Officer: People. Who the officers are (the guild's leaders always; anyone a leader makes one), and everyone
-- else: their line, attendance, whether they have GHCLabs. Leaders: Make officer on any row.
---------------------------------------------------------------------------
local PE = {}
FT.Pages.people = PE

local function Everyone()
    local seen, out = {}, {}
    local function Add(n) if n and not seen[n] then seen[n] = true; out[#out + 1] = n end end
    for n in pairs(D.players or {}) do Add(n) end
    for _, n in ipairs(FT.Roster.List()) do Add(n) end
    for _, o in ipairs(FT.Officers.List()) do Add(o.name) end
    table.sort(out)
    return out
end

function PE.Build(p)
    PE.title, PE.lead = Head(p, L["People"])
    PE.officers = UI.Text(p, 14, "text")
    PE.officers:SetPoint("TOPLEFT", PE.lead, "BOTTOMLEFT", 0, -12)
    PE.officers:SetPoint("RIGHT", -PAD, 0)
    PE.list = UI.List(p, {
        rowHeight = UI.RowH(34),
        setup = function(row)
            row.btn = UI.Button(row, "", 150, 26, "default")
            row.btn:SetPoint("RIGHT", -10, 0)
            row.word = UI.Text(row, 12, "muted", "RIGHT")
            row.word:SetPoint("RIGHT", row.btn, "LEFT", -12, 0)
            row.word:SetWidth(UI.Size(12) * 16)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("LEFT", 10, 0)
            row.text:SetPoint("RIGHT", row.word, "LEFT", -8, 0)
        end,
        update = function(row, n)
            local Off = FT.Officers
            local leader, officer = Off.IsLeader(n), Off.Is(n)
            local p0 = D.players[n] or {}
            local role, place = R.RoleOf(n), nil
            for i, x in ipairs(D.lists[role or ""] or {}) do if x == n then place = i end end
            UI.FitBits(row.text, Lab.Who(n) .. (leader and FT.C("gold", "  " .. L["guild leader"]) or (officer and FT.C("gold", "  " .. L["officer"]) or "")))
            local bits = {}
            if role and place then bits[#bits + 1] = string.format(L["#%d %s"], place, D.roleName[role] or role) end
            bits[#bits + 1] = string.format(L["%d of %d raids"], math.min(p0.att or 0, D.raids or 1), math.max(1, D.raids or 1))
            if not (FT.db.roster[n] or n == D.me) then bits[#bits + 1] = FT.C("down", L["no GHCLabs"]) end
            UI.FitBits(row.word, table.concat(bits, "  ·  "))
            local canSet = Off.IsLeaderMe() and not leader
            row.btn:SetShown(canSet)
            if canSet then
                row.btn:SetLabel(officer and L["Remove officer"] or L["Make officer"])
                row.btn.onClick = function()
                    Off.Set(n, not officer)
                    FT.Print(string.format(officer and L["%s is no longer an officer."] or L["%s is now an officer."], n))
                    PE.Show()
                end
            end
        end,
        onEnter = function(row, n) Lab.PlayerTip(row, n) end,
    })
    PE.list:SetPoint("TOPLEFT", PE.officers, "BOTTOMLEFT", -8, -12)
    PE.list:SetPoint("BOTTOMRIGHT", -PAD, PAD)
end

function PE.Show()
    PE.lead:SetText(FT.Officers.IsLeaderMe() and L["Officers run loot and the roster. Make anyone an officer here."]
        or L["Officers run loot and the roster. The guild's leaders make officers."])
    local names = {}
    for _, o in ipairs(FT.Officers.List()) do names[#names + 1] = FT.Name(o.name) end
    UI.FitBits(PE.officers, FT.C("accent", L["Officers:"]) .. " " .. (#names > 0 and table.concat(names, ", ") or FT.C("dim", L["none yet"])))
    PE.list:SetItems(Everyone(), true)
end
FT.On("FT_RANKS_CHANGED", function() if PE.list and PE.list:IsVisible() then PE.Show() end end)

-- someone new says hello: a leader's copy tells them who the officers are
local catchOfficers = Team.CatchUpMore
function Team.CatchUpMore(name, theirStamp)
    if catchOfficers then catchOfficers(name, theirStamp) end
    local o = FT.db.shared.officers
    if FT.Officers.IsLeaderMe() and o and (o.ts or 0) > (theirStamp or 0) then FT.Officers.Send("WHISPER", name) end
end
