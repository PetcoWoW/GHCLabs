-- GHCLabs: Raid-Helper's sign-ups into the roster, and the launch reset (v1.8).
--   Raid-Helper: an officer pastes an event's data (the page at raid-helper.xyz/api/v4/events/<id>). Each sign-up's
--   Discord account is matched to a character once (a saved link, the same name, or the officer's pick) and the
--   links are shared with the other officers. The sign-ups become that raid's roster: officers, tanks and healers
--   spread out, the rest by standing, whoever doesn't fit (or Raid-Helper benched) on the bench. Saving it shares
--   it, the raid's start shows in everyone's own time, and guild chat gets one line.
--   Launch reset: a guild leader wipes loot history, waits, passes, bonuses and test drops on every copy (copies
--   that were offline get it when they log in). Specs, rosters, officers, stars, wishlists and settings stay.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Share = FT.Team, FT.Share
local R = FT.RaidRoster

local RH = {}
FT.RaidHelper = RH

local function Me() return FT.Me() end
local function Short(n) return FT.Roster.Short(n) end
local function Shared() return FT.db and FT.db.shared end
local function Bump(ts)
    local s = Shared()
    if s and ts > (s.stamp or 0) then s.stamp = ts end
end

---------------------------------------------------------------------------
-- JSON, as much as Raid-Helper's page needs (objects, arrays, strings with escapes, numbers, true/false/null)
---------------------------------------------------------------------------
local function UTF8(cp)
    if cp < 0x80 then return string.char(cp) end
    if cp < 0x800 then return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40) end
    if cp < 0x10000 then
        return string.char(0xE0 + math.floor(cp / 0x1000), 0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
    end
    return string.char(0xF0 + math.floor(cp / 0x40000), 0x80 + math.floor(cp / 0x1000) % 0x40,
        0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
end
local ESC = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

function RH.Decode(s)
    local pos = 1
    local function WS() pos = s:find("[^ \t\r\n]", pos) or (#s + 1) end
    local function Str()
        pos = pos + 1
        local out, n = {}, 0
        while true do
            local a = s:find('["\\]', pos)
            if not a then error("unterminated string") end
            n = n + 1
            out[n] = s:sub(pos, a - 1)
            if s:sub(a, a) == '"' then pos = a + 1 break end
            local c = s:sub(a + 1, a + 1)
            if c == "u" then
                local cp = tonumber(s:sub(a + 2, a + 5), 16) or 63
                local nx = a + 6
                if cp >= 0xD800 and cp <= 0xDBFF and s:sub(nx, nx + 1) == "\\u" then
                    local lo = tonumber(s:sub(nx + 2, nx + 5), 16)
                    if lo and lo >= 0xDC00 and lo <= 0xDFFF then cp = 0x10000 + (cp - 0xD800) * 0x400 + (lo - 0xDC00); nx = nx + 6 end
                end
                n = n + 1
                out[n] = UTF8(cp)
                pos = nx
            else
                n = n + 1
                out[n] = ESC[c] or c
                pos = a + 2
            end
        end
        return table.concat(out)
    end
    local Val
    function Val()
        WS()
        local c = s:sub(pos, pos)
        if c == "{" then
            pos = pos + 1
            local t = {}
            WS()
            if s:sub(pos, pos) == "}" then pos = pos + 1 return t end
            while true do
                WS()
                if s:sub(pos, pos) ~= '"' then error("expected a key at " .. pos) end
                local k = Str()
                WS()
                if s:sub(pos, pos) ~= ":" then error("expected : at " .. pos) end
                pos = pos + 1
                t[k] = Val()
                WS()
                local d = s:sub(pos, pos)
                pos = pos + 1
                if d == "}" then return t end
                if d ~= "," then error("expected , at " .. pos) end
            end
        elseif c == "[" then
            pos = pos + 1
            local t, i = {}, 0
            WS()
            if s:sub(pos, pos) == "]" then pos = pos + 1 return t end
            while true do
                i = i + 1
                t[i] = Val()
                WS()
                local d = s:sub(pos, pos)
                pos = pos + 1
                if d == "]" then return t end
                if d ~= "," then error("expected , at " .. pos) end
            end
        elseif c == '"' then
            return Str()
        elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4 return true
        elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5 return false
        elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4 return nil
        end
        local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
        if num and #num > 0 then pos = pos + #num return tonumber(num) end
        error("unexpected " .. c .. " at " .. pos)
    end
    local ok, v = pcall(Val)
    if ok then return v end
    return nil, v
end

---------------------------------------------------------------------------
-- Names: Discord's and the game's folded to plain lowercase letters (accents, fancy Unicode letters, symbols and
-- digits away), so "Niksy ⋆˙⟡" is niksy and "𝕽𝖎o" is rio
---------------------------------------------------------------------------
local LATIN = {}
local function Span(a, b, ch) for cp = a, b do LATIN[cp] = ch end end
Span(0xC0, 0xC5, "a"); LATIN[0xC6] = "ae"; LATIN[0xC7] = "c"; Span(0xC8, 0xCB, "e"); Span(0xCC, 0xCF, "i")
LATIN[0xD0] = "d"; LATIN[0xD1] = "n"; Span(0xD2, 0xD6, "o"); LATIN[0xD8] = "o"; Span(0xD9, 0xDC, "u"); LATIN[0xDD] = "y"
LATIN[0xDE] = "th"; LATIN[0xDF] = "ss"
for cp = 0xE0, 0xFE do if LATIN[cp - 0x20] then LATIN[cp] = LATIN[cp - 0x20] end end
LATIN[0xFF] = "y"
-- the math letters' gaps (they sit among the letterlike symbols)
local LETTERLIKE = { [0x210E] = "h", [0x212C] = "b", [0x2130] = "e", [0x2131] = "f", [0x210B] = "h", [0x2110] = "i",
    [0x2112] = "l", [0x2133] = "m", [0x211B] = "r", [0x212F] = "e", [0x210A] = "g", [0x2134] = "o", [0x212D] = "c",
    [0x210C] = "h", [0x2111] = "i", [0x211C] = "r", [0x2128] = "z", [0x2102] = "c", [0x210D] = "h", [0x2115] = "n",
    [0x2119] = "p", [0x211A] = "q", [0x211D] = "r", [0x2124] = "z" }

function RH.Fold(s)
    s = tostring(s or "")
    local out, i, n = {}, 1, #s
    while i <= n do
        local c = s:byte(i)
        local cp, len
        if c < 0x80 then cp, len = c, 1
        elseif c >= 0xF0 then
            cp = (c % 0x08) * 0x40000 + ((s:byte(i + 1) or 0) % 0x40) * 0x1000 + ((s:byte(i + 2) or 0) % 0x40) * 0x40 + (s:byte(i + 3) or 0) % 0x40
            len = 4
        elseif c >= 0xE0 then
            cp = (c % 0x10) * 0x1000 + ((s:byte(i + 1) or 0) % 0x40) * 0x40 + (s:byte(i + 2) or 0) % 0x40
            len = 3
        elseif c >= 0xC0 then
            cp = (c % 0x20) * 0x40 + (s:byte(i + 1) or 0) % 0x40
            len = 2
        else cp, len = 0, 1 end
        i = i + len
        local ch
        if cp >= 65 and cp <= 90 then ch = string.char(cp + 32)
        elseif cp >= 97 and cp <= 122 then ch = string.char(cp)
        elseif cp >= 0xC0 and cp <= 0xFF then ch = LATIN[cp]
        elseif cp >= 0x1D400 and cp <= 0x1D6A3 then
            local k = (cp - 0x1D400) % 52
            ch = string.char(k < 26 and (97 + k) or (97 + k - 26))
        elseif cp >= 0xFF21 and cp <= 0xFF3A then ch = string.char(cp - 0xFF21 + 97)
        elseif cp >= 0xFF41 and cp <= 0xFF5A then ch = string.char(cp - 0xFF41 + 97)
        else ch = LETTERLIKE[cp] end
        if ch then out[#out + 1] = ch end
    end
    return table.concat(out)
end

---------------------------------------------------------------------------
-- A sign-up's class and spec. Raid-Helper files tanks under "Tank" and adds a 1 where two classes share a spec's
-- name: Tank Protection is a warrior, Protection1 a paladin; Holy1 a paladin, Restoration1 a shaman.
---------------------------------------------------------------------------
local RH_CLASS = { Warrior = "WARRIOR", Paladin = "PALADIN", Hunter = "HUNTER", Rogue = "ROGUE", Priest = "PRIEST",
    Shaman = "SHAMAN", Mage = "MAGE", Warlock = "WARLOCK", Druid = "DRUID" }
local STATUS = { Absence = "absent", Bench = "bench", Late = "late", Tentative = "tentative" }
local SPEC_FIX = { beastmastery = "beast-mastery", ["beast mastery"] = "beast-mastery", guardian = "feral-tank",
    bear = "feral-tank", cat = "feral-dps", retri = "retribution", ret = "retribution", resto = "restoration", disc = "discipline",
    destro = "destruction", demo = "demonology", affli = "affliction", enh = "enhancement", ele = "elemental", prot = "protection",
    smite = "holy" }
local function HasSlug(slug)
    for _, s in ipairs(FT.BiSData and FT.BiSData.specs or {}) do if s[1] == slug then return true end end
    return false
end

function RH.ClassSpec(className, specName, roleName)
    className, specName, roleName = tostring(className or ""), tostring(specName or ""), tostring(roleName or "")
    local base, one = specName:match("^(.-)(%d*)$")
    base = (base or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local class = RH_CLASS[className]
    if className == "Tank" then
        if base == "Protection" then class = (one ~= "") and "PALADIN" or "WARRIOR"
        elseif base == "Guardian" or base == "Feral" or base == "Bear" then class = "DRUID"
        elseif RH_CLASS[base] then class = RH_CLASS[base] end
    end
    if not class then return nil, nil end
    local word = base:lower()
    word = SPEC_FIX[word] or word:gsub("%s+", "-")
    local slug
    if class == "DRUID" and word == "feral" then
        slug = (roleName == "Tanks" or className == "Tank") and "feral-tank-druid" or "feral-dps-druid"
    elseif class == "HUNTER" and word == "survival" then
        slug = "survival-hunter" -- (Update 14) weave only, whatever Raid-Helper's role
    else
        slug = word .. "-" .. class:lower()
    end
    if not HasSlug(slug) then slug = FT.PREP.classSpec[class] end
    return class, slug
end

---------------------------------------------------------------------------
-- Reading a paste: the event, or (a link pasted) the event's id
---------------------------------------------------------------------------
-- the page to open for an event's data
function RH.DataLink(id) return "https://raid-helper.xyz/api/v4/events/" .. tostring(id) end

-- returns ev, or nil and why ("link" with the id, "empty", "notjson", "nosignups")
function RH.Parse(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil, "empty" end
    if not text:find("{", 1, true) then
        local id = text:match("raid%-helper%.%a+/[%a/]-(%d%d%d%d%d%d%d+)") or text:match("^(%d%d%d%d%d%d%d+)$")
        if id then return nil, "link", id end
        return nil, "notjson"
    end
    local at = text:find("{", 1, true)
    local data = RH.Decode(text:sub(at))
    if type(data) ~= "table" then return nil, "notjson" end
    local list = data.signUps or data.signups or (data.event and data.event.signUps)
    if type(list) ~= "table" then return nil, "nosignups" end
    local ev = { id = tostring(data.id or ""), title = data.displayTitle or data.title, start = tonumber(data.startTime), signups = {} }
    local seen = {}
    for _, s in ipairs(list) do
        if type(s) == "table" and s.name then
            local uid = tostring(s.userId or s.id or s.name)
            local status = STATUS[s.className or ""] or "in"
            if s.status == "bench" then status = "bench" end
            if not seen[uid] and status ~= "absent" then
                seen[uid] = true
                local class, slug = RH.ClassSpec(s.className, s.specName, s.roleName)
                ev.signups[#ev.signups + 1] = { uid = uid, name = tostring(s.name), class = class, slug = slug,
                    status = status, pos = tonumber(s.position) or 999, note = s.note }
            end
        end
    end
    table.sort(ev.signups, function(a, b) return a.pos < b.pos end)
    if #ev.signups == 0 then return nil, "nosignups" end
    return ev
end

---------------------------------------------------------------------------
-- Who's who: shared.dlinks[discord id] = { ts, n = character }. Officers share them (DL uid:name:ts,...)
---------------------------------------------------------------------------
local function Links()
    local s = Shared()
    if not s then return {} end
    s.dlinks = type(s.dlinks) == "table" and s.dlinks or {}
    return s.dlinks
end
RH.Links = Links

local function SendLinks(items, channel, target)
    local cur, len = {}, 0
    local function Flush()
        if #cur > 0 then Comm.Send("DL\t" .. table.concat(cur, ","), channel, target) end
        cur, len = {}, 0
    end
    for _, it in ipairs(items) do
        if len + #it + 1 > 200 then Flush() end
        cur[#cur + 1] = it
        len = len + #it + 1
    end
    Flush()
end

function RH.SetLinks(pairsList)
    if not FT.Officers.IsMe() and D.live then return false end
    local L2, items = Links(), {}
    local ts = FT.Time()
    for _, p in ipairs(pairsList) do
        local cur = L2[p[1]]
        if not (cur and cur.n == p[2]) then
            L2[p[1]] = { ts = ts, n = p[2] }
            items[#items + 1] = p[1] .. ":" .. p[2] .. ":" .. ts
        end
    end
    if #items > 0 then Bump(ts); SendLinks(items, "GUILD") end
    return true
end

Comm.On("DL", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local L2 = Links()
    for uid, name, ts in (f[2] or ""):gmatch("(%d+):([^:,]+):(%d+)") do
        ts = tonumber(ts)
        local cur = L2[uid]
        if not cur or (cur.ts or 0) < ts then L2[uid] = { ts = ts, n = name }; Bump(ts) end
    end
end)

---------------------------------------------------------------------------
-- The guild's characters to match against: the game's guild roster, else the people the addon knows
---------------------------------------------------------------------------
local WORD_CLASS = {}
for w, c in pairs(RH_CLASS) do WORD_CLASS[w] = c; WORD_CLASS[w:upper()] = c end
if LOCALIZED_CLASS_NAMES_MALE then for c, w in pairs(LOCALIZED_CLASS_NAMES_MALE) do WORD_CLASS[w] = c end end

function RH.Guild()
    local out, seen = {}, {}
    local function Add(name, class)
        if type(name) ~= "string" or name == "" or seen[name] then return end
        seen[name] = true
        out[#out + 1] = { name = name, class = class, fold = RH.Fold(name) }
    end
    if GetNumGuildMembers and GetGuildRosterInfo then
        for i = 1, GetNumGuildMembers() or 0 do
            local ok, name, _, _, _, cname, _, _, _, _, _, ctok = pcall(GetGuildRosterInfo, i)
            if ok and type(name) == "string" then
                local class = (type(ctok) == "string" and RH_CLASS[ctok:sub(1, 1) .. ctok:sub(2):lower()] and ctok) or WORD_CLASS[cname or ""]
                Add(Short(name), class)
            end
        end
    end
    for name, p in pairs(D.players or {}) do Add(name, p.class) end
    for name, r in pairs(FT.db and FT.db.roster or {}) do Add(name, r.class) end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- each sign-up's character: { s = sign-up, pick = name, how = "link" | "name" | "guess" | nil }
function RH.Match(ev, guild)
    guild = guild or RH.Guild()
    local L2 = Links()
    local rows, taken = {}, {}
    local byName = {}
    for _, g in ipairs(guild) do byName[g.name] = g end
    for i, s in ipairs(ev.signups) do
        rows[i] = { s = s }
        local l = L2[s.uid]
        if l and l.n and not taken[l.n] then rows[i].pick, rows[i].how = l.n, "link"; taken[l.n] = true end
    end
    -- the same name (same class first)
    for _, row in ipairs(rows) do
        if not row.pick then
            local f = RH.Fold(row.s.name)
            local best
            for _, g in ipairs(guild) do
                if not taken[g.name] and f ~= "" and g.fold == f and (not best or (g.class == row.s.class and best.class ~= row.s.class)) then best = g end
            end
            if best then row.pick, row.how = best.name, "name"; taken[best.name] = true end
        end
    end
    -- a likely one: the same class, one name the start of the other (3 letters at least) or inside it (4)
    for _, row in ipairs(rows) do
        if not row.pick then
            local f = RH.Fold(row.s.name)
            local found, n = nil, 0
            if #f >= 3 then
                for _, g in ipairs(guild) do
                    if not taken[g.name] and (not row.s.class or g.class == row.s.class) and #g.fold >= 3 then
                        local a, b = f, g.fold
                        local hit = a:sub(1, #b) == b or b:sub(1, #a) == a
                            or (#a >= 4 and b:find(a, 1, true)) or (#b >= 4 and a:find(b, 1, true))
                        if hit then found, n = g, n + 1 end
                    end
                end
            end
            if n == 1 then row.pick, row.how = found.name, "guess"; taken[found.name] = true end
        end
    end
    return rows
end

-- the choices for a row: leave out, then the same class (all of the guild when Raid-Helper didn't say)
function RH.Options(row, guild)
    local opts = { { "", L["Leave out (not in the guild)"] } }
    local n = 0
    for _, g in ipairs(guild) do
        if (not row.s.class or g.class == row.s.class) and n < 40 then
            n = n + 1
            opts[#opts + 1] = { g.name, FT.Name(g.name, g.class) }
        end
    end
    if row.pick then
        local there = false
        for _, o in ipairs(opts) do if o[1] == row.pick then there = true end end
        if not there then opts[#opts + 1] = { row.pick, FT.Name(row.pick) } end
    end
    return opts
end

---------------------------------------------------------------------------
-- The raid's start, from the event (shared.event = { ts, start, key, id }); it shows wherever the next raid does
---------------------------------------------------------------------------
local function EventDB() local s = Shared() return s and s.event end
function RH.Event() return EventDB() end

local function SendEvent(channel, target)
    local e = EventDB()
    if not e then return end
    Comm.Send(table.concat({ "EV", tostring(e.ts), tostring(e.start or 0), e.key or "", e.id or "" }, "\t"), channel, target)
end

function RH.SetEvent(start, key, id)
    if not (start and key) then return false end
    local s = Shared()
    if not s then return false end
    local cur = s.event
    local ts = math.max(FT.Time(), (cur and cur.ts or 0) + 1)
    s.event = { ts = ts, start = start, key = key, id = id, by = Me() }
    Bump(ts)
    if D.live then SendEvent("GUILD") end
    FT.Fire("FT_SHARED_CHANGED", "schedule")
    return true
end

Comm.On("EV", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, start = tonumber(f[2]), tonumber(f[3])
    if not (ts and start) then return end
    local s = Shared()
    local cur = s and s.event
    if not s or (cur and cur.ts >= ts) then return end
    s.event = { ts = ts, start = start, key = f[4] ~= "" and f[4] or nil, id = f[5] ~= "" and f[5] or nil, by = Short(sender) }
    Bump(ts)
    FT.Fire("FT_SHARED_CHANGED", "schedule")
end)

-- the next raid: the pasted event when it comes before the weekly times (or there are none)
local nextRaid = Share.NextRaid
function Share.NextRaid()
    local t, raid, size = nextRaid()
    local e = EventDB()
    local info = e and e.key and FT.Sample.raidInfo[e.key]
    if e and e.start and info and e.start > FT.Time() - (Share.RaidHours() + 1) * 3600 and (not t or e.start <= t) then
        return e.start, info.name, info.size
    end
    return t, raid, size
end

---------------------------------------------------------------------------
-- Building the roster from the matched sign-ups
---------------------------------------------------------------------------
-- rows: RH.Match's, with any picks the officer changed. Returns { placed = n, bench = { names }, out = { discord
-- names left out } } or nil
function RH.Apply(ev, rows, key)
    key = key or R.Key()
    if D.live and not FT.Officers.IsMe() then return nil end
    local pool, bench, out, links, used = {}, {}, {}, {}, {}
    local hints = {}
    for _, row in ipairs(rows) do
        local name = row.pick
        if name and name ~= "" and not used[name] then
            used[name] = true
            links[#links + 1] = { row.s.uid, name }
            hints[name] = { class = row.s.class, slug = row.s.slug }
            if row.s.status == "bench" then bench[#bench + 1] = name else pool[#pool + 1] = name end
        else
            out[#out + 1] = row.s.name
        end
    end
    RH.SetLinks(links)
    R.hints = hints
    local g = R.Suggest(key, pool)
    R.hints = nil
    local specs = {}
    for name, h in pairs(hints) do
        local own = Team.SpecOf(name)
        if not own and h.slug then specs[name] = h.slug end
    end
    for _, n in ipairs(bench) do g[n] = 0 end
    local benched = {}
    for n, x in pairs(g) do if x == 0 then benched[#benched + 1] = n end end
    table.sort(benched)
    R.SaveCells(g, key, specs)
    if ev.start then RH.SetEvent(ev.start, key, ev.id) end
    RH.Announce(ev, key)
    return { placed = #pool + #bench - #benched, bench = benched, out = out }
end

-- one guild line a week's event (a second paste of the same event stays quiet)
function RH.Announce(ev, key)
    FT.db.rhSaid = type(FT.db.rhSaid) == "table" and FT.db.rhSaid or {}
    local id = tostring(ev.id or "") .. ":" .. tostring(key)
    if FT.db.rhSaid[id] then return false end
    FT.db.rhSaid[id] = FT.Time()
    local info = FT.Sample.raidInfo[key]
    local text = string.format(L["GHC: the %s roster is up. Open GHCLabs to see your group and the start in your own time."], info and info.name or L["raid"])
    if not D.live or (FT.Test and FT.Test.on) then
        FT.Print(FT.C("orange", L["Test:"]) .. " " .. FT.C("muted", L["guild chat would say"]) .. " " .. text)
        return true
    end
    if IsInGuild and IsInGuild() and SendChatMessage then pcall(SendChatMessage, text, "GUILD") end
    return true
end

---------------------------------------------------------------------------
-- The launch reset: shared.launch = { ts, by }. A copy applies it once (db.launchDone = ts); what it recorded
-- before then goes. LR ts, from an officer (a leader starts it; any officer passes it on to a copy catching up).
---------------------------------------------------------------------------
local LR = {}
FT.LaunchReset = LR

function LR.Can()
    if not D.live then return true end
    return FT.Officers.IsLeaderMe() and true or false
end
function LR.When() local s = Shared() return s and s.launch and s.launch.ts end

local function Since(list, ts)
    local out = {}
    for _, e in ipairs(type(list) == "table" and list or {}) do
        if type(e) == "table" and (e.time or e.t or 0) >= ts then out[#out + 1] = e end
    end
    return out
end
local function SinceBy(map, ts)
    local out = {}
    for k, list in pairs(type(map) == "table" and map or {}) do
        local keep = Since(list, ts)
        if #keep > 0 then out[k] = keep end
    end
    return out
end

function LR.Apply(ts)
    local db = FT.db
    if not (db and ts) or (db.launchDone or 0) >= ts then return false end
    db.launchDone = ts
    db.drops = Since(db.drops, ts)
    db.kills = Since(db.kills, ts)
    db.perf = SinceBy(db.perf, ts)
    db.prepLog = SinceBy(db.prepLog, ts)
    db.passes = SinceBy(db.passes, ts)
    db.bonus = SinceBy(db.bonus, ts)
    db.lootlog = Since(db.lootlog, ts)
    db.ups = Since(db.ups, ts)
    db.owes, db.explain, db.fair, db.softres = {}, {}, {}, nil
    db.spot, db.nightLine, db.reminded, db.noOfficerSaid = nil, nil, nil, nil
    db.advStats = { agree = 0, changed = 0, notes = {} }
    if FT.Calls and FT.Calls.list then for i = #FT.Calls.list, 1, -1 do FT.Calls.list[i] = nil end end
    if FT.Factors and FT.Factors.declined then for k in pairs(FT.Factors.declined) do FT.Factors.declined[k] = nil end end
    if FT.Memory then FT.Memory.dirty = true end
    FT.Fire("FT_LOOT_CHANGED")
    FT.Fire("FT_MEMORY_CHANGED")
    Team.Dirty()
    FT.Print(L["launch reset: loot history, waits, passes and test drops are cleared. Specs, rosters, officers and settings stay."])
    return true
end

function LR.Run()
    if not LR.Can() then return false end
    local s = Shared()
    local ts = math.max(FT.Time(), (s.launch and s.launch.ts or 0) + 1)
    s.launch = { ts = ts, by = Me() }
    Bump(ts)
    LR.Apply(ts)
    if D.live then Comm.Send("LR\t" .. ts .. "\t" .. Me(), "GUILD") end
    return true
end

Comm.On("LR", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts = tonumber(f[2])
    if not ts then return end
    local s = Shared()
    if not s then return end
    if not (s.launch and s.launch.ts >= ts) then
        s.launch = { ts = ts, by = f[3] ~= "" and f[3] or Short(sender) }
        Bump(ts)
    end
    LR.Apply(ts)
end)

-- (Update 14) the launch, for real: each copy clears its test weeks once, by itself, as long as it has no raid kill
-- recorded (a raid night before this update came in is never touched)
FT.On("PLAYER_LOGIN", function()
    local db = FT.db
    if not db or (db.autoLaunch or 0) >= 1 then return end
    db.autoLaunch = 1
    if type(db.kills) == "table" and #db.kills > 0 then return end
    pcall(LR.Apply, FT.Time())
end)

-- a copy catching up hears what it missed
local catchMore = Team.CatchUpMore
function Team.CatchUpMore(name, theirStamp)
    if catchMore then catchMore(name, theirStamp) end
    local s = Shared()
    if not s then return end
    if s.launch and s.launch.ts > theirStamp then Comm.Send("LR\t" .. s.launch.ts .. "\t" .. (s.launch.by or ""), "WHISPER", name) end
    if s.event and s.event.ts > theirStamp then SendEvent("WHISPER", name) end
    local items = {}
    for uid, l in pairs(Links()) do if (l.ts or 0) > theirStamp then items[#items + 1] = uid .. ":" .. l.n .. ":" .. l.ts end end
    if #items > 0 then SendLinks(items, "WHISPER", name) end
end
