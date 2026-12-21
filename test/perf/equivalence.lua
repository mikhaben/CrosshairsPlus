local here = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = here .. "/?.lua;" .. package.path

local wow = require("wow")
local scenarios = require("scenarios")

local rootA, rootB = arg[1], arg[2]
local steps = tonumber(arg[3]) or 4000
local seeds = tonumber(arg[4]) or 3
assert(rootA and rootB, "usage: lua test/perf/equivalence.lua <rootA> <rootB> [steps] [seeds]")

local function rng(seed)
    local state = seed
    return function(n)
        state = (state * 1103515245 + 12345) % 2147483648
        if n then return state % n + 1 end
        return state / 2147483648
    end
end

local function num(v)
    if type(v) ~= "number" then return tostring(v) end
    local r = math.floor(v * 1e4 + 0.5) / 1e4
    if r == 0 then r = 0 end
    return string.format("%.4f", r)
end

local REGIONS = {
    "Core", "CoreGlow", "CoreShadow", "TopLine", "BottomLine", "LeftLine", "RightLine",
    "ArrowTop", "ArrowRight", "ArrowBottom", "ArrowLeft", "RangeText", "TargetInfoText",
}
local POINTS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT", "ALL" }

local function regionName(world, r)
    if r == nil then return "nil" end
    if r == world.frame then return "$frame" end
    for _, key in ipairs(REGIONS) do
        if world.frame[key] == r then return key end
    end
    return r.name or "?"
end

