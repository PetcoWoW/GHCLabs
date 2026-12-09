-- GHCLabs (Update 5): one key in. Key bindings (Bindings.xml) and "Set suggested keys" in Settings.
-- An addon can't take keys on its own: the button only sets keys nothing else uses.
local ADDON, FT = ...
local L = FT.L

BINDING_HEADER_GHCLABS = "GHC Labs"
BINDING_NAME_GHCLABS_TOGGLE = L["Open or close GHC Labs"]
BINDING_NAME_GHCLABS_ME = L["Where do I stand (Me)"]

function GHCLabs_Toggle() FT.Toggle() end
function GHCLabs_Me()
    local f = _G.GHCLabsFrame
    if f and f:IsShown() and FT.Lab.Current and FT.Lab.Current() == "me" then f:Hide() else FT.Show("me") end
end

local Keys = {}
FT.Keys = Keys
Keys.SUGGEST = { { "SHIFT-G", "GHCLABS_TOGGLE" }, { "CTRL-G", "GHCLABS_ME" } }

local function Nice(k) return (k:gsub("SHIFT%-", "Shift-"):gsub("CTRL%-", "Ctrl-"):gsub("ALT%-", "Alt-")) end
Keys.Nice = Nice

-- the keys each action has now ("" when none)
function Keys.Text()
    if not GetBindingKey then return "" end
    local out = {}
    for _, p in ipairs(Keys.SUGGEST) do
        local k = GetBindingKey(p[2])
        if k then out[#out + 1] = Nice(k) end
    end
    return table.concat(out, ", ")
end

-- set the suggested keys where they're free; returns what it set and what it skipped (taken)
function Keys.Suggest()
    if not (SetBinding and GetBindingAction) then return {}, {} end
    if InCombatLockdown and InCombatLockdown() then return nil, nil, true end
    local set, skipped = {}, {}
    for _, p in ipairs(Keys.SUGGEST) do
        local key, action = p[1], p[2]
        local have = GetBindingKey and GetBindingKey(action)
        local cur = GetBindingAction(key)
        if have then set[#set + 1] = Nice(have)
        elseif cur == nil or cur == "" then
            if SetBinding(key, action) then set[#set + 1] = Nice(key) end
        else skipped[#skipped + 1] = Nice(key) end
    end
    if SaveBindings then pcall(SaveBindings, GetCurrentBindingSet and GetCurrentBindingSet() or 1) end
    return set, skipped
end
