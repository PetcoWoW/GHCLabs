-- GHCLabs (Update 18): the master-loot roll's windows (Extra/Logic21.lua).
--   The officer's card: the item, "The advisor says: these 3 roll", each with their bonus (prep and gear), why, and an X to
--   take them off; who sits out; everyone else who can use it and the pugs, a tap to add; the PvP switch when the
--   item looks like a PvP piece. Start roll, Give to…, Why. Then the roll: each roll, bonus and total, best first,
--   and Give to the winner (a tie: Roll off).
--   The raider's bar: only for the listed raiders, the item, their bonus, a countdown, Roll and Pass.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local ML = FT.ML

local W, PAD = 390, 12
local win, bar

local function SavePos(f, key)
    local point, _, rel, x, y = f:GetPoint(1)
    FT.db[key] = { point = point, rel = rel, x = x, y = y }
end
local function Place(f, key, y)
    f:ClearAllPoints()
    local p = FT.db and FT.db[key]
    if p and p.point then f:SetPoint(p.point, UIParent, p.rel or p.point, p.x or 0, p.y or 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", 0, y or 0) end
end
local function Frame(name, key, y)
    local f = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or UI.EdgeTemplate())
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos(self, key) end)
    f:SetScale(FT.S.scale or 1)
    if not (FT.RollWing and FT.RollWing.GameSkin and FT.RollWing.GameSkin(f)) then UI.Skin(f, "popup", "bg1") end
    Place(f, key, y)
    return f
end

