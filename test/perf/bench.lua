local here = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = here .. "/?.lua;" .. package.path

local wow = require("wow")
local scenarios = require("scenarios")

local opts = { root = here .. "/../..", reps = 7, only = nil, mode = "table" }
local i = 1
while i <= #arg do
    local a = arg[i]
    if a == "--root" then opts.root = arg[i + 1]; i = i + 1
    elseif a == "--reps" then opts.reps = tonumber(arg[i + 1]); i = i + 1
    elseif a == "--only" then opts.only = arg[i + 1]; i = i + 1
    elseif a == "--check" then opts.mode = "check"
    elseif a == "--login" then opts.mode = "login"
    elseif a == "--counts" then opts.mode = "counts"
    elseif a == "--slot-api" then scenarios.inventorySlotApi = arg[i + 1]; i = i + 1
    else error("unknown argument " .. a) end
    i = i + 1
end

local function groupOf(key)
    local name = key:match("^%??:(.+)$")
    if not name then return "api" end
    for group, set in pairs(wow.WIDGET_GROUPS) do
        if set[name] then return group end
    end
    return "widgetOther"
end

local function snapshot(world)
    local out = {}
    for k, v in pairs(world.calls) do out[k] = v end
    return out
end

local function summarize(calls, units)
    local s = { api = 0, widget = 0, groups = {}, top = {} }
    for key, n in pairs(calls) do
        local g = groupOf(key)
        if g == "api" then
            s.api = s.api + n
        else
            s.widget = s.widget + n
            s.groups[g] = (s.groups[g] or 0) + n
        end
        s.top[#s.top + 1] = { key = key, n = n }
    end
    table.sort(s.top, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.key < b.key end)
    s.api, s.widget = s.api / units, s.widget / units
    for g, n in pairs(s.groups) do s.groups[g] = n / units end
    return s
end

local function measureOnce(world, body)
    collectgarbage("collect")
    collectgarbage("collect")
    collectgarbage("stop")
    wow.resetCalls(world)
    world.delivered = 0
    local m0 = collectgarbage("count")
    local t0 = os.clock()
    local units = body(world)
    local t1 = os.clock()
    local m1 = collectgarbage("count")
    collectgarbage("restart")
    return { units = units, seconds = t1 - t0, kb = m1 - m0, calls = snapshot(world), delivered = world.delivered }
end

local function median(list)
    local t = {}
    for k, v in ipairs(list) do t[k] = v end
    table.sort(t)
    return t[math.floor((#t + 1) / 2)], t[1], t[#t]
end

local function runScenario(name, useCheckBody)
    local sc = scenarios.scenarios[name]
    local world = sc.setup(opts.root)
    local body = useCheckBody and sc.checkBody or sc.body
    body(world)
    local first
    local times = {}
    local reps = useCheckBody and 2 or opts.reps
    for r = 1, reps do
        local m = measureOnce(world, body)
        first = m
        times[r] = m.seconds / m.units
    end
    local overhead, overheadKb = {}, 0
    if sc.calibrate ~= false then
        world.scriptsOff = true
        for r = 1, reps do
            local m = measureOnce(world, body)
            overhead[r] = m.seconds / m.units
            overheadKb = m.kb
        end
        world.scriptsOff = false
    end
    local med, lo, hi = median(times)
    local omed = #overhead > 0 and median(overhead) or 0
    local s = summarize(first.calls, first.units)
    return {
        name = name, unit = sc.unit, units = first.units,
        us = (med - omed) * 1e6, usLo = (lo - omed) * 1e6, usHi = (hi - omed) * 1e6,
        bytes = math.max(0, first.kb - overheadKb) * 1024 / first.units,
        api = s.api, widget = s.widget, groups = s.groups, top = s.top,
        delivered = first.delivered / first.units,
        missing = world.missing,
    }
end

local function fmt(n, d)
    if n == nil then return "-" end
    return string.format("%." .. (d or 2) .. "f", n)
end

local function printTable(results)
    print(string.format("root: %s   reps: %d   interpreter: %s", opts.root, opts.reps, _VERSION))
    print("Lua us = median Lua time per unit minus the stub-world overhead (scripts off), with min..max over reps.")
    print("Garbage = bytes allocated per unit with the collector stopped, minus the stub world's own. Calls are per unit.")
    print("Events = event deliveries to addon frames per unit, from the engine into Lua.")
    print("")
    print(string.format("%-27s %-7s %6s %18s %10s %8s %8s %7s  %s", "scenario", "unit", "n", "Lua us (min..max)", "bytes", "api", "widget", "events", "widget groups"))
    for _, r in ipairs(results) do
        local groups = {}
        for _, g in ipairs({ "anchor", "size", "texture", "parent", "visibility", "widgetOther" }) do
            if r.groups[g] then groups[#groups + 1] = g .. "=" .. fmt(r.groups[g]) end
        end
        print(string.format("%-27s %-7s %6d %8s (%s..%s) %10s %8s %8s %7s  %s", r.name, r.unit, r.units,
            fmt(r.us), fmt(r.usLo, 1), fmt(r.usHi, 1), fmt(r.bytes, 1), fmt(r.api), fmt(r.widget), fmt(r.delivered), table.concat(groups, " ")))
    end
    print("")
    for _, r in ipairs(results) do
        local parts = {}
        for k = 1, math.min(12, #r.top) do
            parts[#parts + 1] = string.format("%s=%s", r.top[k].key, fmt(r.top[k].n / r.units))
        end
        print(string.format("%-27s %s", r.name, table.concat(parts, " ")))
    end
end

local function selected()
    local names = {}
    for _, name in ipairs(scenarios.order) do
        if not opts.only or opts.only == name then names[#names + 1] = name end
    end
    return names
end

local function runLogin()
    local runs = {}
    for r = 1, opts.reps do
        local world = scenarios.boot(opts.root)
        local u = wow.newUnit(world, { distance = 25 })
        wow.addPlate(world, u)
        collectgarbage("collect")
        local m0 = collectgarbage("count")
        local t0 = os.clock()
        wow.setTarget(world, u)
        local t1 = os.clock()
        scenarios.frames(world, 3)
        local t2 = os.clock()
        collectgarbage("collect")
        world.loadLog[#world.loadLog + 1] = { label = "first attach (includes the range sub-addon files above)", ms = (t1 - t0) * 1000, kb = 0 }
        world.loadLog[#world.loadLog + 1] = { label = "range code warm-up frames (3 s)", ms = (t2 - t1) * 1000, kb = collectgarbage("count") - m0 }
        runs[r] = world.loadLog
    end
    print(string.format("root: %s   reps: %d   interpreter: %s", opts.root, opts.reps, _VERSION))
    print(string.format("%-78s %10s %10s", "load step", "ms (med)", "KB kept"))
    local totals = { lib = { 0, 0 }, own = { 0, 0 }, range = { 0, 0 } }
    for k, entry in ipairs(runs[1]) do
        local ms, kb = {}, {}
        for r = 1, #runs do
            ms[r] = runs[r][k].ms
            kb[r] = runs[r][k].kb
        end
        local mms, mkb = median(ms), median(kb)
        print(string.format("%-78s %10s %10s", entry.label, fmt(mms, 3), fmt(mkb, 1)))
        local bucket = entry.label:match("/Libs/") and "lib" or "own"
        if entry.label:match("^CrosshairsPlus_Range/") then bucket = nil end
        if entry.label:match("^first attach") or entry.label:match("^range code") then bucket = "range" end
        if bucket then
            totals[bucket][1] = totals[bucket][1] + mms
            totals[bucket][2] = totals[bucket][2] + mkb
        end
    end
    print("")
    print(string.format("login libraries: %s ms, %s KB", fmt(totals.lib[1], 3), fmt(totals.lib[2], 1)))
    print(string.format("login first-party (files + login handlers): %s ms, %s KB", fmt(totals.own[1], 3), fmt(totals.own[2], 1)))
    print(string.format("range on first target: %s ms, %s KB", fmt(totals.range[1], 3), fmt(totals.range[2], 1)))
end

local function runCheck()
    local budgets = require("budgets")
    local failed = false
    for _, name in ipairs(scenarios.order) do
        local b = budgets[name]
        if b then
            local r = runScenario(name, true)
            local function over(label, actual, limit)
                if actual > limit + 1e-9 then
                    failed = true
                    print(string.format("%s: %s per %s is %s; the budget is %s. Remove the new work from this path, or raise the budget in test/perf/budgets.lua with the measured receipt in the commit message.",
                        name, label, r.unit, fmt(actual, 3), fmt(limit, 3)))
                end
            end
            over("API calls", r.api, b.api)
            over("widget calls", r.widget, b.widget)
            over("event deliveries", r.delivered, b.events)
            over("bytes allocated", r.bytes, b.bytes)
        end
    end
    if failed then os.exit(1) end
    print("perf budgets: ok")
end

if opts.mode == "login" then
    runLogin()
elseif opts.mode == "check" then
    runCheck()
else
    local results = {}
    for _, name in ipairs(selected()) do
        results[#results + 1] = runScenario(name, opts.mode == "counts")
    end
    printTable(results)
    local missing = {}
    for k in pairs(results[1] and results[1].missing or {}) do missing[#missing + 1] = k end
    table.sort(missing)
    if #missing > 0 then print("\nunstubbed globals read: " .. table.concat(missing, ", ")) end
end
