-- GHCLabs: the loot window and the star editor.
--   The loot window: small, above the game's roll window, movable (it remembers where), no sound. A starred item
--   drops: officers see the advisor's pick big, why, who's next, and Approve / Change; raiders see the rule in
--   plain words and their own place. An item nobody has starred yet (officers): Gold / Silver / None right on it.
--   Several drops stack ("1 of 3"). It goes when the roll ends. Settings can switch it off.
--   The star editor: one item's star, its list and the classes it's for (pre-ticked), on one small panel.
local ADDON, FT = ...
local UI, L, D = FT.UI, FT.L, FT.Data
local Lab, LW, Classes, Star = FT.Lab, FT.LootWin, FT.Classes, FT.StarIt

-- (v1.10) compact: raiders said it covered too much of the screen. Narrower, smaller text, no footer, a thin bar
-- once you've rolled, and the officers' Why opens beside it instead of widening it
local W = 290
local W_SMALL, SIDE_W = 290, 400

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
    -- (5.4) the game's own loot style in every look: the roll frame's dark tooltip box and gold edge
    win = CreateFrame("Frame", "GHCLabsLoot", UIParent, BackdropTemplateMixin and "BackdropTemplate" or UI.EdgeTemplate())
    win:SetFrameStrata("HIGH")
    win:SetSize(W, 200)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos() end)
    win:SetScale((FT.S.scale or 1) * (tonumber(FT.S.lootSize) or 1))
    if not (FT.RollWing and FT.RollWing.GameSkin and FT.RollWing.GameSkin(win)) then UI.Skin(win, "popup", "bg1") end
    Place()
    -- the officers' Why, beside the window
    win.side = CreateFrame("Frame", nil, win, UI.EdgeTemplate())
    win.side:SetSize(SIDE_W, 200)
    UI.Skin(win.side, "popup", "bg1")
    win.side:Hide()

    win.x = UI.CloseButton(win, function()
        local e = LW.Shown()
        if not e then return end
        -- (Update 5) a roll with its answer on the game's frame: close only this window, the answer stays there
        if e.rollID and e.wing then e.opened = nil; win:Hide(); FT.Fire("FT_LOOTWIN") else LW.Remove(e) end
    end, 24)
    win.x:SetPoint("TOPRIGHT", -4, -4)
    -- (v1.9) whose window this is: other addons' popups look alike
    win.brand = UI.Text(win, 11, "accent")
    win.brand:SetPoint("TOPLEFT", 12, -12)
    win.brand:SetText("GHCLabs")
    win.prev = UI.Button(win, "<", 24, 22, "default", function() LW.Step(-1) end)
    win.prev:SetPoint("LEFT", win.brand, "RIGHT", 10, 0)
    win.next = UI.Button(win, ">", 24, 22, "default", function() LW.Step(1) end)
    win.page = UI.Text(win, 12, "muted")
    win.page:SetPoint("LEFT", win.prev, "RIGHT", 6, 0)
    win.next:SetPoint("LEFT", win.page, "RIGHT", 6, 0)
    win.tag = UI.Text(win, 11, "orange", "RIGHT")
    win.tag:SetPoint("RIGHT", win.x, "LEFT", -6, 0)

    win.icon = UI.Icon(win, 32)
    win.star = Lab.Star(win, 16)
    win.star:SetPoint("CENTER", win.icon, "TOPRIGHT", -2, -2)
    win.name = UI.Text(win, 14, "text")
    win.sub = UI.Text(win, 11, "muted")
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

    if UI.Parch() then
        -- (Update 4) Cozy classic: the call is a note on parchment, sealed in wax
        win.box = CreateFrame("Frame", nil, win)
        UI.Parchment(win.box, { edge = 5 })
        win.box.inked = true
        win.box.seal = UI.Seal(win.box, 34)
        if win.box.seal then win.box.seal:SetPoint("RIGHT", win.box, "RIGHT", -6, 0) end
        win.label = UI.Title(win.box, 11, "inkHead")
        win.label:SetShadowOffset(0, 0)
        win.big = UI.Ink(win.box, 15, "ink", nil, "bold")
        win.why = UI.Ink(win.box, 11, "inkSoft", nil, "italic")
        for _, fs in ipairs({ win.label, win.big, win.why }) do fs.inked = true end
    else
        win.box = UI.Panel(win, "bg2", "line")
        win.label = UI.Text(win.box, 11, "muted")
        win.big = UI.Title(win.box, 15, "text")
        win.why = UI.Text(win.box, 11, "muted")
    end

    win.nextLine = UI.Text(win, 11, "muted")
    win.btns = {}
    for i = 1, 3 do
        win.btns[i] = UI.Button(win, "", 100, 26, i == 1 and "primary" or "default")
    end
    -- (v1.9) Need / Greed / Pass: the game's roll, from here
    win.rolls = {}
    -- (Update 4) Cozy classic: the game's own dice, coin and X beside the words
    local ROLL_ICON = { need = "Interface\\Buttons\\UI-GroupLoot-Dice-Up", greed = "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
        pass = "Interface\\Buttons\\UI-GroupLoot-Pass-Up" }
    for i, what in ipairs({ "need", "greed", "pass" }) do
        win.rolls[i] = UI.Button(win, "", 100, 26, "default")
        win.rolls[i].what = what
        if UI.Parch() then
            local ic = win.rolls[i]:CreateTexture(nil, "ARTWORK")
            ic:SetTexture(ROLL_ICON[what])
            ic:SetSize(18, 18)
            ic:SetPoint("LEFT", 5, 0)
            win.rolls[i].icon = ic
        end
    end
    win.rolledLine = UI.Text(win, 11, "muted")
    win.mine = UI.Text(win, 12, "text")
    win.foot = UI.Text(win, 11, "dim")
    -- officers: why the advisor thinks so (click the pick, or Why), in the side panel
    if UI.Parch() then
        -- (Update 4) Cozy classic: Why is a sheet of parchment, its bars pen-hatched
        win.whyBox = CreateFrame("Frame", nil, win.side)
        UI.Parchment(win.whyBox)
        win.whyBox.inked = true
        win.whySum = UI.Ink(win.whyBox, 12, "ink")
        win.whySum.inked = true
    else
        win.whyBox = UI.Panel(win.side, "bg2", "line")
        win.whySum = UI.Text(win.whyBox, 12, "text")
    end
    win.whyRows = {}
    -- (v1.11) the breakdown as text for Discord: the answer to "why didn't I get it"
    win.whyCopy = UI.Button(win.whyBox, L["Copy for Discord"], nil, 22, "default", function()
        local e = LW.Shown()
        if e then Lab.ShowCopy(L["Why this call went how it did"], FT.Why.Discord(e), L["Copy it, then paste it in Discord."]) end
    end)
    win.whyCopy:FitText(20)
    -- (Update 4.1) the top three by default; Everyone shows the whole line
    win.whyAllBtn = UI.Button(win.whyBox, L["Everyone"], nil, 22, "default", function() win.whyAll = not win.whyAll; FT.LootWindow.Draw() end)
    win.whyAllBtn:FitText(20)
    win.whyNote = win.whyBox.inked and UI.Ink(win.whyBox, 11, "inkSoft", nil, "italic") or UI.Text(win.whyBox, 11, "dim")
    win.whyNote.inked = win.whyBox.inked
    -- (v1.11) Why for everyone after the call, also from the one-line view
    win.cWhy = UI.Button(win, L["Why?"], nil, 20, "default", function() win.whyOpen = true; if FT.TestLog then FT.TestLog.Use("why (one line)") end; FT.LootWindow.Draw() end)
    win.cWhy:FitText(16)
    win.cWhy:Hide()
    win.box:EnableMouse(true)
    win.box:SetScript("OnMouseUp", function()
        local e = LW.Shown()
        if e and Lab.StarOf(e.id) == "GOLD" and (Lab.Officer() or FT.LootWindow.Decided(e)) then
            win.whyOpen = not win.whyOpen
            if win.whyOpen and FT.TestLog then FT.TestLog.Use("why (click the window)") end
            FT.LootWindow.Draw()
        end
    end)
    win:Hide()