local function pointsOf(world, r)
    local out = {}
    for _, p in ipairs(POINTS) do
        local a = r.points[p]
        if a then
            out[#out + 1] = string.format("%s>%s.%s(%s,%s)", p, regionName(world, a[1]), tostring(a[2]), num(a[3]), num(a[4]))
        end
    end
    return table.concat(out, " ")
end

local function visible(r)
    while r do
        if not r.shown then return false end
        r = r.parent
    end
    return true
end

local function snapshot(world)
    local f = world.frame
    if not visible(f) then return "hidden" end
    local parts = {
        string.format("parent=%s strata=%s level=%s scale=%s alpha=%s %s", regionName(world, f.parent), tostring(f.strata), tostring(f.level), num(f.scale), num(f.alpha), pointsOf(world, f)),
    }
    for _, key in ipairs(REGIONS) do
        local r = f[key]
        if r.shown then
            parts[#parts + 1] = string.format("%s[%s %s w=%s h=%s rot=%s rgb=%s,%s,%s text=%s font=%s,%s]", key, tostring(r.texture), pointsOf(world, r), num(r.width), num(r.height),
                num(r.rotation), num(r.r), num(r.g), num(r.b), tostring(r.text), tostring(r.font), tostring(r.fontSize))
        else
            parts[#parts + 1] = key .. "[hidden]"
        end
    end
    return table.concat(parts, "\n  ")
end

local function collectOptions(node, out, path)
    if type(node) ~= "table" then return end
    if node.args then
        local keys = {}
        for k in pairs(node.args) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, k in ipairs(keys) do collectOptions(node.args[k], out, path .. "." .. k) end
    elseif node.set or node.func then
        out[#out + 1] = { path = path, opt = node }
    end
end

local function randomValue(world, opt, r)
    if opt.type == "toggle" then return r(2) == 1 end
    if opt.type == "range" then
        local steps_ = math.floor((opt.max - opt.min) / (opt.step or 1))
        return opt.min + (r(steps_ + 1) - 1) * (opt.step or 1)
    end
    if opt.type == "select" then
        local values = opt.values
        if type(values) == "function" then values = values() end
        local keys = {}
        for k in pairs(values) do keys[#keys + 1] = k end
        table.sort(keys)
        return keys[r(#keys)]
    end
    if opt.type == "color" then return r(), r(), r() end
    error("unhandled option type " .. tostring(opt.type) .. " in " .. tostring(world))
end

local function mobSpec(r, i)
    local kind = r(7)
    if kind == 1 then return { name = "Hostile" .. i, reaction = 2 } end
    if kind == 2 then return { name = "Player" .. i, isPlayer = true, class = ({ "MAGE", "PRIEST", "ROGUE" })[r(3)], reaction = 1 } end
    if kind == 3 then return { name = "Guard" .. i, reaction = 5, canAttack = false, isEnemy = false, canAssist = true } end
    if kind == 4 then return { name = "Neutral" .. i, reaction = 4, isEnemy = false } end
    if kind == 5 then return { name = "Critter" .. i, reaction = 2, classification = "minus" } end
    if kind == 6 then return { name = "Friend" .. i, isPlayer = true, class = "WARRIOR", reaction = 5, canAttack = false, isEnemy = false, canAssist = true } end
    return { name = "Elite" .. i, reaction = 2, classification = "elite", level = -1 }
end

local debugMode = os.getenv("CHP_DEBUG") == "1"
scenarios.inventorySlotApi = "both"

local function run(root, seed, out)
    local r = rng(seed)
    local world = scenarios.boot(root, { db = debugMode and { debugMode = true } or nil, logPrints = true })
    local options = {}
    collectOptions(world.env.LibStub("AceConfigRegistry-3.0"):GetOptionsTable("CrosshairsPlus", "dialog", "AceConfigDialog-3.0"), options, "")
    local mobs = {}
    for i = 1, 12 do
        local spec = mobSpec(r, i)
        spec.distance = r(50)
        mobs[i] = wow.newUnit(world, spec)
        if r(4) > 1 then wow.addPlate(world, mobs[i], { forbidden = r(10) == 1 }) end
    end
    local slash = world.env.SlashCmdList.CROSSHAIRSPLUS
    local last, repeats = nil, 0
    local function flush()
        if last then out[#out + 1] = repeats > 1 and (last .. "\n  x" .. repeats) or last end
        last, repeats = nil, 0
    end
    local function step(dt)
        wow.step(world, dt)
        local s = snapshot(world)
        if s == last then
            repeats = repeats + 1
        else
            flush()
            last, repeats = s, 1
        end
    end
    local function logPrints()
        flush()
        for _, line in ipairs(world.printLog) do
            out[#out + 1] = "print: " .. line:gsub("table: 0x%x+", "table"):gsub("Frame%(%w+%)", "Frame")
        end
        world.printLog = {}
    end
    local function frame()
        local dts = { 1 / 144, 1 / 60, 1 / 30, 0.004 + r() * 0.05 }
        local dt = dts[r(#dts)]
        for _ = 1, r(6) do step(dt) end
    end
    logPrints()
    for i = 1, steps do
        local a = r(100)
        local label
        if a <= 45 then
            label = "frame"
        elseif a <= 55 then
            local m = r(13)
            label = "target " .. tostring(m)
            wow.setTarget(world, mobs[m])
        elseif a <= 63 then
            local m = mobs[r(12)]
            if m.plate then
                label = "remove plate " .. m.name
                wow.removePlate(world, m)
            else
                label = "add plate " .. m.name
                wow.addPlate(world, m, { forbidden = r(10) == 1 })
            end
        elseif a <= 66 then
            local t = world.units.target
            if t and t.plate then
                label = "rapid cycle"
                wow.removePlate(world, t)
                step(0.01 + r() * 0.15)
                wow.addPlate(world, t)
            else
                label = "rapid cycle skipped"
            end
        elseif a <= 70 then
            world.inCombat = not world.inCombat
            label = "combat " .. tostring(world.inCombat)
        elseif a <= 76 then
            local t = world.units.target
            if t then t.distance = r(60) - 1 end
            label = "distance"
        elseif a <= 80 then
            local t = world.units.target
            if t then
                local c = r(4)
                if c == 1 then
                    if t.threat then t.threat = nil else t.threat = 1 end
                elseif c == 2 then t.tapDenied = not t.tapDenied
                elseif c == 3 then t.canAttack = not t.canAttack; t.isEnemy = t.canAttack
                else t.dead = not t.dead end
                wow.fire(world, "UNIT_FACTION", "target")
                if t.token then wow.fire(world, "UNIT_FACTION", t.token) end
            end
            label = "unit change"
        elseif a <= 83 then
            local m = r(13)
            world.units.softenemy = mobs[m]
            wow.fire(world, "PLAYER_SOFT_ENEMY_CHANGED")
            label = "softenemy " .. tostring(m)
        elseif a <= 95 then
            local o = options[r(#options)]
            label = "option " .. o.path
            if o.opt.func then
                o.opt.func()
            else
                o.opt.set({}, randomValue(world, o.opt, r))
            end
        elseif a <= 97 then
            label = "preview"
            slash("preview")
        elseif a <= 98 then
            label = "SPELLS_CHANGED"
            wow.fire(world, "SPELLS_CHANGED")
        else
            label = "long frames"
            for _ = 1, 30 do step(1 / 60) end
        end
        logPrints()
        out[#out + 1] = string.format("#%d %s", i, label)
        frame()
    end
    logPrints()
end

local ACCEPTED_RENAMES = {
    ["[CHP]|r LibRangeCheck-3.0 loaded on demand"] = "[CHP]|r Range estimate loaded on demand",
}

local function accepted(lineA, lineB)
    if lineA == nil or lineB == nil then return false end
    for from, to in pairs(ACCEPTED_RENAMES) do
        local s, e = lineA:find(from, 1, true)
        if s and lineA:sub(1, s - 1) .. to .. lineA:sub(e + 1) == lineB then return true end
    end
    return false
end

local totalDiffs = 0
for seed = 1, seeds do
    local a, b = {}, {}
    run(rootA, seed * 7919, a)
    run(rootB, seed * 7919, b)
    local diffs, renamed = 0, 0
    for i = 1, math.max(#a, #b) do
        if a[i] ~= b[i] and accepted(a[i], b[i]) then
            renamed = renamed + 1
        elseif a[i] ~= b[i] then
            diffs = diffs + 1
            if diffs <= 3 then
                local j = i
                while j > 1 and not (a[j] or ""):match("^#") do j = j - 1 end
                print(string.format("seed %d line %d after %s\n  A: %s\n  B: %s", seed, i, tostring(a[j]), tostring(a[i]), tostring(b[i])))
            end
        end
    end
    local visibleLines = 0
    for i = 1, #a do
        if not a[i]:match("^#") and not a[i]:match("^print: ") and not a[i]:match("^hidden") then visibleLines = visibleLines + 1 end
    end
    print(string.format("seed %d: %d trace lines, %d visible frame states, %d differing lines, %d accepted renames", seed, #a, visibleLines, diffs, renamed))
    totalDiffs = totalDiffs + diffs
end
os.exit(totalDiffs == 0 and 0 or 1)
