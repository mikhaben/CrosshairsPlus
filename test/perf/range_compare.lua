local here = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = here .. "/?.lua;" .. package.path

local wow = require("wow")
local loader = require("loader")
local fixture = require("fixture_range")

local libRoot, estimatorRoot = arg[1], arg[2]
local runsPerSetup = tonumber(arg[3]) or 4
local steps = tonumber(arg[4]) or 1500
assert(libRoot and estimatorRoot, "usage: lua test/perf/range_compare.lua <tree with LibRangeCheck-3.0> <tree with RangeCheck.lua> [runs] [steps]")

local CLASSES = { "DEATHKNIGHT", "DEMONHUNTER", "DRUID", "EVOKER", "HUNTER", "MAGE", "MONK", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }
local RACES = { "Human", "Tauren", "Scourge" }

local function rng(seed)
    local state = seed
    return function(n)
        state = (state * 1103515245 + 12345) % 2147483648
        if n then return state % n + 1 end
        return state / 2147483648
    end
end

local function load(world, path, addonName, ns)
    local chunk = assert(loadfile(path, "t", world.env))
    chunk(addonName, ns)
end

local function spellbookFor(r, class)
    local cs = fixture.classSpells[class]
    local book = {}
    local function filler()
        book[#book + 1] = { name = "Filler " .. #book, spellID = 900000 + #book }
    end
    local ids = {}
    for _, kind in ipairs({ "Friend", "Harm", "Res", "Pet" }) do
        for _, sid in ipairs(cs[kind]) do ids[#ids + 1] = sid end
    end
    ids[#ids + 1] = 28880
    for _ = 1, r(40) do filler() end
    for _, sid in ipairs(ids) do
        local roll = r(10)
        if roll > 2 then
            local s = fixture.spells[sid]
            if r(8) == 1 then
                book[#book + 1] = { name = s.name, spellID = sid, itemType = 2 }
            end
            if r(8) == 1 then
                book[#book + 1] = { name = s.name, spellID = sid, isOffSpec = true }
            end
            book[#book + 1] = { name = s.name, spellID = sid, isOffSpec = roll == 3 }
        end
        for _ = 1, r(6) - 1 do filler() end
    end
    return book
end

local function world(class, race, seed)
    local r = rng(seed)
    local w = wow.new({ class = class, race = race, inventorySlotApi = "both" })
    wow.applyFixture(w, fixture)
    loader.installAddOnAPI(w, ".")
    local cacheMode = r(6)
    for _, buckets in ipairs({ fixture.friendBuckets, fixture.harmBuckets }) do
        for _, b in ipairs(buckets) do
            for i, item in ipairs(b.items) do
                if cacheMode == 1 and i == 1 then w.itemCached[item] = true end
                if cacheMode == 2 and r(3) == 1 then w.itemCached[item] = true end
                if cacheMode == 3 and r(5) == 1 then w.itemFail[item] = true end
                if cacheMode == 3 and r(9) == 1 then w.itemEmpty[item] = true end
                if cacheMode == 5 or r(25) == 1 then w.itemSilent[item] = true end
                if cacheMode == 6 and i == #b.items then w.itemCached[item] = true end
            end
        end
    end
    w.itemDelay = 0.02 + r() * 0.3
    w.spellbook = spellbookFor(r, class)
    return w
end

local function unitSpec(r)
    local k = r(7)
    if k == 1 then return { canAttack = true, isEnemy = true } end
    if k == 2 then return { canAttack = false, isEnemy = false, canAssist = true } end
    if k == 3 then return { canAttack = false, isEnemy = false, canAssist = false } end
    if k == 4 then return { canAttack = false, isEnemy = false, canAssist = true, dead = true } end
    if k == 5 then return { canAttack = true, isEnemy = true, dead = true } end
    if k == 6 then return { canAttack = false, isEnemy = false, canAssist = true, pet = true } end
    return { canAttack = true, isEnemy = true, secretGuid = true }
end

local function setUnit(w, spec, distance)
    local u = wow.newUnit(w, { canAttack = spec.canAttack, isEnemy = spec.isEnemy, canAssist = spec.canAssist, dead = spec.dead, secretGuid = spec.secretGuid, distance = distance })
    w.units.target = u
    w.units.pet = spec.pet and u or nil
end

local function fmtRange(a, b)
    return tostring(a) .. "-" .. tostring(b)
end

local function text(minRange, maxRange)
    if not minRange then return "-" end
    if maxRange then return tostring(maxRange) end
    return tostring(minRange) .. "+"
end

local total, rawDiffs, textDiffs, checkerDiffs, samples = 0, 0, 0, 0, {}

local function traceItemChecks(w)
    local inner = w.env.C_Item.IsItemInRange
    w.itemTrace = {}
    w.env.C_Item.IsItemInRange = function(item, unit)
        w.itemTrace[#w.itemTrace + 1] = item
        return inner(item, unit)
    end
end

local function loadBoth(A, B)
    traceItemChecks(A)
    traceItemChecks(B)
    load(A, libRoot .. "/CrosshairsPlus/Libs/LibStub/LibStub.lua")
    load(A, libRoot .. "/CrosshairsPlus_Range/Libs/LibRangeCheck-3.0/LibRangeCheck-3.0.lua")
    load(B, estimatorRoot .. "/CrosshairsPlus/Libs/LibStub/LibStub.lua")
    B.env.CrosshairsPlus = {}
    local nsB = {}
    for _, file in ipairs(loader.parseToc(estimatorRoot .. "/CrosshairsPlus_Range/CrosshairsPlus_Range.toc").files) do
        load(B, estimatorRoot .. "/CrosshairsPlus_Range/" .. file, "CrosshairsPlus_Range", nsB)
    end
    local libB = B.env.CrosshairsPlus.RC
    assert(libB and not B.env.LibStub("LibRangeCheck-3.0", true), "estimator tree must not register LibRangeCheck-3.0")
    return A.env.LibStub("LibRangeCheck-3.0"), libB
end

local function compare(A, B, libA, libB, label)
    A.itemTrace, B.itemTrace = {}, {}
    local a1, a2 = libA:GetRange("target", nil, nil, 0)
    local b1, b2 = libB:GetRange("target")
    total = total + 1
    local traceA, traceB = table.concat(A.itemTrace, ","), table.concat(B.itemTrace, ",")
    local rangeDiffers = a1 ~= b1 or a2 ~= b2
    if rangeDiffers then
        rawDiffs = rawDiffs + 1
        if text(a1, a2) ~= text(b1, b2) then textDiffs = textDiffs + 1 end
    end
    if traceA ~= traceB then checkerDiffs = checkerDiffs + 1 end
    if (rangeDiffers or traceA ~= traceB) and #samples < 8 then
        samples[#samples + 1] = string.format("%s: lib %s items [%s], estimator %s items [%s]", label, fmtRange(a1, a2), traceA, fmtRange(b1, b2), traceB)
    end
end

for _, class in ipairs(CLASSES) do
    for _, race in ipairs(RACES) do
        for run = 1, runsPerSetup do
            local seed = #class * 1000 + #race * 100 + run * 7 + string.byte(class) * 13
            local A, B = world(class, race, seed), world(class, race, seed)
            local libA, libB = loadBoth(A, B)
            local r = rng(seed * 31 + 1)
            for step = 1, steps do
                local a = r(100)
                local action
                if a <= 30 then
                    action = "frames"
                    local n, dt = r(20), 1 / ({ 30, 60, 144 })[r(3)]
                    for _ = 1, n do
                        wow.step(A, dt)
                        wow.step(B, dt)
                    end
                elseif a <= 55 then
                    action = "distance"
                    local d = r() * 70
                    if A.units.target then A.units.target.distance, B.units.target.distance = d, d end
                elseif a <= 70 then
                    action = "unit"
                    local spec, d = unitSpec(r), r() * 70
                    setUnit(A, spec, d)
                    setUnit(B, spec, d)
                elseif a <= 80 then
                    action = "combat"
                    A.inCombat = not A.inCombat
                    B.inCombat = A.inCombat
                elseif a <= 86 and #A.spellbook > 1 then
                    action = "spellbook"
                    local idx = r(#A.spellbook)
                    if r(2) == 1 then
                        A.spellbook[idx].isOffSpec = not A.spellbook[idx].isOffSpec
                        B.spellbook[idx].isOffSpec = A.spellbook[idx].isOffSpec
                    else
                        table.remove(A.spellbook, idx)
                        table.remove(B.spellbook, idx)
                    end
                    local event = ({ "SPELLS_CHANGED", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED" })[r(3)]
                    wow.fire(A, event)
                    wow.fire(B, event)
                elseif a <= 90 then
                    action = "item cached"
                    local buckets = r(2) == 1 and fixture.friendBuckets or fixture.harmBuckets
                    local b = buckets[r(#buckets)]
                    local item = b.items[r(#b.items)]
                    A.itemCached[item], B.itemCached[item] = true, true
                elseif a <= 92 then
                    action = "inventory"
                    wow.fire(A, "UNIT_INVENTORY_CHANGED", "player")
                    wow.fire(B, "UNIT_INVENTORY_CHANGED", "player")
                else
                    action = "long wait"
                    for _ = 1, 120 do
                        wow.step(A, 0.1)
                        wow.step(B, 0.1)
                    end
                end
                if A.units.target then
                    compare(A, B, libA, libB, string.format("%s %s run %d step %d after %s", class, race, run, step, action))
                end
            end
        end
    end
end

local function warmUpWorld(hostileBucket20)
    local w = wow.new({ class = "WARRIOR", race = "Human", inventorySlotApi = "both" })
    wow.applyFixture(w, fixture)
    loader.installAddOnAPI(w, ".")
    wow.cacheFirstItems(w)
    for _, b in ipairs(fixture.harmBuckets) do
        if b.range == 20 then
            for _, id in ipairs(b.items) do w.itemCached[id] = nil end
        end
    end
    w.itemCached[hostileBucket20] = true
    w.spellbook = {}
    return w
end

for _, distance in ipairs({ 21, 19, 26 }) do
    local A, B = warmUpWorld(166230), warmUpWorld(166230)
    local libA, libB = loadBoth(A, B)
    setUnit(A, { canAttack = true, isEnemy = true }, distance)
    setUnit(B, { canAttack = true, isEnemy = true }, distance)
    for _ = 1, 20 do
        wow.step(A, 0.1)
        wow.step(B, 0.1)
    end
    compare(A, B, libA, libB, string.format("warrior warm-up, only 166230 cached at 20 yd hostile, target at %d yd", distance))
end
for _, s in ipairs(samples) do print(s) end
print(string.format("%d range queries across %d classes x %d races x %d runs plus the warm-up cases; %d differ, %d of them in the displayed text; %d asked different items", total, #CLASSES, #RACES, runsPerSetup, rawDiffs, textDiffs, checkerDiffs))
os.exit((rawDiffs == 0 and checkerDiffs == 0) and 0 or 1)
