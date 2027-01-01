dofile("app/src/test/lua/guard.lua")
local path = "app/src/main/assets/wow/addons/ForeverGo/Locale.lua"
local function loadFor(code)
    local ns = { app = {} }
    GetLocale = function() return code end
    assert(loadfile(path))("ForeverGo", ns)
    return ns.L
end

local zh = loadFor("zhCN")
assert(zh("Touch mode") ~= "Touch mode")
assert(zh("Menu") == "菜单")
assert(zh("Bags") == "背包")
assert(zh("Achievements") == "传承挑战")
assert(zh("Social") == "社交")
assert(zh("Reset menu order") == "重置菜单顺序")
assert(zh("Untranslated") == "Untranslated")
assert(loadFor("zhTW")("Touch mode") == "Touch mode")
assert(loadFor("enUS")("Touch mode") == "Touch mode")

-- A text with a number in it keeps the same places for it.
local function places(text) return table.concat((function() local out = {} for p in text:gmatch("%%[-+ #0-9.]*%a") do out[#out + 1] = p end return out end)(), " ") end
local lines = 0
for line in io.lines(path) do
    local en, cn = line:match('^\t%[(".*")%] = (".*"),$')
    if en then
        lines = lines + 1
        en, cn = assert(load("return " .. en))(), assert(load("return " .. cn))()
        assert(cn ~= "" and places(en) == places(cn), en)
    end
end
assert(lines > 300)

-- Every file of the addon loads and logs in, in each language, with the client's fixed texts and without.
local function toc(name)
    local out = {}
    for line in io.lines(("app/src/main/assets/wow/addons/%s/%s.toc"):format(name, name)) do out[#out + 1] = line:match("^(%w+)%.lua") end
    return out
end
local core, files = toc("ForeverGo"), toc("ForeverGo_Touch")
assert(table.remove(core, 1) == "Settings" and table.remove(core, 1) == "Core")
for _, code in ipairs({ "enUS", "zhCN", "zhTW", "deDE" }) do
    GetLocale = function() return code end
    local world = dofile("app/src/test/lua/grid_world.lua")
    -- What the world does not have and these files call.
    GetCurrentKeyBoardFocus = GetCurrentKeyBoardFocus or function() end SetOverrideBinding = SetOverrideBinding or function() end
    local ns = world.boot({ core = core, files = files, forms = 3 })
    assert(ns.EditMode and ns.Wheel and ns.Hub, code)
    assert((ns.L("Edit Mode") == "Edit Mode") == (code ~= "zhCN"), code)
end
io.write("locale_spec ok\n")
