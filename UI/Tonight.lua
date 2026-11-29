-- GHCLabs: Tonight (SAMPLE). The raid-night screen of the star system: tonight's drops on the left (by boss), the
-- chosen item on the right with its rule in one line, your answer, and who is in line for it. Week 1 rules: main
-- spec over off spec for everything. The star system: a gold item goes down its role's list, silver and the rest
-- are rolls. Stars show as the big gold or silver star, with a glow on the item's icon.
-- As an officer: a button to give it, and one to give it to someone else (asks why, and it's logged).
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D, Lab = FT.Data, FT.Lab

local P = {}
FT.Pages.tonight = P

local PAD = 14
local LEFT_W = 380
local selected
local given = {}
local rolls = {}   -- tonight's rolls, yours added as you answer
local mine = {}

for id, list in pairs(D.tonight.rolls) do
    rolls[id] = {}
    for i, r in ipairs(list) do rolls[id][i] = { r[1], r[2], r[3] } end
end
for id, v in pairs(D.tonight.mine) do mine[id] = v end

local function Stars() return FT.state.mode == "stars" end
local function IsGoldList(id) return Stars() and D.items[id].star == "GOLD" end

-- your own roll on an item: a fixed number per item (it's a mock-up)
local function MyRoll(id) return 20 + (id * 7) % 79 end

local function SetMine(id, answer)
    mine[id] = answer
    local list = rolls[id] or {}
    rolls[id] = list
    for i = #list, 1, -1 do if list[i][1] == D.me then table.remove(list, i) end end
    if answer == "MS" or answer == "OS" then list[#list + 1] = { D.me, answer, MyRoll(id) } end
end

local function Wants(who, id)
    for _, w in ipairs(D.wants[who] or {}) do if w == id then return true end end
    return false
end

local function ToggleWant(id)
    D.wants[D.me] = D.wants[D.me] or {}
    local t = D.wants[D.me]
    for i = #t, 1, -1 do
        if t[i] == id then table.remove(t, i); return end
    end
    t[#t + 1] = id
end

-- who gets it under the current rules: name, how
local function Winner(id)
    if given[id] then return given[id].who, given[id].how end
    if IsGoldList(id) then
        local order = Lab.GoldOrder(id)
        if order[1] then return order[1].who, string.format(L["#%d on the %s list"], order[1].place, D.roleName[D.items[id].role]) end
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
    for _, b in ipairs(D.tonight.bosses) do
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
            local it = D.items[r.id]
            row.icon:SetItem(r.id)
            row.name:SetText(FT.ItemText(r.id))
            local kind = Stars() and it.star or nil
            row.star:SetStar(kind)
            row.word:SetText(Lab.StarWord(kind))
            Lab.Glow(row.icon, kind)
            local who = Winner(r.id)
            if given[r.id] then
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
        row.cells.name:SetText(FT.Name(r[1]) .. (r[1] == D.me and FT.C("dim", "  " .. L["(you)"]) or ""))
        row.cells.answer:Set(r[2])
        row.cells.roll:SetText(tostring(r[3]))
        local winner = idx == 1 and not given[selected]
        row.cells.result:SetText(winner and FT.C("up", L["Wins it"]) or "")
    end, function(row, r) Lab.PlayerTip(row, r[1]) end)
    R.goldList = MakeList(box, GOLD_COLS, function(row, r, idx)
        local pl = D.players[r.who]
        row.cells.place:SetText("#" .. r.place)
        row.cells.name:SetText(FT.Name(r.who) .. (r.who == D.me and FT.C("dim", "  " .. L["(you)"]) or ""))
        local gold = pl.gold or {}
        row.cells.gold:SetText(#gold == 0 and FT.C("dim", L["none"]) or (FT.C("gold", #gold) .. "  " .. FT.ItemText(gold[1][1])))
        row.cells.last:SetText(pl.last and FT.Ago(pl.last[2]) or FT.C("dim", L["nothing yet"]))
        row.cells.result:SetText(idx == 1 and not given[selected] and FT.C("up", L["Gets it"]) or "")
    end, function(row, r) Lab.PlayerTip(row, r.who) end)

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
    FT.Print(string.format(L["%s given to %s (%s). In the real addon this line goes to raid chat."], FT.ItemText(selected), who, how))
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
            P.Show()
        end,
    })
end

local function Layout()
    local R = P.R
    local id = selected
    local it = D.items[id]
    local gold = IsGoldList(id)
    local officer = Lab.Officer()

    -- the answer buttons: two for a gold item, three for a roll
    for _, b in pairs(R.btns) do b:Hide(); b:ClearAllPoints() end
    local keys = gold and { "WANT", "NOWANT" } or { "MS", "OS", "PASS" }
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
    R.mineText:SetPoint("LEFT", prev, "RIGHT", 14, 0)
    R.mineText:SetPoint("RIGHT", -16, 0)

    R.lineTitle:ClearAllPoints()
    R.lineTitle:SetPoint("TOPLEFT", R.btns[keys[1]], "BOTTOMLEFT", 0, -20)
    R.lineTitle:SetText(gold and L["WHO MARKED IT, IN LIST ORDER"] or L["ROLLS"])
    R.rollList:SetShown(not gold)
    R.goldList:SetShown(gold)
    local list = gold and R.goldList or R.rollList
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
    P.Show()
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
    P.sub:SetText(L["A sample night, three bosses down: how loot night could look. Pick an item to see who's in line."])
    P.mode = UI.Segmented(p, { { "week1", L["Week 1: main spec over off spec"] }, { "stars", L["Star system"] } }, function(v)
        FT.state.mode = v
        P.Show()
    end, 24)
    P.mode:SetPoint("TOPRIGHT", -PAD, -PAD)
    local ml = UI.Text(p, 11, "dim", "RIGHT")
    ml:SetPoint("RIGHT", P.mode, "LEFT", -8, 0)
    ml:SetText(L["Rules"])
    BuildLeft(p)
    BuildRight(p)
    selected = D.tonight.bosses[1][2][1]
end

function P.Show()
    P.mode:SetValue(FT.state.mode)
    P.drops:SetItems(DropRows(), true)
    local R = P.R
    local id = selected
    local it, gold = Layout()
    R.icon:SetItem(id)
    R.name:SetText(FT.ItemText(id))
    R.slot:SetText(it.slot .. "  ·  " .. string.format(L["for %s"], D.roleName[it.role]))
    local kind = Stars() and it.star or nil
    R.star:SetStar(kind)
    R.starWord:SetText(kind and Lab.StarWord(kind) or FT.C("muted", L["ROLL"]))
    Lab.Glow(R.icon, kind)

    local role = D.roleName[it.role]
    if not Stars() then
        R.rule:SetText(L["Week 1: main spec beats off spec, then the highest roll."])
    elseif it.star == "GOLD" then
        R.rule:SetText(string.format(L["Gold: it goes to the highest raider on the %s list who wants it. They drop to the bottom."], role))
    elseif it.star == "SILVER" then
        R.rule:SetText(L["Silver: a roll, main spec first. Officers can give it to someone instead."])
    else
        R.rule:SetText(L["No star: main spec over off spec roll."])
    end

    -- your line
    if gold then
        local place = D.players[D.me].role == it.role and Lab.Place(D.me) or nil
        if place then
            R.mineText:SetText(string.format(L["You're #%d of %d on %s."], place, #D.lists[it.role], role))
        else
            R.mineText:SetText(string.format(L["Not your list: it goes down %s."], role))
        end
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

    if gold then
        R.goldList.list:SetEmptyText(L["Nobody has marked it yet. Raiders mark the gold items they're going for."])
        R.goldList.list:SetItems(Lab.GoldOrder(id))
    else
        local list = Lab.SortRolls(rolls[id])
        R.rollList.list:SetEmptyText(L["No rolls yet."])
        R.rollList.list:SetItems(list)
    end

    -- the foot: what taking it means (gold), or who it went to
    local who, how = Winner(id)
    if given[id] then
        UI.FitBits(R.foot, FT.C("up", L["Given to"]) .. " " .. FT.Name(who) .. FT.C("dim", "  ·  " .. how .. "  ·  " .. L["logged in History"]))
    elseif gold and D.players[D.me].role == it.role then
        R.foot.fitText = nil; R.foot:SetText(string.format(L["Taking it puts you at the bottom of %s."], role))
    elseif Lab.Officer() then
        R.foot.fitText = nil; R.foot:SetText("")
    else
        R.foot.fitText = nil; R.foot:SetText(who and (L["In line:"] .. " " .. FT.Name(who) .. FT.C("dim", "  ·  " .. how)) or "")
    end
    if Lab.Officer() then
        R.give:SetLabel(who and string.format(L["Give to %s"], who) or L["Nobody to give it to"])
        R.give:FitText(28)
        R.give:SetUsable(who ~= nil and not given[id])
        R.other:SetUsable(not given[id])
    end
end

function P.Dirty() if P.drops then P.drops:Refresh() end end
