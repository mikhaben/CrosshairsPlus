local wow = require("wow")
local loader = require("loader")
local fixture = require("fixture_range")

local M = {}

local FPS = 144

local function copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

function M.boot(root, opts)
    opts = opts or {}
    local world = wow.new({ class = opts.class or "MAGE", race = opts.race or "Human", inventorySlotApi = opts.inventorySlotApi or M.inventorySlotApi })
    if opts.logPrints then world.printLog = {} end
    wow.applyFixture(world, fixture)
    wow.cacheFirstItems(world)
    local cs = fixture.classSpells[world.player.class]
    local known = {}
    for _, kind in ipairs({ "Friend", "Harm", "Res", "Pet" }) do
        for _, sid in ipairs(cs[kind]) do known[#known + 1] = sid end
    end
    wow.buildSpellbook(world, known, opts.spellbookFiller or 150)
    loader.installAddOnAPI(world, root)
    if opts.db then world.env.CrosshairsPlusDB = copy(opts.db) end
    world.root = root
    loader.loadAddon(world, root, "CrosshairsPlus")
    wow.fire(world, "ADDON_LOADED", "CrosshairsPlus")
    world.loggedIn = true
    local t0 = os.clock()
    collectgarbage("collect")
    local m0 = collectgarbage("count")
    wow.fire(world, "PLAYER_LOGIN")
    wow.fire(world, "PLAYER_ENTERING_WORLD", true, false)
    collectgarbage("collect")
    world.loadLog[#world.loadLog + 1] = { label = "PLAYER_LOGIN + PLAYER_ENTERING_WORLD handlers", ms = (os.clock() - t0) * 1000, kb = collectgarbage("count") - m0 }
    world.ns = world.namespaces.CrosshairsPlus
    world.frame = world.env.CrosshairsPlusFrame
    return world
end

local function frames(world, seconds)
    local n = math.floor(seconds * FPS + 0.5)
    local dt = 1 / FPS
    for _ = 1, n do wow.step(world, dt) end
    return n
end
M.frames = frames

local function hostile(world, distance)
    return wow.newUnit(world, { distance = distance or 25, reaction = 2 })
end

local function attachHostile(world, distance)
    local u = hostile(world, distance)
    wow.addPlate(world, u)
    wow.setTarget(world, u)
    frames(world, 3)
    return u
end

local function steady(rotate)
    return {
        unit = "frame",
        setup = function(root)
            local world = M.boot(root, { db = { arrowsRotate = rotate } })
            attachHostile(world, 25)
            return world
        end,
        body = function(world) return frames(world, 60) end,
        checkBody = function(world) return frames(world, 5) end,
    }
end

local function tick(opts)
    return {
        unit = "tick",
        setup = function(root)
            local world = M.boot(root, { db = { arrowsRotate = false, showFriendly = true, showFriendlyNPCs = true } })
            local u
            if opts.friendly then
                u = wow.newUnit(world, { distance = 20, reaction = 5, canAttack = false, isEnemy = false, canAssist = true })
                wow.addPlate(world, u)
                wow.setTarget(world, u)
                frames(world, 3)
            else
                u = attachHostile(world, 20)
            end
            world.inCombat = opts.combat
            world.subject = u
            world.walk = 0
            return world
        end,
        body = function(world, n)
            n = n or 200
            local u = world.subject
            for _ = 1, n do
                world.walk = world.walk + 1
                u.distance = 5 + (world.walk % 41)
                wow.step(world, 0.3)
            end
            return n
        end,
        checkBody = function(world) return M.ticks(world, 40) end,
    }
end

function M.ticks(world, n)
    local u = world.subject
    for _ = 1, n do
        world.walk = world.walk + 1
        u.distance = 5 + (world.walk % 41)
        wow.step(world, 0.3)
    end
    return n
end

local function plates(withTarget)
    return {
        unit = "event",
        setup = function(root)
            local world = M.boot(root)
            if withTarget then attachHostile(world, 25) end
            world.crowd = {}
            for i = 1, 39 do world.crowd[i] = hostile(world, 10 + i) end
            return world
        end,
        body = function(world, seconds)
            seconds = seconds or 10
            local events = 0
            for _ = 1, seconds do
                for i = 1, 20 do wow.addPlate(world, world.crowd[i]) end
                for i = 1, 20 do wow.removePlate(world, world.crowd[i]) end
                for i = 21, 39 do wow.addPlate(world, world.crowd[i]) end
                for i = 21, 39 do wow.removePlate(world, world.crowd[i]) end
                events = events + 78
            end
            return events
        end,
        checkBody = function(world) return M.scenarios[withTarget and "plates_target" or "plates_notarget"].body(world, 2) end,
    }
end

local function factionChurn()
    return {
        unit = "event",
        setup = function(root)
            local world = M.boot(root)
            attachHostile(world, 25)
            world.crowd = {}
            for i = 1, 39 do
                world.crowd[i] = hostile(world, 10 + i)
                wow.addPlate(world, world.crowd[i])
            end
            return world
        end,
        body = function(world, seconds)
            seconds = seconds or 10
            for _ = 1, seconds do
                for i = 1, 39 do wow.fire(world, "UNIT_FACTION", world.crowd[i].token) end
            end
            return seconds * 39
        end,
        checkBody = function(world) return M.scenarios.faction_churn.body(world, 2) end,
    }
end

local function switching()
    return {
        unit = "switch",
        setup = function(root)
            local world = M.boot(root)
            world.mobs = {}
            for i = 1, 10 do
                world.mobs[i] = hostile(world, 8 + i * 3)
                wow.addPlate(world, world.mobs[i])
            end
            wow.setTarget(world, world.mobs[1])
            frames(world, 3)
            world.next = 1
            return world
        end,
        body = function(world, n)
            n = n or 50
            for _ = 1, n do
                world.next = world.next % 10 + 1
                wow.setTarget(world, world.mobs[world.next])
            end
            return n
        end,
        checkBody = function(world) return M.scenarios.target_switch.body(world, 20) end,
    }
end

local function slider()
    return {
        unit = "set",
        calibrate = false,
        setup = function(root)
            local world = M.boot(root)
            attachHostile(world, 25)
            local registry = world.env.LibStub("AceConfigRegistry-3.0")
            world.option = registry:GetOptionsTable("CrosshairsPlus", "dialog", "AceConfigDialog-3.0").args.arrows.args.arrowDistance
            world.sliderValue = 20
            return world
        end,
        body = function(world, n)
            n = n or 90
            local option = world.option
            for _ = 1, n do
                world.sliderValue = world.sliderValue >= 200 and 20 or world.sliderValue + 2
                option.set(nil, world.sliderValue)
            end
            return n
        end,
        checkBody = function(world) return M.scenarios.slider_drag.body(world, 30) end,
    }
end

local function rangeIdle()
    return {
        unit = "frame",
        setup = function(root)
            local world = M.boot(root)
            attachHostile(world, 25)
            wow.setTarget(world, nil)
            frames(world, 1)
            return world
        end,
        body = function(world) return frames(world, 60) end,
        checkBody = function(world) return frames(world, 5) end,
    }
end

local function spellsChanged()
    return {
        unit = "event",
        setup = function(root)
            local world = M.boot(root)
            attachHostile(world, 25)
            wow.setTarget(world, nil)
            frames(world, 1)
            return world
        end,
        body = function(world, n)
            n = n or 5
            for _ = 1, n do
                wow.fire(world, "SPELLS_CHANGED")
                frames(world, 1)
            end
            return n
        end,
        checkBody = function(world) return M.scenarios.spells_changed.body(world, 2) end,
    }
end

M.order = {
    "rotate_144fps", "static_144fps", "tick_range_ooc", "tick_range_combat", "tick_range_combat_friendly",
    "plates_target", "plates_notarget", "faction_churn", "target_switch", "slider_drag", "range_idle", "spells_changed",
}

M.scenarios = {
    rotate_144fps = steady(true),
    static_144fps = steady(false),
    tick_range_ooc = tick({ combat = false }),
    tick_range_combat = tick({ combat = true }),
    tick_range_combat_friendly = tick({ combat = true, friendly = true }),
    plates_target = plates(true),
    plates_notarget = plates(false),
    faction_churn = factionChurn(),
    target_switch = switching(),
    slider_drag = slider(),
    range_idle = rangeIdle(),
    spells_changed = spellsChanged(),
}

M.descriptions = {
    rotate_144fps = "hostile target, defaults (rotating arrows, range on), 60 s at 144 fps",
    static_144fps = "same with Rotate Arrows off",
    tick_range_ooc = "0.3 s tick, range on via the bundled range code, target walking 5-45 yd, out of combat",
    tick_range_combat = "same, in combat, hostile target",
    tick_range_combat_friendly = "same, in combat, friendly NPC target",
    plates_target = "39 nameplates added and removed per second, active target present",
    plates_notarget = "same with no target",
    faction_churn = "UNIT_FACTION for 39 nameplate units per second, active target present",
    target_switch = "target switched between 10 hostile nameplated mobs, 5 per second",
    slider_drag = "Arrows tab Distance slider dragged (option set -> UpdateCrosshairVisuals)",
    range_idle = "range sub-addon loaded, no target (crosshair hidden), 60 s at 144 fps",
    spells_changed = "SPELLS_CHANGED with the range sub-addon loaded, 1 s of frames after each",
}

return M
