-- GHCLabs (v1.11, the guild test): what officers need to see while everyone tries it.
--   Ready: per raider, spec locked, gear seen, raid enchants, GHCLabs up to date; a one-line count for officers and a
--   copy for Discord of who still needs what. Raiders see their own on Me.
--   Error reports: a GHCLabs error on any raider's game reaches the officers (each error once per session per
--   raider), so nobody has to screenshot BugSack.
-- (Kept for the TOC's spare slot: Logic20 holds new code so updates only ever need a /reload.)
local ADDON, FT = ...
local L, Comm, D = FT.L, FT.Comm, FT.Data

local Ready = {}
FT.Ready = Ready

-- the newest GHCLabs anyone in the guild has: its number, then its build (Update 2: numbers like 2, 2.1, 3)
function Ready.Newest()
    local NC = FT.Roster.NewerCopy
    local best, bestB = FT.VERSION ~= "dev" and FT.VERSION or nil, FT.BUILD or 0
    for _, r in pairs(FT.db and FT.db.roster or {}) do
        if type(r.ver) == "string" and r.ver ~= "dev" and (not best or NC(r.ver, r.build, best, bestB)) then best, bestB = r.ver, r.build or 0 end
    end
    return best, bestB
end

-- one raider: { addon, ver, current, spec, locked, gear (seen), ench, enchOf }
function Ready.Of(name)
    local me = name == (D.me or FT.Me())
    local r = FT.db and FT.db.roster and FT.db.roster[name]
    local out = {}
    out.addon = me or (r and r.how == "addon") or false
    out.ver = me and FT.VERSION or (r and r.ver)
    local newest, newestB = Ready.Newest()
    local build = me and FT.BUILD or (r and r.build)
    out.current = out.addon and (not newest or not out.ver or out.ver == "dev"
        or not FT.Roster.NewerCopy(newest, newestB, out.ver, build or newestB)) or false
    out.spec, out.locked = FT.Team.SpecOf(name)
    local g = FT.db and FT.db.gear and FT.db.gear[name]
    out.gear = g ~= nil and g.slots ~= nil and next(g.slots) ~= nil
    out.ench, out.enchOf = FT.Factors.EnchantCount(name)
    return out
end

-- everyone on a raid list (the core): the counts, and who's missing what
function Ready.Guild()
    local names, seen = {}, {}
    for _, role in ipairs(FT.Team.ROLES) do
        for _, n in ipairs(D.lists[role] or {}) do if not seen[n] then seen[n] = true; names[#names + 1] = n end end
    end
    table.sort(names)
    local out = { n = #names, addon = 0, current = 0, locked = 0, gear = 0, enchFull = 0,
        miss = { addon = {}, current = {}, locked = {}, gear = {}, ench = {} } }
    for _, n in ipairs(names) do
        local x = Ready.Of(n)
        if x.addon then out.addon = out.addon + 1 else table.insert(out.miss.addon, n) end
        if x.addon then
            if x.current then out.current = out.current + 1 else table.insert(out.miss.current, n) end
            if x.locked then out.locked = out.locked + 1 else table.insert(out.miss.locked, n) end
            if x.gear then out.gear = out.gear + 1 else table.insert(out.miss.gear, n) end
            if x.ench and x.enchOf and x.enchOf > 0 then
                if x.ench >= x.enchOf then out.enchFull = out.enchFull + 1
                else table.insert(out.miss.ench, string.format("%s (%s/%d)", n, (x.ench % 1 == 0) and tostring(x.ench) or string.format("%.1f", x.ench), x.enchOf)) end
            end
        end
    end
    return out
end

-- the line on Officer › People
function Ready.Line()
    local g = Ready.Guild()
    if g.n == 0 then return L["Nobody on the raid lists yet."] end
    return string.format(L["Raid lists: %d  ·  GHCLabs %d  ·  up to date %d  ·  spec locked %d  ·  gear seen %d  ·  fully enchanted %d"],
        g.n, g.addon, g.current, g.locked, g.gear, g.enchFull)
end

-- who still needs what, for Discord
function Ready.Discord()
    local g = Ready.Guild()
    local t = { "**" .. L["GHCLabs check"] .. "**  " .. Ready.Line() }
    local function Part(title, list)
        if #list > 0 then t[#t + 1] = "- " .. title .. ": " .. table.concat(list, ", ") end
    end
    Part(L["Install GHCLabs"], g.miss.addon)
    Part(L["Update GHCLabs in CurseForge"], g.miss.current)
    Part(L["Pick and lock your spec (Me, top right)"], g.miss.locked)
    Part(L["Log in with GHCLabs on so it sees your gear"], g.miss.gear)
    Part(L["Missing raid enchants (BiS, Enchants)"], g.miss.ench)
    if #t == 1 then t[#t + 1] = L["Everyone's ready."] end
    local errs = Ready.Errors()
    if #errs > 0 then
        t[#t + 1] = ""
        t[#t + 1] = "**" .. string.format(L["GHCLabs errors (%d)"], #errs) .. "**"
        t[#t + 1] = "```"
        for i, e in ipairs(errs) do
            if i > 8 then break end
            t[#t + 1] = string.format("%s x%d (%s, %s): %s", e.who, e.n or 1, e.ver or "?", date("%a %H:%M", e.t or 0), e.msg)
            if e.ctx and e.ctx ~= "" then t[#t + 1] = "  after: " .. e.ctx end
        end
        t[#t + 1] = "```"
    end
    local fbs = FT.Feedback and FT.Feedback.List() or {}
    if #fbs > 0 then
        t[#t + 1] = ""
        t[#t + 1] = "**" .. string.format(L["Feedback (%d)"], #fbs) .. "**"
        for i, f in ipairs(fbs) do
            if i > 15 then break end
            t[#t + 1] = string.format("- %s (%s, %s, %s): %s", f.who or "?", f.page or "?", f.ver or "?", date("%a %H:%M", f.t or 0), f.text or "")
        end
    end
    return table.concat(t, "\n")
end

-- your own line on Me: what's left for you, short (it sits in the Next raid card)
function Ready.MyLine()
    local x = Ready.Of(D.me or FT.Me())
    local YES, NO = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t", "|TInterface\\RaidFrame\\ReadyCheck-NotReady:12|t"
    local bits = {}
    bits[#bits + 1] = (x.locked and YES or NO) .. L["spec"]
    bits[#bits + 1] = (x.gear and YES or NO) .. L["gear"]
    if x.ench and x.enchOf and x.enchOf > 0 then
        local e = (x.ench % 1 == 0) and tostring(x.ench) or string.format("%.1f", x.ench)
        bits[#bits + 1] = (x.ench >= x.enchOf and YES or NO) .. string.format(L["%s/%d ench"], e, x.enchOf)
    end
    if not x.current then bits[#bits + 1] = NO .. L["update"] end
    return table.concat(bits, " ")
end

---------------------------------------------------------------------------
-- Error reports. Only GHCLabs's own errors, the first line and where, once per error per session.
--   "ER" version, message   (GUILD; officers' copies keep the last 40)
---------------------------------------------------------------------------
local sentErr, nSent = {}, 0
local function Short(m)
    m = tostring(m or ""):gsub("\n.*", ""):gsub("Interface[/\\]AddOns[/\\]", ""):gsub("[\t|]", " ")
    return m:sub(1, 200)
end
function Ready.Report(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) or not msg:find("GHCLabs", 1, true) then return end
    local m = Short(msg)
    if sentErr[m] or nSent >= 10 then return end
    sentErr[m], nSent = true, nSent + 1
    if FT.db then
        FT.db.myErrors = FT.db.myErrors or {}
        table.insert(FT.db.myErrors, { t = FT.Time(), msg = m, ver = FT.VERSION })
        while #FT.db.myErrors > 20 do table.remove(FT.db.myErrors, 1) end
    end
    -- (Update 2) what happened just before (newest first), so it can be fixed without a recording
    local ctx = table.concat(FT.RecentEvents and FT.RecentEvents(8) or {}, ">"):sub(1, 200)
    if FT.db then FT.db.myErrors[#FT.db.myErrors].ctx = ctx end
    if IsInGuild and IsInGuild() then Comm.Send(table.concat({ "ER", tostring(FT.VERSION), m, ctx }, "\t"), "GUILD") end
end
local function Keep(who, ver, m, ctx)
    if not FT.db then return end
    FT.db.errors = FT.db.errors or {}
    for _, e in ipairs(FT.db.errors) do
        if e.who == who and e.msg == m then e.n, e.t, e.ver = (e.n or 1) + 1, FT.Time(), ver; e.ctx = ctx or e.ctx return end
    end
    table.insert(FT.db.errors, { who = who, msg = m, ver = ver, t = FT.Time(), n = 1, ctx = ctx })
    while #FT.db.errors > 40 do table.remove(FT.db.errors, 1) end
    FT.Fire("FT_ERRORS")
end
Comm.On("ER", function(f, sender)
    if not FT.Officers.IsMe() or FT.Roster.Short(sender) == FT.Me() then return end
    Keep(FT.Roster.Short(sender), f[2], Short(f[3]), type(f[4]) == "string" and f[4]:gsub("[^%w_>]", ""):sub(1, 200) or nil)
end)
-- newest first; officers' copies (their own errors included)
function Ready.Errors()
    local out = {}
    for _, e in ipairs(FT.db and FT.db.errors or {}) do out[#out + 1] = e end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end
function Ready.ClearErrors() if FT.db then FT.db.errors = {} end FT.Fire("FT_ERRORS") end

-- listen without getting in the way: the game's (or BugSack's) handler still gets every error
if geterrorhandler and seterrorhandler then
    local ok, old = pcall(geterrorhandler)
    if ok and old then
        pcall(seterrorhandler, function(msg, ...)
            pcall(Ready.Report, msg)
            if FT.Officers and FT.Officers.IsMe and FT.db and pcall(FT.Officers.IsMe) and FT.Officers.IsMe() and type(msg) == "string" and msg:find("GHCLabs", 1, true) then
                pcall(Keep, FT.Me(), FT.VERSION, Short(msg))
            end
            return old(msg, ...)
        end)
    end
end
