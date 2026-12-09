-- GHCLabs (Update 6): the Points you control card on Me (Extra/Spare8.lua works the numbers out).
--   Left: Prep. Four sockets (flask, elixir, elixir, food), lit when it's on you or in your bags, and what the next
--   pull does to your points. Right: Gear and enchants. Two strips (gear, enchants), counts in halves, and the
--   easiest wins. Under them: the raid's reminder and the gear-swap promise. Refresh reads everything again.
local ADDON, FT = ...
local UI, L, D, Lab = FT.UI, FT.L, FT.Data, FT.Lab
local P = FT.Pages.home
local C = FT.Control

local KIND = { flask = L["Flask"], elixir = L["Elixir"], food = L["Food"] }
local CREDIT_COL = { [1] = "up", [0.75] = "gold", [0.5] = "muted" }
local NSEG = 20

-- one line, shortened with "..." to fit its box (colour codes kept)
local function Trim(fs, text, col)
    text = text or ""
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    local pre, post = col and ("|cff" .. (FT.HEX[col] or "ffffff")) or "", col and "|r" or ""
    fs:SetText(pre .. text .. post)
    local w = fs:GetWidth()
    if not w or w <= 0 or (fs:GetStringWidth() or 0) <= w + 0.5 then return end
    local cut = text
    while #cut > 3 do
        cut = cut:sub(1, -2):gsub("[\128-\191]+$", ""):gsub("[\192-\255]$", "")
        fs:SetText(pre .. cut:gsub("%s+$", "") .. "..." .. post)
        if (fs:GetStringWidth() or 0) <= w + 0.5 then return end
    end
end

local function N1(x) return string.format("%.1f", math.floor((x or 0) * 10 + 0.5) / 10) end

