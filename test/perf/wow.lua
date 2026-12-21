local M = {}

M.WIDGET_GROUPS = {
    anchor = { ClearAllPoints = true, SetPoint = true, SetAllPoints = true },
    size = { SetSize = true, SetWidth = true, SetHeight = true, SetScale = true },
    texture = {
        SetTexture = true, SetRotation = true, SetVertexColor = true, SetTexCoord = true,
        SetFont = true, SetText = true, SetTextColor = true,
    },
    parent = { SetParent = true, SetFrameStrata = true, SetFrameLevel = true },
    visibility = { Show = true, Hide = true, SetShown = true, SetAlpha = true },
}

local function count(calls, key)
    calls[key] = (calls[key] or 0) + 1
end

local function newWorld()
    local world = {
        calls = {},
        now = 1000,
        timers = {},
        timerSeq = 0,
        frames = {},
        eventFrames = {},
        eventFrameList = {},
        delivered = 0,
        errors = {},
        units = {},
        plates = {},
        secrets = setmetatable({}, { __mode = "k" }),
        inCombat = false,
        prints = 0,
        missing = {},
        itemRange = {},
        itemCached = {},
        spellDB = {},
        spellbook = {},
        tocs = {},
        loaded = {},
        loadLog = {},
        cvars = {
            nameplateShowAll = "1", nameplateShowEnemies = "1",
            nameplateShowFriends = "0", nameplateShowFriendlyNPCs = "0",
        },
    }
    return world
end

local function api(world, name, fn)
    local calls = world.calls
    return function(...)
        count(calls, name)
        return fn(...)
    end
end

local function apiTable(world, prefix, fns)
    local t = {}
    for name, fn in pairs(fns) do
        t[name] = api(world, prefix .. "." .. name, fn)
    end
    return t
end

local function isVisible(region)
    local r = region
    while r do
        if not r.shown then return false end
        r = r.parent
    end
    return true
end

