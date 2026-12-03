-- GHCLabs: (v1.10) Loot › Guild bank, for everyone (Extra/Logic17): an overview (gold, top donors, projects, the
-- BoEs the guild sells, what was spent), the whole ledger, what's in the bank, the projects, and for officers the
-- raid mats page that used to be Officer › Bank. Officers get the buttons; everyone else reads.
-- (The game only picks up new files in the TOC after a full restart; this file was kept empty for that.)
local ADDON, FT = ...
local UI, L, D = FT.UI, FT.L, FT.Data
local Lab, Bank, Mats = FT.Lab, FT.Bank, FT.Mats

local PAD = 14
local function TS() return tonumber(FT.S and FT.S.textSize) or 0 end
local function Gold(c)
    local g = math.floor((c or 0) / 10000)
    return (BreakUpLargeNumbers and BreakUpLargeNumbers(g) or tostring(g)) .. "g"
end
local function Officer() return Lab.Officer() end

local BK = {}
FT.Pages.bank = BK
local view = "overview"

---------------------------------------------------------------------------
-- Officers' dialogs
---------------------------------------------------------------------------
-- "Sulfuras for Kragg: 500g, 8x 17010, 2x Lava Core"
local function ParseProject(text)
    local name, rest = text:match("^%s*(.-)%s*:%s*(.*)$")
    if not name then name, rest = text, "" end
    local title, who = name:match("^(.-)%s+for%s+(.+)$")
    local p = { name = title or name, who = who and FT.Roster.Short(who) or nil, gold = 0, items = {} }
    for part in (rest .. ","):gmatch("%s*([^,]+),") do
        local g = part:match("^(%d+)%s*g%s*$")
        if g then p.gold = p.gold + tonumber(g) * 10000
        else
            local n, what = part:match("^(%d+)%s*x%s*(.+)$")
            n, what = tonumber(n) or 1, what or part
            local id = tonumber(what:match("item:(%d+)") or what:match("^%s*(%d+)%s*$"))
            if not id then
                local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
                local ok, x = pcall(f, (what:gsub("^%s+", ""):gsub("%s+$", "")))
                id = ok and tonumber(x) or nil
            end
            if id then p.items[id] = (p.items[id] or 0) + n end
        end
    end
    return p
end
function BK.NewProject()
    UI.Confirm({
        title = L["New guild project"],
        text = L["A name, who it's for, then what it needs, like:\nSulfuras for Kragg: 500g, 8x Sulfuron Ingot, 2x 17010\nItems by name (once you've seen them) or item number. Deposits of those, and gold, count from now on."],
        input = "",
        ok = L["Start it"],
        onOK = function(text)
            local p = ParseProject(text or "")
            if (p.name or "") == "" or (p.gold == 0 and not next(p.items)) then FT.Print(L["a project needs a name and something it needs (gold or items)."]) return end
            Bank.SaveProject(p)
            BK.Show()
        end,
    })
end
local function SoldDialog(sale)
    UI.Confirm({
        title = string.format(L["%s sold for"], FT.ItemText(sale.id)),
        text = L["How much gold it went for (after the auction house's cut)."],
        input = "",
        ok = L["Save"],
        onOK = function(text)
            local g = tonumber((text or ""):match("(%d+)"))
            if g then Bank.MarkSold(sale, g * 10000); BK.Show() end
        end,
    })
end
local function NoteDialog(e)
    UI.Confirm({
        title = L["What was it for?"],
        text = L["A few words everyone sees, like \"potions for Hyjal\"."],
        input = Bank.NoteOf(e) or "",
        ok = L["Save"],
        onOK = function(text) Bank.SetNote(e, text); BK.Show() end,
    })
end
local function BankerDialog()
    UI.Confirm({
        title = L["The guild's banker"],
        text = L["Who needs on BoEs the guild sells, and sells them. Empty: the officer running the raid."],
        input = (FT.db and FT.db.shared and FT.db.shared.bank and FT.db.shared.bank.banker) or "",
        ok = L["Save and share"],
        onOK = function(text) Bank.SetBanker((text or ""):gsub("^%s+", ""):gsub("%s+$", "")); BK.Show() end,
    })
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function What(e)
    local verb = ({ deposit = L["put in"], withdraw = L["took out"], move = L["moved"], repair = L["repaired with"], buyTab = L["bought a tab with"] })[e.kind] or e.kind or ""
    if e.id then
        local v = (e.value and e.value > 0) and FT.C("muted", "  (" .. Gold(e.value) .. ")") or ""
        return string.format("%s %s %d %s", FT.Name(e.who or "?"), verb, e.n or 1, FT.ItemText(e.id)) .. v, e.id
    end
    return string.format("%s %s %s", FT.Name(e.who or "?"), verb, Gold(e.gold)), nil