-- a short item name: "Elixir of the Mongoose" -> "Mongoose"
local function Short(id)
    if not id then return nil end
    local f = (C_Item and C_Item.GetItemNameByID) or (GetItemInfo and function(x) return (GetItemInfo(x)) end)
    local ok, n = pcall(f or function() end, id)
    if not ok or type(n) ~= "string" then return nil end
    for _, pre in ipairs({ "Elixir of the ", "Elixir of ", "Flask of the ", "Flask of ", "Greater " }) do
        if n:sub(1, #pre) == pre then return n:sub(#pre + 1) end
    end
    return n
end

local function Head(parent, text)
    local h = {}
    h.name = UI.Text(parent, 13, "text")
    h.name:SetPoint("TOPLEFT")
    h.name:SetText(text)
    h.val = UI.Text(parent, 13, "text", "RIGHT")
    h.val:SetPoint("TOPRIGHT")
    h.val:SetPoint("LEFT", h.name, "RIGHT", 8, 0)
    h.bar = CreateFrame("Frame", nil, parent)
    h.bar:SetHeight(6)
    h.bar:SetPoint("TOPLEFT", h.name, "BOTTOMLEFT", 0, -6)
    h.bar:SetPoint("RIGHT", parent, "RIGHT")
    h.bar.bg = UI.Tex(h.bar, "BACKGROUND", "bg2", 1)
    h.bar.bg:SetAllPoints()
    h.bar.fill = UI.Tex(h.bar, "ARTWORK", "gold", 0.9)
    h.bar.fill:SetPoint("TOPLEFT")
    h.bar.fill:SetPoint("BOTTOMLEFT")
    function h.bar:Set(v) self.fill:SetWidth(math.max(1, (self:GetWidth() or 100) * math.max(0, math.min(1, v or 0)))) end
    return h
end

local function SocketH() return math.max(UI.RowH(32), UI.Size(11) + UI.Size(12) + 12) end
local function LineH() return UI.RowH(18) end

local function TopH() return UI.RowH(30) end
local function LeftH() return UI.RowH(18) + 12 + 2 * SocketH() + 4 + LineH() + 6 end
local function RightH() return UI.RowH(18) + 12 + 2 * (LineH() + 4) + UI.Size(11) + 6 + 3 * (LineH() + 2) - 8 end
function P.ControlHeight()
    return TopH() + math.max(LeftH(), RightH()) + 10
end

function P.BuildControl(c)
    c.when = UI.Text(c, 11, "dim", "RIGHT")
    c.refresh = UI.Button(c, L["Refresh"], nil, 18, "default", function()
        C.Refresh()
        c.when:SetText(L["just now"])
    end)
    c.refresh:FitText(14)
    c.refresh:SetPoint("TOPRIGHT", -10, -8)
    c.refresh:SetTip(L["Refresh"], L["Reads your bags, buffs and gear again. It also happens by itself when they change."])
    c.when:SetPoint("RIGHT", c.refresh, "LEFT", -8, 0)
    -- (kept for the tests: the Bring card's fields)
    c.hit = UI.Text(c, 12, "text")
    c.hit:Hide()
    c.missing = UI.Text(c, 12, "muted")
    c.missing:Hide()

    local top = TopH()
    -- left: Prep
    local l = CreateFrame("Frame", nil, c)
    l:SetPoint("TOPLEFT", 16, -top)
    l:SetPoint("RIGHT", c, "CENTER", -10, 0)
    l:SetHeight(LeftH())
    c.left = l
    l.head = Head(l, L["Prep"])
    l.head.name:SetHeight(UI.RowH(18))
    l.sockets = {}
    for i = 1, 4 do
        local s = CreateFrame("Button", nil, l)
        s:SetHeight(SocketH())
        s.bg = UI.Tex(s, "BACKGROUND", "bg2", 1)
        s.bg:SetAllPoints()
        s.icon = UI.Icon(s, 22)
        s.icon:SetPoint("LEFT", 6, 0)
        s.count = UI.Text(s, 12, "text", "RIGHT")
        s.count:SetPoint("RIGHT", -6, 0)
        s.count:SetWidth(UI.Size(12) * 3)
        s.kind = UI.Text(s, 11, "muted")
        s.kind:SetPoint("TOPLEFT", 34, -4)
        s.kind:SetPoint("RIGHT", s.count, "LEFT", -4, 0)
        s.name = UI.Text(s, 12, "text")
        s.name:SetPoint("BOTTOMLEFT", 34, 4)
        s.name:SetPoint("RIGHT", s.count, "LEFT", -4, 0)
        s:SetScript("OnEnter", function(self)
            local x = self.x
            if not x then return end
            local lines = {}
            if x.kind == "flask" and not x.need then lines[1] = L["Optional for your role: bringing one neither adds nor takes points."]
            elseif x.on then lines[1] = L["On you now: the next pull counts it."]
            elseif (x.have or 0) > 0 then lines[1] = string.format(L["%d in your bags. Have it on at the pull."], x.have)
            else lines[1] = L["None in your bags. A pull without it doesn't count."] end
            if x.kind == "elixir" then lines[2] = L["Any two raid elixirs that help your spec count, if they give different stats (two Strength elixirs count once, and only one 2% crit counts)."]
            elseif x.kind == "food" then lines[2] = L["Any Well Fed food counts."]
            elseif x.kind == "flask" and x.need then lines[2] = L["Any flask counts, a Natural one too."] end
            if x.id then Lab.ItemTip(self, x.id, nil, lines[1], lines[2])
            else UI.TipText(self, KIND[x.kind] or "", lines[1] .. "\n" .. (lines[2] or "")) end
        end)
        s:SetScript("OnLeave", function() GameTooltip:Hide() end)
        l.sockets[i] = s
    end
    -- the status under the sockets ("big" keeps the Bring card's name for the tests)
    c.big = UI.Text(c, 12, "text")
    c.bigTip = CreateFrame("Frame", nil, c)
    c.bigTip:SetAllPoints(c.big)
    c.bigTip:EnableMouse(true)
    c.bigTip:SetScript("OnEnter", function(self) if c.bigText then UI.TipText(self, L["Prep"], c.bigText) end end)
    c.bigTip:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- right: Gear and enchants
    local r = CreateFrame("Frame", nil, c)
    r:SetPoint("TOPLEFT", c, "TOP", 10, -top)
    r:SetPoint("RIGHT", -16, 0)
    r:SetHeight(RightH())
    c.right = r
    r.head = Head(r, L["Gear and enchants"])
    r.head.name:SetHeight(UI.RowH(18))
    r.strips = {}
    local prev = r.head.bar
    for i, label in ipairs({ L["Gear"], L["Enchants"] }) do
        local row = CreateFrame("Frame", nil, r)
        row:SetHeight(LineH())
        row:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -8 or -4)
        row:SetPoint("RIGHT", r, "RIGHT")
        row.label = UI.Text(row, 12, "text")
        row.label:SetPoint("LEFT")
        row.label:SetWidth(UI.Size(12) * 5.2)
        row.label:SetText(label)
        row.count = UI.Text(row, 12, "text", "RIGHT")
        row.count:SetPoint("RIGHT")
        row.count:SetWidth(UI.Size(12) * 5)
        row.seg = CreateFrame("Frame", nil, row)
        row.seg:SetHeight(8)
        row.seg:SetPoint("LEFT", row.label, "RIGHT", 4, 0)
        row.seg:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
        row.segs = {}
        for k = 1, NSEG do row.segs[k] = UI.Tex(row.seg, "ARTWORK", "line", 1) end
        r.strips[i] = row
        prev = row
    end
    r.winsHead = UI.Text(r, 11, "dim")
    r.winsHead:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -8)
    r.winsHead:SetPoint("RIGHT", r, "RIGHT")
    r.wins = {}
    prev = r.winsHead
    for i = 1, 2 do
        local w = CreateFrame("Button", nil, r)
        w:SetHeight(LineH())
        w:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -2)
        w:SetPoint("RIGHT", r, "RIGHT")
        w.gain = UI.Text(w, 12, "up", "RIGHT")
        w.gain:SetPoint("RIGHT")
        w.gain:SetWidth(UI.Size(12) * 3)
        w.text = UI.Text(w, 12, "text")
        w.text:SetPoint("LEFT")
        w.text:SetPoint("RIGHT", w.gain, "LEFT", -6, 0)
        w:SetScript("OnEnter", function(self)
            local x = self.x
            if not x then return end
            local row = x.row
            if row.kind == "ench" then
                UI.TipText(self, string.format(L["%s enchant"], row.slot),
                    string.format(L["%s, or any raid enchant: +%s points. Leveling enchants (Minor, Lesser) count half."], row.name or L["The recommended one"], N1(x.gain)))
            else
                local lists = FT.Factors.GearLists and FT.Factors.GearLists(FT.Team.MySpec())
                local bis = lists and lists[row.slot] and lists[row.slot].bar
                if bis then Lab.ItemTip(self, bis, nil, string.format(L["The #1 for your %s: +%s points (anything within 3%% of it counts the same)."], row.slot, N1(x.gain)), L["Click: every slot and what it adds."])
                else UI.TipText(self, row.slot, string.format(L["A piece within 3%% of the #1: +%s points. Click: every slot and what it adds."], N1(x.gain))) end
            end
        end)
        w:SetScript("OnLeave", function() GameTooltip:Hide() end)
        w:SetScript("OnClick", function() if FT.Pages.bis and FT.Pages.bis.OpenGearPoints then FT.Pages.bis.OpenGearPoints() end end)
        r.wins[i] = w
        prev = w
    end
    -- the swap promise, under the wins (under the first, when the window is too short for two)
    c.foot2 = UI.Text(r, 11, "muted")
    c.foot2:SetPoint("RIGHT", r, "RIGHT")
    c.foot2:SetHeight(LineH())
    -- the raid's reminder, in the title row (never points)
    c.foot1 = UI.Text(c, 12, "gold")
    c.foot1:SetPoint("LEFT", c.title, "RIGHT", 12, 0)
    c.foot1:SetPoint("RIGHT", c.when, "LEFT", -10, 0)
    -- the Prep rule, on hover
    local tip = CreateFrame("Frame", nil, l)
    tip:SetAllPoints(l.head.name)
    tip:EnableMouse(true)
    tip:SetScript("OnEnter", function(self) UI.TipText(self, L["Prep"], L["A boss pull counts when you have on: a flask if you tank or heal (optional for everyone else), two raid elixirs that help your spec and give different stats, and food. Your Prep is the share of pulls you were ready for, over your last 4 raid nights."]) end)
    tip:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function ShowSockets(c, pr)
    local l = c.left
    local w = math.max(120, l:GetWidth() or 260)
    local sw = (w - 6) / 2
    for i, s in ipairs(l.sockets) do
        local x = pr and pr.sockets[i]
        s.x = x
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", l.head.bar, "BOTTOMLEFT", ((i - 1) % 2) * (sw + 6), -6 - math.floor((i - 1) / 2) * (SocketH() + 4))
        s:SetWidth(sw)
        if not x then s:Hide() else
            s:Show()
            local optional = x.kind == "flask" and not x.need
            local lit = x.on or (x.have or 0) > 0
            UI.SetTexColor(s.bg, optional and "bg2" or (lit and "up" or "down"), optional and 1 or 0.16)
            if x.id then s.icon:SetItem(x.id) else s.icon:SetItem(nil) end
            s.icon:SetAlpha((lit or optional) and 1 or 0.45)
            Trim(s.kind, KIND[x.kind] or "")
            local name = Short(x.id) or (x.kind == "food" and L["Well Fed"]) or (x.kind == "flask" and L["Any flask"]) or L["Raid elixir"]
            if optional and not lit then name = L["Optional"] end
            Trim(s.name, name, lit and "text" or (optional and "muted" or "down"))
            local cnt = x.on and FT.C("up", L["on"]) or ((x.have or 0) > 0 and ("x" .. x.have)) or (optional and "" or FT.C("down", "0"))
            s.count:SetText(cnt)
        end
    end