local function buildClasses(world)
    local calls = world.calls
    local regionMethods = {
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, v) self.shown = not not v end,
        IsShown = function(self) return self.shown end,
        IsVisible = function(self) return isVisible(self) end,
        SetParent = function(self, p) self.parent = p end,
        GetParent = function(self) return self.parent end,
        ClearAllPoints = function(self)
            local points = self.points
            for k in pairs(points) do points[k] = nil end
        end,
        SetPoint = function(self, point, rel, relPoint, x, y)
            if type(rel) == "number" then
                rel, relPoint, x, y = nil, nil, rel, relPoint
            end
            local pool = self.pointPool
            local p = pool[point]
            if not p then
                p = {}
                pool[point] = p
            end
            p[1], p[2], p[3], p[4] = rel, relPoint, x, y
            self.points[point] = p
        end,
        SetAllPoints = function(self, rel)
            local points = self.points
            for k in pairs(points) do points[k] = nil end
            points.ALL = { rel }
        end,
        GetPoint = function(self) return nil end,
        GetNumPoints = function(self) local n = 0 for _ in pairs(self.points) do n = n + 1 end return n end,
        SetSize = function(self, w, h) self.width, self.height = w, h end,
        SetWidth = function(self, w) self.width = w end,
        SetHeight = function(self, h) self.height = h end,
        GetWidth = function(self) return self.width or 0 end,
        GetHeight = function(self) return self.height or 0 end,
        GetSize = function(self) return self.width or 0, self.height or 0 end,
        SetScale = function(self, s) self.scale = s end,
        GetScale = function(self) return self.scale or 1 end,
        GetEffectiveScale = function(self) return self.scale or 1 end,
        SetAlpha = function(self, a) self.alpha = a end,
        GetAlpha = function(self) return self.alpha or 1 end,
        IsForbidden = function(self) return self.forbidden or false end,
        GetName = function(self) return self.name end,
        GetObjectType = function(self) return self.objectType end,
        IsObjectType = function(self, t) return self.objectType == t end,
        SetDrawLayer = function(self, layer) self.layer = layer end,
    }
    local frameMethods = {
        SetScript = function(self, name, fn) self.scripts[name] = fn end,
        GetScript = function(self, name) return self.scripts[name] end,
        HookScript = function(self, name, fn) self.scripts[name] = self.scripts[name] or fn end,
        HasScript = function() return true end,
        RegisterEvent = function(self, event)
            self.events[event] = true
            M.trackEventFrame(world, self)
        end,
        RegisterUnitEvent = function(self, event, ...)
            self.events[event] = { ... }
            M.trackEventFrame(world, self)
        end,
        UnregisterEvent = function(self, event) self.events[event] = nil end,
        UnregisterAllEvents = function(self) self.events = {} end,
        IsEventRegistered = function(self, event) return self.events[event] ~= nil end,
        SetFrameStrata = function(self, s) self.strata = s end,
        GetFrameStrata = function(self) return self.strata or "MEDIUM" end,
        SetFrameLevel = function(self, l) self.level = l end,
        GetFrameLevel = function(self) return self.level or 0 end,
        CreateTexture = function(self, name, layer) return M.newRegion(world, "Texture", self, name, layer) end,
        CreateFontString = function(self, name, layer) return M.newRegion(world, "FontString", self, name, layer) end,
        CreateAnimationGroup = function() return M.newGeneric(world, "AnimationGroup") end,
        GetChildren = function() return nil end,
        GetRegions = function() return nil end,
        EnableMouse = function() end,
        SetMovable = function() end,
        SetToplevel = function() end,
        SetClampedToScreen = function() end,
    }
    local textureMethods = {
        SetTexture = function(self, path) self.texture = path end,
        GetTexture = function(self) return self.texture end,
        SetRotation = function(self, r) self.rotation = r end,
        GetRotation = function(self) return self.rotation or 0 end,
        SetVertexColor = function(self, r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a end,
        GetVertexColor = function(self) return self.r, self.g, self.b, self.a end,
        SetTexCoord = function(self, ...) self.texCoord = { ... } end,
        SetColorTexture = function(self, r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a end,
        SetBlendMode = function(self, m) self.blend = m end,
        SetAtlas = function(self, a) self.atlas = a end,
        SetDesaturated = function() end,
    }
    local fontStringMethods = {
        SetFont = function(self, path, size, flags) self.font, self.fontSize, self.fontFlags = path, size, flags end,
        GetFont = function(self) return self.font, self.fontSize, self.fontFlags end,
        SetText = function(self, t) self.text = t end,
        GetText = function(self) return self.text end,
        SetTextColor = function(self, r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a end,
        GetTextColor = function(self) return self.r, self.g, self.b, self.a end,
        SetJustifyH = function(self, j) self.justifyH = j end,
        SetJustifyV = function(self, j) self.justifyV = j end,
        SetFontObject = function(self, o) self.fontObject = o end,
        GetStringWidth = function() return 20 end,
        GetStringHeight = function() return 12 end,
        SetWordWrap = function() end,
        SetNonSpaceWrap = function() end,
        SetMaxLines = function() end,
    }
    local function makeClass(...)
        local cls = {}
        for i = 1, select("#", ...) do
            for name, fn in pairs((select(i, ...))) do
                local key = ":" .. name
                cls[name] = function(...)
                    count(calls, key)
                    return fn(...)
                end
            end
        end
        return setmetatable(cls, {
            __index = function(t, name)
                if type(name) ~= "string" or not name:match("^%u") then return nil end
                local key = "?:" .. name
                local fn = function(self)
                    count(calls, key)
                    if name:match("^Get.*Texture$") or name:match("^Get.*FontString$") then
                        local holder = rawget(self, "stubChildren")
                        if not holder then
                            holder = {}
                            rawset(self, "stubChildren", holder)
                        end
                        holder[name] = holder[name] or M.newRegion(world, "Texture", self)
                        return holder[name]
                    end
                end
                rawset(t, name, fn)
                return fn
            end,
        })
    end
    world.classes = {
        Frame = makeClass(regionMethods, frameMethods, textureMethods, fontStringMethods),
        Texture = makeClass(regionMethods, textureMethods),
        FontString = makeClass(regionMethods, fontStringMethods),
    }
end

function M.newRegion(world, objectType, parent, name, layer)
    local cls = world.classes[objectType] or world.classes.Frame
    local r = setmetatable({
        objectType = objectType,
        parent = parent,
        name = name,
        layer = layer,
        shown = true,
        points = {},
        pointPool = {},
        scripts = {},
        events = {},
    }, { __index = cls })
    world.serial = (world.serial or 0) + 1
    r.serial = world.serial
    if objectType ~= "Texture" and objectType ~= "FontString" then
        world.frames[#world.frames + 1] = r
    end
    return r
end

function M.newGeneric(world, objectType)
    return M.newRegion(world, objectType, nil, nil, nil)
end

function M.trackEventFrame(world, frame)
    if world.eventFrames[frame] then return end
    world.eventFrames[frame] = true
    local list = world.eventFrameList
    list[#list + 1] = frame
    table.sort(list, function(a, b) return a.serial < b.serial end)
end

function M.call(world, fn, ...)
    if not world.catchErrors then return fn(...) end
    local ok, err = pcall(fn, ...)
    if not ok then world.errors[#world.errors + 1] = tostring(err) end
end

function M.fire(world, event, ...)
    local list = world.eventFrameList
    local unit = ...
    for i = 1, #list do
        local f = list[i]
        local reg = f.events[event]
        if reg then
            local deliver = true
            if type(reg) == "table" and #reg > 0 then
                deliver = false
                for j = 1, #reg do
                    if reg[j] == unit then deliver = true end
                end
            end
            if deliver then
                world.delivered = world.delivered + 1
                local script = f.scripts.OnEvent
                if script and not world.scriptsOff then M.call(world, script, f, event, ...) end
            end
        end
    end
end

function M.runTimers(world)
    local timers = world.timers
    local i = 1
    while i <= #timers do
        local t = timers[i]
        if t.due <= world.now then
            table.remove(timers, i)
            if not t.cancelled then
                if t.interval then
                    t.due = t.due + t.interval
                    timers[#timers + 1] = t
                end
                if not world.scriptsOff then M.call(world, t.fn, t.handle) end
            end
        else
            i = i + 1
        end
    end
end

function M.step(world, dt)
    world.now = world.now + dt
    M.runTimers(world)
    local frames = world.frames
    for i = 1, #frames do
        local f = frames[i]
        local script = f.scripts.OnUpdate
        if script and not world.scriptsOff and isVisible(f) then
            M.call(world, script, f, dt)
        end
    end
end

local function unitRec(world, token)
    if token == nil then return nil end
    return world.units[token]
end

local function installUnitAPI(world, env)
    local function R(token) return unitRec(world, token) end
    env.UnitExists = api(world, "UnitExists", function(t) return R(t) ~= nil end)
    env.UnitIsUnit = api(world, "UnitIsUnit", function(a, b)
        local ra, rb = R(a), R(b)
        return ra ~= nil and ra == rb
    end)
    env.UnitIsDead = api(world, "UnitIsDead", function(t) local r = R(t) return r and r.dead or false end)
    env.UnitIsDeadOrGhost = api(world, "UnitIsDeadOrGhost", function(t) local r = R(t) return r and r.dead or false end)
    env.UnitCanAttack = api(world, "UnitCanAttack", function(_, t) local r = R(t) return r and r.canAttack or false end)
    env.UnitCanAssist = api(world, "UnitCanAssist", function(_, t) local r = R(t) return r and r.canAssist or false end)
    env.UnitIsEnemy = api(world, "UnitIsEnemy", function(_, t) local r = R(t) return r and r.isEnemy or false end)
    env.UnitIsPlayer = api(world, "UnitIsPlayer", function(t) local r = R(t) return r and r.isPlayer or false end)
    env.UnitClassification = api(world, "UnitClassification", function(t) local r = R(t) return r and r.classification or "normal" end)
    env.UnitReaction = api(world, "UnitReaction", function(_, t) local r = R(t) return r and r.reaction end)
    env.UnitThreatSituation = api(world, "UnitThreatSituation", function(_, t) local r = R(t) return r and r.threat end)
    env.UnitIsTapDenied = api(world, "UnitIsTapDenied", function(t) local r = R(t) return r and r.tapDenied or false end)
    env.UnitClass = api(world, "UnitClass", function(t) local r = R(t) if r then return r.class, r.class end end)
    env.UnitRace = api(world, "UnitRace", function(t) local r = R(t) if r then return r.race, r.race end end)
    env.UnitLevel = api(world, "UnitLevel", function(t) local r = R(t) return r and r.level or 0 end)
    env.GetUnitName = api(world, "GetUnitName", function(t) local r = R(t) return r and r.name end)
    env.UnitGUID = api(world, "UnitGUID", function(t) local r = R(t) return r and r.guid end)
    env.UnitIsVisible = api(world, "UnitIsVisible", function(t) return R(t) ~= nil end)
    env.InCombatLockdown = api(world, "InCombatLockdown", function() return world.inCombat end)
    env.issecretvalue = api(world, "issecretvalue", function(v) return world.secrets[v] == true end)
    env.CheckInteractDistance = api(world, "CheckInteractDistance", function(t, index)
        local r = R(t)
        if not r then return false end
        local race = world.player.race
        local ranges = (race == "Tauren" and { [3] = 6, [4] = 25 }) or (race == "Scourge" and { [3] = 7, [4] = 27 }) or { [3] = 8, [4] = 28 }
        return r.distance <= (ranges[index] or 0)
    end)
    env.C_NamePlate = apiTable(world, "C_NamePlate", {
        GetNamePlateForUnit = function(t, includeForbidden)
            local r = R(t)
            local plate = r and r.plate
            if plate and plate.forbidden and not includeForbidden then return nil end
            return plate
        end,
    })
end

local function installSpellAPI(world, env)
    env.Enum = {
        SpellBookSpellBank = { Player = 0, Pet = 1 },
        SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 },
        AddOnProfilerMetric = { SessionAverageTime = 0, RecentAverageTime = 1, PeakTime = 4, CountTimeOver1Ms = 5 },
    }
    env.C_SpellBook = apiTable(world, "C_SpellBook", {
        GetNumSpellBookSkillLines = function() return 2 end,
        GetSpellBookSkillLineInfo = function(i)
            local half = math.floor(#world.spellbook / 2)
            if i == 1 then
                return { name = "General", iconID = 1, itemIndexOffset = 0, numSpellBookItems = half }
            end
            return { name = "Class", iconID = 2, itemIndexOffset = half, numSpellBookItems = #world.spellbook - half }
        end,
        GetSpellBookItemName = function(i)
            local e = world.spellbook[i]
            return e and e.name
        end,
        GetSpellBookItemInfo = function(i)
            local e = world.spellbook[i]
            if not e then return nil end
            return { itemType = e.itemType or 1, spellID = e.spellID, isOffSpec = e.isOffSpec or false, name = e.name, actionID = e.spellID }
        end,
    })
    env.C_Spell = apiTable(world, "C_Spell", {
        GetSpellInfo = function(sid)
            local s = world.spellDB[sid]
            if not s then return nil end
            return { name = s.name, iconID = sid, castTime = 0, minRange = s.minRange, maxRange = s.maxRange, spellID = sid, originalIconID = sid }
        end,
        IsSpellInRange = function(sid, t)
            local r = unitRec(world, t)
            local s = world.spellDB[sid]
            if not r or not s then return nil end
            local maxRange = s.maxRange == 0 and 2 or s.maxRange
            return r.distance <= maxRange and r.distance >= s.minRange
        end,
    })
    env.C_Item = apiTable(world, "C_Item", {
        IsItemInRange = function(item, t)
            local r = unitRec(world, t)
            if not r then return nil end
            local friend, harm = world.itemFriendRange[item], world.itemHarmRange[item]
            local range
            if r.canAttack then range = harm or friend else range = friend or harm end
            if not range then return nil end
            return r.distance <= range
        end,
        IsItemDataCachedByID = function(item) return world.itemCached[item] == true end,
        GetItemInfo = function(item)
            if world.itemCached[item] then return "Item" .. item end
            if world.itemRange[item] and not world.itemRequested[item] and not world.itemSilent[item] then
                world.itemRequested[item] = true
                local fails = world.itemFail[item] == true
                world.timers[#world.timers + 1] = {
                    due = world.now + (world.itemDelay or 0.05),
                    fn = function()
                        if not fails then world.itemCached[item] = true end
                        M.fire(world, "GET_ITEM_INFO_RECEIVED", item, not fails)
                    end,
                }
            end
            return nil
        end,
    })
    local mixin = {}
    for i = 1, 48 do
        mixin["Method" .. i] = function() end
    end
    function mixin:IsItemDataCached() return world.itemCached[self.itemID] == true end
    function mixin:IsItemEmpty() return world.itemRange[self.itemID] == nil or world.itemEmpty[self.itemID] == true end
    env.Item = {
        CreateFromItemID = api(world, "Item:CreateFromItemID", function(_, id)
            local item = {}
            for k, v in pairs(mixin) do item[k] = v end
            item.itemID = id
            return item
        end),
    }
    local slotApi = world.inventorySlotApi
    local slotInfo = function(slot) return slot == "HANDSSLOT" and 10 or nil end
    if slotApi == "namespaced" or slotApi == "both" then
        env.C_PaperDollInfo = apiTable(world, "C_PaperDollInfo", { GetInventorySlotInfo = slotInfo })
    end
    if slotApi == "global" or slotApi == "both" then
        env.GetInventorySlotInfo = api(world, "GetInventorySlotInfo", slotInfo)
    end
    env.GetInventoryItemLink = api(world, "GetInventoryItemLink", function() return world.handLink or "item:1001" end)
end

local function installFrameAPI(world, env)
    world.newRegion = function(objectType, parent, name)
        local r = M.newRegion(world, objectType, parent, name)
        if name then env[name] = r end
        return r
    end
    env.CreateFrame = api(world, "CreateFrame", function(objectType, name, parent)
        return world.newRegion(objectType or "Frame", parent, name)
    end)
    env.UIParent = world.newRegion("Frame", nil, "UIParent")
    env.WorldFrame = world.newRegion("Frame", nil, "WorldFrame")
    env.GameFontNormal = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
    env.GameFontNormalSmall = env.GameFontNormal
    env.GameFontHighlight = env.GameFontNormal
    env.GameFontHighlightSmall = env.GameFontNormal
    env.ChatFontNormal = env.GameFontNormal
end

local function installTimerAPI(world, env)
    local function schedule(delay, fn, interval)
        world.timerSeq = world.timerSeq + 1
        local t = { due = world.now + delay, fn = fn, interval = interval }
        local handle = {
            Cancel = function() t.cancelled = true end,
            IsCancelled = function() return t.cancelled == true end,
        }
        t.handle = handle
        world.timers[#world.timers + 1] = t
        return handle
    end
    env.C_Timer = apiTable(world, "C_Timer", {
        After = function(delay, fn) schedule(delay, fn) end,
        NewTimer = function(delay, fn) return schedule(delay, fn) end,
        NewTicker = function(interval, fn) return schedule(interval, fn, interval) end,
    })
    env.GetTime = api(world, "GetTime", function() return world.now end)
    env.GetTimePreciseSec = env.GetTime
end

local function installMisc(world, env)
    env.print = api(world, "print", function(...)
        world.prints = world.prints + 1
        local log = world.printLog
        if log then
            local parts = {}
            for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
            log[#log + 1] = table.concat(parts, " ")
        end
    end)
    env.GetCVar = api(world, "GetCVar", function(name) return world.cvars[name] end)
    env.GetBuildInfo = function() return "12.1.7", "60000", "Dec 1 2026", 120107 end
    env.GetLocale = function() return "enUS" end
    env.WOW_PROJECT_ID = 1
    env.WOW_PROJECT_MAINLINE = 1
    env.WOW_PROJECT_CLASSIC = 2
    env.WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5
    env.WOW_PROJECT_CATACLYSM_CLASSIC = 14
    env.FACTION_BAR_COLORS = {
        { r = 0.8, g = 0.3, b = 0.22 }, { r = 0.8, g = 0.3, b = 0.22 }, { r = 0.75, g = 0.27, b = 0 },
        { r = 0.9, g = 0.7, b = 0 }, { r = 0, g = 0.6, b = 0.1 }, { r = 0, g = 0.6, b = 0.1 },
        { r = 0, g = 0.6, b = 0.1 }, { r = 0, g = 0.6, b = 0.1 },
    }
    env.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 0.25, g = 0.78, b = 0.92 } end })
    env.SlashCmdList = {}
    env.hash_SlashCmdList = {}
    env.Settings = apiTable(world, "Settings", {
        OpenToCategory = function() end,
        RegisterCanvasLayoutCategory = function(frame, name) return { ID = name, frame = frame, GetID = function(self) return self.ID end } end,
        RegisterCanvasLayoutSubcategory = function(_, frame, name) return { ID = name, frame = frame, GetID = function(self) return self.ID end } end,
        RegisterAddOnCategory = function() end,
        GetCategory = function() return nil end,
    })
    env.hooksecurefunc = function() end
    env.securecallfunction = function(fn, ...) return fn(...) end
    env.securecall = function(fn, ...) if type(fn) == "function" then return fn(...) end end
    env.geterrorhandler = function() return function(e) error(e, 0) end end
    env.seterrorhandler = function() end
    env.debugstack = function() return "" end
    env.issecurevariable = function() return true end
    env.IsLoggedIn = function() return world.loggedIn == true end
    env.PlaySound = function() end
    env.CreateFont = function(name)
        local f = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end, SetFont = function() end, CopyFontObject = function() end, SetJustifyH = function() end }
        if name then env[name] = f end
        return f
    end
    env.UpdateAddOnMemoryUsage = function() end
    env.GetAddOnMemoryUsage = function() return 0 end
    env.C_AddOnProfiler = { GetAddOnMetric = api(world, "C_AddOnProfiler.GetAddOnMetric", function(_, metric) return metric / 8 end) }
    env.SOUNDKIT = setmetatable({}, { __index = function() return 0 end })
    env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    env.ACCEPT, env.CANCEL, env.OKAY, env.CLOSE, env.DEFAULT = "Accept", "Cancel", "Okay", "Close", "Default"
end

local function installLua(world, env)
    for _, k in ipairs({
        "assert", "error", "ipairs", "next", "pairs", "pcall", "xpcall", "rawequal", "rawget", "rawset",
        "select", "setmetatable", "getmetatable", "tonumber", "tostring", "type", "string", "table", "math",
        "coroutine",
    }) do
        env[k] = _G[k]
    end
    env.unpack = table.unpack
    env.getfenv = function() return env end
    env.setfenv = function() end
    env.loadstring = function(s, name) return load(s, name, "t", env) end
    env.collectgarbage = function() return 0 end
    env.bit = { band = function(a, b) return a & b end, bor = function(a, b) return a | b end, bnot = function(a) return ~a end }
    env.tinsert, env.tremove, env.sort = table.insert, table.remove, table.sort
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    env.table = setmetatable({ wipe = env.wipe }, { __index = table })
    env.format, env.strfind, env.strmatch, env.strlower, env.strupper, env.strsub, env.strlen, env.strrep, env.gsub =
        string.format, string.find, string.match, string.lower, string.upper, string.sub, string.len, string.rep, string.gsub
    env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    getmetatable("").__index.trim = env.strtrim
    env.strsplit = function(sep, s)
        local out = {}
        for piece in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = piece end
        return table.unpack(out)
    end
    env.strjoin = function(sep, ...) return table.concat({ ... }, sep) end
    env.floor, env.ceil, env.min, env.max, env.abs = math.floor, math.ceil, math.min, math.max, math.abs
    env._G = env
    setmetatable(env, {
        __index = function(_, k)
            world.missing[k] = true
            return nil
        end,
    })
end

function M.applyFixture(world, fixture)
    world.fixture = fixture
    world.spellDB = fixture.spells
    world.friendBuckets = fixture.friendBuckets
    world.harmBuckets = fixture.harmBuckets
    world.itemFriendRange, world.itemHarmRange = {}, {}
    for _, pair in ipairs({ { world.friendBuckets, world.itemFriendRange }, { world.harmBuckets, world.itemHarmRange } }) do
        for _, b in ipairs(pair[1]) do
            for _, item in ipairs(b.items) do
                world.itemRange[item] = world.itemRange[item] or b.range
                pair[2][item] = pair[2][item] or b.range
            end
        end
    end
end

function M.cacheFirstItems(world)
    for _, buckets in ipairs({ world.friendBuckets, world.harmBuckets }) do
        for _, b in ipairs(buckets) do
            if b.items[1] then world.itemCached[b.items[1]] = true end
        end
    end
end

function M.buildSpellbook(world, classSpellIDs, filler)
    local book = {}
    local n = filler + #classSpellIDs
    local stride = math.max(1, math.floor(n / (#classSpellIDs + 1)))
    local nextSpell = 1
    for i = 1, n do
        if nextSpell <= #classSpellIDs and i % stride == 0 then
            local sid = classSpellIDs[nextSpell]
            book[i] = { name = world.spellDB[sid].name, spellID = sid }
            nextSpell = nextSpell + 1
        else
            book[i] = { name = "Filler Spell " .. i, spellID = 900000 + i }
        end
    end
    while nextSpell <= #classSpellIDs do
        local sid = classSpellIDs[nextSpell]
        book[#book + 1] = { name = world.spellDB[sid].name, spellID = sid }
        nextSpell = nextSpell + 1
    end
    world.spellbook = book
end

function M.newUnit(world, spec)
    world.unitSerial = (world.unitSerial or 0) + 1
    local u = {
        guid = spec.guid or string.format("Creature-0-3767-2552-13817-%d-0000%06X", 200000 + world.unitSerial, world.unitSerial),
        name = spec.name or ("Mob " .. world.unitSerial),
        level = spec.level or 80,
        isPlayer = spec.isPlayer or false,
        class = spec.class or "WARRIOR",
        race = spec.race or "Human",
        canAttack = spec.canAttack ~= false,
        canAssist = spec.canAssist or false,
        isEnemy = spec.isEnemy ~= false,
        reaction = spec.reaction or 2,
        classification = spec.classification or "normal",
        dead = spec.dead or false,
        tapDenied = spec.tapDenied or false,
        threat = spec.threat,
        distance = spec.distance or 20,
    }
    if spec.secretGuid then
        u.guid = setmetatable({}, { __concat = function() error("concatenated a secret GUID") end })
        world.secrets[u.guid] = true
    end
    return u
end

function M.addPlate(world, unit, opts)
    for i = 1, 40 do
        local token = "nameplate" .. i
        if not world.units[token] then
            local plate = world.plates[i]
            if not plate then
                plate = world.newRegion("Frame", world.env.WorldFrame, "NamePlate" .. i)
                plate.width = 110
                world.plates[i] = plate
            end
            plate.forbidden = opts and opts.forbidden or false
            plate.shown = true
            world.units[token] = unit
            unit.plate = plate
            unit.token = token
            M.fire(world, "NAME_PLATE_UNIT_ADDED", token)
            return token
        end
    end
    error("more than 40 nameplates")
end

function M.removePlate(world, unit)
    local token = unit.token
    if not token then return end
    M.fire(world, "NAME_PLATE_UNIT_REMOVED", token)
    world.units[token] = nil
    unit.plate.shown = false
    unit.plate = nil
    unit.token = nil
end

function M.setTarget(world, unit)
    world.units.target = unit
    M.fire(world, "PLAYER_TARGET_CHANGED")
end

function M.new(opts)
    local world = newWorld()
    world.inventorySlotApi = opts.inventorySlotApi or "namespaced"
    world.itemRequested = {}
    world.itemFail = {}
    world.itemEmpty = {}
    world.itemSilent = {}
    local env = {}
    world.env = env
    buildClasses(world)
    installLua(world, env)
    installFrameAPI(world, env)
    installTimerAPI(world, env)
    installUnitAPI(world, env)
    installSpellAPI(world, env)
    installMisc(world, env)
    world.player = M.newUnit(world, { name = "Player", class = opts.class or "MAGE", race = opts.race or "Human", canAttack = false, isEnemy = false, canAssist = true, isPlayer = true, distance = 0 })
    world.units.player = world.player
    return world
end

function M.resetCalls(world)
    local calls = world.calls
    for k in pairs(calls) do calls[k] = nil end
end

return M
