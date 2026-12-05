-- GHCLabs (v1.11, the guild test): feedback, and sending us your test file. Made to be impossible to get wrong.
--   Feedback (the button at the top of the window, or /ghc feedback): one line, Send. It's kept in your own file and
--   goes to the officers online, with your version and the page you were on. Officers see it on Officer > People
--   and in its Copy for Discord.
--   /ghc file: where your file is and a button that saves it right now (a /reload).
--   "FB" version, page, text   (GUILD; officers' copies keep the last 60)
local ADDON, FT = ...
local UI, L, Comm = FT.UI, FT.L, FT.Comm

local FB = {}
FT.Feedback = FB
FB.MAX = 240

local function Clean(text)
    text = tostring(text or ""):gsub("[\t\r\n|]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return text:sub(1, FB.MAX)
end

function FB.Send(text)
    text = Clean(text)
    if text == "" then return false end
    local page = FT.TestLog and FT.TestLog.lastPage or "?"
    local t = FT.TestLog and FT.TestLog.DB()
    if t then
        table.insert(t.feedback, { t = FT.Time(), ver = FT.VERSION, page = page, text = text })
        while #t.feedback > 60 do table.remove(t.feedback, 1) end
    end
    if FT.Officers.IsMe() then FB.Keep(FT.Me(), FT.VERSION, page, text) end
    if IsInGuild and IsInGuild() then Comm.Send(table.concat({ "FB", tostring(FT.VERSION), page, text }, "\t"), "GUILD") end
    FT.Print(L["thanks! The officers have it."])
    return true
end

function FB.Keep(who, ver, page, text)
    if not FT.db then return end
    FT.db.feedback = FT.db.feedback or {}
    for _, f in ipairs(FT.db.feedback) do
        if f.who == who and f.text == text then return end
    end
    table.insert(FT.db.feedback, { who = who, ver = ver, page = page, text = text, t = FT.Time() })
    while #FT.db.feedback > 60 do table.remove(FT.db.feedback, 1) end
    FT.Fire("FT_ERRORS")
end
Comm.On("FB", function(f, sender)
    if not FT.Officers.IsMe() then return end
    local who = FT.Roster.Short(sender)
    if who == FT.Me() or type(f[4]) ~= "string" then return end
    FB.Keep(who, f[2], Clean(f[3]):sub(1, 20), Clean(f[4]))
end)
-- newest first
function FB.List()
    local out = {}
    for _, f in ipairs(FT.db and FT.db.feedback or {}) do out[#out + 1] = f end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end

-- the box: one line and Send
function FB.Ask()
    if FT.TestLog then FT.TestLog.Use("feedback opened") end
    UI.Confirm({
        owner = FB,
        title = L["Feedback for the officers"],
        text = L["Anything broken, confusing, or missing? One line is plenty. It goes to the officers with your version and the page you were on."],
        input = "",
        ok = L["Send"],
        cancel = L["Cancel"],
        onOK = function(text) FB.Send(text) end,
    })
end

-- where the file is, and saving it now
FB.PATH = "World of Warcraft > _classic_ (your WoW Forever folder) > WTF > Account > (your account) > SavedVariables > GHCLabs.lua"
function FB.File()
    if FT.TestLog then FT.TestLog.Use("file screen") end
    UI.Confirm({
        owner = FB,
        title = L["Send us your test file"],
        text = L["The game writes it when you log out, or now with the button below (a quick reload)."] .. "\n\n"
            .. FT.C("text", L["Then find it here:"]) .. "\n" .. FT.C("accent", L[FB.PATH]) .. "\n\n"
            .. L["Drag GHCLabs.lua into Discord and send it to Jay. That's it."],
        ok = L["Save it now"],
        cancel = L["Close"],
        onOK = function() if ReloadUI then ReloadUI() end end,
    })
end

local slash = SlashCmdList["GHCLABS"]
SlashCmdList["GHCLABS"] = function(msg)
    local raw = (msg or ""):gsub("^%s+", "")
    local w, rest = raw:match("^(%a+)%s*(.*)$")
    w = w and w:lower()
    if w == "feedback" or w == "fb" or w == "bug" then
        if rest and rest ~= "" then FB.Send(rest) else FB.Ask() end
        return
    end
    if w == "file" or w == "send" or w == "upload" then FB.File() return end
    return slash(msg)
end
