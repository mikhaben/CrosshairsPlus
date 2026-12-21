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

if failed > 0 then
    print(failed .. " range case(s) failed")
    os.exit(1)
end
print("range cases: ok")
