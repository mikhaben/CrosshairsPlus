local libPath, outPath = arg[1], arg[2]
assert(libPath and outPath, "usage: lua test/perf/gen_range_data.lua <LibRangeCheck-3.0.lua> <RangeData.lua>")
local f = assert(io.open(libPath, "rb"))
local text = f:read("a")
f:close()

local lines = {}
for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end

local CLASSES = { "EVOKER", "DEATHKNIGHT", "DEMONHUNTER", "DRUID", "HUNTER", "SHAMAN", "MAGE", "PALADIN", "PRIEST", "WARLOCK", "WARRIOR", "MONK", "ROGUE" }
local flags = { isRetail = true, isEra = false, isTBC = false, isCata = false }
local lists = { Friend = {}, Harm = {}, Res = {}, Pet = {} }
for _, kind in pairs(lists) do
    for _, c in ipairs(CLASSES) do kind[c] = {} end
end

local stack, inSpells = {}, false
local function active()
    for i = 1, #stack do
        if not stack[i] then return false end
    end
    return true
end
for _, line in ipairs(lines) do
    if line:match("^local MeleeRange") then inSpells = true end
    if line:match("^%-%- Items") then inSpells = false end
    if inSpells then
        local cond = line:match("^if (.-) then$")
        if cond then
            local neg, name = cond:match("^(not )(%w+)$")
            local v = flags[name or cond]
            assert(v ~= nil, "unknown condition " .. cond)
            if neg then v = not v end
            stack[#stack + 1] = v
        elseif line:match("^else") then
            stack[#stack] = not stack[#stack]
        elseif line == "end" then
            stack[#stack] = nil
        else
            local kind, class, sid = line:match("^%s*tinsert%((%a+)Spells%.(%u+), (%d+)%)")
            if kind and active() then
                local list = lists[kind][class]
                list[#list + 1] = tonumber(sid)
            end
        end
    end
end
assert(text:find("for _, v in pairs%(FriendSpells%) do\n  tinsert%(v, 28880%)"), "Gift of the Naaru loop moved")
for _, c in ipairs(CLASSES) do
    local list = lists.Friend[c]
    list[#list + 1] = 28880
end

local function itemSection(startPattern)
    local i = 1
    while lines[i] and not lines[i]:match(startPattern) do i = i + 1 end
    while lines[i] and lines[i] ~= "else" do i = i + 1 end
    local order, byRange, bucket = {}, {}, nil
    i = i + 1
    while lines[i] and lines[i] ~= "end" do
        local range = lines[i]:match("^%s+%[(%d+)%] = {")
        if range then
            range = tonumber(range)
            bucket = {}
            if not byRange[range] then order[#order + 1] = range end
            byRange[range] = bucket
        else
            local item = lines[i]:match("^%s+(%d+),")
            if item and bucket then bucket[#bucket + 1] = tonumber(item) end
        end
        i = i + 1
    end
    return order, byRange
end

local function interact(pattern)
    local block = text:match(pattern)
    local t = {}
    for index, range in block:gmatch("\n%s+%[(%d)%] = (%d+),") do t[#t + 1] = string.format("[%s] = %s", index, range) end
    return "{ " .. table.concat(t, ", ") .. " }"
end

local out = { "local _, RangeNS = ...", "" }
local function emit(s) out[#out + 1] = s end
emit(string.format("RangeNS.MeleeRange = %s", text:match("\nlocal MeleeRange = (%d+)")))
emit("RangeNS.DefaultInteractList = " .. interact("local DefaultInteractList = (%b{})"))
emit("RangeNS.InteractLists = {")
emit("    Tauren = " .. interact("Tauren = (%b{})") .. ",")
emit("    Scourge = " .. interact("Scourge = (%b{})") .. ",")
emit("}")
for _, kind in ipairs({ "Friend", "Harm", "Res", "Pet" }) do
    emit("")
    emit(string.format("RangeNS.%sSpells = {", kind))
    for _, c in ipairs(CLASSES) do
        emit(string.format("    %s = { %s },", c, table.concat(lists[kind][c], ", ")))
    end
    emit("}")
end
for _, section in ipairs({ { "FriendItems", "^local FriendItems" }, { "HarmItems", "^local HarmItems" } }) do
    local order, byRange = itemSection(section[2])
    emit("")
    emit(string.format("RangeNS.%s = {", section[1]))
    for _, range in ipairs(order) do
        local items = byRange[range]
        emit(string.format("    [%d] = {", range))
        for i = 1, #items, 10 do
            local chunk = {}
            for j = i, math.min(i + 9, #items) do chunk[#chunk + 1] = tostring(items[j]) end
            emit("        " .. table.concat(chunk, ", ") .. ",")
        end
        emit("    },")
    end
    emit("}")
end
local o = assert(io.open(outPath, "wb"))
o:write(table.concat(out, "\n"), "\n")
o:close()
