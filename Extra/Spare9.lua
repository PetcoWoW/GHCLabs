-- GHCLabs (Update 9): Prep and Gear and enchants on Me, two wide cards side by side (Extra/Spare8.lua works the
-- numbers out, with the loot score's own rules).
--   Prep: tonight's state and your share of ready pulls, four sockets two by two (flask, elixir, elixir, food) with
--   the whole item name and where it stands, then what the next pull does to tonight's bonus, and the raid's reminder.
--   Gear and enchants: a meter against BiS (it doesn't decide loot), the gear and enchant strips with a legend, the
--   easiest wins (as many as fit), and the gear-swap promise. Refresh (next to Prep's title) reads bags, buffs and gear again.
local ADDON, FT = ...
local UI, L, Lab = FT.UI, FT.L, FT.Lab
local P = FT.Pages.home
local C = FT.Control

local KIND = { flask = L["Flask"], elixir = L["Elixir"], food = L["Food"], blasted = L["Blasted Lands buff"], imbue = L["Weapon stone or oil"] }
-- an icon for each kind when there's no item to show
local KIND_ICON = { flask = "Interface\\Icons\\INV_Potion_62", elixir = "Interface\\Icons\\INV_Potion_32", food = "Interface\\Icons\\INV_Misc_Food_64",
    blasted = "Interface\\Icons\\INV_Drink_12", imbue = "Interface\\Icons\\INV_Stone_SharpeningStone_05" }
local CREDIT_COL = { [1] = "up", [0.75] = "gold", [0.5] = "muted" }
local NSEG, MAXWINS = 20, 4

local function N1(x) return string.format("%.1f", math.floor((x or 0) * 10 + 0.5) / 10) end
local function ItemName(id)
    if not id then return nil end
    local n = FT.Item(id)
    if type(n) == "string" and n ~= "" then return n end
    local f = (C_Item and C_Item.GetItemNameByID) or (GetItemInfo and function(x) return (GetItemInfo(x)) end)
    local ok, m = pcall(f or function() end, id)
    return ok and type(m) == "string" and m or nil
end

-- one line, shortened with "..." to fit its box (a leading colour code is kept)
local function Trim(fs, text)
    text = text or ""
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    fs:SetText(text)
    local w = fs:GetWidth()
    if not w or w <= 0 or (fs:GetStringWidth() or 0) <= w + 0.5 then return end
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local pre = text:match("^(|c%x%x%x%x%x%x%x%x)") or ""
    local cut = plain
    while #cut > 3 do
        cut = cut:sub(1, -2):gsub("[\128-\191]+$", ""):gsub("[\192-\255]$", "")
        fs:SetText(pre .. cut:gsub("%s+$", "") .. "..." .. (pre ~= "" and "|r" or ""))
        if (fs:GetStringWidth() or 0) <= w + 0.5 then return end
    end
end

local function SockH() return math.max(UI.RowH(34), UI.Size(11) + UI.Size(13) + 12) end
local function HeadH() return 14 + UI.RowH(26) + 8 + 10 end
local function LineH() return UI.RowH(20) end

-- the card's score: the number on the right of the title, a bar under both
local function Head(c)
    c.val = UI.Text(c, 18, "text", "RIGHT")
    c.val:SetPoint("TOPRIGHT", -16, -10)
    c.bar = CreateFrame("Frame", nil, c)
    c.bar:SetHeight(8)
    c.bar:SetPoint("TOPLEFT", 16, -(14 + UI.RowH(26)))
    c.bar:SetPoint("RIGHT", -16, 0)
    c.bar.bg = UI.Tex(c.bar, "BACKGROUND", "bg2", 1)
    c.bar.bg:SetAllPoints()
    c.bar.fill = UI.Tex(c.bar, "ARTWORK", "gold", 0.9)
    c.bar.fill:SetPoint("TOPLEFT")
    c.bar.fill:SetPoint("BOTTOMLEFT")
    function c.bar:Set(v) self.fill:SetWidth(math.max(1, (self:GetWidth() or 100) * math.max(0, math.min(1, v or 0)))) end
end

-- the least height the Prep card wants (it gets the rest of the page)
-- (Update 14) the optional row: a label and small icons
local OPT = 22
local function OptH() return math.max(UI.RowH(OPT), OPT) + 8 end
function P.ControlHeight(rows, lines)
    return HeadH() + (rows or 2) * (SockH() + 6) + OptH() + (lines or 3) * LineH() + 16
end

function P.BuildControl(c, g)
    Head(c)
    -- refresh, next to the title
    c.refresh = UI.Button(c, L["Refresh"], nil, 20, "default", function()
        C.Refresh()
        c.when:SetText(L["just now"])
    end)
    c.refresh:FitText(16)
    c.refresh:SetPoint("LEFT", c.title, "RIGHT", 12, 0)
    c.refresh:SetTip(L["Refresh"], L["Reads your bags, buffs and gear again. It also happens by itself when they change."])
    c.when = UI.Text(c, 11, "dim")
    c.when:SetPoint("LEFT", c.refresh, "RIGHT", 8, 0)
    c.when:SetPoint("RIGHT", c.val, "LEFT", -10, 0)
    -- the rule, on the title
    local tip = CreateFrame("Frame", nil, c)
    tip:SetAllPoints(c.title)
    tip:EnableMouse(true)
    tip:SetScript("OnEnter", function(self) UI.TipText(self, L["Consumables (your roll's bonus)"], L["You're ready at a pull with one of each on: a flask, a raid elixir that helps your spec, food, a Blasted Lands buff and a stone or oil on your main hand. Ready at tonight's first boss pull, or for half its pulls: +20 on tonight's rolls."]) end)
    tip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- (kept for the tests: the old card's fields)
    c.hit = UI.Text(c, 12, "text"); c.hit:Hide()
    c.missing = UI.Text(c, 12, "muted"); c.missing:Hide()
    c.sockets = {}
    -- up to six (Update 15 uses five: a flask, an elixir, food, a Blasted Lands buff, a stone or oil)
    for i = 1, 6 do
        local s = CreateFrame("Button", nil, c)
        s:SetHeight(SockH())
        s.bg = UI.Tex(s, "BACKGROUND", "bg2", 1)
        s.bg:SetAllPoints()
        s.icon = UI.Icon(s, 26)
        s.icon:SetPoint("LEFT", 6, 0)
        -- (Update 12) the count sits on the top line, beside the kind: the item's name gets the whole width
        s.count = UI.Text(s, 11, "text", "RIGHT")
        s.count:SetPoint("TOPRIGHT", -8, -5)
        s.kind = UI.Text(s, 11, "muted")
        s.kind:SetPoint("TOPLEFT", 40, -5)
        s.kind:SetPoint("RIGHT", s.count, "LEFT", -6, 0)
        s.name = UI.Text(s, 13, "text")
        s.name:SetPoint("BOTTOMLEFT", 40, 5)
        s.name:SetPoint("RIGHT", -8, 0)
        s:SetScript("OnEnter", function(self)
            local x = self.x
            if not x then return end
            local lines = {}
            if x.kind == "flask" and not x.need then lines[1] = L["Optional for your role: you're ready without one."]
            elseif x.on then lines[1] = L["On you now: the next pull counts it."]
            elseif (x.have or 0) > 0 then lines[1] = string.format(L["%d in your bags. Have it on at the pull."], x.have)
            else lines[1] = L["None in your bags. A pull without it doesn't count."] end
            if x.kind == "elixir" then lines[2] = L["Any raid elixir that helps your spec counts."]
            elseif x.kind == "food" then lines[2] = L["Any Well Fed food counts."]
            elseif x.kind == "blasted" then lines[2] = L["Any one of Ground Scorpok Assay, R.O.I.D.S., Cerebral Cortex Compound or Lung Juice Cocktail counts (one at a time; they stack with your elixirs)."]
            elseif x.kind == "imbue" then lines[2] = L["Any stone or oil on your main hand counts at the pull."]
            elseif x.kind == "flask" and x.need then lines[2] = L["Any flask counts, a Natural one too. Tanks: bring Flask of the Titans."] end
            if x.id then Lab.ItemTip(self, x.id, nil, lines[1], lines[2])
            else UI.TipText(self, KIND[x.kind] or "", lines[1] .. (lines[2] and ("\n" .. lines[2]) or "")) end
        end)
        s:SetScript("OnLeave", function() GameTooltip:Hide() end)
        c.sockets[i] = s
    end
    c.left = { sockets = c.sockets }
    -- what the next pull does ("big" keeps the old card's name for the tests), the detail, the raid's reminder
    c.big = UI.Text(c, 13, "text")
    c.detail = UI.Text(c, 12, "muted")
    c.foot1 = UI.Text(c, 12, "gold")

    -- Gear and enchants
    Head(g)
    c.right = g
    g.head = { val = g.val }
    g.strips = {}
    for i, label in ipairs({ L["Gear"], L["Enchants"] }) do
        local row = CreateFrame("Frame", nil, g)
        row:SetHeight(LineH())
        row.label = UI.Text(row, 13, "text")
        row.label:SetPoint("LEFT")
        row.label:SetWidth(UI.Size(13) * 5.5)
        row.label:SetText(label)
        row.count = UI.Text(row, 13, "text", "RIGHT")
        row.count:SetPoint("RIGHT")
        row.count:SetWidth(UI.Size(13) * 5)
        row.seg = CreateFrame("Frame", nil, row)
        row.seg:SetHeight(10)
        row.seg:SetPoint("LEFT", row.label, "RIGHT", 6, 0)
        row.seg:SetPoint("RIGHT", row.count, "LEFT", -10, 0)
        row.segs = {}
        for k = 1, NSEG do row.segs[k] = UI.Tex(row.seg, "ARTWORK", "line", 1) end
        g.strips[i] = row
    end
    g.legend = UI.Text(g, 11, "muted")
    g.winsHead = UI.Text(g, 11, "muted")
    g.wins = {}
    for i = 1, MAXWINS do
        local w = CreateFrame("Button", nil, g)
        w:SetHeight(LineH())
        w.gain = UI.Text(w, 13, "up", "RIGHT")
        w.gain:SetPoint("RIGHT")
        w.gain:SetWidth(UI.Size(13) * 3.5)
        w.text = UI.Text(w, 13, "text")
        w.text:SetPoint("LEFT")
        w.text:SetPoint("RIGHT", w.gain, "LEFT", -8, 0)
        w:SetScript("OnLeave", function() GameTooltip:Hide() end)
        w:SetScript("OnClick", function() if FT.Pages.bis and FT.Pages.bis.OpenGearPoints then FT.Pages.bis.OpenGearPoints() end end)
        g.wins[i] = w
    end
    g.swap = UI.Text(g, 12, "muted")
    c.foot2 = g.swap
    g.all = UI.Button(g, L["Every slot"], nil, 20, "default", function()
        if FT.Pages.bis and FT.Pages.bis.OpenGearPoints then FT.Pages.bis.OpenGearPoints() end
    end)
    g.all:FitText(16)
    g.all:SetPoint("LEFT", g.title, "RIGHT", 12, 0)
    g.all:SetTip(L["Every slot"], L["What each of your gear slots and enchants adds, and why."])
end

local function SetStrip(row, credits)
    local n = #credits
    local w = math.max(40, row.seg:GetWidth() or 120)
    local gap = 3
    local sw = n > 0 and (w - gap * (n - 1)) / n or 0
    for k, t in ipairs(row.segs) do
        local v = credits[k]
        t:SetShown(v ~= nil)
        if v then
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", row.seg, "TOPLEFT", (k - 1) * (sw + gap), 0)
            t:SetSize(math.max(1, sw), 10)
            UI.SetTexColor(t, CREDIT_COL[v] or "line", 1)
        end
    end
end

local function ShowPrep(c)
    c.when:SetText(C.When())
    local ok, pr = pcall(C.Prep)
    if not ok then pr = nil end
    local inner = math.max(120, (c:GetWidth() or 500) - 32)
    if pr then
        local word = pr.tonight == true and FT.C("up", L["ready tonight"]) or pr.tonight == false and FT.C("down", L["not ready tonight"])
            or FT.C("text", string.format(L["%d%% of pulls"], math.floor((pr.now or 0) * 100 + 0.5)))
        c.val:SetText(word)
        c.bar:Set(pr.tonight == true and 1 or pr.tonight == false and 0.5 or (pr.now or 0))
    else
        c.val:SetText(FT.C("dim", "-")); c.bar:Set(0)
    end
    -- the sockets, two by two (Update 11: a wide card, one row of four)
    local cols = inner >= 620 and 3 or 2
    -- (Update 14) a card too short for two rows of slots: one row of all of them
    local nSock = pr and #pr.sockets or 4
    if HeadH() + math.ceil(nSock / cols) * (SockH() + 6) + 12 > (c:GetHeight() or 300) then cols = math.max(cols, nSock) end
    local sw = (inner - 8 * (cols - 1)) / cols
    local y = HeadH()
    for i, s in ipairs(c.sockets) do
        local x = pr and pr.sockets[i]
        s.x = x
        s:SetShown(x ~= nil)
        if x then
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", 16 + ((i - 1) % cols) * (sw + 8), -(y + math.floor((i - 1) / cols) * (SockH() + 6)))
            s:SetWidth(sw)
            local optional = x.kind == "flask" and not x.need
            local lit = x.on or (x.have or 0) > 0
            UI.SetTexColor(s.bg, optional and "bg2" or (lit and "up" or "down"), optional and 1 or 0.14)
            if x.id then s.icon:SetItem(x.id) else s.icon:SetIcon(KIND_ICON[x.kind]) end
            s.icon:SetAlpha((lit or optional) and 1 or 0.5)
            Trim(s.kind, optional and (KIND[x.kind] .. "  ·  " .. L["optional for you"]) or (KIND[x.kind] or ""))
            local name = ItemName(x.id) or (x.kind == "food" and L["Any Well Fed food"]) or (x.kind == "flask" and L["Any flask"]) or L["A raid elixir"]
            Trim(s.name, (lit or optional) and name or FT.C("down", name))
            if x.on then s.count:SetText(FT.C("up", L["on you"]))
            elseif (x.have or 0) > 0 and x.have < (x.want or 1) then s.count:SetText(FT.C("gold", string.format(L["%d of %d"], x.have, x.want)))
            elseif (x.have or 0) > 0 then s.count:SetText(string.format(L["%d in bags"], x.have))
            elseif optional then s.count:SetText("")
            else s.count:SetText(FT.C("down", L["none"])) end
        end
    end
    y = y + math.ceil(#c.sockets / cols) * (SockH() + 6) + 2
    -- (Update 14) optional: the rest of your spec's WoWSims list, lit when it's in your bags (no points either way)
    c.opt = c.opt or {}
    if not c.optLabel then
        c.optLabel = UI.Text(c, 11, "muted")
        c.optLabel:SetText(L["Optional:"])
    end
    c.optLabel:ClearAllPoints()
    c.optLabel:SetPoint("TOPLEFT", 16, -(y + (OptH() - 8 - UI.Size(11)) / 2))
    local ox = 16 + math.ceil(c.optLabel:GetStringWidth() or 50) + 8
    local fit = math.max(0, math.floor((16 + inner - ox + 4) / (OPT + 4)))
    local opts = pr and pr.optional or {}
    -- (only when the card has room for it and the lines under it)
    if y + OptH() + 2 * LineH() + 12 > (c:GetHeight() or 300) then opts = {} end
    c.optLabel:SetShown(#opts > 0)
    for i = 1, math.max(#c.opt, math.min(#opts, fit)) do
        local b = c.opt[i]
        local x = opts[i]
        if not b and x and i <= fit then
            b = CreateFrame("Button", nil, c)
            b:SetSize(OPT, OPT)
            b.icon = UI.Icon(b, OPT)
            b.icon:SetAllPoints()
            b:SetScript("OnEnter", function(self)
                local o = self.x
                if o then Lab.ItemTip(self, o.id, nil, (o.have or 0) > 0 and string.format(L["%d in your bags"], o.have) or L["None in your bags"],
                    L["Optional: good to have; you're ready without it."]) end
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            c.opt[i] = b
        end
        if b then
            b.x = (i <= fit) and x or nil
            b:SetShown(b.x ~= nil)
            if b.x then
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", ox + (i - 1) * (OPT + 4), -(y + 4))
                b.icon:SetItem(x.id)
                b.icon:SetAlpha((x.have or 0) > 0 and 1 or 0.35)
            end
        end
    end
    if #opts > 0 then y = y + OptH() end
    -- what the next pull does
    c.big:ClearAllPoints(); c.big:SetPoint("TOPLEFT", 16, -y); c.big:SetWidth(inner); c.big:SetHeight(LineH())
    c.detail:ClearAllPoints(); c.detail:SetPoint("TOPLEFT", c.big, "BOTTOMLEFT", 0, 0); c.detail:SetWidth(inner); c.detail:SetHeight(LineH())
    if not pr then
        Trim(c.big, FT.C("dim", L["Pick your spec first"])); Trim(c.detail, "")
    elseif pr.readyNow then
        Trim(c.big, FT.C("up", L["Ready: the next pull counts."]))
        Trim(c.detail, string.format(L["Ready at the pull: +%d on tonight's rolls (your full bonus)."], pr.full or 0))
    elseif #pr.missing > 0 then
        -- (the red slots above say which)
        Trim(c.big, FT.C("down", string.format(#pr.missing == 1 and L["%d missing: a pull without everything doesn't count."] or L["%d missing: a pull without everything doesn't count."], #pr.missing)))
        Trim(c.detail, string.format(L["Ready at the pull: +%d on tonight's rolls. Not ready: +%d."], pr.full or 0, pr.half or 0))
    else
        Trim(c.big, L["All in your bags. Have it on at the pull."])
        Trim(c.detail, string.format(L["Ready at the pull: +%d on tonight's rolls. Not ready: +%d."], pr.full or 0, pr.half or 0))
    end
    -- (Update 14) a card too short for even the status line (big text, small window): the count goes beside Refresh
    local room = (c:GetHeight() or 300) - y - 12
    c.big:SetShown(room >= LineH())
    if room < LineH() and pr and #pr.missing > 0 then
        c.when:SetText(C.When() .. "  ·  " .. FT.C("down", string.format(L["%d missing"], #pr.missing)))
    elseif room < LineH() and pr and pr.readyNow then
        c.when:SetText(C.When() .. "  ·  " .. FT.C("up", L["ready"]))
    end
    -- the raid's reminder, at the bottom. A short card (big text): the detail line goes first, then the reminder
    local ri = C.RaidItem and C.RaidItem()
    local wantLines = 2 + (ri and 1 or 0)
    c.detail:SetShown(room >= wantLines * LineH() or (not ri and room >= 2 * LineH()))
    if ri and room < 3 * LineH() then ri = (room >= 2 * LineH() and not c.detail:IsShown()) and ri or nil end
    c.foot1:ClearAllPoints(); c.foot1:SetPoint("BOTTOMLEFT", 16, 12); c.foot1:SetWidth(inner); c.foot1:SetHeight(LineH())
    if ri then
        local raidName = FT.Sample and FT.Sample.raidInfo and FT.Sample.raidInfo[ri.key] and FT.Sample.raidInfo[ri.key].name
        Trim(c.foot1, string.format(L["%s: bring %d %s (you have %d). A reminder: it doesn't change your bonus."], raidName or L["This raid"], ri.need, ItemName(ri.id) or FT.ItemText(ri.id), ri.have))
    else
        Trim(c.foot1, "")
    end
end

local function ShowGear(g)
    local inner = math.max(120, (g:GetWidth() or 500) - 32)
    local ok, gp = pcall(C.Gear)
    if not ok then gp = nil end
    if gp then
        g.val:SetText(FT.C("text", N1(gp.total)) .. FT.C("muted", " " .. string.format(L["of %d"], gp.weight)))
        g.bar:Set(gp.weight > 0 and gp.total / gp.weight or 0)
    else
        g.val:SetText(FT.C("dim", "-")); g.bar:Set(0)
    end
    local y = HeadH()
    for i, row in ipairs(g.strips) do
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", 16, -y); row:SetWidth(inner)
        y = y + LineH() + 2
        local credits, have, of = {}, 0, 0
        if gp then
            if i == 1 then credits, have, of = gp.gear, gp.gearHave, gp.gearOf else credits, have, of = gp.ench, gp.enchHave, gp.enchOf end
        end
        SetStrip(row, credits)
        row.count:SetText(of > 0 and string.format(L["%s of %d"], C.HalfText(have), of) or FT.C("dim", "-"))
    end
    g.legend:ClearAllPoints(); g.legend:SetPoint("TOPLEFT", 16, -y); g.legend:SetWidth(inner); g.legend:SetHeight(LineH())
    Trim(g.legend, FT.C("up", L["full"]) .. FT.C("muted", L[" (within 3% of the #1)   "]) .. FT.C("gold", L["3/4"]) .. FT.C("muted", L[" (within 8%)   "])
        .. FT.C("text", L["1/2"]) .. FT.C("muted", L[" (further down the list)"]))
    y = y + LineH() + 4
    g.winsHead:ClearAllPoints(); g.winsHead:SetPoint("TOPLEFT", 16, -y); g.winsHead:SetWidth(inner); g.winsHead:SetHeight(UI.Size(11) + 2)
    local wins = gp and gp.wins or {}
    Trim(g.winsHead, gp and (#wins > 0 and L["Easiest wins (toward BiS)"] or FT.C("up", L["Every slot counts in full."])) or FT.C("dim", L["Shows once your gear has been read: hit Refresh."]))
    y = y + UI.Size(11) + 6
    -- as many wins as fit above the swap line (none fit: their heading steps aside too)
    local room = math.max(0, math.floor(((g:GetHeight() or 200) - y - LineH() - 14) / (LineH() + 2)))
    g.winsHead:SetShown(room > 0 or not gp or #wins == 0)
    if room == 0 and (g:GetHeight() or 200) - (y - UI.Size(11) - 6) - LineH() - 14 < UI.Size(11) + 2 then g.winsHead:Hide() end
    for i, w in ipairs(g.wins) do
        local x = (i <= room) and wins[i] or nil
        w.x = x
        w:SetShown(x ~= nil)
        if x then
            w:ClearAllPoints(); w:SetPoint("TOPLEFT", 16, -y); w:SetWidth(inner)
            y = y + LineH() + 2
            local row = x.row
            local slot = (row.slot or ""):gsub("^%l", string.upper)
            Trim(w.text, row.kind == "ench" and string.format(L["%s: any raid enchant"], slot) or string.format(L["%s: a piece closer to the #1"], slot))
            w.gain:SetText("+" .. N1(x.gain))
            w:SetScript("OnEnter", function(self)
                if row.kind == "ench" then
                    UI.TipText(self, string.format(L["%s enchant"], slot), string.format(L["%s, or any raid enchant: +%s toward BiS. Leveling enchants (Minor, Lesser) count half."], row.name or L["The recommended one"], N1(x.gain)))
                else
                    local lists = FT.Factors.GearLists and FT.Factors.GearLists(FT.Team.MySpec())
                    local bis = lists and lists[row.slot] and lists[row.slot].bar
                    if bis then Lab.ItemTip(self, bis, nil, string.format(L["The #1 for this slot: +%s toward BiS (anything within 3%% of it counts the same)."], N1(x.gain)), L["Click: every slot and what it adds."])
                    else UI.TipText(self, slot, string.format(L["A piece within 3%% of the #1: +%s toward BiS. Click: every slot against BiS."], N1(x.gain))) end
                end
            end)
        end
    end
    g.swap:ClearAllPoints(); g.swap:SetPoint("BOTTOMLEFT", 16, 12); g.swap:SetWidth(inner); g.swap:SetHeight(LineH())
    Trim(g.swap, L["Swapping gear for a fight? Your best piece and enchant in each slot still count."])
end

function P.ShowControl(c)
    ShowPrep(c)
    if c.right then ShowGear(c.right) end
end