end
local function LedgerRow(e)
    local text, id = What(e)
    local note = Bank.NoteOf(e)
    local sub = date("%b %d", e.t or 0) .. ((note and note ~= "") and ("  ·  " .. FT.C("gold", note)) or "")
    local r = { text = text, sub = sub, id = id, entry = e }
    if Officer() and e.kind == "withdraw" then r.b1 = { L["Reason..."], function() NoteDialog(e) end } end
    return r
end
local function Rows()
    local out = {}
    local db = Bank.DB()
    if view == "overview" then
        local b = Bank.Get()
        out[#out + 1] = { head = L["Gold"] }
        if b then
            local then30
            for _, m in ipairs(db.bankMoney) do if m.t >= FT.Time() - 30 * 86400 then then30 = then30 or m end end
            local trend = then30 and then30.money and string.format(L["  ·  30 days ago %s"], Gold(then30.money)) or ""
            out[#out + 1] = { text = string.format(L["%s in the guild bank"], Gold(b.money)), sub = string.format(L["read %s by %s"], FT.AgoTime(b.ts), FT.Name(b.by or "?")) .. trend }
        else
            out[#out + 1] = { text = L["Not read yet"], sub = L["Open the guild bank once: your copy reads it for everyone."] }
        end
        out[#out + 1] = { head = L["Top donors, last 30 days"] }
        local donors = Bank.Donors(30)
        for i = 1, math.min(8, #donors) do
            local d = donors[i]
            local bits = {}
            if d.gold > 0 then bits[#bits + 1] = string.format(L["%s in gold"], Gold(d.gold)) end
            if d.items > 0 then bits[#bits + 1] = string.format(L["%d items worth %s"], d.items, Gold(d.value)) end
            out[#out + 1] = { text = i .. ". " .. FT.Name(d.who), sub = table.concat(bits, "  ·  "), right = Gold(d.total) }
        end
        if #donors == 0 then out[#out + 1] = { text = L["No deposits seen yet."], sub = L["They show here once someone's copy reads the bank's log."] } end
        local projects = Bank.Projects()
        if #projects > 0 then
            out[#out + 1] = { head = L["Projects"] }
            for _, p in ipairs(projects) do
                local pr = Bank.Progress(p)
                local givers = {}
                for i = 1, math.min(4, #pr.givers) do givers[#givers + 1] = FT.Name(pr.givers[i].who) end
                out[#out + 1] = { text = (p.name or "") .. (p.who and ("  ·  " .. string.format(L["for %s"], FT.Name(p.who))) or ""),
                    sub = (#givers > 0 and (L["Chipped in: "] .. table.concat(givers, ", ")) or L["Nobody's chipped in yet"]), right = math.floor(pr.share * 100 + 0.5) .. "%" }
            end
        end
        out[#out + 1] = { head = L["BoEs the guild sells"] }
        local sales = 0
        for i = #db.bankSales, math.max(1, #db.bankSales - 7), -1 do
            local s = db.bankSales[i]
            local state = s.state == "sold" and FT.C("up", string.format(L["sold for %s"], Gold(s.gold)))
                or (s.state == "banked" and FT.C("gold", L["in the bank, to sell"]) or string.format(L["with %s, to bank"], FT.Name(s.holder or "?")))
            local r = { text = FT.ItemText(s.id), id = s.id, sub = date("%b %d", s.t or 0) .. "  ·  " .. state }
            if Officer() and s.state ~= "sold" then r.b1 = { L["Sold..."], function() SoldDialog(s) end } end
            if Officer() and Bank.PolicyOf(s.id) == "guild" then r.b2 = { L["Give to raiders"], function() Bank.SetPolicy(s.id, "raid"); BK.Show() end } end
            out[#out + 1] = r
            sales = sales + 1
        end
        if sales == 0 then
            out[#out + 1] = { text = Bank.PolicyOf(nil) == "guild" and L["BoE drops: the guild sells them"] or L["BoE drops: they go to raiders"],
                sub = string.format(L["The banker (%s) needs on them, then sells them; they show here."], FT.Name(Bank.Banker() or "?")) }
        end
        local spent = 0
        for i = #db.bankLog, 1, -1 do
            local e = db.bankLog[i]
            if (e.t or 0) < FT.Time() - 30 * 86400 then break end
            if e.kind == "withdraw" then
                if spent == 0 then out[#out + 1] = { head = L["Taken out, last 30 days"] } end
                out[#out + 1] = LedgerRow(e)
                spent = spent + 1
                if spent >= 8 then break end
            end
        end
    elseif view == "ledger" then
        for i = #db.bankLog, math.max(1, #db.bankLog - 299), -1 do out[#out + 1] = LedgerRow(db.bankLog[i]) end
    elseif view == "items" then
        for _, r in ipairs(Bank.Rows()) do out[#out + 1] = { text = FT.ItemText(r.id), id = r.id, sub = r.tab or "", right = tostring(r.n) } end
    elseif view == "projects" then
        for _, p in ipairs(Bank.Projects(true)) do
            local pr = Bank.Progress(p)
            local need = {}
            if (p.gold or 0) > 0 then need[#need + 1] = Gold(pr.gold) .. " / " .. Gold(p.gold) end
            for id, n in pairs(p.items or {}) do need[#need + 1] = (pr.items[id] or 0) .. "/" .. n .. " " .. FT.ItemText(id) end
            local r = { text = (p.name or "") .. (p.who and ("  ·  " .. string.format(L["for %s"], FT.Name(p.who))) or "") .. (p.done and FT.C("muted", "  " .. L["(done)"]) or ""),
                sub = table.concat(need, "  ·  "), right = math.floor(pr.share * 100 + 0.5) .. "%" }
            if Officer() and not p.done then r.b1 = { L["Done"], function() p.done = FT.Time(); Bank.SaveProject(p); BK.Show() end } end
            out[#out + 1] = r
        end
    end
    return out
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
function BK.Build(p)
    BK.title = UI.Title(p, 20, "text")
    BK.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    BK.title:SetText(L["Guild bank"])
    BK.lead = UI.Text(p, 13, "muted")
    BK.lead:SetPoint("TOPLEFT", BK.title, "BOTTOMLEFT", 0, -8)
    BK.lead:SetPoint("RIGHT", -PAD, 0)
    BK.seg = UI.Segmented(p, { { "overview", L["Overview"] }, { "ledger", L["Ledger"] }, { "items", L["In the bank"] }, { "projects", L["Projects"] }, { "mats", L["Raid mats"] } },
        function(v) view = v; BK.Show() end, 26)
    BK.seg:SetPoint("TOPLEFT", BK.lead, "BOTTOMLEFT", -2, -10)
    -- the buttons on the right: export for everyone, the rest for officers
    BK.sheet = UI.Button(p, L["Spreadsheet"], nil, 24, "default", function() Lab.ShowCopy(L["The guild bank's ledger"], Bank.ExportCSV(), L["Copy it, then paste into Google Sheets or Excel."]) end)
    BK.sheet:FitText(24)
    BK.sheet:SetPoint("TOPRIGHT", -PAD, -PAD)
    BK.discord = UI.Button(p, L["For Discord"], nil, 24, "default", function() Lab.ShowCopy(L["The guild bank, for Discord"], Bank.ExportDiscord(), L["Copy it, then paste it in Discord."]) end)
    BK.discord:FitText(24)
    BK.discord:SetPoint("RIGHT", BK.sheet, "LEFT", -8, 0)
    BK.project = UI.Button(p, L["New project"], nil, 24, "default", function() BK.NewProject() end)
    BK.project:FitText(24)
    BK.project:SetPoint("RIGHT", BK.discord, "LEFT", -8, 0)
    BK.boe = UI.Button(p, "", nil, 24, "default", function()
        Bank.SetPolicy(nil, Bank.PolicyOf(nil) == "guild" and "raid" or "guild")
        BK.Show()
    end)
    BK.boe:SetPoint("RIGHT", BK.project, "LEFT", -8, 0)
    BK.banker = UI.Button(p, L["Banker..."], nil, 24, "default", function() BankerDialog() end)
    BK.banker:FitText(24)
    BK.banker:SetPoint("RIGHT", BK.boe, "LEFT", -8, 0)
    BK.list = UI.List(p, {
        rowHeight = UI.RowH(46) + 2 * TS(),
        setup = function(row)
            row.icon = UI.Icon(row, 28)
            row.icon:SetPoint("LEFT", 10, 0)
            row.b1 = UI.Button(row, "", nil, 26, "default")
            row.b1:SetPoint("RIGHT", -10, 0)
            row.b2 = UI.Button(row, "", nil, 26, "default")
            row.b2:SetPoint("RIGHT", row.b1, "LEFT", -6, 0)
            row.right = UI.Text(row, 14, "text", "RIGHT")
            row.right:SetPoint("RIGHT", -12, 0)
            row.right:SetWidth(UI.Size(14) * 5)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("TOPLEFT", 48, -6)
            row.sub = UI.Text(row, 12, "muted")
            row.sub:SetPoint("BOTTOMLEFT", 48, 6)
            row.head = UI.Text(row, 12, "accent")
            row.head:SetPoint("BOTTOMLEFT", 12, 6)
            row.head:SetPoint("RIGHT", -12, 0)
        end,
        update = function(row, r)
            local head = r.head ~= nil
            row.head:SetShown(head)
            row.text:SetShown(not head)
            row.sub:SetShown(not head)
            row.icon:SetShown(not head and r.id ~= nil)
            if head then
                row.head:SetText(string.upper(r.head))
                row.b1:Hide(); row.b2:Hide(); row.right:Hide()
                return
            end
            if r.id then row.icon:SetItem(r.id) end
            local left = r.id and 48 or 12
            row.text:SetPoint("TOPLEFT", left, -6)
            row.sub:SetPoint("BOTTOMLEFT", left, 6)
            row.b1:SetShown(r.b1 ~= nil)
            row.b2:SetShown(r.b2 ~= nil)
            if r.b1 then row.b1:SetLabel(r.b1[1]); row.b1:FitText(26); row.b1.onClick = r.b1[2] end
            if r.b2 then row.b2:SetLabel(r.b2[1]); row.b2:FitText(26); row.b2.onClick = r.b2[2] end
            row.right:SetShown(r.right ~= nil and not r.b1)
            if r.right then row.right:SetText(r.right) end
            local anchor = r.b2 and row.b2 or (r.b1 and row.b1) or (r.right and row.right) or nil
            for _, t in ipairs({ row.text, row.sub }) do t:SetPoint("RIGHT", anchor or row, anchor and "LEFT" or "RIGHT", -10, 0) end
            UI.FitBits(row.text, r.text or "")
            UI.FitBits(row.sub, r.sub or "")
        end,
        onEnter = function(row, r)
            if not r.id then return end
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetItemByID, GameTooltip, r.id)
            GameTooltip:Show()
        end,
    })
    BK.list:SetPoint("TOPLEFT", BK.seg, "BOTTOMLEFT", 0, -10)
    BK.list:SetPoint("BOTTOMRIGHT", -PAD, PAD)
end

local LEADS = {
    overview = L["Gold, donors, projects, BoE sales and spending. Every copy that opens the bank keeps its log (the game keeps only 25)."],
    ledger = L["Every deposit and withdrawal seen, newest first, items at what they're worth."],
    items = L["What's in the bank, from the last read."],
    projects = L["Goals the guild saves for: deposits of what one needs count toward it."],
    mats = L["Raid mats by who has them. Say where each kind goes; a trade or a bank deposit marks it given."],
}
function BK.Show()
    if not BK.list then return end
    if view == "mats" and not Officer() then view = "overview" end
    BK.seg:SetValue(view)
    -- raid mats: officers only (it's the last button, so hiding it leaves no gap)
    for _, b in ipairs(BK.seg.buttons or {}) do if b.value == "mats" then b:SetShown(Officer()) end end
    BK.lead:SetText(LEADS[view] or "")
    local off = Officer()
    BK.project:SetShown(off)
    BK.boe:SetShown(off)
    BK.banker:SetShown(off)
    BK.boe:SetLabel(Bank.PolicyOf(nil) == "guild" and L["BoEs: guild sells"] or L["BoEs: to raiders"])
    BK.boe:FitText(24)
    if view == "mats" then
        -- the raid mats list, as Officer › Bank had it
        local rows = {}
        for _, r in ipairs(Mats.Rows()) do
            local state = r.owed > 0 and FT.C("gold", string.format(L["still has %d"], r.owed)) or FT.C("up", L["all handed over"])
            local x = { text = FT.Name(r.who) .. "  ·  " .. r.n .. " " .. FT.ItemText(r.id), id = r.id,
                sub = L["Goes to"] .. " " .. Mats.ToText(r.to) .. "  ·  " .. state .. "  ·  " .. FT.AgoTime(r.last) }
            if r.owed > 0 then x.b1 = { L["Given"], function() Mats.MarkGiven(r.who, r.id); BK.Show() end } end
            x.b2 = { L["Goes to..."], function()
                UI.Confirm({
                    title = string.format(L["Where %s goes"], FT.ItemText(r.id)),
                    text = L["A crafter's name, or bank for the guild bank. Every raider holding it sees it on their profile."],
                    input = Mats.Where(r.id) or "",
                    ok = L["Save and share"],
                    onOK = function(text)
                        text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
                        if text:lower() == "bank" or text:lower() == "guild bank" then text = "bank" end
                        Mats.SetTo(r.id, text)
                        BK.Show()
                    end,
                })
            end }
            if not x.b1 then x.b1, x.b2 = x.b2, nil end
            rows[#rows + 1] = x
        end
        BK.list:SetEmptyText(L["No raid mats looted yet."])
        BK.list:SetItems(rows, true)
        return
    end
    BK.list:SetEmptyText(view == "projects" and L["No projects yet. Officers start one with New project."] or L["Nothing to show yet: open the guild bank once."])
    BK.list:SetItems(Rows(), true)
end
FT.On("FT_BANK_CHANGED", function() if BK.list and BK.list:IsVisible() then BK.Show() end end)
FT.On("FT_MATS_CHANGED", function() if BK.list and BK.list:IsVisible() then BK.Show() end end)
