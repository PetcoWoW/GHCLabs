-- GHCLabs: Tonight. The raid-night screen: tonight's drops on the left (by boss), the chosen item on the right
-- with its rule in one line, your answer, and who is in line for it. A gold item goes down its role's list;
-- silver and everything without a star are rolls, main spec over off spec. Stars show as the big gold or silver
-- star, with a glow on the item's icon. Live drops as they happen; a practice drop (button at the top) shows the
-- same over the sample book; the sample night otherwise.
-- As an officer: a button to give it (the line goes to raid chat), and one to give it to someone else (asks why).
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D, Lab = FT.Data, FT.Lab

local P = {}
FT.Pages.tonight = P

local PAD = 14
local LEFT_W = 380
local selected
local given = {}
local rolls = {}   -- tonight's rolls, yours added as you answer (on the sample night)
local mine = {}
local T, loadedT   -- the night shown, and the one rolls/mine were read from

local function Item(id) return FT.Team.ItemInfo(id) or {} end

-- read the night's rolls (again for a live night: they come in as people roll)
local function Load()
    T = FT.Team.Tonight()
    if T == loadedT and not T.live then return end
    loadedT = T
    rolls, mine = {}, {}
    for id, list in pairs(T.rolls or {}) do
        rolls[id] = {}
        for i, r in ipairs(list) do rolls[id][i] = { r[1], r[2], r[3] } end
    end
    for id, v in pairs(T.mine or {}) do mine[id] = v end
end
P.Load = Load

local function IsGoldList(id) return Item(id).star == "GOLD" end