end

-- a text stacked under the last thing, wrapped to the window's width; returns its height
local function Stack(fs, text, y, x, w)
    fs:ClearAllPoints()
    if not text or text == "" then fs:SetText(""); fs:Hide() return 0 end
    fs:Show()
    fs:SetPoint("TOPLEFT", x or 12, -y)
    if fs.inked then text = UI.InkStr(text) end
    return UI.Wrap(fs, text, w or (W - 24)) or fs:GetHeight()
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
    local gap = 6
    local bw = math.floor((W - 24 - gap * (n - 1)) / n)
    for i = 1, n do
        local b = win.btns[i]
        b:SetWidth(bw)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 12 + (i - 1) * (bw + gap), -y)
    end
    return win.btns[1]:GetHeight()
end

-- (v1.9) Need / Greed / Pass under the box (once you've rolled: what you rolled). The one to press glows: Need
-- when it's yours, Pass when it's going to someone else.
local ROLL_WORD = { need = L["Need"], greed = L["Greed"], pass = L["Pass"] }
local function RollRow(e, kind, y)
    local show = e.rollID and not e.open and not e.rolled
    for _, b in ipairs(win.rolls) do b:SetShown(show and true or false) end
    win.rolledLine:SetText("")
    win.rolledLine:Hide()
    if not show then
        if e.rolled and e.rolled ~= true then
            return Stack(win.rolledLine, FT.C("muted", string.format(L["You rolled %s."], ROLL_WORD[e.rolled] or e.rolled)), y)
        end
        return 0
    end
    local v = (kind == "GOLD") and LW.RaiderView(e) or {}
    local me = D.me
    local mineNow = (v.state == "going" and v.who == me) or (v.state == "roll-off" and v.roll and (v.roll[1] == me or v.roll[2] == me))
    local othersNow = (v.state == "going" and v.who ~= me) or v.state == "roll-off" and not mineNow
    local gap = 6
    local bw = math.floor((W - 24 - gap * 2) / 3)
    for i, b in ipairs(win.rolls) do
        b:SetLabel(ROLL_WORD[b.what])
        b:SetWidth(bw)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 12 + (i - 1) * (bw + gap), -y)
        b.onClick = function() LW.Roll(e, b.what) end
        local usable = true
        if b.what == "need" then usable = e.canNeed ~= false end
        if b.what == "greed" then usable = e.canGreed ~= false end
        -- while the addon picks: only Pass (it's not called yet)
        if b.what ~= "pass" and v.state == "deciding" then usable = false end
        b:SetUsable(usable)
        b:SetActive((b.what == "need" and mineNow) or (b.what == "pass" and othersNow) or false)
    end
    -- Pass when it's yours (or before the call) gives it to the next one
    if e.declineOnPass then
        win.rolls[3]:SetTip(L["Pass"], LW.RaiderView(e).passCost and L["You don't want it: the addon gives it to the next one in line. It's a real upgrade for you, so your Waiting resets, as if you'd won it."]
            or L["You don't want it: the addon gives it to the next one in line. A small upgrade: your Waiting stays."])
    else
        win.rolls[3]:SetTip(nil)
    end
    return win.rolls[1]:GetHeight()
end

-- the six factors' colours, the same in every bar and the key
local FCOL = { upgrade = { 0.30, 0.65, 0.95 }, bis = { 0.62, 0.45, 0.95 }, wait = { 0.95, 0.75, 0.25 },
    parse = { 0.95, 0.45, 0.35 }, att = { 0.35, 0.80, 0.45 }, prep = { 0.40, 0.85, 0.85 }, geared = { 0.85, 0.55, 0.30 } }
local function Hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
-- (Update 4.1) a little square of the part's colour (the game's font has no "■": it drew a random shape)
local function Swatch(c)
    return string.format("|TInterface\\Buttons\\WHITE8X8:10:10:0:0:8:8:0:8:0:8:%d:%d:%d|t", c[1] * 255, c[2] * 255, c[3] * 255)
