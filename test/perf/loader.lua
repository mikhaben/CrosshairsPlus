local M = {}

local function readFile(path)
    local f = assert(io.open(path, "rb"), "cannot open " .. path)
    local text = f:read("a")
    f:close()
    return text
end
M.readFile = readFile

local function dirname(path)
    return path:match("^(.*)/[^/]*$") or "."
end

local function normalize(path)
    return (path:gsub("\\", "/"))
end

function M.parseXml(text)
    text = text:gsub("<!%-%-.-%-%->", ""):gsub("<%?.-%?>", "")
    local root = { tag = "#root", children = {} }
    local stack = { root }
    for close, tag, attrs, selfClose in text:gmatch("<(/?)([%w_:]+)(.-)(/?)>") do
        if close == "/" then
            stack[#stack] = nil
        else
            local node = { tag = tag, attrs = {}, children = {} }
            for k, v in attrs:gmatch('([%w_:]+)%s*=%s*"([^"]*)"') do node.attrs[k] = v end
            local parent = stack[#stack]
            parent.children[#parent.children + 1] = node
            if selfClose ~= "/" then stack[#stack + 1] = node end
        end
    end
    return root
end

local function find(node, tag)
    for _, c in ipairs(node.children) do
        if c.tag == tag then return c end
    end
end

local function absDimension(node)
    local size = node and find(node, "Size")
    if not size then return nil end
    local abs = find(size, "AbsDimension")
    local a = abs and abs.attrs or size.attrs
    return tonumber(a.x), tonumber(a.y)
end

local function resolveRelative(frame, key)
    if not key then return nil end
    local k = key:match("^%$parent%.(.+)$")
    return k and frame[k] or nil
end

local function applyAnchors(frame, region, node)
    local anchors = find(node, "Anchors")
    if not anchors then return end
    for _, a in ipairs(anchors.children) do
        local at = a.attrs
        region.points[at.point] = { resolveRelative(frame, at.relativeKey), at.relativePoint or at.point, tonumber(at.x) or 0, tonumber(at.y) or 0 }
    end
end

local function buildFrame(world, node)
    local env = world.env
    local at = node.attrs
    local parent = at.parent and env[at.parent] or env.UIParent
    local frame = world.newRegion("Frame", parent, at.name)
    frame.shown = at.hidden ~= "true"
    frame.strata = at.frameStrata
    frame.width, frame.height = absDimension(node)
    local layers = find(node, "Layers")
    if layers then
        for _, layer in ipairs(layers.children) do
            for _, el in ipairs(layer.children) do
                local objectType = el.tag == "FontString" and "FontString" or "Texture"
                local r = (require("wow")).newRegion(world, objectType, frame, nil, layer.attrs.level)
                r.texture = el.attrs.file
                r.width, r.height = absDimension(el)
                if el.attrs.parentKey then frame[el.attrs.parentKey] = r end
                applyAnchors(frame, r, el)
            end
        end
    end
    return frame
end

local function loadLua(world, path, addonName, ns)
    local text = readFile(path)
    local chunk = assert(load(text, "@" .. path, "t", world.env))
    require("wow").call(world, chunk, addonName, ns)
end

local function measure(world, label, fn)
    collectgarbage("collect")
    collectgarbage("collect")
    local m0 = collectgarbage("count")
    local t0 = os.clock()
    fn()
    local t1 = os.clock()
    collectgarbage("collect")
    collectgarbage("collect")
    local m1 = collectgarbage("count")
    world.loadLog[#world.loadLog + 1] = { label = label, ms = (t1 - t0) * 1000, kb = m1 - m0 }
end

local function loadXml(world, path, addonName, ns, root, group)
    local tree = M.parseXml(readFile(path))
    local base = dirname(path)
    local function walk(node)
        for _, c in ipairs(node.children) do
            if c.tag == "Script" and c.attrs.file then
                local p = base .. "/" .. normalize(c.attrs.file)
                M.loadFile(world, p, addonName, ns, root, group)
            elseif c.tag == "Include" and c.attrs.file then
                M.loadFile(world, base .. "/" .. normalize(c.attrs.file), addonName, ns, root, group)
            elseif c.tag == "Frame" then
                buildFrame(world, c)
            else
                walk(c)
            end
        end
    end
    walk(tree)
end

function M.loadFile(world, path, addonName, ns, root, group)
    local rel = path:sub(#root + 2)
    local label = group or rel
    local fn
    if path:match("%.xml$") then
        fn = function() loadXml(world, path, addonName, ns, root, label) end
    else
        fn = function() loadLua(world, path, addonName, ns) end
    end
    if group then
        fn()
    else
        measure(world, label, fn)
    end
end

function M.parseToc(path)
    local toc = { files = {}, meta = {} }
    for line in (readFile(path) .. "\n"):gmatch("(.-)\r?\n") do
        local key, value = line:match("^##%s*([^:]+):%s*(.-)%s*$")
        if key then
            toc.meta[key] = value
        elseif line ~= "" and not line:match("^#") then
            toc.files[#toc.files + 1] = normalize(line)
        end
    end
    return toc
end

local function libGroup(file)
    local lib = file:match("^Libs/([^/]+)/")
    return lib and ("Libs/" .. lib) or nil
end

function M.loadAddon(world, root, name)
    local dir = root .. "/" .. name
    local toc = M.parseToc(dir .. "/" .. name .. ".toc")
    world.tocs[name] = toc
    local ns = {}
    world.namespaces = world.namespaces or {}
    world.namespaces[name] = ns
    for _, file in ipairs(toc.files) do
        local group = libGroup(file)
        local path = dir .. "/" .. file
        if group then
            measure(world, name .. "/" .. group .. " (" .. file:match("[^/]+$") .. ")", function()
                M.loadFile(world, path, name, ns, dir, group)
            end)
        else
            M.loadFile(world, path, name, ns, dir, nil)
            world.loadLog[#world.loadLog].label = name .. "/" .. file
        end
    end
    world.loaded[name] = true
    return ns
end

function M.installAddOnAPI(world, root)
    local env = world.env
    local wowApi = require("wow")
    local function exists(name)
        local f = io.open(root .. "/" .. name .. "/" .. name .. ".toc", "r")
        if f then f:close() return true end
        return false
    end
    local calls = world.calls
    local function counted(name, fn)
        return function(...)
            calls[name] = (calls[name] or 0) + 1
            return fn(...)
        end
    end
    env.C_AddOns = {
        GetAddOnMetadata = counted("C_AddOns.GetAddOnMetadata", function(name, key)
            if not world.tocs[name] then world.tocs[name] = M.parseToc(root .. "/" .. name .. "/" .. name .. ".toc") end
            return world.tocs[name].meta[key]
        end),
        GetAddOnEnableState = counted("C_AddOns.GetAddOnEnableState", function(name)
            if world.disabledAddons and world.disabledAddons[name] then return 0 end
            return exists(name) and 2 or 0
        end),
        LoadAddOn = counted("C_AddOns.LoadAddOn", function(name)
            if world.loaded[name] then return true end
            if not exists(name) or (world.disabledAddons and world.disabledAddons[name]) then return false, "MISSING" end
            M.loadAddon(world, root, name)
            wowApi.fire(world, "ADDON_LOADED", name)
            return true
        end),
        IsAddOnLoaded = counted("C_AddOns.IsAddOnLoaded", function(name) return world.loaded[name] == true end),
    }
end

return M