-- your own roll on an item: a fixed number per item (it's a mock-up)
local function MyRoll(id) return 20 + (id * 7) % 79 end

local function SetMine(id, answer)
    mine[id] = answer
    local list = rolls[id] or {}
    rolls[id] = list
    for i = #list, 1, -1 do if list[i][1] == D.me then table.remove(list, i) end end
    if answer == "MS" or answer == "OS" then list[#list + 1] = { D.me, answer, MyRoll(id) } end
end

local function Wants(who, id) return FT.Team.IsWanted(who, id) end
local function ToggleWant(id) FT.Team.ToggleWant(id) end

-- who gets it under the current rules: name, how
local function Winner(id)
    if given[id] then return given[id].who, given[id].how end
    -- a live drop the game already settled
    local d = T and T.drops and T.drops[id]
    if d and d.winner then
        local how = d.how == "master" and L["given by the master looter"] or (d.tradedFrom and string.format(L["traded from %s"], d.tradedFrom)) or L["won the roll"]
        for _, r in ipairs(d.rolls or {}) do
            if r.name == d.winner and r.roll then how = string.format(r.state == "MS" and L["main spec roll %d"] or L["off spec roll %d"], r.roll) end
        end
        return d.winner, how, true
    end
    if IsGoldList(id) then
        -- the advisor's pick (or an officer's call); the first on the list who wants it with the advisor off
        local who = FT.Auto.Expect(id)
        if who and FT.Advisor.On() then return who, L["the addon's pick"] end
        local order = Lab.GoldOrder(id)
        if order[1] then return order[1].who, string.format(L["#%d on the %s list"], order[1].place, D.roleName[Item(id).role] or "") end
        return nil
    end
    local sorted = Lab.SortRolls(rolls[id])
    if sorted[1] then
        return sorted[1][1], string.format(sorted[1][2] == "MS" and L["main spec roll %d"] or L["off spec roll %d"], sorted[1][3])
    end
    return nil
end

---------------------------------------------------------------------------
-- Left: tonight's drops
---------------------------------------------------------------------------
local function DropRows()
    local out = {}
    for _, b in ipairs(T.bosses or {}) do
        out[#out + 1] = { head = b[1] }
        for _, id in ipairs(b[2]) do out[#out + 1] = { id = id } end
    end
    return out
end

local function BuildLeft(p)
    local box = UI.Panel(p, "bg1", "line")
    box:SetPoint("TOPLEFT", PAD, -(PAD + UI.RowH(56)))
    box:SetPoint("BOTTOMLEFT", PAD, PAD)
    box:SetWidth(LEFT_W)
    P.drops = UI.List(box, {
        rowHeight = UI.RowH(40),
        setup = function(row)
            row.icon = UI.Icon(row, 28)
            row.icon:SetPoint("LEFT", 10, 0)
            row.badge = CreateFrame("Frame", nil, row)
            row.badge:SetSize(84, 24)
            row.badge:SetPoint("RIGHT", -8, 0)
            row.star = Lab.Star(row.badge, 22)
            row.star:SetPoint("RIGHT")
            row.word = UI.Text(row.badge, 12, "text", "RIGHT")
            row.word:SetPoint("RIGHT", row.star, "LEFT", -4, 0)
            row.name = UI.Text(row, 14, "text")
            row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, 1)
            row.name:SetPoint("RIGHT", row.badge, "LEFT", -8, 0)
            row.sub = UI.Text(row, 12, "muted")
            row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
            row.sub:SetPoint("RIGHT", row.badge, "LEFT", -8, 0)
            row.head = UI.Text(row, 12, "accent")
            row.head:SetPoint("LEFT", 10, -4)
            row.head:SetPoint("RIGHT", -10, 0)
        end,
        update = function(row, r)
            local isHead = r.head ~= nil
            row.icon:SetShown(not isHead)
            row.badge:SetShown(not isHead)
            row.name:SetShown(not isHead)
            row.sub:SetShown(not isHead)
            row.head:SetShown(isHead)
            if isHead then
                row.head:SetText(string.upper(r.head))
                return
            end
            local it = Item(r.id)
            row.icon:SetItem(r.id)
            if row.name.SetWordWrap then row.name:SetWordWrap(false) end
            UI.FitName(row.name, r.id)
            local kind = it.star
            row.star:SetStar(kind)
            row.word:SetText(Lab.StarWord(kind))
            Lab.Glow(row.icon, kind)
            local who, _, done = Winner(r.id)
            if given[r.id] or done then
                row.sub:SetText(FT.C("up", L["Given to"]) .. " " .. FT.Name(who))
            elseif who then
                row.sub:SetText(L["In line:"] .. " " .. FT.Name(who))
            else
                row.sub:SetText(FT.C("dim", L["Nobody yet"]))
            end
        end,
        isSelected = function(r) return r.id and r.id == selected end,
        onClick = function(r) if r.id then P.Select(r.id) end end,
        onEnter = function(row, r) if r.id then Lab.ItemTip(row, r.id) end end,
    })
    P.drops:SetPoint("TOPLEFT", 6, -6)
    P.drops:SetPoint("BOTTOMRIGHT", -6, 6)
end

---------------------------------------------------------------------------
-- Right: the chosen item
---------------------------------------------------------------------------
local ROLL_COLS = {
    { key = "name", title = L["Raider"], width = "fill" },
    { key = "answer", title = L["Answer"], width = 96, make = function(row) return Lab.Badge(row, 92, 20) end },
    { key = "roll", title = L["Roll"], width = 60, justify = "RIGHT" },
    { key = "result", title = "", width = 150, justify = "RIGHT" },
}
-- officers, with the gold advisor on: its ranking and why
local ADV_COLS = {
    { key = "num", title = "", width = 30 },
    { key = "name", title = L["Raider"], width = 150 },
    { key = "why", title = L["Why"], width = "fill" },
    { key = "score", title = L["Upgrade"], width = 64, justify = "RIGHT" },
    { key = "result", title = "", width = 76, justify = "RIGHT" },
}
local GOLD_COLS = {
    { key = "place", title = L["List"], width = 44 },
    { key = "name", title = L["Raider"], width = 150 },
    { key = "gold", title = L["Gold they have"], width = "fill" },
    { key = "last", title = L["Last item"], width = 110, justify = "RIGHT" },
    { key = "result", title = "", width = 110, justify = "RIGHT" },
}

local function MakeList(parent, cols, update, enter)
    local wrap = CreateFrame("Frame", nil, parent)
    wrap.header = UI.Header(wrap, cols)
    wrap.header:SetPoint("TOPLEFT")
    wrap.header:SetPoint("TOPRIGHT")
    wrap.list = UI.List(wrap, { rowHeight = UI.RowH(30), cols = cols, update = update, onEnter = enter })
    wrap.list:SetPoint("TOPLEFT", wrap.header, "BOTTOMLEFT", 0, -2)
    wrap.list:SetPoint("BOTTOMRIGHT")
    return wrap
end

local function BuildRight(p)
    local box = UI.Panel(p, "bg1", "line")
    box:SetPoint("TOPLEFT", PAD + LEFT_W + PAD, -(PAD + UI.RowH(56)))
    box:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    P.box = box
    local R = {}
    P.R = R

    R.icon = UI.Icon(box, 44)
    R.icon:SetPoint("TOPLEFT", 16, -16)
    R.badge = CreateFrame("Frame", nil, box)
    R.badge:SetSize(120, 34)
    R.badge:SetPoint("TOPRIGHT", -16, -16)
    R.star = Lab.Star(R.badge, 32)
    R.star:SetPoint("RIGHT")
    R.starWord = UI.Text(R.badge, 16, "text", "RIGHT")
    R.starWord:SetPoint("RIGHT", R.star, "LEFT", -6, 0)
    R.name = UI.Text(box, 17, "text")
    R.name:SetPoint("TOPLEFT", R.icon, "TOPRIGHT", 12, -2)
    R.name:SetPoint("RIGHT", R.badge, "LEFT", -10, 0)
    R.slot = UI.Text(box, 13, "muted")
    R.slot:SetPoint("TOPLEFT", R.name, "BOTTOMLEFT", 0, -5)
    R.slot:SetPoint("RIGHT", R.badge, "LEFT", -10, 0)

    R.rule = UI.Text(box, 14, "text")
    R.rule:SetPoint("TOPLEFT", R.icon, "BOTTOMLEFT", 0, -16)
    R.rule:SetPoint("RIGHT", -16, 0)
    if R.rule.SetWordWrap then R.rule:SetWordWrap(true) end
    R.rule:SetJustifyV("TOP")
    R.rule:SetHeight(UI.RowH(36))

    -- your answer
    R.yours = UI.Text(box, 12, "muted")
    R.yours:SetPoint("TOPLEFT", R.rule, "BOTTOMLEFT", 0, -16)
    R.yours:SetText(L["YOUR ANSWER"])
    R.btns = {}
    local function Btn(key, label)
        local b = UI.Button(box, label, nil, 26, "default", function() P.Answer(key) end)
        b:FitText(28)
        R.btns[key] = b
        return b
    end
    Btn("MS", L["Main spec"]); Btn("OS", L["Off spec"]); Btn("PASS", L["Pass"]); Btn("WANT", L["I want it"]); Btn("NOWANT", L["Not for me"])
    R.mineText = UI.Text(box, 13, "muted")

    -- who is in line
    R.lineTitle = UI.Text(box, 12, "muted")
    R.rollList = MakeList(box, ROLL_COLS, function(row, r, idx)
        row.cells.name:SetText(Lab.Who(r[1]) .. (r[1] == D.me and FT.C("dim", "  " .. L["(you)"]) or "") .. Lab.BiSTag(r[1], selected))
        row.cells.answer:Set(r[2])
        row.cells.roll:SetText(tostring(r[3]))
        local winner = idx == 1 and not given[selected]
        row.cells.result:SetText(winner and FT.C("up", L["Wins it"]) or "")
    end, function(row, r) Lab.PlayerTip(row, r[1]) end)
    R.goldList = MakeList(box, GOLD_COLS, function(row, r, idx)
        local pl = D.players[r.who] or {}
        row.cells.place:SetText("#" .. r.place)
        row.cells.name:SetText(Lab.Who(r.who) .. (r.who == D.me and FT.C("dim", "  " .. L["(you)"]) or "") .. Lab.BiSTag(r.who, selected))
        local gold = pl.gold or {}
        row.cells.gold:SetText(#gold == 0 and FT.C("dim", L["none"]) or (FT.C("gold", #gold) .. "  " .. FT.ItemText(gold[1][1])))
        row.cells.last:SetText(pl.last and FT.Ago(pl.last[2]) or FT.C("dim", L["nothing yet"]))
        row.cells.result:SetText(idx == 1 and not given[selected] and FT.C("up", L["Gets it"]) or "")
    end, function(row, r) Lab.PlayerTip(row, r.who) end)

    R.adviseList = MakeList(box, ADV_COLS, function(row, r, idx)
        row.cells.num:SetText(idx == 1 and FT.C("accent", "1") or tostring(idx))
        row.cells.name:SetText(Lab.Who(r.who) .. Lab.BiSTag(r.who, selected))
        UI.FitBits(row.cells.why, table.concat(r.reasons, FT.C("dim", "  ·  ")))
        row.cells.score:SetText(r.up and FT.C(idx == 1 and "accent" or "muted", "+" .. r.up .. "%") or "")
        local who = Winner(selected)
        row.cells.result:SetText(r.who == who and not given[selected] and FT.C("up", L["Gets it"]) or "")
    end, function(row, r)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Lab.Who(r.who))
        for _, w in ipairs(r.reasons) do GameTooltip:AddLine(w, 1, 1, 1) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Officers only. Of the top 3 in line, the biggest upgrade wins; two too close roll off."], 0.58, 0.55, 0.5, true)
        GameTooltip:Show()
    end)

    -- the officer's part
    R.give = UI.Button(box, "", nil, 28, "primary", function() P.Give() end)
    R.other = UI.Button(box, L["Give to someone else"], nil, 28, "default", function() P.GiveOther() end)
    R.other:FitText(28)
    R.foot = UI.Text(box, 13, "muted")
    R.foot:SetPoint("BOTTOMLEFT", 16, 18)
    R.foot:SetPoint("RIGHT", -16, 0)
end

function P.Answer(key)
    if not selected then return end
    if key == "WANT" or key == "NOWANT" then
        if (key == "WANT") ~= Wants(D.me, selected) then ToggleWant(selected) end
    else
        SetMine(selected, key)
    end
    P.Show()
end

function P.Give()
    local who, how = Winner(selected)
    if not who then return end
    given[selected] = { who = who, how = how }
    local d = T.drops and T.drops[selected]
    local link = d and d.link or ("[" .. (FT.Item(selected) or "?") .. "]")
    local text = string.format(L["GHC: %s goes to %s (%s)."], link, who, how)
    -- a real raid night: one line in raid chat; practice and the sample: only you see it
    local practice = not (T.live and d and not d.practice)
    if IsGoldList(selected) then FT.Auto.Give(selected, who, practice) end
    FT.Auto.Say(text, practice)
    P.Show()
end

function P.GiveOther()
    local id = selected
    UI.Confirm({
        title = L["Give it to someone else"],
        text = L["Who gets it, and why? The reason is kept in the history."],
        input = "Bladewyn: " .. L["tank swap tonight"],
        ok = L["Give it"],
        onOK = function(typed)
            local who, why = (typed or ""):match("^%s*([^:]+):%s*(.*)$")
            who = who and who:gsub("%s+$", "") or (typed ~= "" and typed or "?")
            given[id] = { who = who, how = L["Officer:"] .. " " .. ((why and why ~= "") and why or L["no reason given"]) }
            -- an officer's call is final: every copy expects them now
            if IsGoldList(id) then FT.Auto.Give(id, who, not (T.live and T.drops and T.drops[id] and not T.drops[id].practice)) end
            P.Show()
        end,
    })
end

local function Layout()
    local R = P.R
    local id = selected
    local it = Item(id)
    local gold = IsGoldList(id)
    local officer = Lab.Officer()

    -- the answer buttons: two for a gold item, three for a roll
    for _, b in pairs(R.btns) do b:Hide(); b:ClearAllPoints() end
    local wish = FT.Feature("wishlist")
    local keys = gold and (wish and { "WANT", "NOWANT" } or {}) or ((T.live and not given[id]) and {} or { "MS", "OS", "PASS" })
    if not gold and T.live and wish then keys = { "WANT", "NOWANT" } end
    R.yours:SetShown(#keys > 0)
    local prev
    for _, k in ipairs(keys) do
        local b = R.btns[k]
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("TOPLEFT", R.yours, "BOTTOMLEFT", 0, -8) end
        b:Show()
        prev = b
    end
    local active
    if gold then active = Wants(D.me, id) and "WANT" or "NOWANT" else active = mine[id] end
    for k, b in pairs(R.btns) do b:SetActive(k == active) end
    R.mineText:ClearAllPoints()
    if prev then R.mineText:SetPoint("LEFT", prev, "RIGHT", 14, 0) else R.mineText:SetPoint("TOPLEFT", R.rule, "BOTTOMLEFT", 0, -16) end
    R.mineText:SetPoint("RIGHT", -16, 0)

    R.lineTitle:ClearAllPoints()
    R.lineTitle:SetPoint("TOPLEFT", keys[1] and R.btns[keys[1]] or R.mineText, "BOTTOMLEFT", 0, -20)
    local advise = gold and officer and FT.Advisor.On()
    R.lineTitle:SetText(advise and L["THE ADDON'S PICK (OFFICERS ONLY)"] or (gold and (wish and L["WHO MARKED IT, IN LIST ORDER"] or "") or L["ROLLS"]))
    R.rollList:SetShown(not gold)
    R.goldList:SetShown(gold and not advise and wish)
    R.adviseList:SetShown(advise and true or false)
    local list = advise and R.adviseList or (gold and R.goldList or R.rollList)
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", R.lineTitle, "BOTTOMLEFT", 0, -6)
    list:SetPoint("RIGHT", -16, 0)
    list:SetPoint("BOTTOM", P.box, "BOTTOM", 0, officer and UI.RowH(84) or UI.RowH(44))

    R.give:SetShown(officer)
    R.other:SetShown(officer)
    R.give:ClearAllPoints()
    R.other:ClearAllPoints()
    if officer then
        R.give:SetPoint("BOTTOMLEFT", 16, 14)
        R.other:SetPoint("LEFT", R.give, "RIGHT", 8, 0)
        R.foot:ClearAllPoints()
        R.foot:SetPoint("BOTTOMLEFT", R.give, "TOPLEFT", 0, 10)
        R.foot:SetPoint("RIGHT", -16, 0)
    else
        R.foot:ClearAllPoints()
        R.foot:SetPoint("BOTTOMLEFT", 16, 18)
        R.foot:SetPoint("RIGHT", -16, 0)
    end
    return it, gold
end

function P.Select(id)
    selected = id
    if P.drops then P.Show() end
end

function P.Build(p)
    P.title = UI.Text(p, 16, "accent")
    P.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 4)
    local info = D.raidInfo[D.tonight.raid]
    P.title:SetText(string.format("%s  ·  %d  ·  %s", info.name, info.size, D.tonightLabel))
    P.sample = Lab.SampleTag(p)
    P.sample:SetPoint("LEFT", P.title, "RIGHT", 12, 0)
    P.sub = UI.Text(p, 13, "muted")
    P.sub:SetPoint("TOPLEFT", P.title, "BOTTOMLEFT", 0, -6)
    P.sub:SetPoint("RIGHT", -PAD, 0)
    -- practice: a drop on your screen only, and practice mode (non-raid drops recorded, marked practice)
    P.practice = UI.Button(p, L["Practice drop"], nil, 24, "default", function() FT.Practice.Drop() end)
    P.practice:FitText(28)
    P.practice:SetPoint("TOPRIGHT", -PAD, -PAD)
    P.practice:SetScript("OnEnter", function(self) UI.TipText(self, L["Practice drop"], L["Drops a real item on your screen only, with made-up rolls: the loot call, who's in line and who it goes to, as on a raid night. Nothing is sent or saved for real."]) end)
    P.practice:SetScript("OnLeave", function() GameTooltip:Hide() end)
    P.pmode = UI.Check(p, L["Practice mode"], function(on) FT.Practice.Set(on) end)
    P.pmode:SetPoint("RIGHT", P.practice, "LEFT", -14, 0)
    P.clear = UI.Button(p, L["Clear practice"], nil, 24, "default", function() FT.Loot.ClearPractice(); selected = nil; P.Show() end)
    P.clear:FitText(28)
    P.clear:SetPoint("TOPRIGHT", P.practice, "BOTTOMRIGHT", 0, -6)
    BuildLeft(p)
    BuildRight(p)
    P.none = UI.Text(P.box, 14, "dim", "CENTER")
    P.none:SetPoint("CENTER")
end

local function First()
    for _, b in ipairs(T.bosses or {}) do if b[2][1] then return b[2][1] end end
end

function P.Show()
    Load()
    local info = D.raidInfo[T.raid] or D.raidInfo.bd
    local practiceNight = T.live and T.drops and next(T.drops) and true
    for _, d in pairs(T.drops or {}) do if not d.practice then practiceNight = false end end
    P.title:SetText(string.format("%s  ·  %d  ·  %s", practiceNight and L["Practice"] or info.name, info.size, T.live and (practiceNight and L["only on your screen"] or D.tonightLabel) or FT.Sample.tonightLabel))
    if not T.live then
        P.sub:SetText(L["A sample night, three bosses down: how loot night could look. Pick an item to see who's in line."])
    elseif practiceNight then
        P.sub:SetText(L["Practice drops: real items, made-up rolls. Pick one to see who's in line; Clear practice takes them away."])
    else
        P.sub:SetText(L["Tonight's drops as they happen. Roll on the game's own window; pick an item here to see who's in line."])
    end
    P.sample:SetShown(not T.live)
    if P.pmode.SetChecked then P.pmode:SetChecked(FT.Practice.on) end
    local hasPractice = false
    for _, d in ipairs(FT.Loot.AllDrops()) do if d.practice then hasPractice = true break end end
    P.clear:SetShown(hasPractice)
    local here = {}
    for _, b in ipairs(T.bosses or {}) do for _, x in ipairs(b[2]) do here[x] = true end end
    if not (selected and here[selected]) then selected = First() end
    P.drops:SetItems(DropRows(), true)
    local R = P.R
    local id = selected
    local empty = id == nil
    for _, k in ipairs({ "icon", "badge", "name", "slot", "rule", "yours", "mineText", "lineTitle", "rollList", "goldList", "give", "other", "foot" }) do
        if empty and R[k] then R[k]:Hide() elseif R[k] and k ~= "rollList" and k ~= "goldList" and k ~= "give" and k ~= "other" then R[k]:Show() end
    end
    for _, b in pairs(R.btns) do if empty then b:Hide() end end
    P.none:SetShown(empty)
    if empty then
        P.none:SetText(L["Nothing has dropped tonight yet. On a raid night every drop shows here as it drops; Practice drop shows how it looks."])
        return
    end
    local it, gold = Layout()
    R.icon:SetItem(id)
    R.name:SetText(FT.ItemText(id))
    R.slot:SetText((it.slot or "") .. (it.role and ("  ·  " .. string.format(L["for %s"], D.roleName[it.role])) or ""))
    local kind = it.star
    R.star:SetStar(kind)
    R.starWord:SetText(kind and Lab.StarWord(kind) or FT.C("muted", L["ROLL"]))
    Lab.Glow(R.icon, kind)

    local role = D.roleName[it.role or ""] or L["its role"]
    if it.star == "GOLD" then
        R.rule:SetText(L["In line: whoever near the front gains most gets it, then goes to the back."])
    elseif it.star == "SILVER" then
        R.rule:SetText(L["Main spec roll. Officers can give it to someone instead."])
    else
        R.rule:SetText(L["Main spec roll."])
    end

    -- your line
    local me = D.players[D.me] or {}
    if gold then
        local place = Lab.Place(D.me)
        if not FT.Feature("lines") then
            local m = FT.Factors.Mine(D.me)
            R.mineText:SetText(string.format(L["You bring %d of %d points before the item."], m.total, m.max))
        elseif place and place > 0 then
            R.mineText:SetText(string.format(L["You're #%d in the %s line."], place, D.roleName[me.role or ""] or ""))
        else
            R.mineText:SetText(L["You're not in a line yet."])
        end
    elseif T.live then
        local m = mine[id]
        R.mineText:SetText(m == "MS" and L["You picked main spec on the roll window."] or m == "OS" and L["You picked off spec on the roll window."]
            or m == "PASS" and L["You passed."] or FT.C("dim", L["Roll on the game's own window."]))
    else
        local m = mine[id]
        if m == "MS" or m == "OS" then
            R.mineText:SetText(string.format(L["You rolled %d."], MyRoll(id)))
        elseif m == "PASS" then
            R.mineText:SetText(L["You passed."])
        else
            R.mineText:SetText(FT.C("dim", L["Not answered yet."]))
        end
    end

    if gold and R.adviseList:IsShown() then
        R.adviseList.list:SetEmptyText(L["Nobody on its list yet."])
        R.adviseList.list:SetItems(FT.Advisor.Rank(id))
    elseif gold then
        R.goldList.list:SetEmptyText(L["Nobody has marked it yet. Raiders mark the gold items they're going for."])
        R.goldList.list:SetItems(Lab.GoldOrder(id))
    else
        local list = Lab.SortRolls(rolls[id])
        R.rollList.list:SetEmptyText(L["No rolls yet."])
        R.rollList.list:SetItems(list)
    end

    -- the foot: what taking it means (gold), or who it went to
    local who, how, done = Winner(id)
    local d = T.drops and T.drops[id]
    if given[id] or done then
        UI.FitBits(R.foot, FT.C("up", done and L["Went to"] or L["Given to"]) .. " " .. FT.Name(who) .. FT.C("dim", "  ·  " .. how .. "  ·  " .. L["logged in History"]))
        if d and d.mistake then R.foot.fitText = nil; R.foot:SetText(FT.C("down", string.format(L["%s won it, but it's %s's: the addon asked for a trade."], d.winner, d.mistake))) end
    elseif gold and not Lab.Officer() then
        R.foot.fitText = nil; R.foot:SetText(L["The loot window says who it goes to."])
    elseif Lab.Officer() then
        R.foot.fitText = nil; R.foot:SetText("")
    else
        R.foot.fitText = nil; R.foot:SetText(who and (L["In line:"] .. " " .. FT.Name(who) .. FT.C("dim", "  ·  " .. how)) or "")
    end
    if Lab.Officer() then
        R.give:SetLabel(who and string.format(L["Give to %s"], who) or L["Nobody to give it to"])
        R.give:FitText(28)
        R.give:SetUsable(who ~= nil and not given[id] and not done)
        R.other:SetUsable(not given[id] and not done)
    end
end

function P.Dirty() if P.drops then P.drops:Refresh() end end