end

-- one candidate in the Why list: name and score, how it ended for them, a bar of their six parts, the grades
local function WhyRow(i)
    local r = win.whyRows[i]
    if r then return r end
    r = { segs = {} }
    local inked = win.whyBox.inked
    if inked then
        r.name = UI.Ink(win.whyBox, 13, "ink", nil, "bold")
        r.status = UI.Ink(win.whyBox, 12, "inkSoft", "RIGHT", "italic")
        r.detail = UI.Ink(win.whyBox, 11, "inkSoft")
        r.inked = true
    else
        r.name = UI.Text(win.whyBox, 13, "text")
        r.status = UI.Text(win.whyBox, 12, "muted", "RIGHT")
        r.detail = UI.Text(win.whyBox, 11, "muted")
    end
    r.track = win.whyBox:CreateTexture(nil, "ARTWORK")
    if inked then UI.SetTexColor(r.track, "ink", 0.12) else r.track:SetColorTexture(1, 1, 1, 0.06) end
    for k, c in pairs(FCOL) do
        local t = win.whyBox:CreateTexture(nil, "OVERLAY")
        -- on parchment: the same colours as ink, pen-hatched
        if inked then UI.Hatch(t, { c[1] * 0.62, c[2] * 0.62, c[3] * 0.62 }, 1) else t:SetColorTexture(c[1], c[2], c[3], 0.9) end
        r.segs[k] = t
    end
    -- (Update 4.1) one line each: the numbers behind it show on hover
    r.hit = CreateFrame("Button", nil, win.whyBox)
    r.hit:SetScript("OnEnter", function(self)
        local x = self.x
        if not x then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddDoubleLine(Lab.Who(x.who), x.total and tostring(x.total) or "", 1, 1, 1, 1, 0.82, 0)
        if x.status and x.status ~= "" then GameTooltip:AddLine(FT.C(x.color, x.status), 1, 1, 1) end
        if self.line and self.line ~= "" then GameTooltip:AddLine(self.line, 0.8, 0.8, 0.8, true) end
        GameTooltip:AddLine(L["Fixed math, not AI: the same numbers always give the same result."], 0.5, 0.5, 0.5, true)
        GameTooltip:Show()
    end)
    r.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.whyRows[i] = r
    return r
