-- GHCLabs: the profile card and the advisor's page.
--   Profile: a raider's card - standing out of 100 and what it's made of, what they've won, their recent parses.
--   Officers see anyone's (click a name: Extra/UI6.lua's raider card), with their gear and, on request, their bags.
--   Advisor (Settings › How the advisor decides, officers): how much each thing counts, and the picks it made.
local ADDON, FT = ...
local UI, L, D = FT.UI, FT.L, FT.Data
local Lab, Team = FT.Lab, FT.Team

local PAD, GAP = 14, 12
local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

local function Me() return D.me end

-- a small item icon with its tooltip and shift-click link
local function ItemButton(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = UI.Icon(b, size)
    b.icon:SetAllPoints()
    b:SetScript("OnEnter", function(self)
        if not self.id then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetItemByID, GameTooltip, self.id)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        if not self.id then return end
        local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        local ok, _, link = pcall(GetInfo, self.id)
        if ok and link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
    end)
    function b:SetItem(id) self.id = id; self.icon:SetItem(id); self:SetShown(id ~= nil) end
    return b
end

---------------------------------------------------------------------------
-- The profile card
---------------------------------------------------------------------------
local Profile = {}
FT.Profile = Profile

local function Bar(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(UI.RowH(40))
    f.label = UI.Text(f, 13, "text")
    f.label:SetPoint("TOPLEFT", 0, 0)
    f.value = UI.Text(f, 12, "muted", "RIGHT")
    f.value:SetPoint("TOPRIGHT", 0, 0)
    f.value:SetPoint("LEFT", f.label, "RIGHT", 8, 0)
    f.track = UI.RoundTex(f, "BACKGROUND", "bg3", 3)
    f.track:SetPoint("BOTTOMLEFT", 0, 4)
    f.track:SetPoint("BOTTOMRIGHT", 0, 4)
    f.track:SetHeight(8)
    f.fill = UI.RoundTex(f, "ARTWORK", "accent", 3)
    f.fill:SetPoint("BOTTOMLEFT", 0, 4)
    f.fill:SetHeight(8)
    function f:Set(label, frac, text)
        self.label:SetText(label)
        UI.FitBits(self.value, text or "")
        local w = (self:GetWidth() or 200) * math.max(0.02, math.min(1, frac or 0))
        self.fill:SetWidth(math.max(2, w))
    end
    return f
end

function Profile.New(parent)
    local c = UI.Panel(parent, "bg1", "line")
    c.name = UI.Title(c, 20, "text")
    c.name:SetPoint("TOPLEFT", 18, -16)
    c.sub = UI.Text(c, 13, "muted")
    c.sub:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -6)
    c.left = CreateFrame("Frame", nil, c)
    c.right = CreateFrame("Frame", nil, c)
    -- standing
    c.score = UI.Title(c.left, 40, "accent")
    c.score:SetPoint("TOPLEFT", 0, 0)
    c.word = UI.Title(c.left, 16, "text")
    c.word:SetPoint("LEFT", c.score, "RIGHT", 12, 6)
    c.wordSub = UI.Text(c.left, 12, "muted")
    c.wordSub:SetPoint("TOPLEFT", c.word, "BOTTOMLEFT", 0, -4)
    c.wordSub:SetPoint("RIGHT", c.left, "RIGHT", 0, 0)
    UI.FitBits(c.wordSub, L["Standing, out of 100"])
    c.bars = {}
    local prev = c.score
    for i = 1, 4 do
        local b = Bar(c.left)
        b:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -18 or -10)
        b:SetPoint("RIGHT", c.left, "RIGHT", 0, 0)
        c.bars[i] = b
        prev = b
    end
    -- the right: loot, parses, (officers) gear and bags
    c.lootTitle = UI.Title(c.right, 14, "accent")
    c.lootTitle:SetPoint("TOPLEFT", 0, 0)
    c.lootTitle:SetText(L["Loot"])
    c.loot = UI.Text(c.right, 13, "text")
    c.loot:SetPoint("TOPLEFT", c.lootTitle, "BOTTOMLEFT", 0, -6)
    c.loot:SetPoint("RIGHT", c.right, "RIGHT")
    c.won = {}
    for i = 1, 8 do
        c.won[i] = ItemButton(c.right, 26)
        c.won[i]:SetPoint("TOPLEFT", c.loot, "BOTTOMLEFT", (i - 1) * 30, -6)
    end
    c.parseTitle = UI.Title(c.right, 14, "accent")
    c.parseTitle:SetPoint("TOPLEFT", c.loot, "BOTTOMLEFT", 0, -44)
    -- (Update 16) officers only: Warcraft Logs, never in the score (Extra/Spare10.lua)
    c.parseTitle:SetText(L["Warcraft Logs (officers)"])
    c.parses = UI.Text(c.right, 13, "text")
    c.parses:SetPoint("TOPLEFT", c.parseTitle, "BOTTOMLEFT", 0, -6)
    c.parses:SetPoint("RIGHT", c.right, "RIGHT")
    -- raid mats they hold for the guild (Extra/Logic9)
    c.mats = UI.Text(c.right, 13, "text")
    c.mats:SetPoint("TOPLEFT", c.parses, "BOTTOMLEFT", 0, -12)
    c.mats:SetPoint("RIGHT", c.right, "RIGHT")
    -- your own card: your raid prep (Extra/Logic2)
    c.prepTitle = UI.Title(c.right, 14, "accent")
    c.prepTitle:SetPoint("TOPLEFT", c.mats, "BOTTOMLEFT", 0, -16)
    c.prepTitle:SetText(L["Your raid prep"])
    c.prepNote = UI.Text(c.right, 12, "muted")
    c.prepNote:SetPoint("LEFT", c.prepTitle, "RIGHT", 10, 0)
    c.prepAll = UI.Button(c.right, L["The full list"], nil, 22, "default", function() FT.Show("prep") end)
    c.prepAll:FitText(24)
    c.prepAll:SetPoint("LEFT", c.prepNote, "RIGHT", 10, 0)
    c.prepNote2 = UI.Text(c.right, 12, "gold")
    c.prepNote2:SetPoint("TOPLEFT", c.prepTitle, "BOTTOMLEFT", 0, -6)
    c.prepNote2:SetPoint("RIGHT", c.right, "RIGHT")
    -- your list: two columns of rows (icon, name, how many you have of how many you need)
    c.prep = {}
    for i = 1, 10 do
        local r = CreateFrame("Frame", nil, c.right)
        r:SetHeight(UI.RowH(26))
        r.btn = ItemButton(r, 22)
        r.btn:SetPoint("LEFT")
        r.count = UI.Text(r, 13, "text", "RIGHT")
        r.count:SetPoint("RIGHT")
        r.count:SetWidth(UI.Size(13) * 3.4)
        r.name = UI.Text(r, 13, "text")
        r.name:SetPoint("LEFT", r.btn, "RIGHT", 8, 0)
        r.name:SetPoint("RIGHT", r.count, "LEFT", -6, 0)
        c.prep[i] = r
    end
    UI.OnSize(c.right, function(_, w)
        local cw = (w - 16) / 2
        for i, r in ipairs(c.prep) do
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", c.prepNote2, "BOTTOMLEFT", (i <= 5) and 0 or (cw + 16), -8 - ((i - 1) % 5) * (UI.RowH(26) + 2))
            r:SetWidth(cw)
        end
    end)
    -- officers only
    c.gearTitle = UI.Title(c.right, 14, "accent")
    c.gearTitle:SetPoint("TOPLEFT", c.mats, "BOTTOMLEFT", 0, -16)
    c.gearTitle:SetText(L["Gear"])
    c.gearNote = UI.Text(c.right, 12, "dim")
    c.gearNote:SetPoint("LEFT", c.gearTitle, "RIGHT", 10, 0)
    c.gear = {}
    for i = 1, #SLOTS do
        c.gear[i] = ItemButton(c.right, 24)
        c.gear[i]:SetPoint("TOPLEFT", c.gearTitle, "BOTTOMLEFT", ((i - 1) % 9) * 27, -6 - math.floor((i - 1) / 9) * 27)
    end
    c.bagTitle = UI.Title(c.right, 14, "accent")
    c.bagTitle:SetPoint("TOPLEFT", c.gearTitle, "BOTTOMLEFT", 0, -68)
    c.bagTitle:SetText(L["Bags"])
    c.ask = UI.Button(c.right, L["Ask for their bags"], nil, 22, "default", function()
        if c.who then FT.Bags.Ask(c.who) end
    end)
    c.ask:FitText(24)
    c.ask:SetPoint("LEFT", c.bagTitle, "RIGHT", 10, 0)
    c.bagNote = UI.Text(c.right, 12, "dim")
    c.bagNote:SetPoint("LEFT", c.ask, "RIGHT", 10, 0)
    c.bagNote:SetPoint("RIGHT", c.right, "RIGHT")
    c.bags = {}
    for i = 1, 36 do
        c.bags[i] = ItemButton(c.right, 22)
        c.bags[i]:SetPoint("TOPLEFT", c.bagTitle, "BOTTOMLEFT", ((i - 1) % 12) * 25, -8 - math.floor((i - 1) / 12) * 25)
    end
    UI.OnSize(c, function(_, w, h)
        local top = UI.RowH(70)
        local lw = math.floor((w - 54) * 0.46)
        c.left:ClearAllPoints(); c.left:SetPoint("TOPLEFT", 18, -top); c.left:SetSize(lw, h - top - 16)
        c.right:ClearAllPoints(); c.right:SetPoint("TOPLEFT", 18 + lw + 18, -top); c.right:SetSize(w - lw - 54, h - top - 16)
    end)
    return c
