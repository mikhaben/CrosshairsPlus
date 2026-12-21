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
    attach(world, { distance = 25, secretGuid = true })
    check(#world.errors == 0, "Lua errors: %s", world.errors[1])
    local lib, minor = env.LibStub("LibRangeCheck-3.0")
    check(lib == shared and minor == 29, "the shared library changed to minor %s", tostring(minor))
    check(lib.GetRange == shared.GetRange, "the shared library's GetRange was replaced")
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

if failed > 0 then
    print(failed .. " range case(s) failed")
    os.exit(1)
end
print("range cases: ok")