end
local function ShowRow(r, on)
    for _, k in ipairs({ "name", "status", "track" }) do r[k]:SetShown(on) end
    r.detail:Hide()
    r.hit:SetShown(on)
    for _, t in pairs(r.segs) do t:SetShown(on) end
end

-- the Why list beside the window: one plain line on top (who got it, by how much, the biggest difference), the key,
-- then every candidate: name and score, how it ended for them, a bar of their parts, and the points that add up to it.
-- (v1.11) the same for officers and raiders: raiders see it once the call is out. Points, not grades, so the numbers
-- on a row add up to its score.
local function DrawWhy(e, rank)
    local box = win.whyBox
    local call
    if not rank then rank, call = FT.Why.RankOf(e) end
    -- beside the window, on whichever side has room
    local side = win.side
    side:ClearAllPoints()
    local right = (win:GetRight() or 0) * win:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if right + SIDE_W + 20 > UIParent:GetWidth() then side:SetPoint("TOPRIGHT", win, "TOPLEFT", -6, 0)
    else side:SetPoint("TOPLEFT", win, "TOPRIGHT", 6, 0) end
    side:Show()
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", 8, -8)
    box:SetPoint("RIGHT", side, "RIGHT", -8, 0)
    box:Show()
    local w = SIDE_W - 40
    local by = 10
    if not rank then
        by = by + Stack(win.whySum, FT.C("accent", L["Why"]) .. "  " .. L["The breakdown comes from the raid lead's copy right after the call. Nothing yet: their addon may be out of date."], by, 12, w) + 6
        win.whyKey = win.whyKey or UI.Text(box, 11, "muted")
        win.whyKey:Hide()
        for i = 1, #win.whyRows do ShowRow(win.whyRows[i], false) end
        win.whyCopy:Hide(); win.whyNote:Hide(); win.whyAllBtn:Hide()
        box:SetHeight(by)
        side:SetHeight(by + 16)
        return by
    end
    local ex = FT.Advisor.Explain(e.id, rank)
    local head = FT.Why.Headline(rank, (call or FT.Calls.Find(e.id) or {}).who) or ex.summary
    if rank.chase then head = FT.C("orange", L["Chase item"]) .. "  ·  " .. head end
    by = by + Stack(win.whySum, FT.C("accent", L["Why"]) .. "  " .. head, by, 12, w) + 6
    -- the key: which colour is which part, and the most it can give
    if not win.whyKey then
        win.whyKey = box.inked and UI.Ink(box, 11, "inkSoft") or UI.Text(box, 11, "muted")
        win.whyKey.inked = box.inked
    end
    local key = {}
    local wts = rank.weights or (rank.chase and FT.Advisor.ChaseWeights()) or FT.Advisor.ScoreWeights()
    for _, k in ipairs(FT.Score.FACTORS) do
        if (wts[k] or 0) > 0 then key[#key + 1] = Swatch(FCOL[k]) .. " " .. L[FT.Score.NAMES[k]] end
    end
    win.whyKey:Show()
    by = by + Stack(win.whyKey, table.concat(key, "   "), by, 12, w) + 8
    -- (Update 4.1) one line each: name, a bar of the parts, the score. The top three, or Everyone. Hover a line for
    -- its numbers, how it ended for them and their notes.
    local shownN = win.whyAll and #ex.rows or math.min(3, #ex.rows)
    win.whyCount = #ex.rows
    local nameW = math.floor(w * 0.34)
    for i, x in ipairs(ex.rows) do
        local r = WhyRow(i)
        local on = i <= shownN
        ShowRow(r, on)
        -- the points that make the score (each part in its colour), then the notes: for the tooltip (and Discord)
        local bits = {}
        for _, n in ipairs(x.detail or {}) do if not tostring(n):find("%d") or tostring(n):find("%%") then bits[#bits + 1] = n end end
        local passed = x.who and FT.Factors.PassCount and FT.Factors.PassCount(x.who, 30) or 0
        if passed > 0 then
            bits[#bits + 1] = FT.C("gold", string.format(passed == 1 and L["passed 1 real upgrade (30 days)"] or L["passed %d real upgrades (30 days)"], passed))
        end
        local pts = {}
        if x.points then
            for _, k in ipairs(FT.Score.FACTORS) do
                if (wts[k] or 0) > 0 then
                    local v = x.points[k] or 0
                    pts[#pts + 1] = Hex(FCOL[k]) .. L[FT.Score.NAMES[k]] .. "|r " .. ((v == math.floor(v)) and tostring(math.floor(v)) or string.format("%.1f", v))
                end
            end
        end
        local line = table.concat(pts, "  ") .. (#bits > 0 and ((#pts > 0 and "  ·  " or "") .. table.concat(bits, "  ·  ")) or "")
        r.detail:SetText(line)
        r.hit.x, r.hit.line = x, line
        if on then
            local ink = r.inked and UI.InkStr or function(t) return t end
            local you = x.who == D.me and FT.C("up", " " .. L["(you)"]) or ""
            r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", 12, -by); r.name:SetWidth(nameW)
            UI.FitBits(r.name, ink(Lab.Who(x.who) .. you))
            -- the score where the status was; someone out of it reads dimmer
            r.status:ClearAllPoints(); r.status:SetPoint("TOPRIGHT", box, "TOPRIGHT", -12, -by); r.status:SetWidth(34)
            r.status:SetText(x.total and ink(FT.C(i == 1 and "accent" or "text", tostring(math.floor(x.total + 0.5)))) or "")
            local out = x.color == "dim" or x.color == "muted" or x.color == "down"
            r.name:SetAlpha(out and 0.6 or 1)
            local rowH = UI.Size(13)
            local barX, barW = 12 + nameW + 8, w - nameW - 8 - 40
            local barH = 8
            local by0 = by + math.floor((rowH - barH) / 2)
            r.track:ClearAllPoints(); r.track:SetPoint("TOPLEFT", barX, -by0); r.track:SetSize(barW, barH)
            local xoff = 0
            for _, k in ipairs(FT.Score.FACTORS) do
                local t = r.segs[k]
                local pv = x.points and x.points[k] or 0
                local sw = math.floor(barW * pv / 100 + 0.5)
                t:ClearAllPoints()
                if sw > 0 then t:SetPoint("TOPLEFT", barX + xoff, -by0); t:SetSize(sw, barH); t:Show() else t:Hide() end
                xoff = xoff + sw
            end
            if not x.points then r.track:Hide() end
            r.hit:ClearAllPoints(); r.hit:SetPoint("TOPLEFT", 8, -(by - 3)); r.hit:SetSize(w + 8, rowH + 6)
            by = by + rowH + 10
        end
    end
    for i = #ex.rows + 1, #win.whyRows do ShowRow(win.whyRows[i], false) end
    local more = #ex.rows - shownN
    local hint = L["Hover a line for its numbers."] .. (more > 0 and ("  " .. string.format(L["%d more in line."], more)) or "")
    by = by + Stack(win.whyNote, hint, by, 12, w) + 8
    win.whyAllBtn:SetShown(#ex.rows > 3)
    win.whyAllBtn:SetLabel(win.whyAll and L["Top three"] or L["Everyone"])
    win.whyAllBtn:FitText(20)
    win.whyCopy:ClearAllPoints(); win.whyCopy:SetPoint("TOPLEFT", 12, -by); win.whyCopy:Show()
    win.whyAllBtn:ClearAllPoints(); win.whyAllBtn:SetPoint("LEFT", win.whyCopy, "RIGHT", 8, 0)
    by = by + win.whyCopy:GetHeight() + 10
    box:SetHeight(by)
    side:SetHeight(by + 16)
    return by
end

local function Draw()
    local e, i, n = LW.Shown()
    -- (Update 5) the answer sits on the game's roll frame now: this window only when it's wanted
    if e and FT.RollWing and not FT.RollWing.WindowWanted(e) then
        local j = FT.RollWing.FirstWanted()
        if j then LW.current = j; e, i, n = LW.Shown() else e = nil end
    end
    if not e then if win then win:Hide() end return end
    if not win then Build() end
    local officer = Lab.Officer()
    -- (v1.11) raiders too, once the call is out
    local whyOpen = win.whyOpen and Lab.StarOf(e.id) == "GOLD" and not e.open and (officer or FT.LootWindow.Decided(e))
    W = W_SMALL
    win:SetWidth(W)
    win:SetScale((FT.S.scale or 1) * (tonumber(FT.S.lootSize) or 1))
    win.whyBox:Hide()
    win.side:SetShown(false)
    win.cWhy:Hide()
    win.prev:SetShown(n > 1)
    win.next:SetShown(n > 1)
    win.page:SetShown(n > 1)
    win.page:SetText(string.format(L["%d of %d"], i, n))
    win.prev:SetUsable(i > 1)
    win.next:SetUsable(i < n)
    win.brand:SetText((FT.Rec and FT.Rec.On()) and ("GHCLabs  |cffff3030REC|r") or "GHCLabs")
    win.tag:SetText(e.test and (n > 1 and L["TEST"] or L["TEST  ·  only you see this"]) or (e.practice and L["PRACTICE"] or ""))
    win.tag:ClearAllPoints(); win.tag:SetPoint("RIGHT", win.x, "LEFT", -6, 0)

    local y = 32
    win.icon:ClearAllPoints()
    win.icon:SetPoint("TOPLEFT", 12, -y)
    win.icon:SetItem(e.id)
    local kind, role = Lab.StarOf(e.id)
    win.star:SetStar(kind)
    Lab.Glow(win.icon, kind)
    local textX, textW = 52, W - 52 - 12
    win.name:ClearAllPoints()
    win.name:SetPoint("TOPLEFT", textX, -y)
    win.name:SetWidth(textW)
    UI.FitBits(win.name, e.link and FT.LinkText(e.link) or FT.ItemText(e.id))
    local sub
    if kind == "GOLD" then sub = FT.C("gold", L["In line"]) .. (FT.Share.Chase(e.id) and ("  ·  " .. FT.C("orange", L["Chase item"])) or "")
    else sub = L["Main spec roll"] end
    if e.group then sub = sub .. "  ·  " .. string.format(L["Group %d"], e.group) end
    -- (v1.10) rolled already (and no officer's Why open): one thin line, what you rolled and who it's going to
    -- (officers keep the full window on gold items: Change stays until the roll ends)
    local collapsed = e.rolled and e.rolled ~= true and not whyOpen and not e.open and not (officer and kind == "GOLD")
    if collapsed then
        local v = (kind == "GOLD") and LW.RaiderView(e) or {}
        local going = (v.state == "going" and v.who) and string.format(L["  ·  going to %s"], v.who) or ""
        sub = string.format(L["You rolled %s"], ({ need = L["Need"], greed = L["Greed"], pass = L["Pass"] })[e.rolled] or e.rolled) .. going
        if kind == "GOLD" and FT.LootWindow.Decided(e) then
            win.cWhy:ClearAllPoints(); win.cWhy:SetPoint("RIGHT", win.x, "LEFT", -4, 0); win.cWhy:Show()
            -- the PRACTICE / TEST tag moves left of it
            win.tag:ClearAllPoints(); win.tag:SetPoint("RIGHT", win.cWhy, "LEFT", -6, 0)
        end
    end
    local sh = Stack(win.sub, sub, y + UI.Size(14) + 4, textX, textW)
    y = y + math.max(32, UI.Size(14) + 4 + sh) + 10
    if collapsed then
        for _, f in ipairs({ win.box, win.nextLine, win.mine, win.foot, win.rolledLine }) do f:Hide() end
        for _, b in ipairs(win.btns) do b:Hide() end
        for _, b in ipairs(win.rolls) do b:Hide() end
        win:SetHeight(y + 2)
        win:Show()
        return
    end
    win.box:Show()

    -- the box: who it goes to. Officers: the advisor's call, the seconds left, and Change. Raiders: the result.
    local label, big, why, tint, nextLine, btns, mine
    local function Names(roll) return string.format(L["%s roll off"], table.concat(roll, " and ")) end
    if e.open then
        local v = LW.RaiderView(e)
        label, big, why, tint = L["Pug raid"], FT.SoftRes.Hard(e.id) and L["Hard reserve"] or L["Soft reserves"], v.line, "gold"
    elseif officer and kind == "GOLD" then
        local v = LW.OfficerView(e)
        e.declineOnPass = LW.RaiderView(e).canDecline and true or nil
        local roll = v.who and FT.Calls.RollOf(v.who) or (not v.who and v.roll)
        if v.who then
            label, tint = L["Done"], "up"
            big = roll and Names(roll) or Lab.Who(v.who)
            why = (v.how == "officer" and v.by) and string.format(L["Changed by %s."], v.by) or nil
            btns = { { whyOpen and L["Hide why"] or L["Why?"], function() win.whyOpen = not win.whyOpen; Draw() end },
                { L["Change"], function(self) FT.Pages.calls.PickMenu(self, e.id) end } }
        elseif v.pick then
            label = v.left and string.format(L["Too close: your pick  ·  %d s left in the roll"], v.left + FT.Calls.EARLY) or L["The score's call"]
            tint = "gold"
            big = roll and Names(roll) or Lab.Who(v.pick)
            why = v.why
            btns = { { whyOpen and L["Hide why"] or L["Why?"], function() win.whyOpen = not win.whyOpen; Draw() end },
                { L["Change"], function(self)
                if (e.practice or e.test) and not FT.Calls.Find(e.id) then FT.Calls.Open(e.id, e.link, true) end
                FT.Pages.calls.PickMenu(self, e.id)
            end } }
        else
            label, big, why = L["In line"], FT.C("muted", L["Nobody here it's for"]), L["Disenchant. Anyone can still roll."]
        end
    else
        local v = LW.RaiderView(e)
        if kind == "GOLD" then
            if v.state == "going" then label, big, tint = L["Going to"], Lab.Who(v.who), "up"
            elseif v.state == "roll-off" then label, big, tint = L["Roll-off"], Names(v.roll), "gold"
            elseif v.state == "deciding" then
                local left = math.max(0, (e.ends or FT.Time()) - FT.Time())
                label, big, tint = string.format(L["Roll ends in %d s"], left), L["Hold your roll"], "gold"
            elseif (v.state == "party" or v.state == "noofficer") and v.top and v.top[1] then
                label, big, tint = L["#1 by the score"], Lab.Who(v.top[1]), "gold"
                if v.top[1] == D.me then mine = FT.C("up", L["That's you."]) end
            elseif v.state == "noofficer" then label, big = L["No officer here"], L["Main spec roll"]
            else label, big = L["In line"], L["Main spec roll"] end
            -- (v1.10) everyone sees the top 3 with their scores, and what put #1 ahead of #2
            local t3 = LW.Top3 and LW.Top3(e)
            if t3 and #t3.rows > 0 then
                local bits = {}
                for k, r in ipairs(t3.rows) do bits[#bits + 1] = string.format("%d. %s %s", k, Lab.Who(r.who), FT.C("accent", tostring(r.total))) end
                nextLine = table.concat(bits, "   ") .. (t3.edge and ("\n" .. t3.edge) or "")
            elseif v.top and #v.top > 1 then
                local rest = {}
                for k = 2, #v.top do rest[#rest + 1] = Lab.Who(v.top[k]) end
                nextLine = string.format(L["Next: %s"], table.concat(rest, ", "))
            end
            e.declineOnPass = v.canDecline and true or nil
            -- (v1.11) once it's called: Why, the same breakdown officers see
            if v.state == "going" or v.state == "roll-off" or (v.state == "party" and e.practice) then
                btns = { { whyOpen and L["Hide why"] or L["Why?"], function() win.whyOpen = not win.whyOpen; if win.whyOpen and FT.TestLog then FT.TestLog.Use("why (raider)") end; Draw() end } }
            end
        else
            label, big = L["Main spec roll"], L["Roll for it"]
        end
        why, mine = v.line, mine or v.mine
    end
    win.box:ClearAllPoints()
    win.box:SetPoint("TOPLEFT", 12, -y)
    win.box:SetPoint("RIGHT", win, "RIGHT", -12, 0)
    local inked = win.box.inked
    if not inked then UI.SetTexColor(win.box.bg, tint or "bg2", tint and 0.14 or 1) end
    local by = 8
    local w = W - 24 - 20 - (inked and 34 or 0)
    by = by + Stack(win.label, label, by, 10, w) + 1
    by = by + Stack(win.big, big, by, 10, w) + 1
    if inked then UI.SetTextColor(win.label, tint == "up" and "inkUp" or "inkHead")
    else UI.SetTextColor(win.label, tint == "gold" and "gold" or (tint == "up" and "up" or "muted")) end
    by = by + Stack(win.why, why, by, 10, w) + 8
    -- room for the seal
    if inked then by = math.max(by, 44) end
    win.box:SetHeight(by)
    y = y + by + 8

    local h = Stack(win.nextLine, nextLine, y)
    if h > 0 then y = y + h + 6 end
    h = Buttons(btns, y)
    if h > 0 then y = y + h + 8 end
    h = RollRow(e, kind, y)
    if h > 0 then y = y + h + 8 end
    if whyOpen then
        DrawWhy(e, officer and LW.OfficerView(e).rank or nil)
    end
    h = Stack(win.mine, mine, y)
    if h > 0 then y = y + h + 8 end
    win.foot:Hide()
    win:SetHeight(y + 4)
    win:Show()
end
-- a gold call that's out: raiders may open Why
local function Decided(e)
    if not e then return false end
    local c = FT.Calls.Find(e.id)
    if c and c.status == "called" then return true end
    local v = LW.RaiderView(e)
    return v and (v.state == "going" or v.state == "roll-off" or (v.state == "party" and e.practice and true)) or false
end
FT.LootWindow = { Draw = Draw, Frame = function() return win end, Decided = Decided }

FT.On("FT_LOOTWIN", function() Draw() end)
FT.On("FT_VIEW_CHANGED", function() if win and win:IsShown() then Draw() end end)
-- the clock on a close call
C_Timer.NewTicker(1, function()
    if not (win and win:IsShown()) then return end
    local e = LW.Shown()
    local c = e and FT.Calls.Find(e.id)
    if c and c.status == "waiting" then Draw() return end
    -- raiders: the roll's clock while the addon picks
    if e and not Lab.Officer() and Lab.StarOf(e.id) == "GOLD" and not (c and c.status == "called") then Draw() end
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
    -- (v1.10) chase items: called with the chase recipe (performance counts for more)
    ed.chase = UI.Check(ed, L["Chase item: performance counts for more"], function(on) ed.state.chase = on end)
    ed.chase:SetTip(L["Chase item"], L["The ones everyone wants (a legendary's parts, the best trinkets). Scored with parses 30, attendance 15, upgrade 20, waiting 15, BiS 10, prep 10."])
    ed.save = UI.Button(ed, L["Save and share"], nil, 28, "primary", function()
        local s = ed.state
        local list, specs = {}, {}
        for c in pairs(s.classes or {}) do list[#list + 1] = c end
        for x in pairs(s.specs or {}) do specs[#specs + 1] = x end
        table.sort(specs)
        Star.Set(s.id, s.kind, s.kind == "GOLD" and s.role or nil, s.kind == "GOLD" and (#list > 0 and list or "") or nil, s.kind == "GOLD" and specs or nil)
        if FT.SoftRes and (s.hr or false) ~= FT.SoftRes.Hard(s.id) and D.live then FT.SoftRes.SetHard(s.id, s.hr) end
        if s.kind == "GOLD" and (s.chase or false) ~= FT.Share.Chase(s.id) then FT.Share.SetChase(s.id, s.chase) end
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
        ed.chase:ClearAllPoints()
        ed.chase:SetPoint("TOPLEFT", ed.hr, "BOTTOMLEFT", 0, -8)
        ed.chase:SetShown(gold)
        if ed.chase.SetChecked then ed.chase:SetChecked(s.chase and true or false) end
        local n = 0
        for _ in pairs(s.classes) do n = n + 1 end
        UI.FitBits(ed.hint, gold and (n == 0 and L["No class ticked: anyone on the list."] or string.format(L["%d classes"], n))
            or (s.kind == "SILVER" and L["A roll, main spec first."] or L["Main spec over off spec."]))
        local ts = tonumber(FT.S.textSize) or 0
        ed:SetHeight(gold and (UI.RowH(420) + 11 * ts + rows * (28 + 2 * ts)) or UI.RowH(220))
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
    ed.state = { id = id, kind = kind, role = role, classes = classes, specs = specs, hr = FT.SoftRes and FT.SoftRes.Hard(id), chase = FT.Share.Chase(id) }
    ed.onDone = onDone
    ed.icon:SetItem(id)
    ed.name:SetText(FT.ItemText(id))
    ed.Draw()
    ed:Show()
    ed:Raise()
end
