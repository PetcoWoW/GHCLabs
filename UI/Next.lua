-- GHCLabs: Who's next. Every gold and silver item of a raid on a card, so everyone can see who it goes to:
-- a gold card lists the raiders who want it in list order (the first one gets it) and who already has a gold item;
-- a silver card lists who's rolling main spec and off spec, and who has gone longest without an item.
-- Filters: All, Gold, Silver, Mine. Sample data until the star system starts.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D, Lab = FT.Data, FT.Lab

local P = {}
FT.Pages.next = P

local PAD, GAP = 14, 12
local ROW = 26
local raid, filter = "bd", "all"
local cards = {}

local function Ord(n)
    if n % 100 >= 11 and n % 100 <= 13 then return n .. "th" end
    local s = ({ "st", "nd", "rd" })[n % 10]
    return n .. (s or "th")
end
P.Ord = Ord

-- who already holds a gold item on this role's list (they're at the bottom)
local function HaveGold(role)
    local out = {}
    for _, who in ipairs(D.lists[role] or {}) do
        local g = D.players[who] and D.players[who].gold
        if g and g[1] then out[#out + 1] = Lab.Who(who) .. FT.C("dim", " (" .. g[1][2]:lower() .. ")") end
    end
    return out
end

-- the raider on a role's list who has gone longest without an item
local function Longest(role)
    local best, bestDays
    for _, who in ipairs(D.lists[role] or {}) do
        local last = D.players[who] and D.players[who].last
        local days = last and last[2] or 99
        if not bestDays or days > bestDays then best, bestDays = who, days end
    end
    return best, bestDays
end

local function SilverRolls(id)
    local ms, os = {}, {}
    for _, r in ipairs(Lab.SortRolls((D.tonight.rolls or {})[id])) do
        local t = r[2] == "MS" and ms or os
        t[#t + 1] = Lab.Who(r[1]) .. (r[1] == D.me and FT.C("dim", " " .. L["(you)"]) or "") .. Lab.BiSTag(r[1], id)
    end
    return ms, os
end

local function Mine(id, it)
    if it.star == "GOLD" then
        for _, o in ipairs(Lab.GoldOrder(id)) do if o.who == D.me then return true end end
        return false
    end
    if FT.Team.IsWanted(D.me, id) then return true end
    for _, r in ipairs((D.tonight.rolls or {})[id] or {}) do if r[1] == D.me then return true end end
    return (D.players[D.me] or {}).role == it.role
end

local function Items()
    local out = {}
    for _, b in ipairs(D.raidInfo[raid].bosses) do
        for _, id in ipairs(b[2]) do
            local it = D.items[id] or {}
            local ok = it.star ~= nil and it.star ~= "NONE"
            if filter == "gold" then ok = it.star == "GOLD" elseif filter == "silver" then ok = it.star == "SILVER" end
            if ok and filter == "mine" then ok = it.star ~= "NONE" and Mine(id, it) end
            if ok then out[#out + 1] = { id = id, boss = b[1] } end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- A card
---------------------------------------------------------------------------
local function Card(i)
    local c = cards[i]
    if c then return c end
    c = UI.Panel(P.content, "bg2", "line")
    c.star = Lab.Star(c, 28)
    c.star:SetPoint("TOPLEFT", 14, -12)
    -- your wishlist: mark it (officers see it; they have the final say)
    c.want = UI.Button(c, L["I want it"], nil, 22, "default", function(self)
        FT.Team.ToggleWant(c.id)
        P.Show()
    end)
    c.want:FitText(24)
    c.want:SetPoint("TOPRIGHT", -12, -12)
    c.want:SetScript("OnEnter", function(self) UI.TipText(self, L["Your wishlist"], L["Mark the items you're going for. Everyone sees who wants what; officers have the final say."]) end)
    c.want:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c.name = UI.Text(c, 15, "text")
    c.name:SetPoint("TOPLEFT", c.star, "TOPRIGHT", 10, 1)
    c.name:SetPoint("RIGHT", c.want, "LEFT", -8, 0)
    c.sub = UI.Text(c, 12, "muted")
    c.sub:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3)
    c.sub:SetPoint("RIGHT", c.want, "LEFT", -8, 0)
    c.rows = {}
    c.foot = UI.Text(c, 12, "dim")
    c.foot:SetPoint("TOPLEFT", 14, 0)
    c:EnableMouse(true)
    c:SetScript("OnEnter", function(self) if self.id then Lab.ItemTip(self, self.id) end end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cards[i] = c
    return c
end

local function Row(c, i)
    local r = c.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, c)
    r:SetHeight(UI.RowH(ROW))
    r.hl = UI.RoundTex(r, "BACKGROUND", "bg3", 1)
    r.hl:SetAllPoints()
    r.num = UI.Text(r, 13, "muted")
    r.num:SetPoint("LEFT", 8, 0)
    r.num:SetWidth(20)
    r.right = UI.Text(r, 12, "muted", "RIGHT")
    r.right:SetPoint("RIGHT", -8, 0)
    r.right:SetWidth(150)
    r.who = UI.Text(r, 14, "text")
    r.who:SetPoint("LEFT", r.num, "RIGHT", 4, 0)
    r.who:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
    c.rows[i] = r
    return r
end

local function Fill(c, item, w)
    local id = item.id
    local it = D.items[id] or { star = "NONE" }
    c.id = id
    c:SetWidth(w)
    c.star:SetStar(it.star)
    c.name:SetText(FT.ItemText(id))
    local wanted = FT.Team.IsWanted(D.me, id)
    c.want:SetLabel(wanted and L["Wanted"] or L["I want it"])
    c.want:FitText(24)
    c.want:SetActive(wanted)
    local lines = {}
    local foot
    if it.star == "GOLD" then
        c.sub:SetText(item.boss .. "  ·  " .. string.format(L["%s list"], D.roleName[it.role or ""] or L["its role"]))
        local advisor = FT.Advisor.On()
        local pickWho, pickWhy, ranked
        if advisor and Lab.Officer() then
            -- officers: the addon's ranking (raiders only see the list). Ranked once: the pick comes with it.
            pickWho, pickWhy, ranked = FT.Advisor.Pick(id)
            for i, r in ipairs(ranked or {}) do
                if i > 5 then break end
                lines[#lines + 1] = { num = tostring(i), who = Lab.Who(r.who) .. (r.who == D.me and FT.C("dim", " " .. L["(you)"]) or "") .. Lab.BiSTag(r.who, id),
                    right = string.format(L["score %d"], r.score) .. (i == 1 and ("  ·  " .. FT.C("up", L["gets it"])) or ""), first = i == 1, why = r.reasons }
            end
        else
            for i, o in ipairs(Lab.GoldOrder(id)) do
                lines[#lines + 1] = { num = tostring(i), who = Lab.Who(o.who) .. (o.who == D.me and FT.C("dim", " " .. L["(you)"]) or "") .. Lab.BiSTag(o.who, id),
                    right = string.format(L["#%d on list"], o.place) .. ((i == 1 and not advisor) and ("  ·  " .. FT.C("up", L["gets it"])) or ""), first = i == 1 and not advisor }
            end
        end
        if #lines == 0 then lines[1] = { who = FT.C("dim", L["Nobody has marked it yet."]) } end
        local have = HaveGold(it.role)
        foot = #have > 0 and (L["Already have a gold item:"] .. " " .. table.concat(have, ", ")) or nil
        if advisor and Lab.Officer() then
            if pickWho then foot = string.format(L["The addon picks %s: %s"], FT.Name(pickWho), pickWhy) end
        elseif advisor then
            foot = (foot and (foot .. "  ·  ") or "") .. L["The officers' addon picks who gets it, from how big an upgrade it is, attendance and the list."]
        end
    else
        c.sub:SetText(item.boss .. "  ·  " .. L["a roll"])
        local ms, os = SilverRolls(id)
        if #ms + #os == 0 then
            lines[1] = { who = string.format(L["Anyone on the %s list rolls main spec."], D.roleName[it.role or ""] or L["its role"]) }
        else
            lines[#lines + 1] = { num = "", who = FT.C("muted", L["Main spec:"]) .. " " .. (#ms > 0 and table.concat(ms, ", ") or FT.C("dim", L["nobody yet"])) }
            lines[#lines + 1] = { num = "", who = FT.C("muted", L["Off spec:"]) .. " " .. (#os > 0 and table.concat(os, ", ") or FT.C("dim", L["nobody"])) }
        end
        local who, days = Longest(it.role)
        if who then
            foot = (days >= 99) and string.format(L["%s hasn't had an item yet: officers may give it to them."], FT.Name(who))
                or string.format(L["%s: nothing for %d days. Officers may give it to them."], FT.Name(who), days)
        end
    end
    local y = -12 - 28 - 10
    for i, l in ipairs(lines) do
        local r = Row(c, i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 8, y)
        r:SetPoint("RIGHT", -8, 0)
        r.num:SetText(l.num and (l.first and FT.C("accent", l.num) or l.num) or "")
        r.who:SetText(l.who or "")
        r.right:SetText(l.right or "")
        r.who:ClearAllPoints()
        r.who:SetPoint("LEFT", r.num, "RIGHT", 4, 0)
        if l.right then r.who:SetPoint("RIGHT", r.right, "LEFT", -6, 0) else r.who:SetPoint("RIGHT", r, "RIGHT", -8, 0) end
        r.hl:SetShown(l.first and true or false)
        r:Show()
        y = y - UI.RowH(ROW) - 4
    end
    for i = #lines + 1, #c.rows do c.rows[i]:Hide() end
    local fh = 0
    c.foot:ClearAllPoints(); c.foot:SetPoint("TOPLEFT", c, "TOPLEFT", 14, y - 6)
    if foot then fh = UI.Wrap(c.foot, foot, w - 28) + 6 else c.foot:SetText("") end
    local h = -y + fh + 12
    c:SetHeight(h)
    return h
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
function P.Build(p)
    P.title = UI.Title(p, 20, "text")
    P.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    P.title:SetText(L["Who's next"])
    P.sample = Lab.SampleTag(p)
    P.sample:SetPoint("LEFT", P.title, "RIGHT", 12, 0)

    P.filter = UI.Segmented(p, { { "all", L["All"] }, { "gold", L["Gold"] }, { "silver", L["Silver"] }, { "mine", L["Mine"] } }, function(v)
        filter = v; P.Show()
    end, 24)
    P.filter:SetPoint("TOPRIGHT", -PAD, -PAD)
    local opts = {}
    for _, key in ipairs(D.raidOrder) do opts[#opts + 1] = { key, D.raidInfo[key].name .. " (" .. D.raidInfo[key].size .. ")" } end
    P.raid = UI.Segmented(p, opts, function(v) raid = v; P.Show() end, 24)
    P.raid:SetPoint("RIGHT", P.filter, "LEFT", -12, 0)

    P.lead = UI.Text(p, 13, "muted")
    P.lead:SetPoint("TOPLEFT", P.title, "BOTTOMLEFT", 0, -8)
    P.lead:SetPoint("RIGHT", -PAD, 0)

    -- the rules in one strip
    local strip = UI.Panel(p, "bg1", false)
    strip:SetPoint("TOPLEFT", P.lead, "BOTTOMLEFT", -2, -10)
    strip:SetPoint("RIGHT", -PAD, 0)
    strip:SetHeight(UI.RowH(30))
    local g = UI.Text(strip, 13, "text")
    g:SetPoint("TOPLEFT", 12, -8)
    local s = UI.Text(strip, 13, "text")
    P.strip, P.gold, P.silver = strip, g, s
    local function Rules()
        local w = (strip:GetWidth() or 0) - 24
        if w <= 40 then return end
        local h1 = UI.Wrap(g, FT.C("gold", L["Gold:"]) .. " " .. L["the highest on that role's list who wants it gets it, then drops to the bottom."], w)
        s:ClearAllPoints(); s:SetPoint("TOPLEFT", g, "BOTTOMLEFT", 0, -4)
        local h2 = UI.Wrap(s, FT.C("silver", L["Silver:"]) .. " " .. L["a roll among everyone who wants it, main spec first."], w)
        strip:SetHeight(h1 + h2 + 20)
    end
    P.Rules = Rules
    strip:HookScript("OnSizeChanged", Rules)
    Rules()

    local scroll, content = UI.ScrollArea(p)
    scroll:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -12)
    scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    P.scroll, P.content = scroll, content
    P.empty = UI.Text(p, 13, "dim", "CENTER")
    P.empty:SetPoint("CENTER", scroll, "CENTER")
    UI.OnSize(scroll, function() if P.shown then P.Layout() end end)
end

function P.Layout()
    local w = P.scroll:GetWidth() or 800
    P.content:SetWidth(w)
    local cw = math.floor((w - GAP) / 2)
    local colY = { 0, 0 }
    for i, item in ipairs(P.items or {}) do
        local c = Card(i)
        local col = colY[1] <= colY[2] and 1 or 2
        local h = Fill(c, item, cw)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", P.content, "TOPLEFT", (col - 1) * (cw + GAP), -colY[col])
        c:Show()
        colY[col] = colY[col] + h + GAP
    end
    for i = #(P.items or {}) + 1, #cards do cards[i]:Hide() end
    P.content:SetHeight(math.max(colY[1], colY[2], 10))
end

function P.Show()
    P.shown = true
    P.raid:SetValue(raid)
    P.filter:SetValue(filter)
    local info = D.raidInfo[raid]
    P.lead:SetText(info.standIn and string.format(L["%s  ·  stand-in loot (%s's) until our first kill here: who it would go to"], info.name, info.standIn)
        or string.format(L["%s  ·  every gold and silver item, and who it goes to if it drops"], info.name))
    P.items = Items()
    local none = filter == "mine" and L["Nothing you're in line for here yet. Mark the items you want."]
        or (D.live and string.format(L["No starred items from %s yet. Officers star them on the Officer tab, Loot table."], info.name))
        or L["No star items here yet."]
    P.empty:SetText(#P.items == 0 and none or "")
    P.scroll:SetVerticalScroll(0)
    P.Layout()
end

function P.Dirty() if P.shown and P.content:IsVisible() then P.Show() end end
