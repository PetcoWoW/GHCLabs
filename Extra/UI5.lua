-- GHCLabs: the loot window and the star editor.
--   The loot window: small, above the game's roll window, movable (it remembers where), no sound. A starred item
--   drops: officers see the advisor's pick big, why, who's next, and Approve / Change; raiders see the rule in
--   plain words and their own place. An item nobody has starred yet (officers): Gold / Silver / None right on it.
--   Several drops stack ("1 of 3"). It goes when the roll ends. Settings can switch it off.
--   The star editor: one item's star, its list and the classes it's for (pre-ticked), on one small panel.
local ADDON, FT = ...
local UI, L, D = FT.UI, FT.L, FT.Data
local Lab, LW, Classes, Star = FT.Lab, FT.LootWin, FT.Classes, FT.StarIt

local W = 360

local win

local function SavePos()
    local point, _, rel, x, y = win:GetPoint(1)
    FT.db.lootPos = { point = point, rel = rel, x = x, y = y }
end

local function Place()
    win:ClearAllPoints()
    local p = FT.db and FT.db.lootPos
    if p and p.point then
        win:SetPoint(p.point, UIParent, p.rel or p.point, p.x or 0, p.y or 0)
    else
        -- above the game's roll window
        win:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 340)
    end
end
function FT.ResetLootWindow() if win then FT.db.lootPos = nil; Place() end end

local function Build()
    win = CreateFrame("Frame", "GHCLabsLoot", UIParent, UI.EdgeTemplate())
    win:SetFrameStrata("HIGH")
    win:SetSize(W, 200)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos() end)
    win:SetScale(FT.S.scale or 1)
    UI.Skin(win, "popup", "bg1")
    Place()

    win.x = UI.CloseButton(win, function() local e = LW.Shown(); if e then LW.Remove(e) end end, 24)
    win.x:SetPoint("TOPRIGHT", -4, -4)
    win.prev = UI.Button(win, "<", 24, 22, "default", function() LW.Step(-1) end)
    win.prev:SetPoint("TOPLEFT", 12, -10)
    win.next = UI.Button(win, ">", 24, 22, "default", function() LW.Step(1) end)
    win.page = UI.Text(win, 12, "muted")
    win.page:SetPoint("LEFT", win.prev, "RIGHT", 6, 0)
    win.next:SetPoint("LEFT", win.page, "RIGHT", 6, 0)
    win.tag = UI.Text(win, 11, "orange", "RIGHT")
    win.tag:SetPoint("RIGHT", win.x, "LEFT", -6, 0)

    win.icon = UI.Icon(win, 40)
    win.star = Lab.Star(win, 20)
    win.star:SetPoint("CENTER", win.icon, "TOPRIGHT", -2, -2)
    win.name = UI.Text(win, 15, "text")
    win.sub = UI.Text(win, 12, "muted")
    win.iconBtn = CreateFrame("Button", nil, win)
    win.iconBtn:SetAllPoints(win.icon)
    win.iconBtn:SetScript("OnEnter", function(self)
        local e = LW.Shown()
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if e.link and GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, e.link) else pcall(GameTooltip.SetItemByID, GameTooltip, e.id) end
        GameTooltip:Show()
    end)
    win.iconBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    win.box = UI.Panel(win, "bg2", "line")
    win.label = UI.Text(win.box, 12, "muted")
    win.big = UI.Title(win.box, 18, "text")
    win.why = UI.Text(win.box, 12, "muted")

    win.nextLine = UI.Text(win, 12, "muted")
    win.btns = {}
    for i = 1, 3 do
        win.btns[i] = UI.Button(win, "", 100, 30, i == 1 and "primary" or "default")
    end
    win.mine = UI.Text(win, 13, "text")
    win.foot = UI.Text(win, 11, "dim")
    win:Hide()
end

-- a text stacked under the last thing, wrapped to the window's width; returns its height
local function Stack(fs, text, y, x, w)
    fs:ClearAllPoints()
    if not text or text == "" then fs:SetText(""); fs:Hide() return 0 end
    fs:Show()
    fs:SetPoint("TOPLEFT", x or 16, -y)
    return UI.Wrap(fs, text, w or (W - 32)) or fs:GetHeight()