---------------------------------------------------------------------------
-- the officer's card
---------------------------------------------------------------------------
local rows, chips, results = {}, {}, {}
local function Row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, win)
    r:SetSize(W - 2 * PAD, UI.RowH(40))
    r.line = UI.Panel(r, "bg2", "line")
    r.line:SetAllPoints()
    r.name = UI.Text(r, 13, "text")
    r.name:SetPoint("TOPLEFT", 8, -5)
    r.bonus = UI.Text(r, 12, "up")
    r.bonus:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
    r.why = UI.Text(r, 11, "muted")
    r.why:SetPoint("BOTTOMLEFT", 8, 5)
    r.x = UI.Button(r, "x", 26, 26, "default")
    r.x:SetPoint("RIGHT", -6, 0)
    UI.SetTextColor(r.x.label, "down")
    r.why:SetPoint("RIGHT", r.x, "LEFT", -6, 0)
    r.name:SetPoint("RIGHT", r.x, "LEFT", -60, 0)
    -- (Update 21) a healer's line from our logs, on hover (officers only, not part of the roll)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
        if not self.healer then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["In our logs"], 1, 0.82, 0)
        GameTooltip:AddLine(self.healer, 1, 1, 1, true)
        GameTooltip:AddLine(L["Officers only. Healing numbers depend on assignments: next to your call, not part of the roll."], 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
    return r
end
local function Chip(i)
    local b = chips[i]
    if b then return b end
    b = UI.Button(win, "", 60, 22, "default")
    chips[i] = b
    return b
end
local function Result(i)
    local r = results[i]
    if r then return r end
    r = CreateFrame("Frame", nil, win)
    r:SetSize(W - 2 * PAD, UI.RowH(24))
    r.bg = UI.Panel(r, "bg2", "line")
    r.bg:SetAllPoints()
    local cw = (W - 2 * PAD) / 4
    r.cells = {}
    for k = 1, 4 do
        local t = UI.Text(r, 13, k == 1 and "text" or "muted")
        t:SetPoint("LEFT", 8 + (k - 1) * cw, 0)
        t:SetWidth(cw - 10)
        r.cells[k] = t
    end
    results[i] = r
    return r
end

-- the card's state for the item on show: { e, sl, chosen = { who... }, pvp }
local st
local function Entry(c, pug)
    return { who = c.who, bonus = pug and 0 or ML.Bonus(c, st.pvp), pug = pug }
end
local function Fresh(e)
    local sl = ML.Shortlist(e.id, e.link)
    st = { e = e, sl = sl, chosen = {}, pvp = false, by = {} }
    for _, c in ipairs(sl.rank) do st.by[c.who] = c end
    for _, c in ipairs(sl.list) do st.chosen[#st.chosen + 1] = c.who end
    e.st = st
end
local function Chosen(who) for i, n in ipairs(st.chosen) do if n == who then return i end end end
local function Toggle(who)
    local i = Chosen(who)
    if i then table.remove(st.chosen, i) else st.chosen[#st.chosen + 1] = who end
    ML.Draw()
end
local function SetPvP(on)
    st.pvp = on and true or false
    st.chosen = {}
    local from = on and st.sl.pvpList or st.sl.list
    for _, c in ipairs(from) do st.chosen[#st.chosen + 1] = c.who end
    ML.Draw()
end
local function IsPug(who) for _, p in ipairs(st.sl.pugs) do if p.who == who then return true end end end

local function Build()
    win = Frame("GHCLabsRoll", "mlPos", 120)
    win:SetSize(W, 300)
    -- (Update 19, the mug) X only closes the card: the drop waits on the mug (Give to… has Skip it)
    win.x = UI.CloseButton(win, function()
        ML.cardOpen = false
        win:Hide()
        FT.Fire("FT_MUG")
    end, 24)
    win.x:SetPoint("TOPRIGHT", -4, -4)
    win.brand = UI.Text(win, 11, "accent")
    win.brand:SetPoint("TOPLEFT", PAD, -12)
    win.brand:SetText("GHCLabs")
    win.more = UI.Text(win, 11, "muted", "RIGHT")
    win.more:SetPoint("RIGHT", win.x, "LEFT", -6, 0)
    win.icon = UI.Icon(win, 32)
    win.icon:SetPoint("TOPLEFT", PAD, -32)
    win.iconBtn = CreateFrame("Button", nil, win)
    win.iconBtn:SetAllPoints(win.icon)
    win.iconBtn:SetScript("OnEnter", function(self)
        local e = ML.Current()
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if e.link and GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, e.link) else pcall(GameTooltip.SetItemByID, GameTooltip, e.id) end
        GameTooltip:Show()
    end)
    win.iconBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.name = UI.Title(win, 14, "purple")
    win.name:SetPoint("TOPLEFT", win.icon, "TOPRIGHT", 8, 0)
    win.name:SetPoint("RIGHT", -PAD, 0)
    win.sub = UI.Text(win, 11, "muted")
    win.sub:SetPoint("BOTTOMLEFT", win.icon, "BOTTOMRIGHT", 8, 0)
    win.sub:SetPoint("RIGHT", -PAD, 0)
    -- the advisor's line
    win.head = UI.Panel(win, "bg2", "line")
    win.head:SetSize(W - 2 * PAD, UI.RowH(26))
    win.headL = UI.Text(win.head, 13, "accent")
    win.headL:SetPoint("LEFT", 8, 0)
    win.headR = UI.Text(win.head, 11, "muted", "RIGHT")
    win.headR:SetPoint("RIGHT", -8, 0)
    win.headL:SetPoint("RIGHT", win.headR, "LEFT", -8, 0)
    -- the PvP piece
    win.pvpHint = UI.Text(win, 11, "accent")
    win.pvpHint:SetWidth(W - 2 * PAD)
    win.pvp = UI.Check(win, L["PvP roll: open to every spec that uses its stats"], function(on) SetPvP(on) end)
    win.sitting = UI.Text(win, 11, "muted")
    win.sitting:SetWidth(W - 2 * PAD)
    win.addL = UI.Text(win, 11, "muted")
    win.pugL = UI.Text(win, 11, "muted")
    win.pugL:SetText(L["Pugs in the raid"] .. FT.C("dim", "  " .. L["(no bonus)"]))
    win.cols = UI.Text(win, 11, "muted")
    -- (Update 21, Jay Dec 24) taking someone off the advisor's list: a reason, which everyone sees in the Why
    win.ask = UI.Panel(win, "bg2", "line")
    win.ask:SetSize(W - 2 * PAD, UI.RowH(62))
    win.askL = UI.Text(win.ask, 12, "accent")
    win.askL:SetPoint("TOPLEFT", 8, -6)
    win.askL:SetPoint("RIGHT", -8, 0)
    local function Confirm()
        local who = st and st.asking
        if not who then return end
        FT.Advisor.TakeOff(st.e.id, who, win.askBox:GetText())
        win.askBox:SetValue("")
        local e = st.e
        Fresh(e)
        ML.Draw()
    end
    win.askBox = UI.Input(win.ask, W - 2 * PAD - 16 - 150, 24, L["why? everyone sees it"], nil, function() Confirm() end)
    win.askBox:SetPoint("BOTTOMLEFT", 8, 6)
    win.askGo = UI.Button(win.ask, L["Take off"], 70, 24, "primary", function() Confirm() end)
    win.askGo:SetPoint("LEFT", win.askBox, "RIGHT", 6, 0)
    win.askNo = UI.Button(win.ask, L["Cancel"], 66, 24, "default", function() if st then st.asking = nil end; win.askBox:SetValue(""); ML.Draw() end)
    win.askNo:SetPoint("LEFT", win.askGo, "RIGHT", 4, 0)
    win.ask:Hide()
    win.btn1 = UI.Button(win, "", 120, 26, "primary")
    win.btn2 = UI.Button(win, L["Give to…"], 80, 26, "default", function() ML.GiveMenu() end)
    win.btn2:FitText(24)
    win.btn3 = UI.Button(win, L["Why"], 50, 26, "default")
    win.btn3:FitText(24)
    win.btn3:SetScript("OnEnter", function(self)
        if not st then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Why these"], 1, 0.82, 0)
        local n = 0
        for _, c in ipairs(st.sl.rank) do
            if n >= 10 then break end
            if not c.excluded then
                n = n + 1
                GameTooltip:AddLine(FT.Name(c.who) .. "  " .. ML.Why(c), 1, 1, 1, true)
            end
        end
        if st.sl.officer then GameTooltip:AddLine(string.format(L["Officer's call: %s."], FT.Advisor.UnsureWords(st.sl.officer)), 1, 0.82, 0, true)
        else GameTooltip:AddLine(string.format(L["On the list: at least half the biggest upgrade (%s%%)."], tostring(math.floor((st.sl.top or 0) + 0.5))), 0.7, 0.7, 0.7, true) end
        -- (Update 21, Jay Dec 24) the healers, from our Warcraft Logs: next to your call, not part of the roll
        local heal = {}
        for _, c in ipairs(st.sl.rank) do
            local line = (not c.excluded or c.takenOff) and FT.Factors.HealerLine and FT.Factors.HealerLine(c.who)
            if line and #heal < 6 then heal[#heal + 1] = FT.Name(c.who) .. "  " .. line end
        end
        if #heal > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L["Healers in our logs (officers only, not part of the roll)"], 1, 0.82, 0, true)
            for _, l in ipairs(heal) do GameTooltip:AddLine(l, 0.85, 0.85, 0.85, true) end
        end
        GameTooltip:Show()
    end)
    win.btn3:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Give to…: everyone in the raid, beside the card
    win.side = CreateFrame("Frame", nil, win, UI.EdgeTemplate())
    UI.Skin(win.side, "popup", "bg1")
    win.side:SetPoint("TOPLEFT", win, "TOPRIGHT", 4, 0)
    win.side:Hide()
    win.side.title = UI.Text(win.side, 12, "accent")
    win.side.title:SetPoint("TOPLEFT", PAD, -12)
    win.side.title:SetText(L["Give it to"])
    win.side.btns = {}
    win:SetScript("OnUpdate", function(self, el)
        self.tick = (self.tick or 0) + el
        if self.tick < 0.5 then return end
        self.tick = 0
        if ML.session and not ML.session.closed then ML.Draw() end
    end)
end

local function Layout(y, f, h, x)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", win, "TOPLEFT", x or PAD, y)
    f:Show()
    return y - h
end
local function Flow(y, list, n0)
    local x, n = PAD, n0
    local h = UI.ControlH(22)
    for _, it in ipairs(list) do
        n = n + 1
        local b = Chip(n)
        b:SetLabel(it.text)
        b:FitText(18)
        b.onClick = it.click
        if x + b:GetWidth() > W - PAD and x > PAD then x = PAD; y = y - h - 4 end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", win, "TOPLEFT", x, y)
        b:Show()
        x = x + b:GetWidth() + 4
    end
    if #list > 0 then y = y - h - 6 end
    return y, n
end

local function DrawPick(y)
    local sl = st.sl
    local n = #st.chosen
    win.head:Show()
    -- (Update 21, Jay Dec 24) the officer's call: GHCLabs isn't sure who it's for, so no list; its best guess, you pick
    local call = sl.officer and not st.pvp
    if call then
        win.headL:SetText(FT.C("gold", L["Officer's call: you pick who rolls"]))
        win.headR:SetText(sl.guess and string.format(L["best guess %s"], sl.guess.who) or "")
    else
        win.headL:SetText(st.pvp and L["PvP roll: these roll"] or (n == 1 and L["The advisor says: this one rolls"] or string.format(L["The advisor says: these %d roll"], n)))
        win.headR:SetText(st.pvp and L["no bonus"] or L["+prep +gear"])
    end
    y = Layout(y, win.head, win.head:GetHeight() + 8)
    if st.asking and not st.pvp then
        win.askL:SetText(string.format(L["Take %s off the roll: why?"], st.asking))
        y = Layout(y, win.ask, win.ask:GetHeight() + 6)
    else win.ask:Hide() end
    if sl.pvp or st.pvp then
        local h = UI.Wrap(win.pvpHint, L["Looks like a PvP piece: mostly stamina, and nobody's raid upgrade."], W - 2 * PAD)
        y = Layout(y, win.pvpHint, h + 4)
        win.pvp:SetChecked(st.pvp)
        y = Layout(y, win.pvp, 24)
    else win.pvpHint:Hide(); win.pvp:Hide() end
    for i, who in ipairs(st.chosen) do
        local r = Row(i)
        local c = st.by[who] or { who = who }
        local pug = IsPug(who) or not st.by[who]
        local b = pug and 0 or ML.Bonus(c, st.pvp)
        local spec = c.slug and FT.Advisor.SpecWords and FT.Advisor.SpecWords(c.slug) or ""
        r.name:SetText(FT.Name(who, ML.ClassOf(who)) .. (spec ~= "" and FT.C("muted", "  " .. spec) or "") .. (pug and FT.C("dim", "  " .. L["pug"]) or ""))
        r.bonus:SetText(b > 0 and ("+" .. b) or "")
        UI.FitBits(r.why, pug and L["not scored"] or ML.Why(c))
        r.healer = not pug and FT.Factors.HealerLine and FT.Factors.HealerLine(who) or nil
        -- the advisor's list: taking them off asks why (it goes in the Why); someone you added: just off again
        local listed = false
        for _, lc in ipairs(sl.list) do if lc.who == who then listed = true end end
        r.x.onClick = function()
            if listed and not st.pvp then st.asking = who; ML.Draw(); if win.askBox.SetFocus then win.askBox:SetFocus() end
            else Toggle(who) end
        end
        r.x:SetTip(string.format(L["Take %s off the roll"], who))
        y = Layout(y, r, r:GetHeight() + 4)
    end
    for i = #st.chosen + 1, #rows do rows[i]:Hide() end
    if call and #st.chosen == 0 then
        local h = UI.Wrap(win.sitting, string.format(L["GHCLabs isn't sure: %s. Tap who should roll (best guess first), or Give to…"], FT.Advisor.UnsureWords(sl.officer)), W - 2 * PAD)
        y = Layout(y, win.sitting, h + 6)
    elseif #st.chosen == 0 then
        win.sitting:SetText(L["Nobody on the roll: tap someone to add them."])
        y = Layout(y, win.sitting, 18)
    end
    -- who sits out
    if #sl.sitting > 0 and not st.pvp then
        local bits = {}
        for _, s in ipairs(sl.sitting) do
            if not Chosen(s.c.who) then bits[#bits + 1] = string.format(L["%s won %s"], s.c.who, FT.ItemText(s.drop.itemID)) end
        end
        if #bits > 0 then
            UI.Wrap(win.sitting, FT.C("accent", L["Sitting out"]) .. "  " .. table.concat(bits, "; "), W - 2 * PAD)
            y = Layout(y, win.sitting, win.sitting:GetHeight() + 6)
        elseif #st.chosen > 0 then win.sitting:Hide() end
    elseif #st.chosen > 0 then win.sitting:Hide() end
    -- everyone else, a tap to add
    local add, nchip = {}, 0
    local pool = st.pvp and sl.pvpList or sl.others
    for _, c in ipairs(pool) do
        if not Chosen(c.who) and #add < 8 then
            local up = (not st.pvp and c.up and c.up > 0) and FT.C("muted", " +" .. c.up .. "%") or ""
            if call and sl.guess and c == sl.guess then up = up .. FT.C("gold", " " .. L["best guess"]) end
            add[#add + 1] = { text = "+ " .. c.who .. up, click = function() Toggle(c.who) end }
        end
    end
    -- taken off by an officer: a tap puts them back
    if not st.pvp then
        for _, c in ipairs(sl.rank) do
            if c.takenOff and #add < 10 then
                add[#add + 1] = { text = "+ " .. c.who .. FT.C("dim", " " .. L["taken off"]), click = function()
                    FT.Advisor.PutBack(st.e.id, c.who)
                    local e = st.e
                    Fresh(e)
                    ML.Draw()
                end }
            end
        end
    end
    if #add > 0 then
        win.addL:SetText(L["Tap to add to the roll"])
        y = Layout(y, win.addL, 16)
        y, nchip = Flow(y, add, nchip)
    else win.addL:Hide() end
    local pugs = {}
    for _, p in ipairs(sl.pugs) do
        if not Chosen(p.who) then pugs[#pugs + 1] = { text = "+ " .. p.who, click = function() Toggle(p.who) end } end
    end
    if #pugs > 0 then
        y = Layout(y, win.pugL, 16)
        y, nchip = Flow(y, pugs, nchip)
    else win.pugL:Hide() end
    for i = nchip + 1, #chips do chips[i]:Hide() end
    for _, r in ipairs(results) do r:Hide() end
    win.cols:Hide()
    -- the buttons
    win.btn1:SetLabel(string.format(st.pvp and L["Start PvP roll (%d)"] or L["Start roll (%d)"], n))
    win.btn1:FitText(30)
    win.btn1:SetUsable(n > 0)
    win.btn1.onClick = function()
        local list = {}
        for _, who in ipairs(st.chosen) do
            local pug = IsPug(who) or not st.by[who]
            list[#list + 1] = Entry(st.by[who] or { who = who }, pug)
        end
        ML.Start(st.e.id, st.e.link, list, st.pvp)
    end
    win.btn3:Show()
    return y
end

local function DrawRoll(y)
    local s = ML.session
    local r = ML.Results(s)
    local n, got = #s.order, 0
    for _, x in ipairs(r) do if x.roll or x.passed then got = got + 1 end end
    win.head:Hide(); win.pvpHint:Hide(); win.pvp:Hide(); win.sitting:Hide(); win.addL:Hide(); win.pugL:Hide()
    for _, x in ipairs(rows) do x:Hide() end
    for _, x in ipairs(chips) do x:Hide() end
    local tie = s.closed and ML.Tie(s)
    if tie then win.sub:SetText(FT.C("accent", string.format(L["Tie: %s roll again"], table.concat(tie, ", "))))
    elseif s.closed then win.sub:SetText(string.format(L["Roll closed · %d of %d rolled"], got, n))
    else win.sub:SetText(string.format(L["Rolling · %d of %d in · %ds"], got, n, math.max(0, math.ceil(s.ends - (GetTime and GetTime() or 0))))) end
    win.cols:SetText(L["Raider"])
    y = Layout(y, win.cols, 16)
    local cw = (W - 2 * PAD) / 4
    if not win.colsR then
        win.colsR = {}
        for k = 2, 4 do
            local t = UI.Text(win, 11, "muted")
            win.colsR[k] = t
        end
    end
    for k, w in pairs({ [2] = L["Roll"], [3] = L["Bonus"], [4] = L["Total"] }) do
        win.colsR[k]:SetText(w)
        win.colsR[k]:ClearAllPoints()
        win.colsR[k]:SetPoint("TOPLEFT", win, "TOPLEFT", PAD + 8 + (k - 1) * cw, y + 16)
        win.colsR[k]:Show()
    end
    for i, x in ipairs(r) do
        local row = Result(i)
        row.cells[1]:SetText(FT.Name(x.who, ML.ClassOf(x.who)) .. (x.pug and FT.C("dim", " " .. L["pug"]) or ""))
        row.cells[2]:SetText(x.roll and tostring(x.roll) or (x.passed and FT.C("dim", L["passed"]) or FT.C("dim", "…")))
        row.cells[3]:SetText((x.bonus or 0) > 0 and FT.C("up", "+" .. x.bonus) or FT.C("dim", "—"))
        row.cells[4]:SetText(x.total and (i == 1 and FT.C("accent", tostring(x.total)) or tostring(x.total)) or "")
        y = Layout(y, row, row:GetHeight() + 4)
    end
    for i = #r + 1, #results do results[i]:Hide() end
    local lead = r[1] and r[1].total and r[1].who
    if tie then
        win.btn1:SetLabel(string.format(L["Roll off (%d)"], #tie))
        win.btn1:SetUsable(true)
        win.btn1.onClick = function()
            local list = {}
            for _, who in ipairs(tie) do list[#list + 1] = { who = who, bonus = s.names[who].bonus, pug = s.names[who].pug } end
            ML.Start(s.id, s.link, list, s.pvp, true)
        end
    else
        win.btn1:SetLabel(lead and string.format(L["Give to %s"], lead) or L["Waiting for rolls"])
        win.btn1:SetUsable(lead and true or false)
        win.btn1.onClick = function() if lead then ML.Give(lead) end end
    end
    win.btn1:FitText(30)
    win.btn3:Hide()
    return y
end

-- (Update 19, the mug) one tab per drop waiting, across the top of the card
local function Tabs(pending, e)
    win.tabs = win.tabs or {}
    if #pending < 2 then for _, b in ipairs(win.tabs) do b:Hide() end return 0 end
    local n = math.min(#pending, 4)
    local gap = 4
    local bw = math.floor((W - 2 * PAD - (n - 1) * gap) / n)
    for i = 1, n do
        local x = pending[i]
        local b = win.tabs[i]
        if not b then b = UI.Button(win, "", bw, 24, "default"); win.tabs[i] = b end
        b:SetWidth(bw)
        b:SetLabel("")
        b.label:SetWidth(bw - 8)
        if b.label.SetWordWrap then b.label:SetWordWrap(false) end
        UI.FitName(b.label, x.id)
        b:SetActive(x == e)
        b.onClick = function() ML.pick = x; if win.side then win.side:Hide() end; ML.Draw() end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", win, "TOPLEFT", PAD + (i - 1) * (bw + gap), -30)
        b:Show()
    end
    for i = n + 1, #win.tabs do win.tabs[i]:Hide() end
    return 24 + 8
end

function ML.Draw()
    local e = ML.Current()
    if not (e and FT.Officers.IsMe()) then ML.cardOpen = false; if win then win:Hide() end; FT.Fire("FT_MUG") return end
    -- (Update 19, the mug) only when an officer opens it from the mug (the old card opened by itself)
    if not ML.cardOpen then if win then win:Hide() end; FT.Fire("FT_MUG") return end
    if not win then Build() end
    if not (st and st.e == e) then if e.st then st = e.st else Fresh(e) end end
    local pending = ML.Pending()
    local tabH = Tabs(pending, e)
    win.icon:ClearAllPoints()
    win.icon:SetPoint("TOPLEFT", PAD, -32 - tabH)
    win.icon:SetItem(e.id)
    UI.FitName(win.name, e.id)
    local left = #pending - 1
    win.more:SetText((tabH == 0 and left > 0) and string.format(L["+%d more"], left) or "")
    local y = -32 - tabH - 32 - 10
    -- (Update 19 fix) back from a roll to picking (another drop's tab, a cancelled roll): the roll's column heads go
    if win.colsR and not (ML.session and ML.session.id == e.id) then for _, t in pairs(win.colsR) do t:Hide() end end
    if ML.session and ML.session.id == e.id then
        y = DrawRoll(y)
    else
        win.sub:SetText(FT.Loot.MasterLoot and FT.Loot.MasterLoot() and L["In your master loot"] or L["Hand it over by trade"])
        y = DrawPick(y)
    end
    y = y - 4
    win.btn1:ClearAllPoints(); win.btn1:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, y)
    win.btn2:ClearAllPoints(); win.btn2:SetPoint("LEFT", win.btn1, "RIGHT", 6, 0)
    win.btn3:ClearAllPoints(); win.btn3:SetPoint("LEFT", win.btn2, "RIGHT", 6, 0)
    y = y - win.btn1:GetHeight() - PAD
    win:SetHeight(-y)
    win:Show()
    FT.Fire("FT_MUG")
end
-- (Update 19) the mug's click: the card for the drop waiting, or closed again
function ML.Toggle()
    ML.cardOpen = not (ML.cardOpen and win and win:IsShown())
    ML.Draw()
end
ML.Frame = function() return win end
ML.CardRows = function() return rows end

-- Give to…: everyone in the raid (and the list), in columns beside the card
function ML.GiveMenu()
    if not win then return end
    if win.side:IsShown() then win.side:Hide() return end
    local names, seen = {}, {}
    local function add(n) if n and not seen[n] then seen[n] = true; names[#names + 1] = n end end
    if st then for _, n in ipairs(st.chosen) do add(n) end end
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
        local ok, n = pcall(GetRaidRosterInfo, i)
        if ok and n then add(FT.Roster.Short(n)) end
    end
    local cols, bw, bh = 3, 96, UI.ControlH(22)
    for i, n in ipairs(names) do
        local b = win.side.btns[i]
        if not b then b = UI.Button(win.side, "", bw, 22, "default"); win.side.btns[i] = b end
        b:SetLabel(n)
        b.onClick = function()
            win.side:Hide()
            local e = ML.Current()
            if not e then return end
            local s = ML.session
            local why = not (s and s.id == e.id and s.rolls[n]) and L["officers' pick"] or nil
            ML.Give(n, e.id, e.link, why)
        end
        local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", win.side, "TOPLEFT", PAD + c * (bw + 4), -34 - r * (bh + 4))
        b:Show()
    end
    -- (Update 19) Skip it: nobody rolls, the mug lets it go (a BoE for the bank, a drop already handed out)
    local skipI = #names + 1
    local sb = win.side.btns[skipI]
    if not sb then sb = UI.Button(win.side, "", bw, 22, "default"); win.side.btns[skipI] = sb end
    sb:SetLabel(L["Skip it"])
    sb.onClick = function()
        win.side:Hide()
        local e = ML.Current()
        if ML.session and e and ML.session.id == e.id then ML.Cancel() end
        if e then ML.Done(e) end
        if ML.pick == e then ML.pick = nil end
    end
    do
        local c, r = (skipI - 1) % cols, math.floor((skipI - 1) / cols)
        sb:ClearAllPoints()
        sb:SetPoint("TOPLEFT", win.side, "TOPLEFT", PAD + c * (bw + 4), -34 - r * (bh + 4))
        sb:Show()
    end
    names[#names + 1] = "-"
    for i = #names + 1, #win.side.btns do win.side.btns[i]:Hide() end
    local rowsN = math.max(1, math.ceil(#names / cols))
    win.side:SetSize(2 * PAD + cols * bw + (cols - 1) * 4, 34 + rowsN * (bh + 4) + PAD)
    win.side:Show()
end

FT.On("FT_ML", function() ML.Draw() end)
FT.On("FT_ML_GIVEN", function() if win and win.side then win.side:Hide() end end)

---------------------------------------------------------------------------
-- the raider's bar
---------------------------------------------------------------------------
local function BuildBar()
    bar = Frame("GHCLabsRollBar", "mlBarPos", -160)
    bar:SetSize(W, UI.RowH(52))
    bar.icon = UI.Icon(bar, 34)
    bar.icon:SetPoint("LEFT", 10, 0)
    bar.pass = UI.Button(bar, L["Pass"], 50, 28, "default", function() ML.PassNow() end)
    bar.pass:FitText(22)
    bar.pass:SetPoint("RIGHT", -10, 0)
    bar.roll = UI.Button(bar, L["Roll"] .. " · 20", 60, 28, "primary", function() ML.RollNow() end)
    bar.roll:FitText(30)
    bar.roll:SetPoint("RIGHT", bar.pass, "LEFT", -6, 0)
    bar.name = UI.Title(bar, 13, "purple")
    bar.name:SetPoint("TOPLEFT", bar.icon, "TOPRIGHT", 8, -1)
    bar.name:SetPoint("RIGHT", bar.roll, "LEFT", -8, 0)
    bar.line = UI.Text(bar, 11, "muted")
    bar.line:SetPoint("BOTTOMLEFT", bar.icon, "BOTTOMRIGHT", 8, 1)
    bar.line:SetPoint("RIGHT", bar.roll, "LEFT", -8, 0)
    bar:SetScript("OnUpdate", function(self, el)
        self.tick = (self.tick or 0) + el
        if self.tick < 0.5 then return end
        self.tick = 0
        ML.DrawBar()
    end)
end
function ML.DrawBar()
    local a = ML.asked
    local left = a and (a.ends - (GetTime and GetTime() or 0)) or 0
    if not a or left <= 0 then if bar then bar:Hide() end if a and left <= 0 then ML.asked = nil end return end
    if not bar then BuildBar() end
    bar.icon:SetItem(a.id)
    UI.FitName(bar.name, a.id)
    -- the countdown rides on the Roll button, so it's never the part that doesn't fit
    bar.roll:SetLabel(L["Roll"] .. " · " .. math.ceil(left))
    if a.pvp then
        UI.FitBits(bar.line, FT.C("down", L["PvP roll"]) .. " · " .. L["open roll, no bonus"])
    elseif (a.bonus or 0) > 0 then
        UI.FitBits(bar.line, L["You're on the roll"] .. " · " .. FT.C("up", "+" .. a.bonus) .. " " .. L["for prep and gear"])
    else
        UI.FitBits(bar.line, L["You're on the roll"])
    end
    bar:Show()
end
ML.Bar = function() return bar end
FT.On("FT_ML_ASKED", function() ML.DrawBar() end)
