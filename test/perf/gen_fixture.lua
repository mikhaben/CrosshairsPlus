local libPath, outPath = arg[1], arg[2]
local f = assert(io.open(libPath, "rb"))
local text = f:read("a")
f:close()

local lines = {}
for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end

local flags = { isRetail = true, isEra = false, isTBC = false, isCata = false, isMidnight = true }
local function evalCond(cond)
    local neg, name = cond:match("^(not )(%w+)$")
    if not neg then name = cond end
    local v = flags[name]
    assert(v ~= nil, "unknown condition " .. cond)
    if neg then return not v end
    return v
end

local spells, classSpells = {}, {}
local stack = {}
local function active()
    for i = 1, #stack do
        if not stack[i] then return false end
    end
    return true
end

local function rangeOf(comment)
    if comment:find("Melee Range") then return 0, 0 end
    local a, b = comment:match("%((%d+)%-(%d+) yards")
    if a then return tonumber(a), tonumber(b) end
    local m = comment:match("%((%d+)[/ ]")
    return 0, tonumber(m) or 0
end

local inSpells = false
for _, line in ipairs(lines) do
    if line:match("^local MeleeRange") then inSpells = true end
    if line:match("^%-%- Items") then inSpells = false end
    if inSpells then
        local cond = line:match("^if (.-) then$")
        if cond then
            stack[#stack + 1] = evalCond(cond)
        elseif line:match("^else") then
            stack[#stack] = not stack[#stack]
        elseif line == "end" then
            stack[#stack] = nil
        else
            local kind, class, sid, comment = line:match("^%s*tinsert%((%a+)Spells%.(%u+), (%d+)%) %-%- (.*)$")
            if kind and active() then
                sid = tonumber(sid)
                local minR, maxR = rangeOf(comment)
                spells[sid] = spells[sid] or { name = comment:match("^(.-) %(") or comment, minRange = minR, maxRange = maxR }
                classSpells[class] = classSpells[class] or { Friend = {}, Harm = {}, Res = {}, Pet = {} }
                local list = classSpells[class][kind]
                list[#list + 1] = sid
            end
        end
    end
end
spells[28880] = { name = "Gift of the Naaru", minRange = 0, maxRange = 40 }

local function itemSection(startPattern)
    local i = 1
    while lines[i] and not lines[i]:match(startPattern) do i = i + 1 end
    while lines[i] and lines[i] ~= "else" do i = i + 1 end
    local buckets, bucket = {}, nil
    i = i + 1
    while lines[i] and lines[i] ~= "end" do
        local range = lines[i]:match("^%s+%[(%d+)%] = {")
        if range then
            bucket = { range = tonumber(range), items = {} }
            buckets[#buckets + 1] = bucket
        else
            local item = lines[i]:match("^%s+(%d+),")
            if item and bucket then bucket.items[#bucket.items + 1] = tonumber(item) end
        end
        i = i + 1
    end
    return buckets
end

local out = { "return {" }
local function emit(s) out[#out + 1] = s end
emit("    spells = {")
local sids = {}
for sid in pairs(spells) do sids[#sids + 1] = sid end
table.sort(sids)
for _, sid in ipairs(sids) do
    local s = spells[sid]
    emit(string.format("        [%d] = { name = %q, minRange = %d, maxRange = %d },", sid, s.name, s.minRange, s.maxRange))
end
emit("    },")
emit("    classSpells = {")
local classes = {}
for c in pairs(classSpells) do classes[#classes + 1] = c end
table.sort(classes)
for _, c in ipairs(classes) do
    local cs = classSpells[c]
    emit(string.format("        %s = {", c))
    for _, kind in ipairs({ "Friend", "Harm", "Res", "Pet" }) do
        emit(string.format("            %s = { %s },", kind, table.concat(cs[kind], ", ")))
    end
    emit("        },")
end
emit("    },")
for _, section in ipairs({ { "friendBuckets", "^local FriendItems" }, { "harmBuckets", "^local HarmItems" } }) do
    emit(string.format("    %s = {", section[1]))
    for _, b in ipairs(itemSection(section[2])) do
        emit(string.format("        { range = %d, items = { %s } },", b.range, table.concat(b.items, ", ")))
    end
    emit("    },")
end
emit("}")
local o = assert(io.open(outPath, "wb"))
o:write(table.concat(out, "\n"), "\n")
o:close()