end

local function Buttons(list, y)
    local n = 0
    for i, b in ipairs(win.btns) do
        local spec = list and list[i]
        b:SetShown(spec ~= nil)
        if spec then
            n = n + 1
            b:SetLabel(spec[1])
            b.onClick = spec[2]
        end
    end
    if n == 0 then return 0 end
    local gap = 8
    local bw = math.floor((W - 32 - gap * (n - 1)) / n)
    for i = 1, n do
        local b = win.btns[i]
        b:SetWidth(bw)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 16 + (i - 1) * (bw + gap), -y)
    end
    return win.btns[1]:GetHeight()
end

local function Draw()
    local e, i, n = LW.Shown()
    if not e then if win then win:Hide() end return end
    if not win then Build() end
    local officer = Lab.Officer()
    win.prev:SetShown(n > 1)
    win.next:SetShown(n > 1)
    win.page:SetShown(n > 1)
    win.page:SetText(string.format(L["%d of %d"], i, n))
    win.prev:SetUsable(i > 1)
    win.next:SetUsable(i < n)
    win.tag:SetText(e.test and L["TEST  ·  only you see this"] or (e.practice and L["PRACTICE"] or ""))

    local y = 40
    win.icon:ClearAllPoints()
    win.icon:SetPoint("TOPLEFT", 16, -y)
    win.icon:SetItem(e.id)
    local kind, role = Lab.StarOf(e.id)
    win.star:SetStar(kind)
    Lab.Glow(win.icon, kind)
    local textX, textW = 66, W - 66 - 16
    win.name:ClearAllPoints()
    win.name:SetPoint("TOPLEFT", textX, -y)
    win.name:SetWidth(textW)
    UI.FitBits(win.name, e.link and FT.LinkText(e.link) or FT.ItemText(e.id))
    local cls = Classes.Of(e.id)
    local sub
    if kind == "GOLD" then
        sub = FT.C("gold", L["Gold"]) .. "  ·  " .. (cls and Classes.Words(cls) or string.format(L["%s list"], D.roleName[role or ""] or "?"))
    elseif kind == "SILVER" then
        sub = FT.C("silver", L["Silver"]) .. "  ·  " .. L["main spec roll"]
    else
        sub = L["No star"] .. "  ·  " .. L["main spec over off spec"]
    end
    if e.group then sub = sub .. "  ·  " .. string.format(L["Group %d"], e.group) end
    local sh = Stack(win.sub, sub, y + UI.Size(15) + 6, textX, textW)
    y = y + math.max(40, UI.Size(15) + 6 + sh) + 12

    -- the box: who it goes to
    local label, big, why, tint, nextLine, btns, mine
    if e.open then
        local v = LW.RaiderView(e)
        label, big, why, tint = L["Pug raid"], FT.SoftRes.Hard(e.id) and L["Hard reserve"] or L["Soft reserves"], v.line, "gold"
    elseif officer and kind == "GOLD" then
        local v = LW.OfficerView(e)
        if v.who then
            label, tint = string.format(L["Done  ·  %s"], FT.Calls.Words(v.how) or ""), "up"
            big = Lab.Who(v.who)
            why = v.by and string.format(L["Decided by %s."], v.by) or nil
        elseif v.pick then
            label = v.tank and (v.tank.caster and string.format(L["Tank's call: %s decides"], v.tank.tank) or L["The advisor's pick"]) or L["The advisor's pick"]
            tint = "gold"
            big = Lab.Who(v.pick)
            why = v.question or v.why
            if v.tank and v.tank.caster then why = (why and (why .. "\n") or "") .. string.format(L["%s could use it too."], v.tank.caster) end
            local t = {}
            for _, r in ipairs(v.next or {}) do t[#t + 1] = FT.Name(r.who) end
            nextLine = #t > 0 and (L["Next in line:"] .. " " .. table.concat(t, ", ")) or nil
            btns = {
                { L["Approve"], function() FT.Calls.Approve(e.id, v.pick); Draw() end },
                { L["Pick someone else"], function(self)
                    if (e.practice or e.test) and not FT.Calls.Find(e.id) then FT.Calls.Open(e.id, e.link, true) end
                    FT.Pages.calls.PickMenu(self, e.id)
                end },
            }
            mine = v.left and FT.C("muted", string.format(L["If nobody clicks, the advisor's pick goes out in %d s."], v.left)) or nil
        else
            label, big, why = L["Gold"], FT.C("muted", L["Nobody on its list"]), L["Main spec roll."]
        end
    else
        local v = LW.RaiderView(e)
        if kind == "GOLD" then
            if v.state == "going" then
                label, big, tint = string.format(L["Going to  ·  %s"], FT.Calls.Words(v.how) or ""), Lab.Who(v.who), "up"
            elseif v.state == "deciding" then label, big, tint = L["Gold item"], L["The officers are deciding"], "gold"
            else label, big = L["Gold item"], L["Main spec roll"] end
        elseif kind == "SILVER" then
            label, big, tint = L["Silver item"], L["Roll for it"], "silver"
        else
            label, big = L["No star"], L["Roll for it"]
        end
        why, mine = v.line, v.mine
    end
    win.box:ClearAllPoints()
    win.box:SetPoint("TOPLEFT", 12, -y)
    win.box:SetPoint("RIGHT", win, "RIGHT", -12, 0)
    UI.SetTexColor(win.box.bg, tint or "bg2", tint and 0.14 or 1)
    local by = 10
    local w = W - 24 - 24
    by = by + Stack(win.label, label, by, 12, w) + 2
    by = by + Stack(win.big, big, by, 12, w) + 2
    UI.SetTextColor(win.label, tint == "gold" and "gold" or (tint == "up" and "up" or "muted"))
    by = by + Stack(win.why, why, by, 12, w) + 10
    win.box:SetHeight(by)
    y = y + by + 10

    local h = Stack(win.nextLine, nextLine, y)
    if h > 0 then y = y + h + 8 end
    h = Buttons(btns, y)
    if h > 0 then y = y + h + 10 end
    h = Stack(win.mine, mine, y)
    if h > 0 then y = y + h + 8 end
    local foot = officer and L["Only officers see the advisor. Raiders see the decision."] or L["This window closes when the roll ends."]
    y = y + Stack(win.foot, foot, y) + 14
    win:SetHeight(y)
    win:Show()
end
FT.LootWindow = { Draw = Draw, Frame = function() return win end }

FT.On("FT_LOOTWIN", function() Draw() end)
FT.On("FT_VIEW_CHANGED", function() if win and win:IsShown() then Draw() end end)
-- the clock on a close call
C_Timer.NewTicker(1, function()
    if not (win and win:IsShown()) then return end
    local e = LW.Shown()
    local c = e and FT.Calls.Find(e.id)
    if c and c.status == "waiting" then Draw() end
end)

---------------------------------------------------------------------------
-- The star editor
---------------------------------------------------------------------------
local ed

local function BuildEditor()
    ed = CreateFrame("Frame", "GHCLabsStar", UIParent, UI.EdgeTemplate())
    ed:SetFrameStrata("DIALOG")
    ed:SetSize(420, 330)
    ed:SetPoint("CENTER", 0, 60)
    ed:EnableMouse(true)
    UI.Skin(ed, "popup", "bg1")
    table.insert(UISpecialFrames, "GHCLabsStar")
    ed.x = UI.CloseButton(ed, function() ed:Hide() end, 26)
    ed.x:SetPoint("TOPRIGHT", -4, -4)
    ed.icon = UI.Icon(ed, 32)
    ed.icon:SetPoint("TOPLEFT", 16, -14)
    ed.name = UI.Text(ed, 14, "text")
    ed.name:SetPoint("LEFT", ed.icon, "RIGHT", 10, 0)
    ed.name:SetPoint("RIGHT", -36, 0)

    ed.starLabel = UI.Text(ed, 12, "muted")
    ed.starLabel:SetPoint("TOPLEFT", ed.icon, "BOTTOMLEFT", 0, -14)
    ed.starLabel:SetText(L["Star"])
    ed.kind = UI.Segmented(ed, { { "GOLD", L["Gold"] }, { "SILVER", L["Silver"] }, { "NONE", L["None"] } }, function(v) ed.state.kind = v; ed.Draw() end, 28)
    ed.kind:SetPoint("TOPLEFT", ed.starLabel, "BOTTOMLEFT", 0, -6)

    ed.roleLabel = UI.Text(ed, 12, "muted")
    ed.roleLabel:SetPoint("TOPLEFT", ed.kind, "BOTTOMLEFT", 0, -14)
    ed.roleLabel:SetText(L["Its list"])
    local opts = {}
    for _, r in ipairs(D.roles) do opts[#opts + 1] = { r.key, D.roleName[r.key] } end
    ed.role = UI.Segmented(ed, opts, function(v)
        ed.state.role = v
        ed.state.classes = {}
        for _, c in ipairs(Classes.Suggest(ed.state.id, v) or {}) do ed.state.classes[c] = true end
        ed.state.specs = {}
        for _, x in ipairs(Classes.SuggestSpecs(ed.state.id, Classes.Suggest(ed.state.id, v) or {})) do ed.state.specs[x] = true end
        ed.Draw()
    end, 26)
    ed.role:SetPoint("TOPLEFT", ed.roleLabel, "BOTTOMLEFT", 0, -6)

    ed.clsLabel = UI.Text(ed, 12, "muted")
    ed.clsLabel:SetPoint("TOPLEFT", ed.role, "BOTTOMLEFT", 0, -14)
    ed.clsLabel:SetText(L["For these classes (pre-ticked from the BiS lists)"])
    ed.cls = {}
    for i, c in ipairs(Classes.ALL) do
        local b = UI.Button(ed, Lab.ClassIcon(c, 14) .. Classes.Name(c), 122, 26, "default", function()
            ed.state.classes[c] = not ed.state.classes[c] or nil
            -- the class's specs follow it
            for _, sp in ipairs(Classes.SpecsOfClasses({ c })) do ed.state.specs[sp[1]] = ed.state.classes[c] and (Classes.SuggestSpecs(ed.state.id, { c })[1] and true) or nil end
            local keep = Classes.SuggestSpecs(ed.state.id, { c })
            for _, sp in ipairs(Classes.SpecsOfClasses({ c })) do ed.state.specs[sp[1]] = nil end
            if ed.state.classes[c] then for _, x in ipairs(keep) do ed.state.specs[x] = true end end
            ed.Draw()
        end)
        b:SetPoint("TOPLEFT", ed.clsLabel, "BOTTOMLEFT", ((i - 1) % 3) * 128, -6 - math.floor((i - 1) / 3) * 30)
        b.class = c
        ed.cls[i] = b
    end
    -- the specs of the ticked classes (pre-ticked from the BiS lists)
    ed.specLabel = UI.Text(ed, 12, "muted")
    ed.specLabel:SetText(L["For these specs"])
    ed.specs = {}
    for i = 1, 16 do
        local b = UI.Button(ed, "", 122, 24, "default", function(self)
            if self.slug then ed.state.specs[self.slug] = not ed.state.specs[self.slug] or nil; ed.Draw() end
        end)
        ed.specs[i] = b
    end
    ed.hr = UI.Check(ed, L["Hard reserve in pug raids (the guild keeps it)"], function(on) ed.state.hr = on end)
    ed.save = UI.Button(ed, L["Save and share"], nil, 28, "primary", function()
        local s = ed.state
        local list, specs = {}, {}
        for c in pairs(s.classes or {}) do list[#list + 1] = c end
        for x in pairs(s.specs or {}) do specs[#specs + 1] = x end
        table.sort(specs)
        Star.Set(s.id, s.kind, s.kind == "GOLD" and s.role or nil, s.kind == "GOLD" and (#list > 0 and list or "") or nil, s.kind == "GOLD" and specs or nil)
        if FT.SoftRes and (s.hr or false) ~= FT.SoftRes.Hard(s.id) and D.live then FT.SoftRes.SetHard(s.id, s.hr) end
        ed:Hide()
        if ed.onDone then ed.onDone() end
    end)
    ed.save:FitText(30)
    ed.save:SetPoint("BOTTOMRIGHT", -16, 14)
    ed.cancel = UI.Button(ed, L["Cancel"], nil, 28, "default", function() ed:Hide() end)
    ed.cancel:FitText(30)
    ed.cancel:SetPoint("RIGHT", ed.save, "LEFT", -8, 0)
    ed.hint = UI.Text(ed, 11, "dim")
    ed.hint:SetPoint("BOTTOMLEFT", 16, 20)
    ed.hint:SetPoint("RIGHT", ed.cancel, "LEFT", -8, 0)

    function ed.Draw()
        local s = ed.state
        ed.kind:SetValue(s.kind)
        ed.role:SetValue(s.role)
        local gold = s.kind == "GOLD"
        for _, x in ipairs({ ed.roleLabel, ed.role, ed.clsLabel }) do x:SetShown(gold) end
        for _, b in ipairs(ed.cls) do
            b:SetShown(gold)
            b:SetActive(s.classes[b.class] == true)
        end
        -- the spec chips under the classes
        local cls = {}
        for c in pairs(s.classes) do cls[#cls + 1] = c end
        local list = gold and Classes.SpecsOfClasses(cls) or {}
        ed.specLabel:ClearAllPoints()
        ed.specLabel:SetPoint("TOPLEFT", ed.cls[7], "BOTTOMLEFT", 0, -12)
        ed.specLabel:SetShown(gold and #list > 0)
        for i, b in ipairs(ed.specs) do
            local sp = list[i]
            b:SetShown(sp ~= nil)
            if sp then
                b.slug = sp[1]
                b:SetLabel(Lab.ClassIcon(sp[2], 12) .. sp[3])
                b:SetActive(s.specs[sp[1]] == true)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", ed.specLabel, "BOTTOMLEFT", ((i - 1) % 3) * 128, -6 - math.floor((i - 1) / 3) * 28)
            end
        end
        local rows = math.ceil(math.min(#list, 16) / 3)
        ed.hr:ClearAllPoints()
        if gold and #list > 0 then ed.hr:SetPoint("TOPLEFT", ed.specLabel, "BOTTOMLEFT", 0, -12 - rows * 28)
        elseif gold then ed.hr:SetPoint("TOPLEFT", ed.cls[7], "BOTTOMLEFT", 0, -12)
        else ed.hr:SetPoint("TOPLEFT", ed.kind, "BOTTOMLEFT", 0, -14) end
        if ed.hr.SetChecked then ed.hr:SetChecked(s.hr and true or false) end
        local n = 0
        for _ in pairs(s.classes) do n = n + 1 end
        UI.FitBits(ed.hint, gold and (n == 0 and L["No class ticked: anyone on the list."] or string.format(L["%d classes"], n))
            or (s.kind == "SILVER" and L["A roll, main spec first."] or L["Main spec over off spec."]))
        local ts = tonumber(FT.S.textSize) or 0
        ed:SetHeight(gold and (UI.RowH(390) + 10 * ts + rows * (28 + 2 * ts)) or UI.RowH(220))
    end
end

-- open it for an item (officers); onDone after Save
function FT.OpenStarEditor(id, onDone)
    if not (id and FT.Officers.IsMe()) then return end
    if not ed then BuildEditor() end
    FT.Team.Sync()
    local kind, role = Lab.StarOf(id)
    kind = kind or "GOLD"
    role = role or Classes.SuggestRole(id)
    local classes, clist = {}, Classes.Of(id) or Classes.Suggest(id, role) or {}
    for _, c in ipairs(clist) do classes[c] = true end
    local specs = {}
    local have = Classes.SpecsOf(id)
    if have then for x in pairs(have) do specs[x] = true end
    else for _, x in ipairs(Classes.SuggestSpecs(id, clist)) do specs[x] = true end end
    ed.state = { id = id, kind = kind, role = role, classes = classes, specs = specs, hr = FT.SoftRes and FT.SoftRes.Hard(id) }
    ed.onDone = onDone
    ed.icon:SetItem(id)
    ed.name:SetText(FT.ItemText(id))
    ed.Draw()
    ed:Show()
    ed:Raise()
end