end

local function SetStrip(row, credits)
    local n = #credits
    local w = math.max(40, row.seg:GetWidth() or 120)
    local gap = 2
    local sw = n > 0 and (w - gap * (n - 1)) / n or 0
    for k, t in ipairs(row.segs) do
        local v = credits[k]
        if v then
            t:Show()
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", row.seg, "TOPLEFT", (k - 1) * (sw + gap), 0)
            t:SetSize(math.max(1, sw), 8)
            UI.SetTexColor(t, CREDIT_COL[v] or "line", 1)
        else t:Hide() end
    end
end

function P.ShowControl(c)
    c.when:SetText(C.When())
    local ok, pr = pcall(C.Prep)
    if not ok then pr = nil end
    local l, r = c.left, c.right
    -- Prep
    if pr then
        l.head.val:SetText(FT.C("text", N1(pr.now)) .. FT.C("muted", " " .. string.format(L["of %d"], pr.weight)))
        l.head.bar:Set(pr.weight > 0 and pr.now / pr.weight or 0)
    else
        l.head.val:SetText(FT.C("dim", "-"))
        l.head.bar:Set(0)
    end
    ShowSockets(c, pr)
    c.big:ClearAllPoints()
    c.big:SetPoint("TOPLEFT", l, "TOPLEFT", 0, -(UI.RowH(18) + 12 + 2 * SocketH() + 8))
    c.big:SetPoint("RIGHT", l, "RIGHT")
    c.big:SetHeight(LineH())
    local status, col, long
    if not pr then status, col = L["Pick your spec first"], "dim"
    elseif pr.readyNow then status, col = string.format(L["Ready: the next pull keeps you at %s."], N1(pr.ifReady)), "up"
        long = L["Everything's on you. Each pull you're ready for keeps or raises your Prep."]
    elseif #pr.missing > 0 then
        local what = {}
        for _, s in ipairs(pr.missing) do what[#what + 1] = (KIND[s.kind] or ""):lower() end
        status, col = string.format(L["%d missing: a pull without it doesn't count"], #pr.missing), "down"
        long = string.format(L["Missing: %s. A pull without everything doesn't count: %s now, %s after a pull you're not ready for, %s after one you are."],
            table.concat(what, ", "), N1(pr.now), N1(pr.ifNot), N1(pr.ifReady))
    else status, col = L["All in your bags. Have it on at the pull."], "text"
        long = string.format(L["%s now: %s after a pull you're ready for, %s after one you're not."], N1(pr.now), N1(pr.ifReady), N1(pr.ifNot))
    end
    c.bigText = long
    Trim(c.big, status, col)
    -- Gear and enchants
    local gok, g = pcall(C.Gear)
    if not gok then g = nil end
    if g then
        r.head.val:SetText(FT.C("text", N1(g.total)) .. FT.C("muted", " " .. string.format(L["of %d"], g.weight)))
        r.head.bar:Set(g.weight > 0 and g.total / g.weight or 0)
        SetStrip(r.strips[1], g.gear)
        SetStrip(r.strips[2], g.ench)
        r.strips[1].count:SetText(string.format(L["%s of %d"], C.HalfText(g.gearHave), g.gearOf))
        r.strips[2].count:SetText(g.enchOf > 0 and string.format(L["%s of %d"], C.HalfText(g.enchHave), g.enchOf) or FT.C("dim", "-"))
        UI.FitBits(r.winsHead, #g.wins > 0 and L["Easiest wins"] or FT.C("up", L["Every slot counts in full."]))
        local room = (c:GetHeight() or 0) >= P.ControlHeight() - 0.5
        for i, w in ipairs(r.wins) do
            local x = (i == 1 or room) and g.wins[i] or nil
            w.x = x
            w:SetShown(x ~= nil)
            if x then
                local row = x.row
                local slot = (row.slot or ""):gsub("^%l", string.upper)
                local text = row.kind == "ench" and string.format(L["%s: any raid enchant"], slot) or string.format(L["%s: a better piece"], slot)
                Trim(w.text, text)
                w.gain:SetText("+" .. N1(x.gain))
            end
        end
    else
        r.head.val:SetText(FT.C("dim", "-"))
        r.head.bar:Set(0)
        SetStrip(r.strips[1], {})
        SetStrip(r.strips[2], {})
        r.strips[1].count:SetText(FT.C("dim", "-"))
        r.strips[2].count:SetText(FT.C("dim", "-"))
        UI.FitBits(r.winsHead, FT.C("dim", L["Shows once your gear has been read."]))
        for _, w in ipairs(r.wins) do w:Hide() end
    end
    -- the raid's reminder (never points), then the swap promise
    local ri = C.RaidItem and C.RaidItem()
    local raidName = ri and FT.Sample and FT.Sample.raidInfo and FT.Sample.raidInfo[ri.key] and FT.Sample.raidInfo[ri.key].name
    if ri then
        local nm = Short(ri.id) or FT.ItemText(ri.id)
        Trim(c.foot1, string.format(L["%s: bring %d %s (you have %d)"], raidName or L["This raid"], ri.need, nm, ri.have), ri.have >= ri.need and "muted" or "gold")
        c.foot1.tipText = L["A reminder for this raid. It doesn't change your points."]
    else
        Trim(c.foot1, "")
    end
    local last = r.winsHead
    for _, w in ipairs(r.wins) do if w:IsShown() then last = w end end
    c.foot2:ClearAllPoints()
    c.foot2:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -2)
    c.foot2:SetPoint("RIGHT", r, "RIGHT")
    Trim(c.foot2, L["Swapping gear for a fight? Your best still counts."])
end