end

-- fill a card for a raider; extras = gear and bags (officers)
function Profile.Fill(c, who, extras)
    c.who = who
    local p = D.players[who] or {}
    c.name:SetText(Lab.Who(who) .. (who == Me() and FT.C("dim", "  " .. L["(you)"]) or ""))
    local flex = FT.Team.FlexOf and FT.Team.FlexOf(who)
    UI.FitBits(c.sub, (p.spec ~= nil and p.spec ~= "" and (p.spec .. "  ·  ") or "") .. (D.roleName[p.role or ""] or "")
        .. (flex and ("  ·  " .. string.format(L["off spec %s"], FT.Team.SpecName(flex) or flex)) or ""))
    local st = FT.Memory.Standing(who)
    c.score:SetText(tostring(st.score))
    c.word:SetText(st.word)
    for i, b in ipairs(c.bars) do
        local part = st.parts[i]
        b:SetShown(part ~= nil)
        if part then b:Set(part[1], part[2], part[3]) end
    end
    -- loot
    local won, golds = {}, #(p.gold or {})
    for _, d in ipairs(FT.Loot.Drops()) do if d.winner == who then table.insert(won, 1, d.itemID) end end
    if not D.live then
        -- the sample raid: their last item and their gold
        if p.last then won[#won + 1] = p.last[1] end
        for _, g in ipairs(p.gold or {}) do won[#won + 1] = g[1] end
    end
    c.loot:SetText(string.format(L["%d items won  ·  %d gold"], #won, golds) .. (p.last and FT.C("muted", "  ·  " .. string.format(L["last one %d days ago"], p.last[2])) or ""))
    for i, b in ipairs(c.won) do b:SetItem(won[i]) end
    -- (Update 16) Warcraft Logs, officers only: the last kills, and the flag (very bottom of their spec, many kills)
    local W = FT.WCL
    c.mats:ClearAllPoints()
    if extras and W then
        c.parseTitle:Show(); c.parses:Show()
        c.mats:SetPoint("TOPLEFT", c.parses, "BOTTOMLEFT", 0, -12)
        local recent = W.Recent(who, 6, p.role == "healer")
        local t = {}
        for _, r in ipairs(recent) do t[#t + 1] = FT.Board.Text(r.parse) .. FT.C("dim", " " .. (r.boss or "")) end
        local text = #t > 0 and table.concat(t, "  ·  ") or FT.C("dim", L["No logged kills yet."])
        local flag = W.Flag(who, p.role)
        if flag then text = FT.C("orange", string.format(L["Low for their spec: %d over %d kills."], math.floor(flag.avg + 0.5), flag.kills)) .. "  " .. text end
        UI.FitBits(c.parses, text)
    else
        c.parseTitle:Hide(); c.parses:Hide()
        c.mats:SetPoint("TOPLEFT", c.loot, "BOTTOMLEFT", 0, -44)
    end
    c.mats:SetPoint("RIGHT", c.right, "RIGHT")
    -- raid mats they hold
    local held = {}
    for _, r in ipairs(FT.Mats.Rows(who)) do
        if r.owed > 0 then held[#held + 1] = r.owed .. " " .. FT.ItemText(r.id) .. FT.C("muted", " -> " .. FT.Mats.ToText(r.to)) end
    end
    UI.FitBits(c.mats, #held > 0 and (FT.C("accent", L["Holding for the guild:"]) .. " " .. table.concat(held, "  ·  ")) or FT.C("dim", L["No raid mats to hand over."]))
    -- your raid prep (your own card)
    local own = who == Me() and not extras
    for _, x in ipairs({ c.prepTitle, c.prepNote, c.prepAll, c.prepNote2 }) do x:SetShown(own) end
    local m = own and FT.Prep.Mine()
    local ORDER = { protection = 1, flask = 2, elixir = 3, potion = 4, food = 5 }
    local items = {}
    for _, it in ipairs(m and m.items or {}) do items[#items + 1] = it end
    table.sort(items, function(a, b) return (ORDER[a.kind] or 9) < (ORDER[b.kind] or 9) end)
    for i, r in ipairs(c.prep) do
        local it = own and items[i]
        r:SetShown(it and true or false)
        if it then
            r.btn:SetItem(it.id)
            UI.FitBits(r.name, FT.ItemText(it.id))
            r.count:SetText(FT.C(it.have >= it.need and "up" or "down", math.min(it.have, 99) .. "/" .. it.need))
        end
    end
    if own then
        -- your hit against the cap (Forever: 8% melee and ranged, 17% spells), healers don't need it
        local hitText = ""
        local hit = FT.Advisor.MyHit and FT.Advisor.MyHit()
        local myRole = FT.RaidRoster.RoleOf(who)
        if hit and myRole ~= "healer" then
            local cap = FT.Advisor.HitCap(who)
            hitText = "  ·  " .. FT.C(hit >= cap and "up" or "gold", string.format(L["Hit %d%% of %d%%"], hit, cap))
        end
        c.prepNote:SetText((m and (m.done >= m.total and FT.C("up", L["all ready"]) or FT.C("gold", string.format(L["%d of %d ready"], m.done, m.total))) or "") .. hitText)
        local key = FT.RaidRoster and FT.RaidRoster.NextKey()
        UI.FitBits(c.prepNote2, (FT.PREP.notes and FT.PREP.notes[key or ""]) or L["Your list for the next raid, ticked off from your bags."])
    end
    -- gear and bags (officers)
    for _, x in ipairs({ c.gearTitle, c.gearNote, c.bagTitle, c.ask, c.bagNote }) do x:SetShown(extras and true or false) end
    local g = extras and FT.Advisor.Gear(who)
    for i, b in ipairs(c.gear) do b:SetItem(extras and g and g.slots[SLOTS[i]] or nil) end
    if extras then c.gearNote:SetText(g and (g.sample and L["made-up gear (the sample raid)"] or L["shared by their copy"]) or L["not shared yet"]) end
    local bags = extras and (D.live and FT.db.bags[who] or (not D.live and FT.Bags.Sample and FT.Bags.Sample(who)))
    for i, b in ipairs(c.bags) do b:SetItem(bags and bags.ids[i] or nil) end
    if extras then
        c.ask:SetShown(D.live and who ~= Me())
        UI.FitBits(c.bagNote, bags and (string.format(L["%d items  ·  %s"], #bags.ids, FT.AgoTime(bags.ts)) .. (bags.sample and FT.C("dim", "  ·  " .. L["made up"]) or "")) or L["Not asked yet."])
    end
end

-- your name: Me; officers: anyone's card (Officer › Raiders, Extra/UI6.lua)
function FT.OpenProfile(who)
    if not who then return end
    if who == Me() then FT.Show("home") return end
    if Lab.Officer() then FT.OpenRaider(who) end
end

---------------------------------------------------------------------------
-- A page with a title and a line under it (for the Officer tab's screens)
---------------------------------------------------------------------------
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
-- Advisor: how much each thing counts, and the scorecard
---------------------------------------------------------------------------
local AD = {}
FT.Pages.advisor = AD
local Value, Step

-- four, in plain words ("Performance and prep" is the two together; the list place and gold owned keep their
-- defaults)
-- the score's six weights, and where "regulars first" starts (shared with the guild)
local ROWS = {
    { "upgrade", L["Upgrade"], L["How much better than what they wear now."] },
    { "bis", L["BiS"], L["How close it gets them to their BiS piece."] },
    { "wait", L["Waiting"], L["Raid nights since their last epic."] },
    { "att", L["Attendance"], L["The last 8 raid nights."] },
    { "prep", L["Prep"], L["One of each at every pull: flask, elixir, food, Blasted Lands, stone."] },
    { "geared", L["Gear and enchants"], L["Pre-raid gear and raid enchants (launch weeks add 15, 15, 5)."] },
    { "regular", L["Regulars first at"], L["Share of the last 8 raid nights (%)."] },
}
local RECIPE = {
    L["1. Who it's for: the specs whose own BiS gear carries its stats (wasting 40% of it or more: not for them). Only they're scored."],
    L["2. Everyone it's for gets a score: five parts, each graded 0 to 10 (parses don't count)."],
    L["3. Regulars first: others only when no regular can use it."],
    L["4. Master loot: everyone within half of the biggest upgrade (or for whom it's BiS) makes the shortlist and rolls; +5 on the roll per night waited (10 at most)."],
    L["5. A winner sits out the next roll while someone else on the shortlist hasn't won. A win resets your wait; a small win halves it."],
    L["6. Nobody here it's for, or it's no upgrade for them: disenchant (anyone can still roll)."],
    L["7. Gear and enchants: 5 all season; the first two raid weeks it takes 15 more from Waiting (5 in the third)."],
    L["8. Gear credit against the raid BiS: its top 3, or within 3% of the #1, in full; within 8% 3/4; good pre-raid gear 1/2. Pieces in your bags count."],
}
function Value(w, key)
    if key == "regular" then return w.regular or 75 end
    if key == "pp" then return (w.perf or 0) + (w.prep or 0) end
    return w[key] or 0
end
local SCORE_KEYS = { upgrade = true, bis = true, wait = true, parse = true, att = true, prep = true, regular = true, geared = true }
function Step(key, d)
    if SCORE_KEYS[key] then
        local w = FT.Advisor.EditWeights()
        FT.Advisor.SetScoreWeight(key, Value(w, key) + d)
        return
    end
    local w = FT.Advisor.Weights()
    if key == "pp" then
        -- the lower one goes up first, the higher one comes down first
        if d > 0 then
            local k = (w.perf <= w.prep) and "perf" or "prep"
            FT.Advisor.SetWeight(k, w[k] + 5)
        else
            local k = (w.perf >= w.prep) and "perf" or "prep"
            FT.Advisor.SetWeight(k, w[k] - 5)
        end
        return
    end
    FT.Advisor.SetWeight(key, w[key] + d)
end
AD.Value, AD.Step = Value, Step

function AD.Build(p)
    AD.title, AD.lead = Head(p, L["Advisor"])
    AD.reset = UI.Button(p, L["Back to the defaults"], nil, 26, "default", function() FT.Advisor.ResetWeights(); AD.Show() end)
    AD.reset:FitText(30)
    AD.reset:SetPoint("TOPRIGHT", -PAD, -PAD)
    AD.back = UI.Button(p, L["Back to Settings"], nil, 26, "default", function() FT.SelectPage("settings") end)
    AD.back:FitText(30)
    AD.back:SetPoint("RIGHT", AD.reset, "LEFT", -8, 0)
    AD.box = UI.Panel(p, "bg1", "line")
    AD.box:SetPoint("TOPLEFT", AD.lead, "BOTTOMLEFT", -2, -14)
    AD.box:SetPoint("BOTTOMLEFT", PAD, PAD)
    AD.box:SetWidth(620)
    AD.rows = {}
    for i, r in ipairs(ROWS) do
        local f = CreateFrame("Frame", nil, AD.box)
        f:SetHeight(UI.RowH(44))
        f:SetPoint("TOPLEFT", 16, -12 - (i - 1) * (UI.RowH(44) + 4))
        f:SetPoint("RIGHT", AD.box, "RIGHT", -16, 0)
        f.label = UI.Text(f, 14, "text")
        f.label:SetPoint("TOPLEFT", 0, -2)
        f.label:SetText(r[2])
        f.hint = UI.Text(f, 12, "muted")
        f.hint:SetPoint("BOTTOMLEFT", 0, 3)
        f.hint:SetText(r[3])
        f.plus = UI.Button(f, "+", 34, 30, "default", function() Step(r[1], 5); AD.Show() end)
        f.plus:SetPoint("RIGHT", 0, 0)
        f.minus = UI.Button(f, "-", 34, 30, "default", function() Step(r[1], -5); AD.Show() end)
        f.minus:SetPoint("RIGHT", f.plus, "LEFT", -6, 0)
        f.value = UI.Title(f, 16, "accent", "RIGHT")
        f.value:SetPoint("RIGHT", f.minus, "LEFT", -10, 0)
        f.value:SetWidth(44)
        f.track = UI.RoundTex(f, "BACKGROUND", "bg3", 3)
        f.track:SetPoint("RIGHT", f.value, "LEFT", -10, 0)
        f.track:SetSize(160, 8)
        f.fill = UI.RoundTex(f, "ARTWORK", "accent", 3)
        f.fill:SetPoint("LEFT", f.track, "LEFT")
        f.fill:SetHeight(8)
        f.key = r[1]
        AD.rows[i] = f
    end
    AD.recipe = UI.Text(AD.box, 13, "text")
    AD.recipe:SetPoint("TOPLEFT", AD.rows[#AD.rows], "BOTTOMLEFT", 0, -18)
    AD.recipe:SetPoint("RIGHT", AD.box, "RIGHT", -16, 0)
    AD.recipe:SetJustifyV("TOP")
    if AD.recipe.SetSpacing then AD.recipe:SetSpacing(6) end
    AD.recipeText = FT.C("accent", L["The recipe"]) .. "\n" .. table.concat(RECIPE, "\n")
    AD.recipe:SetText(AD.recipeText)
    -- (Update 20) raiders' picks to check (the scorecard of changed calls went with the calls)
    AD.card = UI.Panel(p, "bg1", "line")
    AD.card:SetPoint("TOPLEFT", AD.box, "TOPRIGHT", GAP, 0)
    AD.card:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    AD.cardTitle = UI.Title(AD.card, 15, "text")
    AD.cardTitle:SetPoint("TOPLEFT", 16, -14)
    AD.cardTitle:SetText(L["My picks"])
    -- (v1.11) My picks waiting for an OK: a raider uses a piece that isn't close to their BiS (a tank's mitigation piece,
    -- a hit-cap piece). OK: it counts as their best in Gear and enchants. No: it counts by its stats, as before.
    AD.pickHead = UI.Text(AD.card, 12, "muted")
    AD.pickRows = {}
    for i = 1, 5 do
        local r = CreateFrame("Button", nil, AD.card)
        r:SetHeight(UI.RowH(26))
        r.text = UI.Text(r, 12, "text")
        r.ok = UI.Button(r, L["OK"], 40, 22, "primary", function() if r.item then FT.MyPicks.SetOk(r.item.who, r.item.slot, r.item.id); AD.Show() end end)
        r.no = UI.Button(r, L["No"], 40, 22, "default", function() if r.item then FT.MyPicks.SetOk(r.item.who, r.item.slot, 0); AD.Show() end end)
        r.no:SetPoint("RIGHT", 0, 0)
        r.ok:SetPoint("RIGHT", r.no, "LEFT", -4, 0)
        r.text:SetPoint("LEFT", 0, 0)
        r.text:SetPoint("RIGHT", r.ok, "LEFT", -8, 0)
        r:SetScript("OnEnter", function(self) if self.item then Lab.ItemTip(self, self.item.id) end end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        AD.pickRows[i] = r
    end
end

function AD.Show()
    local sum = 0
    local ew = FT.Advisor.EditWeights()
    for _, k in ipairs(FT.Score.FACTORS) do sum = sum + (ew[k] or 0) end
    local waiting = ew.from and ew.from > FT.Time()
    UI.FitBits(AD.lead, string.format(L["How the addon scores each epic. The weights add up to %d."], sum) .. "  " ..
        (waiting and FT.C("gold", string.format(L["These start at the weekly reset (%s); until then the old ones count."], date("%a %H:%M", ew.from)))
        or L["Changes after this week's first kill start at the next weekly reset."]))
    -- the recipe, wrapped to the box: one line each, two if it must
    local rw = math.max(120, (AD.box:GetWidth() or 620) - 32)
    local parts = {}
    for _, line in ipairs({ FT.C("accent", L["The recipe"]), unpack(RECIPE) }) do parts[#parts + 1] = line end
    if AD.recipe.SetSpacing then AD.recipe:SetSpacing(0) end
    UI.Wrap(AD.recipe, table.concat(parts, "\n"), rw)
    local _, size = AD.recipe:GetFont()
    local lines = 0
    for _, line in ipairs(parts) do
        AD.recipe:SetText(line)
        lines = lines + math.max(1, math.ceil(((AD.recipe:GetStringWidth() or 0) + 1) / rw))
    end
    AD.recipe:SetText(table.concat(parts, "\n"))
    AD.recipe:SetHeight(lines * ((size or 13) + 3))
    local w = FT.Advisor.EditWeights()
    for _, f in ipairs(AD.rows) do
        local v = Value(w, f.key)
        local max = f.key == "regular" and 100 or 60
        f.value:SetText(tostring(v))
        f.fill:SetWidth(math.max(2, 160 * v / max))
        f.minus:SetUsable(v > 0)
        f.plus:SetUsable(v < max)
    end
    -- raiders' picks waiting for an OK
    local waiting = FT.MyPicks and FT.MyPicks.Waiting() or {}
    local room = math.floor(((AD.card:GetHeight() or 300) - 80) / (UI.RowH(26) + 4))
    AD.pickHead:ClearAllPoints()
    AD.pickHead:SetPoint("TOPLEFT", AD.cardTitle, "BOTTOMLEFT", 0, -12)
    AD.pickHead:SetPoint("RIGHT", AD.card, "RIGHT", -16, 0)
    UI.FitBits(AD.pickHead, #waiting > 0 and string.format(L["Raider picks to check (%d): OK counts it as their best"], #waiting) or L["No raider picks to check."])
    local prev = AD.pickHead
    for i, r in ipairs(AD.pickRows) do
        local it = waiting[i]
        r.item = it
        local show = it ~= nil and i <= math.max(0, room)
        r:SetShown(show)
        if show then
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -4)
            r:SetPoint("RIGHT", AD.card, "RIGHT", -16, 0)
            UI.FitBits(r.text, Lab.Who(it.who) .. FT.C("muted", "  " .. it.slot .. "  ") .. FT.ItemText(it.id))
            prev = r
        end
    end
end

---------------------------------------------------------------------------
-- Talents (v1.5): the builds MythicSim's sims run, drawn as the game's own talent trees. Pick any spec of your
-- class and see its build the way the talent window shows it: every talent's icon where it sits, the points in
-- it, the empty ones dim. The trees come from your game (your class's real trees, icons and places); the points
-- from the sim build's string, read in the game's order (row by row, left to right), as MythicSim reads it.
---------------------------------------------------------------------------
local TL = {}
FT.Pages.talents = TL

-- the classic trees' names, in the game's order
local TREE_NAMES = {
    WARRIOR = { L["Arms"], L["Fury"], L["Protection"] }, PALADIN = { L["Holy"], L["Protection"], L["Retribution"] },
    HUNTER = { L["Beast Mastery"], L["Marksmanship"], L["Survival"] }, ROGUE = { L["Assassination"], L["Combat"], L["Subtlety"] },
    PRIEST = { L["Discipline"], L["Holy"], L["Shadow"] }, SHAMAN = { L["Elemental"], L["Enhancement"], L["Restoration"] },
    MAGE = { L["Arcane"], L["Fire"], L["Frost"] }, WARLOCK = { L["Affliction"], L["Demonology"], L["Destruction"] },
    DRUID = { L["Balance"], L["Feral Combat"], L["Restoration"] },
}
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then local ok, n = pcall(C_Spell.GetSpellName, id); if ok and n then return n end end
    if GetSpellInfo then local ok, n = pcall(GetSpellInfo, id); if ok then return n end end
end
local function SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then local ok, t = pcall(C_Spell.GetSpellTexture, id); if ok and t then return t end end
    if GetSpellTexture then local ok, t = pcall(GetSpellTexture, id); if ok then return t end end
end

-- Forever's talents are the game's modern talent system laid out as the three classic trees: every talent a node
-- with its place (posX, posY), its ranks and its spell. Three trees: by their own tree IDs when the game has three,
-- else by where they sit (the two widest gaps across). Then rows and columns from the places.
-- a talent's name as a key: lower case, letters only ("Predator's Edge" -> "predatorsedge")
-- each tree's art in the game's files (Interface\TalentFrame\<name>-TopLeft and so on), in tree order
local ART = {
    DRUID = { "DruidBalance", "DruidFeralCombat", "DruidRestoration" },
    HUNTER = { "HunterBeastMastery", "HunterMarksmanship", "HunterSurvival" },
    MAGE = { "MageArcane", "MageFire", "MageFrost" },
    PALADIN = { "PaladinHoly", "PaladinProtection", "PaladinCombat" },
    PRIEST = { "PriestDiscipline", "PriestHoly", "PriestShadow" },
    ROGUE = { "RogueAssassination", "RogueCombat", "RogueSubtlety" },
    SHAMAN = { "ShamanElementalCombat", "ShamanEnhancement", "ShamanRestoration" },
    WARLOCK = { "WarlockCurses", "WarlockSummoning", "WarlockDestruction" },
    WARRIOR = { "WarriorArms", "WarriorFury", "WarriorProtection" },
}
local function NameKey(name) return (tostring(name or ""):lower():gsub("[^%a]", "")) end
TL.NameKey = NameKey

local function TraitTrees()
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo) then return nil end
    local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
    if not ok or not configID then return nil end
    local okc, cfg = pcall(C_Traits.GetConfigInfo, configID)
    if not (okc and cfg and cfg.treeIDs) then return nil end
    local nodes, treeIDs = {}, {}
    for ti, treeID in ipairs(cfg.treeIDs) do
        treeIDs[ti] = treeID
        local okn, ids = pcall(C_Traits.GetTreeNodes, treeID)
        for _, nodeID in ipairs(okn and ids or {}) do
            local oki, info = pcall(C_Traits.GetNodeInfo, configID, nodeID)
            -- (every talent, learned or not; Forever keeps each classic tree as a sub-tree, so those count too)
            if oki and info and (info.ID or nodeID) ~= 0 and info.entryIDs and #info.entryIDs > 0 then
                local entryID = (info.activeEntry and info.activeEntry.entryID) or info.entryIDs[1]
                local oke, entry = pcall(C_Traits.GetEntryInfo, configID, entryID)
                local def
                if oke and entry and entry.definitionID then
                    local okd, d = pcall(C_Traits.GetDefinitionInfo, entry.definitionID)
                    if okd then def = d end
                end
                local spellID = def and (def.spellID or def.overriddenSpellID)
                local name = (def and def.overrideName) or (spellID and SpellName(spellID))
                if name then
                    nodes[#nodes + 1] = { name = name, icon = (def and def.overrideIcon) or (spellID and SpellIcon(spellID)), spellID = spellID,
                        x = info.posX or 0, y = info.posY or 0, max = info.maxRanks or 1,
                        rank = info.currentRank or info.ranksPurchased or 0, tree = ti, sub = info.subTreeID, order = #nodes + 1 }
                end
            end
        end
    end
    if #nodes == 0 then return nil end
    local _, class = UnitClass("player")
    local names = TREE_NAMES[class or ""] or {}
    local byTree, subNames = {}, {}
    -- which tree: by name first. MythicSim's layout lists each tree's talents in the client's order, so a
    -- talent's name says its tree and its place in a build string, whatever the positions on screen say
    local layout = FT.SimData and FT.SimData.layouts and FT.SimData.layouts[class or ""]
    local named = 0
    if layout then
        local where = {}
        for t = 1, 3 do for i, e in ipairs(layout[t] or {}) do where[NameKey(e[1])] = { t, i } end end
        for _, n in ipairs(nodes) do
            local w = where[NameKey(n.name)]
            if w then n.tree, n.lpos, named = w[1], w[2], named + 1 else n.tree = nil end
        end
    end
    local subs, subCount = {}, 0
    for _, n in ipairs(nodes) do
        if n.sub then
            if not subs[n.sub] then subs[n.sub] = { id = n.sub, list = {}, left = n.x }; subCount = subCount + 1 end
            table.insert(subs[n.sub].list, n)
            subs[n.sub].left = math.min(subs[n.sub].left, n.x)
        end
    end
    if layout and named >= #nodes * 0.6 then
        -- a talent the layout doesn't name (one Forever added since) joins the tree of its nearest named neighbour
        for _, n in ipairs(nodes) do
            if not n.tree then
                local best, bd
                for _, o in ipairs(nodes) do
                    if o.lpos then
                        local d = (o.x - n.x) ^ 2 + ((o.y - n.y) * 0.25) ^ 2
                        if not bd or d < bd then best, bd = o, d end
                    end
                end
                n.tree = best and best.tree or 1
            end
            byTree[n.tree] = byTree[n.tree] or {}
            table.insert(byTree[n.tree], n)
        end
    elseif subCount >= 3 then
        for _, n in ipairs(nodes) do n.lpos = nil end
        local ordered = {}
        for _, sb in pairs(subs) do ordered[#ordered + 1] = sb end
        table.sort(ordered, function(a, b) return #a.list > #b.list end)
        local three = { ordered[1], ordered[2], ordered[3] }
        table.sort(three, function(a, b) return a.left < b.left end)
        for t, sb in ipairs(three) do
            byTree[t] = sb.list
            if C_Traits.GetSubTreeInfo then
                local okS, si = pcall(C_Traits.GetSubTreeInfo, configID, sb.id)
                if okS and si and si.name and si.name ~= "" then subNames[t] = si.name end
            end
        end
    else
        -- no names to go by: three groups by left-right position (the split with the tightest groups)
        for _, n in ipairs(nodes) do n.lpos = nil end
        local xs = {}
        for _, n in ipairs(nodes) do xs[#xs + 1] = n.x end
        table.sort(xs)
        local function Cost(a, b)
            if b < a then return 0 end
            local m = 0
            for k = a, b do m = m + xs[k] end
            m = m / (b - a + 1)
            local c = 0
            for k = a, b do c = c + (xs[k] - m) ^ 2 end
            return c
        end
        local N, best, c1, c2 = #xs
        for i = 1, N - 2 do
            for j = i + 1, N - 1 do
                if xs[i + 1] > xs[i] and xs[j + 1] > xs[j] then
                    local c = Cost(1, i) + Cost(i + 1, j) + Cost(j + 1, N)
                    if not best or c < best then best, c1, c2 = c, xs[i + 1], xs[j + 1] end
                end
            end
        end
        for _, n in ipairs(nodes) do
            local t = (c1 and n.x >= c1) and ((c2 and n.x >= c2) and 3 or 2) or 1
            byTree[t] = byTree[t] or {}
            table.insert(byTree[t], n)
        end
    end
    -- rows and columns in each tree: positions that sit close together are one row (or column); the step
    -- between neighbouring rows sets the spacing, so an empty row still leaves its gap
    local function Grid(list, key, out, tol)
        local vals = {}
        for _, n in ipairs(list) do vals[#vals + 1] = n[key] end
        table.sort(vals)
        if #vals == 0 then return end
        local groups, cur = {}, { vals[1] }
        for k = 2, #vals do
            if vals[k] - vals[k - 1] <= tol then cur[#cur + 1] = vals[k]
            else groups[#groups + 1] = cur; cur = { vals[k] } end
        end
        groups[#groups + 1] = cur
        local centers = {}
        for g, list2 in ipairs(groups) do
            local m = 0
            for _, v in ipairs(list2) do m = m + v end
            centers[g] = m / #list2
        end
        -- the usual step between neighbours (the middle one, so a stray talent between rows can't shrink it)
        local diffs = {}
        for g = 2, #centers do diffs[#diffs + 1] = centers[g] - centers[g - 1] end
        table.sort(diffs)
        local step = diffs[math.floor((#diffs + 1) / 2)]
        local limit = key == "y" and 11 or 4
        local at, over = {}, false
        for _, n in ipairs(list) do
            local best, bd
            for g, c in ipairs(centers) do local d = math.abs(n[key] - c); if not bd or d < bd then best, bd = g, d end end
            at[n] = { step and step > 0 and (math.floor((centers[best] - centers[1]) / step + 0.5) + 1) or 1, best }
            if at[n][1] > limit then over = true end
        end
        -- uneven spacing that runs past the page: count the rows (or columns) instead
        for _, n in ipairs(list) do n[out] = over and math.min(at[n][2], limit) or at[n][1] end
    end
    local trees = {}
    for t = 1, 3 do
        local list = byTree[t] or {}
        -- how far apart neighbouring talents usually sit (the middle of each one's nearest neighbour), which
        -- sets what counts as the same row; a talent far from all the rest (something the game parks off the
        -- tree) is set aside so it can't stretch the grid
        local near = {}
        for _, n in ipairs(list) do
            local bd
            for _, o in ipairs(list) do
                if o ~= n then local d = math.sqrt((o.x - n.x) ^ 2 + (o.y - n.y) ^ 2); if not bd or d < bd then bd = d end end
            end
            n.near = bd or 0
            if bd and bd > 0 then near[#near + 1] = bd end
        end
        table.sort(near)
        local typical = near[math.floor((#near + 1) / 2)] or 1
        local kept, seen, aside = {}, {}, {}
        for _, n in ipairs(list) do
            if n.near > typical * 3 then n.aside = true; aside[#aside + 1] = n else kept[#kept + 1] = n; if n.lpos then seen[n.lpos] = true end end
        end
        -- a set-aside talent that repeats a name already on the tree is a copy: dropped; any other stays in your
        -- points, just not drawn
        local list2 = {}
        for _, n in ipairs(kept) do list2[#list2 + 1] = n end
        for _, n in ipairs(aside) do
            if n.lpos and seen[n.lpos] then trees.dropped = (trees.dropped or 0) + 1 else list2[#list2 + 1] = n end
            trees.aside = trees.aside or {}
            table.insert(trees.aside, string.format("%s@%d,%d", n.name, n.x, n.y))
        end
        list = list2
        local tol = math.max(0.5, typical * 0.3)
        Grid(kept, "y", "tier", tol)
        Grid(kept, "x", "column", tol)
        for _, n in ipairs(aside) do n.tier, n.column = 1, 1 end
        -- reading order: row by row, left to right, as the game lists them
        table.sort(list, function(a, b)
            if a.tier ~= b.tier then return a.tier < b.tier end
            if a.column ~= b.column then return a.column < b.column end
            return a.order < b.order
        end)
        local shown = {}
        for _, n in ipairs(list) do if not n.aside then shown[#shown + 1] = n end end
        trees[t] = { name = subNames[t] or names[t] or "", talents = list, shown = shown }
    end
    trees.named = layout and named or nil
    trees.traits = true
    trees.found, trees.subs = #nodes, subCount
    return trees
end

-- the classic way (name, icon, tier, column, rank, max per talent): older clients
local function ClassicTrees()
    if not (GetNumTalentTabs and GetTalentTabInfo and GetNumTalents and GetTalentInfo) then return nil end
    local ok, n = pcall(GetNumTalentTabs)
    if not ok or not n or n < 1 then return nil end
    local _, class = UnitClass("player")
    local names = TREE_NAMES[class or ""] or {}
    local trees = {}
    for tab = 1, math.min(3, n) do
        local r = { pcall(GetTalentTabInfo, tab) }
        -- (name, icon, points) or (id, name, description, icon, points): the first text is the name
        local tname
        for k = 2, #r do if type(r[k]) == "string" then tname = r[k] break end end
        local okN, count = pcall(GetNumTalents, tab)
        local list = {}
        for i = 1, (okN and count or 0) do
            local okI, name, icon, tier, column, rank, max = pcall(GetTalentInfo, tab, i)
            if okI and name then list[#list + 1] = { name = name, icon = icon, tier = tier or 1, column = column or 1, max = max or 1, rank = rank or 0, tab = tab, index = i, order = i } end
        end
        trees[tab] = { name = tname or names[tab] or "", talents = list }
    end
    if not (trees[1] and #trees[1].talents > 0) then return nil end
    return trees
end

-- your class's trees from the game, each talent with its row, column, ranks and icon
function TL.Trees()
    return TraitTrees() or ClassicTrees()
end

-- your points in each tree, from the same trees ("10/31/10")
function TL.MySplit()
    local trees = TL.Trees()
    if not trees then return nil end
    local pts, total = {}, 0
    for t = 1, 3 do
        local p = 0
        for _, tal in ipairs(trees[t] and trees[t].talents or {}) do p = p + (tal.rank or 0) end
        pts[t], total = p, total + p
    end
    return table.concat(pts, "/"), total
end

-- a sim build's points on each talent. The string reads each tree in the game's order (row by row, left to
-- right); in case the game orders them another way, every likely order is tried and the one where the build's key
-- talents land at their ranks wins. Returns { [tree] = { [talent] = points } }, whether it fits, and the order
local ORDERS = {
    rows = function(a, b) if a.tier ~= b.tier then return a.tier < b.tier end if a.column ~= b.column then return a.column < b.column end return a.order < b.order end,
    columns = function(a, b) if a.column ~= b.column then return a.column < b.column end if a.tier ~= b.tier then return a.tier < b.tier end return a.order < b.order end,
    game = function(a, b) return a.order < b.order end,
}
local function Digits(str)
    local out, t = {}, 0
    for part in ((str or "") .. "-"):gmatch("([^%-]*)%-") do
        t = t + 1
        out[t] = {}
        for d in part:gmatch("%d") do out[t][#out[t] + 1] = tonumber(d) end
    end
    return out
end
function TL.Points(str, trees, key)
    local digits = Digits(str)
    local want = {}
    for _, k in ipairs(key or {}) do
        local name, r = tostring(k):match("^(.-)%s+(%d+)/%d+$")
        if name then want[name] = tonumber(r) end
    end
    -- by name: the layout says which talent each digit belongs to
    if trees and trees.named then
        local at, pts, fits, missing = {}, {}, true, 0
        for t = 1, 3 do
            pts[t] = {}
            for _, tal in ipairs(trees[t] and trees[t].talents or {}) do if tal.lpos then at[t .. ":" .. tal.lpos] = tal end end
        end
        for t = 1, 3 do
            for i, v in ipairs(digits[t] or {}) do
                if v > 0 then
                    local tal = at[t .. ":" .. i]
                    if not tal then missing = missing + 1
                    else
                        pts[t][tal] = v
                        if v > (tal.max or 5) then fits = false end
                    end
                end
            end
        end
        if missing == 0 then return pts, fits, "names" end
    end
    local best
    for _, how in ipairs({ "rows", "columns", "game" }) do
        local pts, fits, hits = {}, true, 0
        for t = 1, 3 do
            pts[t] = {}
            local tree = trees and trees[t]
            local sorted = {}
            for _, tal in ipairs(tree and tree.talents or {}) do sorted[#sorted + 1] = tal end
            table.sort(sorted, ORDERS[how])
            for i, v in ipairs(digits[t] or {}) do
                local tal = sorted[i]
                if v > 0 and (not tal or v > (tal.max or 5)) then fits = false end
                if tal then pts[t][tal] = v; if want[tal.name] and want[tal.name] == v then hits = hits + 1 end end
            end
        end
        local score = (fits and 100 or 0) + hits
        if not best or score > best.score then best = { score = score, pts = pts, fits = fits, how = how } end
    end
    return best.pts, best.fits, best.how
end

-- the specs of your class that have a sim build
-- (two specs MythicSim sims as one build share a tab: Survival and Survival Melee are one Survival build)
local alias = {}
-- (Update 4.1) any class's builds, like the BiS page (to check one for a guildie); yours by default
local function SpecsOf(class)
    local out, byString = {}, {}
    for _, sp in ipairs(FT.BiSData and FT.BiSData.specs or {}) do
        local t = FT.SimData and FT.SimData.talents and FT.SimData.talents[sp[1]]
        if sp[2] == class and t then
            local first = t.string and byString[t.string]
            if first then
                alias[sp[1]] = first[1]
                first.also = first.also or {}
                table.insert(first.also, sp[3])
            else
                local e = { sp[1], sp[3] }
                out[#out + 1] = e
                if t.string then byString[t.string] = e end
            end
        end
    end
    return out
end
local function MyClass() local _, class = UnitClass("player"); return class end
local function MySpecs() return SpecsOf(MyClass()) end
local TL_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local function ClassOfSpec(slug)
    for _, sp in ipairs(FT.BiSData and FT.BiSData.specs or {}) do if sp[1] == slug then return sp[2] end end
end
TL.Alias = function(slug) return alias[slug or ""] or slug end
-- the spec you play, as the tab that shows it
local function MyTab() return TL.Alias(FT.Team.MySpec()) end

local CELL = 40
function TL.Build(p)
    TL.title = UI.Title(p, 20, "text")
    TL.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    TL.title:SetText(L["Talents"])
    TL.lead = UI.Text(p, 13, "muted")
    TL.lead:SetPoint("LEFT", TL.title, "RIGHT", 14, -1)
    TL.lead:SetPoint("RIGHT", -PAD, 0)
    TL.lead:SetText(L["The builds MythicSim's sims run. Pick a spec to see its build."])
    -- (Update 4.1) the classes as icons, then the chosen class's specs
    TL.classBtns, TL.segs = {}, {}
    local prev
    for _, class in ipairs(TL_CLASSES) do
        if #SpecsOf(class) > 0 then
            local b = CreateFrame("Button", nil, p)
            b:SetSize(28, 28)
            b.icon = UI.Icon(b, 28)
            b.icon:SetAllPoints()
            b.icon:SetIcon("Interface\\Icons\\ClassIcon_" .. class:sub(1, 1) .. class:sub(2):lower())
            b.ring = b:CreateTexture(nil, "BACKGROUND", nil, -2)
            b.ring:SetPoint("TOPLEFT", -3, 3)
            b.ring:SetPoint("BOTTOMRIGHT", 3, -3)
            b.ring:SetColorTexture(1, 1, 1, 1)
            b.class = class
            if prev then b:SetPoint("LEFT", prev, "RIGHT", 7, 0) else b:SetPoint("TOPLEFT", PAD + 3, -PAD - UI.RowH(40) - 1) end
            b:SetScript("OnClick", function(self)
                local first = SpecsOf(self.class)[1]
                if first then TL.spec = first[1]; TL.Show() end
            end)
            b:SetScript("OnEnter", function(self) UI.TipText(self, self.class:sub(1, 1) .. self.class:sub(2):lower()) end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            TL.classBtns[#TL.classBtns + 1] = b
            prev = b
        end
    end
    for _, class in ipairs(TL_CLASSES) do
        local specs = SpecsOf(class)
        if #specs > 0 then
            local seg = UI.Segmented(p, specs, function(v) TL.spec = v; TL.Show() end, 26)
            if prev then seg:SetPoint("LEFT", prev, "RIGHT", 16, 0) else seg:SetPoint("TOPLEFT", PAD, -PAD - UI.RowH(40)) end
            seg:Hide()
            TL.segs[class] = seg
        end
    end
    TL.seg = TL.segs[MyClass()] or select(2, next(TL.segs)) or UI.Segmented(p, {}, function() end, 26)
    -- the rows below hang off the icons' row
    TL.row = CreateFrame("Frame", nil, p)
    TL.row:SetPoint("TOPLEFT", PAD, -PAD - UI.RowH(40))
    TL.row:SetSize(10, 28)
    -- the build in a line: its split, yours, the key talents, what it wants from loot
    TL.split = UI.Title(p, 22, "accent")
    TL.split:SetPoint("TOPLEFT", TL.row, "BOTTOMLEFT", 2, -12)
    TL.mine = UI.Text(p, 13, "text")
    TL.mine:SetPoint("BOTTOMLEFT", TL.split, "BOTTOMRIGHT", 12, 3)
    TL.mine:SetPoint("RIGHT", -PAD, 0)
    TL.key = UI.Text(p, 13, "text")
    TL.key:SetPoint("TOPLEFT", TL.split, "BOTTOMLEFT", 0, -8)
    TL.key:SetPoint("RIGHT", -PAD, 0)
    TL.wants = UI.Text(p, 13, "muted")
    TL.wants:SetPoint("TOPLEFT", TL.key, "BOTTOMLEFT", 0, -4)
    TL.wants:SetPoint("RIGHT", -PAD, 0)
    -- the three trees
    TL.trees = {}
    for t = 1, 3 do
        local box = UI.Panel(p, "bg1", "line")
        box.head = UI.Title(box, 14, "text")
        box.head:SetPoint("TOPLEFT", 12, -10)
        box.pts = UI.Title(box, 14, "accent", "RIGHT")
        box.pts:SetPoint("TOPRIGHT", -12, -10)
        -- the tree's own art behind it, as the game's talent window paints it (four pieces; where the game
        -- doesn't have it, nothing shows and the plain panel stays)
        box.art = {}
        for k, piece in ipairs({ "TopLeft", "TopRight", "BottomLeft", "BottomRight" }) do
            local a = box:CreateTexture(nil, "BACKGROUND", nil, 1)
            a.piece = piece
            a:SetAlpha(0.55)
            box.art[k] = a
        end
        box.shade = box:CreateTexture(nil, "BACKGROUND", nil, 2)
        box.shade:SetPoint("TOPLEFT", 3, -3)
        box.shade:SetPoint("BOTTOMRIGHT", -3, 3)
        box.shade:SetColorTexture(0, 0, 0, 0.35)
        box.cells = {}
        for i = 1, 30 do
            local c = CreateFrame("Button", nil, box)
            c:SetSize(CELL, CELL)
            -- the slot: a coloured rim (gold maxed, green started, grey none), dark inside, the icon in it
            c.rim = c:CreateTexture(nil, "BACKGROUND")
            c.rim:SetAllPoints()
            c.inner = c:CreateTexture(nil, "BORDER")
            c.inner:SetPoint("TOPLEFT", 2, -2)
            c.inner:SetPoint("BOTTOMRIGHT", -2, 2)
            c.inner:SetColorTexture(0, 0, 0, 0.9)
            c.icon = UI.Icon(c, CELL - 6)
            c.icon:SetPoint("CENTER")
            -- the rank badge, bottom right, half outside like the game's
            c.badge = CreateFrame("Frame", nil, c)
            c.badge:SetFrameLevel(c:GetFrameLevel() + 3)
            c.badge.bg = c.badge:CreateTexture(nil, "BACKGROUND")
            c.badge.bg:SetAllPoints()
            c.badge.bg:SetColorTexture(0.03, 0.03, 0.03, 0.92)
            c.rank = UI.Text(c.badge, 11, "text", "CENTER")
            c.rank:SetPoint("CENTER", 0, 0)
            c.badge:SetPoint("CENTER", c, "BOTTOMRIGHT", -2, 2)
            c:SetScript("OnEnter", function(self)
                if not self.tal then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                -- the game's own description of the talent, then the build's points on it and yours
                local ok = false
                if self.tal.spellID and GameTooltip.SetSpellByID then ok = pcall(GameTooltip.SetSpellByID, GameTooltip, self.tal.spellID) end
                if not ok and self.tal.tab and GameTooltip.SetTalent then ok = pcall(GameTooltip.SetTalent, GameTooltip, self.tal.tab, self.tal.index) end
                if not ok then GameTooltip:AddLine(self.tal.name) end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(string.format(L["This build: %d of %d"], self.pts or 0, self.tal.max or 1), 0.87, 0.75, 0.42)
                if TL.spec == TL.Alias(FT.Team.MySpec()) then GameTooltip:AddLine(string.format(L["You: %d of %d"], self.tal.rank or 0, self.tal.max or 1), 0.75, 0.78, 0.82) end
                GameTooltip:Show()
            end)
            c:SetScript("OnLeave", function() GameTooltip:Hide() end)
            box.cells[i] = c
        end
        -- no trees from the game (shouldn't happen): the build as a list
        box.list = UI.Text(box, 12, "text")
        box.list:SetPoint("TOPLEFT", 12, -36)
        TL.trees[t] = box
    end
    -- (Update 9) the build is WoWSims' (the class Discords' sim): its link, to check it yourself
    TL.ws = UI.Button(p, L["WoWSims"], nil, 22, "default", function()
        local link = FT.WowSims.Link(TL.spec)
        if link then FT.Lab.ShowCopy(L["WoWSims"], link, L["Paste it in your browser: the talent build here is that sim's."]) end
    end)
    TL.ws:FitText(22)
    TL.ws:SetPoint("BOTTOMRIGHT", -PAD, PAD - 4)
    TL.note = UI.Text(p, 12, "dim")
    TL.note:SetPoint("BOTTOMLEFT", PAD + 2, PAD)
    TL.note:SetPoint("RIGHT", TL.ws, "LEFT", -10, 0)
    TL.empty = UI.EmptyState(p, L["No sim build for your class yet"], L["MythicSim has builds for every Forever spec; they show here."])
    TL.empty:SetPoint("CENTER")
    UI.OnSize(p, function() if TL.shown then TL.Show() end end)
end

function TL.Show()
    TL.shown = true
    if not TL.spec then TL.spec = MyTab() end
    -- the class: the chosen spec's (any class), else yours
    local class = ClassOfSpec(TL.spec) or MyClass()
    local specs = SpecsOf(class)
    if #specs == 0 then class = MyClass(); specs = MySpecs() end
    TL.spec = TL.Alias(TL.spec)
    TL.seg = TL.segs[class] or TL.seg
    for c, seg in pairs(TL.segs) do seg:SetShown(c == class) end
    for _, b in ipairs(TL.classBtns) do
        local on = b.class == class
        local hex = FT.CLASS_HEX and FT.CLASS_HEX[b.class] or "ffffff"
        b.ring:SetVertexColor(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, on and 1 or 0)
        b:SetAlpha(on and 1 or 0.55)
    end
    local ok = false
    for _, s in ipairs(specs) do if s[1] == TL.spec then ok = true end end
    if not ok then TL.spec = specs[1] and specs[1][1] end
    local t = TL.spec and FT.SimData.talents[TL.spec]
    TL.empty:SetShown(t == nil)
    for _, x in ipairs({ TL.seg, TL.split, TL.mine, TL.key, TL.wants, TL.note }) do x:SetShown(t ~= nil) end
    for _, box in ipairs(TL.trees) do box:SetShown(t ~= nil) end
    if not t then return end
    TL.seg:SetValue(TL.spec)
    TL.split:SetText(t.split)
    local mine, total = TL.MySplit()
    local mineTab = TL.spec == MyTab()
    local you
    if not mineTab and class ~= MyClass() then you = FT.C("dim", L["Another class's build."])
    elseif not mineTab then you = FT.C("dim", L["Not your spec: a look at another build for your class."])
    elseif not mine or (total or 0) == 0 then you = FT.C("dim", L["You: no points spent yet."])
    elseif mine == t.split then you = FT.C("up", string.format(L["You: %s. Same as the sim build."], mine))
    else you = FT.C("gold", string.format(L["You: %s. Different from the sim build."], mine)) end
    -- your hit against the cap (talents count toward it), for your own spec; healers don't need it
    local hit = mineTab and FT.Advisor and FT.Advisor.MyHit and FT.Advisor.MyHit()
    if hit and FT.RaidRoster.RoleOf(D.me) ~= "healer" then
        local cap = FT.Advisor.HitCap(D.me)
        you = you .. "   " .. FT.C(hit >= cap and "up" or "gold", string.format(L["Hit %d%% of %d%%"], hit, cap))
    end
    UI.FitBits(TL.mine, you)
    UI.FitBits(TL.key, (#(t.key or {}) > 0) and (FT.C("accent", L["Key talents:"]) .. " " .. table.concat(t.key, "  ·  ")) or FT.C("dim", L["Key talents not listed for this spec."]))
    UI.FitBits(TL.wants, (#(t.priority or {}) > 0) and (L["What it wants from loot:"] .. " " .. table.concat(t.priority, "  ·  ")) or L["Healers: no sim weights yet."])
    -- the trees, side by side, filling the page
    local p = TL.seg:GetParent()
    local w, h = (p:GetWidth() or 1000) - PAD * 2, (p:GetHeight() or 600)
    local top = PAD + UI.RowH(40) + UI.RowH(26) + 12 + UI.Size(22) + 8 + (UI.Size(13) + 6) * 2 + 10
    local bw = (w - GAP * 2) / 3
    local bh = h - top - PAD - UI.RowH(22)
    local trees = TL.Trees()
    local pts, fits = TL.Points(t.string, trees, t.key)
    local split = {}
    for s0 in tostring(t.split):gmatch("%d+") do split[#split + 1] = s0 end
    local rows = 7
    for _, tr in ipairs(trees or {}) do for _, tal in ipairs(tr.talents) do rows = math.max(rows, tal.tier) end end
    local rowGap = 10
    local cell = math.floor(math.max(28, math.min(46, (bh - 48) / rows - rowGap)))
    local _, class = UnitClass("player")
    for ti, box in ipairs(TL.trees) do
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (ti - 1) * (bw + GAP), -top)
        box:SetSize(bw, bh)
        local tree = trees and trees[ti]
        box.head:SetText(tree and tree.name ~= "" and tree.name or string.format(L["Tree %d"], ti))
        box.pts:SetText(split[ti] or "0")
        local cols = 4
        for _, tal in ipairs(tree and tree.talents or {}) do cols = math.max(cols, tal.column or 1) end
        local fitCell = math.floor((bw - 24) / (cols + (cols - 1) * 0.3))
        if fitCell < cell then cell = math.max(20, fitCell) end
        local gapX = (bw - 24 - cols * cell) / math.max(1, cols - 1)
        -- the tree's art, stretched to fill the panel. The game's files carry blank edges (the right pieces are
        -- 64 wide with 44 painted, the bottom ones 128 tall with 75 painted), so those are cut off first: the
        -- painted picture is 256+44 across and 256+75 down
        local art = ART[class or ""] and ART[class or ""][ti]
        for _, a in ipairs(box.art) do
            a:ClearAllPoints()
            local okA = art and a:SetTexture("Interface\\TalentFrame\\" .. art .. "-" .. a.piece)
            a:SetShown(art ~= nil and okA ~= false)
            local left, top = a.piece:find("Left") ~= nil, a.piece:find("Top") ~= nil
            local iw, ih = bw - 6, bh - 6
            a:SetSize(left and iw * 256 / 300 or iw * 44 / 300, top and ih * 256 / 331 or ih * 75 / 331)
            a:SetTexCoord(0, left and 1 or 44 / 64, 0, top and 1 or 75 / 128)
            a:SetPoint(top and (left and "TOPLEFT" or "TOPRIGHT") or (left and "BOTTOMLEFT" or "BOTTOMRIGHT"), box, top and (left and "TOPLEFT" or "TOPRIGHT") or (left and "BOTTOMLEFT" or "BOTTOMRIGHT"), left and 3 or -3, top and -3 or 3)
        end
        box.shade:SetShown(art ~= nil)
        local badge = math.max(16, math.floor(UI.Size(11) * 1.9))
        for i, c in ipairs(box.cells) do
            local tal = tree and (tree.shown or tree.talents)[i]
            if tal and t.string then
                c:Show()
                c:SetSize(cell, cell)
                c.icon:SetSize(cell - 6, cell - 6)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", box, "TOPLEFT", 12 + (tal.column - 1) * (cell + gapX), -(36 + (tal.tier - 1) * (cell + rowGap)))
                c.icon:SetIcon(tal.icon)
                local n = pts[ti] and pts[ti][tal] or 0
                c.tal, c.pts = tal, n
                -- as the game shows it: gold rim when maxed, green when started, grey and faded when not taken
                local maxed = n >= (tal.max or 1)
                if n == 0 then c.rim:SetColorTexture(0.35, 0.35, 0.35, 0.9)
                elseif maxed then c.rim:SetColorTexture(1, 0.82, 0, 1)
                else c.rim:SetColorTexture(0.1, 0.9, 0.1, 1) end
                c.icon:SetAlpha(n > 0 and 1 or 0.45)
                if c.icon.tex.SetDesaturated then c.icon.tex:SetDesaturated(n == 0) end
                c.badge:SetSize(badge * 1.6, badge * 0.9)
                c.badge:SetShown(n > 0)
                c.rank:SetText(n > 0 and FT.C(maxed and "gold" or "up", n .. "/" .. tal.max) or "")
            else
                c:Hide()
            end
        end
        -- no trees from the game, or no string: the key talents as a list
        local list = not (trees and t.string)
        box.list:SetShown(list)
        if list then UI.Wrap(box.list, ti == 1 and (#(t.key or {}) > 0 and table.concat(t.key, "\n") or L["No talent build listed for this spec yet."]) or "", bw - 24) end
    end
    local also
    for _, e in ipairs(specs) do if e[1] == TL.spec and e.also then also = string.format(L["MythicSim sims one build for %s and %s."], e[2], table.concat(e.also, ", ")) .. "  ·  " end end
    UI.FitBits(TL.note, (fits and "" or (FT.C("gold", L["This build doesn't fit your game's trees: Forever may have changed them since."]) .. "  ·  ")) .. (also or "")
        .. ((t.from == "WoWSims")
            and (string.format(L["From WoWSims (the class Discords' sim), %s."], (FT.WowSimsData and FT.WowSimsData.updated) or "?")
                .. ((t.mythicString and t.mythicString ~= t.string) and ("  ·  " .. string.format(L["MythicSim's build: %s"], t.mythicSplit or "?")) or ""))
            or string.format(L["From MythicSim (mythicsim.com/wow-forever), %s. Sim race: %s."], FT.SimData.updated or "?", t.race or "?")))
    TL.ws:SetShown(FT.WowSims.Link(TL.spec) ~= nil)
end

-- /ghc talents: one line on what the game's talent system gave us (for when a tree looks wrong)
function TL.Report()
    if not (C_ClassTalents and C_Traits) then
        local t = ClassicTrees()
        FT.Print(t and string.format("talents (classic): %d / %d / %d", #t[1].talents, #(t[2] and t[2].talents or {}), #(t[3] and t[3].talents or {})) or "talents: the game gave none")
        return
    end
    local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
    local okc, cfg = pcall(C_Traits.GetConfigInfo, configID)
    local total, subs, noEntry, hidden = 0, {}, 0, 0
    for _, treeID in ipairs(okc and cfg and cfg.treeIDs or {}) do
        local okn, ids = pcall(C_Traits.GetTreeNodes, treeID)
        for _, nodeID in ipairs(okn and ids or {}) do
            local oki, info = pcall(C_Traits.GetNodeInfo, configID, nodeID)
            if oki and info then
                total = total + 1
                if not (info.entryIDs and #info.entryIDs > 0) then noEntry = noEntry + 1 end
                if info.isVisible == false then hidden = hidden + 1 end
                local k = tostring(info.subTreeID or "none")
                subs[k] = (subs[k] or 0) + 1
            end
        end
    end
    local bits = {}
    for k, n in pairs(subs) do bits[#bits + 1] = k .. ":" .. n end
    table.sort(bits)
    local trees = TL.Trees()
    local rows = 0
    for t = 1, 3 do for _, tal in ipairs(trees and trees[t] and trees[t].talents or {}) do rows = math.max(rows, tal.tier or 0) end end
    if trees and trees.aside then FT.Print("talents set aside (far from the rest): " .. table.concat(trees.aside, "  ")) end
    FT.Print(string.format("talents: config %s, %d trees, %d nodes (%d no entry, %d hidden), sub-trees %s; named %s; read %s, %d rows",
        tostring(configID), #(okc and cfg and cfg.treeIDs or {}), total, noEntry, hidden, table.concat(bits, " "),
        tostring(trees and trees.named or "no"),
        trees and string.format("%d / %d / %d", #trees[1].talents, #(trees[2] and trees[2].talents or {}), #(trees[3] and trees[3].talents or {})) or "none", rows))
end
