local dir = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local wow = require("wow")
local scenarios = require("scenarios")

local root = arg[1] or (dir .. "/../..")
local failed = 0

local function case(name, fn)
    local ok, err = pcall(fn)
    print((ok and "ok    " or "FAIL  ") .. name .. (ok and "" or ("\n      " .. tostring(err))))
    if not ok then failed = failed + 1 end
end

local function check(cond, fmt, ...)
    if not cond then error(string.format(fmt, ...), 2) end
end

local function boot(opts)
    local world = scenarios.boot(root, opts)
    world.catchErrors = true
    return world
end

local function attach(world, spec)
    local u = wow.newUnit(world, spec or { distance = 25 })
    wow.addPlate(world, u)
    wow.setTarget(world, u)
    scenarios.frames(world, 3)
    return u
end

local function rangeText(world)
    local t = world.frame.RangeText
    return t:IsShown() and t:GetText() or nil
end

case("another addon's older LibRangeCheck-3.0 is neither used nor replaced", function()
    local world = boot()
    local env = world.env
    local shared = env.LibStub:NewLibrary("LibRangeCheck-3.0", 29)
    function shared:GetRange(unit)
        return 0, 28, env.UnitGUID(unit) .. "-0"
    end
    local sharedGetRange = shared.GetRange
    attach(world, { distance = 25, secretGuid = true })
    check(#world.errors == 0, "Lua errors: %s", world.errors[1])
    local lib, minor = env.LibStub("LibRangeCheck-3.0")
    check(lib == shared and minor == 29, "the shared library changed to minor %s", tostring(minor))
    check(lib.GetRange == sharedGetRange, "the shared library's GetRange was replaced")
    check(world.ns.RC ~= shared, "range display uses the shared library")
    check(rangeText(world) == "25", "range text is %s, want 25", tostring(rangeText(world)))
end)

local function spellbookCalls(world)
    local n = 0
    for k, v in pairs(world.calls) do
        if k:find("^C_SpellBook%.") then n = n + v end
    end
    return n
end

for _, slotApi in ipairs({ "namespaced", "global", "both", "none" }) do
    case("inventory slot API " .. slotApi .. ": range shows and the glove rule follows the API", function()
        local world = boot({ inventorySlotApi = slotApi })
        attach(world)
        check(#world.errors == 0, "Lua errors: %s", world.errors[1])
        check(rangeText(world) == "25", "range text is %s, want 25", tostring(rangeText(world)))
        local before = spellbookCalls(world)
        world.handLink = "item:2002"
        wow.fire(world, "UNIT_INVENTORY_CHANGED", "player")
        scenarios.frames(world, 1)
        check(#world.errors == 0, "Lua errors after a glove change: %s", world.errors[1])
        local rebuilt = spellbookCalls(world) > before
        if slotApi == "none" then
            check(not rebuilt, "the estimate rebuilt on a glove change without a slot API")
            check(not world.calls.GetInventoryItemLink, "GetInventoryItemLink ran without a slot id")
        else
            check(rebuilt, "a mage's glove change did not rebuild the estimate")
        end
    end)
end

local function treeWithBrokenRange(setsIncompleteProvider)
    local tmp = os.tmpname()
    os.remove(tmp)
    assert(os.execute(string.format("mkdir -p '%s' && cp -R '%s/CrosshairsPlus' '%s/CrosshairsPlus_Range' '%s'", tmp, root, root, tmp)))
    local path = tmp .. "/CrosshairsPlus_Range/RangeCheck.lua"
    local f = io.open(path, "r")
    if f then
        local text = f:read("a")
        f:close()
        local inject = (setsIncompleteProvider and "CrosshairsPlus.RC = {}\n" or "") .. "error(\"injected load failure\")\n"
        local patched, n = text:gsub("\nlocal RangeCheck = {}\n", "\n" .. inject .. "local RangeCheck = {}\n", 1)
        assert(n == 1, "RangeCheck.lua has no 'local RangeCheck = {}' line to inject the failure before")
        f = assert(io.open(path, "w"))
        f:write(patched)
        f:close()
    end
    return tmp
end

for _, variant in ipairs({ { "before setting the provider", false }, { "after setting an incomplete provider", true } }) do
    case("range sub-addon throws halfway " .. variant[1] .. ": one message, no per-tick errors", function()
        local tree = treeWithBrokenRange(variant[2])
        local world = scenarios.boot(tree, { db = { debugMode = true } })
        world.catchErrors = true
        world.printLog = {}
        local ok, err = pcall(function()
            attach(world, { distance = 25, name = "Dummy" })
            local loadErrors = #world.errors
            check(loadErrors <= 1, "%d Lua errors while attaching, first: %s", loadErrors, world.errors[1])
            local loads = world.calls["C_AddOns.LoadAddOn"]
            scenarios.frames(world, 3)
            check(#world.errors == loadErrors, "%d Lua errors on later ticks, first: %s", #world.errors - loadErrors, world.errors[loadErrors + 1])
            check(world.calls["C_AddOns.LoadAddOn"] == loads, "the sub-addon load was retried")
            check(rangeText(world) == nil, "range text shows %s", tostring(rangeText(world)))
            check(world.ns.RC == nil, "the broken provider is still CPlusNS.RC")
            local messages = 0
            for _, line in ipairs(world.printLog) do
                if line:find("range display is off", 1, true) then messages = messages + 1 end
            end
            check(messages == 1, "%d 'range display is off' messages, want 1", messages)
            local info = world.frame.TargetInfoText
            check(info:IsShown() and info:GetText() and info:GetText():find("Dummy", 1, true), "target info is not showing the target")
        end)
        os.execute(string.format("rm -rf '%s'", tree))
        if not ok then error(err, 0) end
    end)
end

if failed > 0 then
    print(failed .. " range case(s) failed")
    os.exit(1)
end
print("range cases: ok")
