local _, RangeNS = ...

local UPDATE_DELAY = 0.5
local ITEM_REQUEST_TIMEOUT = 10.0
local MeleeRange = RangeNS.MeleeRange

local _G = _G
local next, pairs, type, tremove, wipe = next, pairs, type, tremove, wipe
local math_floor = math.floor
local C_Item = C_Item
local UnitCanAttack = UnitCanAttack
local UnitCanAssist = UnitCanAssist
local UnitExists = UnitExists
local UnitIsUnit = UnitIsUnit
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local InCombatLockdown = InCombatLockdown
local CheckInteractDistance = CheckInteractDistance
local GetInventoryItemLink = GetInventoryItemLink
local GetTime = GetTime

local BOOKTYPE_SPELL = BOOKTYPE_SPELL or Enum.SpellBookSpellBank.Player
local GetSpellBookItemName = GetSpellBookItemName or C_SpellBook.GetSpellBookItemName
local IsSpellBookItemInRange = _G.IsSpellInRange or function(index, _, unit)
    local result = C_Spell.IsSpellInRange(index, unit)
    if result == true then
        return 1
    elseif result == false then
        return 0
    end
    return nil
end
local SPELL_TYPES = { "SPELL", "FUTURESPELL", "PETACTION", "FLYOUT" }
local GetSpellBookItemInfo = _G.GetSpellBookItemInfo or function(index, spellBank)
    if type(spellBank) == "string" then
        spellBank = (spellBank == "spell") and Enum.SpellBookSpellBank.Player or Enum.SpellBookSpellBank.Pet
    end
    local info = C_SpellBook.GetSpellBookItemInfo(index, spellBank)
    if info and SPELL_TYPES[info.itemType or 0] then
        return SPELL_TYPES[info.itemType or 0] or "None", info.spellID, info
    end
end
local GetSpellInfo = _G.GetSpellInfo or function(spellID)
    if not spellID then
        return nil
    end
    local spellInfo = C_Spell.GetSpellInfo(spellID)
    if spellInfo then
        return spellInfo.name, nil, spellInfo.iconID, spellInfo.castTime, spellInfo.minRange, spellInfo.maxRange
    end
end
local GetNumSpellTabs = _G.GetNumSpellTabs or C_SpellBook.GetNumSpellBookSkillLines
local GetSpellTabInfo = _G.GetSpellTabInfo or function(index)
    local skillLineInfo = C_SpellBook.GetSpellBookSkillLineInfo(index)
    if skillLineInfo then
        return skillLineInfo.name, skillLineInfo.iconID, skillLineInfo.itemIndexOffset, skillLineInfo.numSpellBookItems
    end
end
local GetInventorySlotInfo = C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo or _G.GetInventorySlotInfo
local HandSlotId = GetInventorySlotInfo and GetInventorySlotInfo("HANDSSLOT")

local function InCombatLockdownRestriction(unit)
    return InCombatLockdown() and not UnitCanAttack("player", unit)
end

local spellCheckers = setmetatable({}, {
    __index = function(t, spellIdx)
        local checker = function(unit)
            if IsSpellBookItemInRange(spellIdx, BOOKTYPE_SPELL, unit) == 1 then
                return true
            end
        end
        t[spellIdx] = checker
        return checker
    end,
})
local spellWithMinCheckers = {}
local itemCheckers = setmetatable({}, {
    __index = function(t, item)
        local checker = function(unit)
            return C_Item.IsItemInRange(item, unit) or nil
        end
        t[item] = checker
        return checker
    end,
})
local interactCheckers = setmetatable({}, {
    __index = function(t, index)
        local checker = function(unit)
            return CheckInteractDistance(unit, index) and true or false
        end
        t[index] = checker
        return checker
    end,
})

local function getNumSpells()
    local _, _, offset, numSpells = GetSpellTabInfo(GetNumSpellTabs())
    if not offset or not numSpells then
        return 0
    end
    return offset + numSpells
end

local function fixRange(range)
    if range then
        return math_floor(range + 0.5)
    end
end

local SpellBook = {}

function SpellBook:Load(spellLists)
    local names, wanted, pending = {}, {}, 0
    for _, list in pairs(spellLists) do
        for i = 1, #list do
            local sid = list[i]
            if names[sid] == nil then
                local name, _, _, _, minRange, range = GetSpellInfo(sid)
                names[sid] = { name = name, minRange = fixRange(minRange), range = fixRange(range) }
                if name and name ~= "" and not wanted[name] then
                    wanted[name] = true
                    pending = pending + 1
                end
            end
        end
    end
    local found = {}
    local numSpells = pending > 0 and getNumSpells() or 0
    for i = 1, numSpells do
        local spell = GetSpellBookItemName(i, BOOKTYPE_SPELL)
        if wanted[spell] and found[spell] == nil then
            local spellType, spellID, spellInfo = GetSpellBookItemInfo(i, BOOKTYPE_SPELL)
            if spellInfo then
                if Enum.SpellBookItemType and spellInfo.itemType == Enum.SpellBookItemType.Spell and not spellInfo.isOffSpec then
                    found[spell] = spellID
                end
            elseif spellType == "SPELL" then
                found[spell] = i
            end
            if found[spell] then
                pending = pending - 1
                if pending == 0 then break end
            end
        end
    end
    self.data, self.found = names, found
end

function SpellBook:Get(sid)
    local d = self.data[sid]
    return d.name, d.minRange, d.range, d.name and self.found[d.name]
end

local function findMinRangeChecker(origMinRange, origRange, spellList, interactList)
    for i = 1, #spellList do
        local _, minRange, range, spellIdx = SpellBook:Get(spellList[i])
        if range and spellIdx and origMinRange <= range and range <= origRange and minRange == 0 then
            return spellCheckers[spellIdx]
        end
    end
    for index, range in pairs(interactList) do
        if origMinRange <= range and range <= origRange then
            return interactCheckers[index]
        end
    end
end

local function getCheckerForSpellWithMinRange(spellIdx, minRange, range, spellList, interactList)
    local checker = spellWithMinCheckers[spellIdx]
    if checker then
        return checker
    end
    local minRangeChecker = findMinRangeChecker(minRange, range, spellList, interactList)
    if minRangeChecker then
        checker = function(unit)
            if IsSpellBookItemInRange(spellIdx, BOOKTYPE_SPELL, unit) == 1 then
                return true
            elseif minRangeChecker(unit) then
                return true, true
            end
        end
        spellWithMinCheckers[spellIdx] = checker
        return checker
    end
end

local function addChecker(t, range, checker)
    for i = 1, #t do
        local v = t[i]
        if range == v.range then
            return
        end
        if range > v.range then
            table.insert(t, i, { range = range, checker = checker })
            return
        end
    end
    t[#t + 1] = { range = range, checker = checker }
end

local cachedItemPerBucket = {}

local function findCachedItem(items)
    local item = cachedItemPerBucket[items]
    if item then
        return item
    end
    for i = 1, #items do
        item = items[i]
        if Item:CreateFromItemID(item):IsItemDataCached() and C_Item.GetItemInfo(item) then
            cachedItemPerBucket[items] = item
            return item
        end
    end
end

local function createCheckerList(spellList, itemList, interactList)
    local res, resInCombat = {}, {}
    if itemList then
        for range, items in pairs(itemList) do
            local item = findCachedItem(items)
            if item then
                addChecker(res, range, itemCheckers[item])
            end
        end
    end

    if interactList and not next(res) then
        for index, range in pairs(interactList) do
            addChecker(res, range, interactCheckers[index])
        end
    end

    if spellList then
        for i = 1, #spellList do
            local _, minRange, range, spellIdx = SpellBook:Get(spellList[i])
            if spellIdx and range then
                if minRange == 0 then
                    minRange = nil
                end
                if range == 0 then
                    range = MeleeRange
                end
                if minRange then
                    local checker = getCheckerForSpellWithMinRange(spellIdx, minRange, range, spellList, interactList)
                    if checker then
                        addChecker(res, range, checker)
                        addChecker(resInCombat, range, checker)
                    end
                else
                    addChecker(res, range, spellCheckers[spellIdx])
                    addChecker(resInCombat, range, spellCheckers[spellIdx])
                end
            end
        end
    end

    return res, resInCombat
end

local function getRangeWithCheckerList(unit, checkerList)
    local lo, hi = 1, #checkerList
    while lo <= hi do
        local mid = math_floor((lo + hi) / 2)
        if checkerList[mid].checker(unit) then
            lo = mid + 1
        else
            hi = mid - 1
        end
    end
    if #checkerList == 0 then
        return nil, nil
    elseif lo > #checkerList then
        return 0, checkerList[#checkerList].range
    elseif lo <= 1 then
        return checkerList[1].range, nil
    else
        return checkerList[lo].range, checkerList[lo - 1].range
    end
end

local RangeCheck = {}

do
    local interactOnly = createCheckerList(nil, nil, RangeNS.DefaultInteractList)
    RangeCheck.miscRC, RangeCheck.miscRCInCombat = interactOnly, {}
    RangeCheck.friendRC, RangeCheck.friendRCInCombat = interactOnly, {}
    RangeCheck.harmRC, RangeCheck.harmRCInCombat = interactOnly, {}
    RangeCheck.resRC, RangeCheck.resRCInCombat = interactOnly, {}
    RangeCheck.petRC, RangeCheck.petRCInCombat = interactOnly, {}
end

local function getRange(rc, unit)
    local canAssist = UnitCanAssist("player", unit)
    if UnitIsDeadOrGhost(unit) then
        if canAssist then
            return getRangeWithCheckerList(unit, InCombatLockdownRestriction(unit) and rc.resRCInCombat or rc.resRC)
        else
            return getRangeWithCheckerList(unit, InCombatLockdownRestriction(unit) and rc.miscRCInCombat or rc.miscRC)
        end
    end

    if UnitCanAttack("player", unit) then
        return getRangeWithCheckerList(unit, rc.harmRC)
    elseif UnitIsUnit("pet", unit) then
        if InCombatLockdownRestriction(unit) then
            local minRange, maxRange = getRangeWithCheckerList(unit, rc.friendRCInCombat)
            if minRange or maxRange then
                return minRange, maxRange
            else
                return getRangeWithCheckerList(unit, rc.petRCInCombat)
            end
        else
            local minRange, maxRange = getRangeWithCheckerList(unit, rc.friendRC)
            if minRange or maxRange then
                return minRange, maxRange
            else
                return getRangeWithCheckerList(unit, rc.petRC)
            end
        end
    elseif canAssist then
        if InCombatLockdownRestriction(unit) then
            return getRangeWithCheckerList(unit, rc.friendRCInCombat)
        else
            return getRangeWithCheckerList(unit, rc.friendRC)
        end
    else
        return getRangeWithCheckerList(unit, InCombatLockdownRestriction(unit) and rc.miscRCInCombat or rc.miscRC)
    end
end

function RangeCheck:GetRange(unit)
    if not UnitExists(unit) then
        return nil
    end
    return getRange(self, unit)
end

function RangeCheck:Init(forced)
    if self.initialized and not forced then
        return
    end
    self.initialized = true
    local _, playerClass = UnitClass("player")
    local _, playerRace = UnitRace("player")
    local interactList = RangeNS.InteractLists[playerRace] or RangeNS.DefaultInteractList
    local friendSpells, harmSpells = RangeNS.FriendSpells[playerClass], RangeNS.HarmSpells[playerClass]
    local resSpells, petSpells = RangeNS.ResSpells[playerClass], RangeNS.PetSpells[playerClass]
    self.handSlotItem = HandSlotId and GetInventoryItemLink("player", HandSlotId)
    SpellBook:Load({ friendSpells, harmSpells, resSpells, petSpells })
    self.friendRC, self.friendRCInCombat = createCheckerList(friendSpells, RangeNS.FriendItems, interactList)
    self.harmRC, self.harmRCInCombat = createCheckerList(harmSpells, RangeNS.HarmItems, interactList)
    self.miscRC, self.miscRCInCombat = createCheckerList(nil, nil, interactList)
    self.resRC, self.resRCInCombat = createCheckerList(resSpells, nil, interactList)
    self.petRC, self.petRCInCombat = createCheckerList(petSpells, nil, interactList)
end

local pendingItemRequest, itemRequestTimeoutAt, failedItemRequests = {}, {}, {}
local friendItemRequests, harmItemRequests, foundNewItems
local lastUpdate = 0

local function copyItemLists(src)
    local dst = {}
    for range, items in pairs(src) do
        local copy = {}
        for i = 1, #items do copy[i] = items[i] end
        dst[range] = copy
    end
    return dst
end

function RangeCheck:ProcessItemRequests(itemRequests)
    while true do
        local range, items = next(itemRequests)
        if not range then
            return
        end
        while true do
            local i, item = next(items)
            if not i then
                itemRequests[range] = nil
                break
            elseif Item:CreateFromItemID(item):IsItemEmpty() or failedItemRequests[item] then
                tremove(items, i)
            elseif pendingItemRequest[item] and GetTime() < itemRequestTimeoutAt[item] then
                return true
            elseif C_Item.GetItemInfo(item) then
                foundNewItems = true
                itemRequestTimeoutAt[item] = nil
                pendingItemRequest[item] = nil
                itemRequests[range] = nil
                break
            elseif not itemRequestTimeoutAt[item] then
                itemRequestTimeoutAt[item] = GetTime() + ITEM_REQUEST_TIMEOUT
                pendingItemRequest[item] = true
                if not self.frame:IsEventRegistered("GET_ITEM_INFO_RECEIVED") then
                    self.frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
                end
                return true
            elseif GetTime() >= itemRequestTimeoutAt[item] then
                failedItemRequests[item] = true
                itemRequestTimeoutAt[item] = nil
                pendingItemRequest[item] = nil
                tremove(items, i)
            else
                return true
            end
        end
    end
end

function RangeCheck:InitialOnUpdate()
    self:Init()
    if friendItemRequests then
        if self:ProcessItemRequests(friendItemRequests) then
            return
        end
        friendItemRequests = nil
    end
    if harmItemRequests then
        if self:ProcessItemRequests(harmItemRequests) then
            return
        end
        harmItemRequests = nil
    end
    if foundNewItems then
        self:Init(true)
        foundNewItems = nil
    end
    self.frame:Hide()
    self.frame:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
end

function RangeCheck:ScheduleInit()
    self.initialized = nil
    lastUpdate = 0
    self.frame:Show()
end

local events = {}

function events.CHARACTER_POINTS_CHANGED(self)
    self:ScheduleInit()
end

function events.PLAYER_TALENT_UPDATE(self)
    self:ScheduleInit()
end

function events.SPELLS_CHANGED(self)
    self:ScheduleInit()
end

function events.UNIT_INVENTORY_CHANGED(self, unit)
    if self.initialized and unit == "player" and self.handSlotItem ~= GetInventoryItemLink("player", HandSlotId) then
        self:ScheduleInit()
    end
end

function events.GET_ITEM_INFO_RECEIVED(_, item, success)
    if pendingItemRequest[item] then
        pendingItemRequest[item] = nil
        itemRequestTimeoutAt[item] = nil
        if not success then
            failedItemRequests[item] = true
        end
        lastUpdate = UPDATE_DELAY
    end
end

function RangeCheck:Activate()
    local frame = CreateFrame("Frame")
    self.frame = frame
    frame:RegisterEvent("CHARACTER_POINTS_CHANGED")
    frame:RegisterEvent("SPELLS_CHANGED")
    frame:RegisterEvent("PLAYER_TALENT_UPDATE")
    local _, playerClass = UnitClass("player")
    if HandSlotId and (playerClass == "MAGE" or playerClass == "SHAMAN") then
        frame:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
    end
    friendItemRequests = copyItemLists(RangeNS.FriendItems)
    harmItemRequests = copyItemLists(RangeNS.HarmItems)
    foundNewItems = nil
    wipe(pendingItemRequest)
    frame:SetScript("OnEvent", function(_, event, ...)
        events[event](self, ...)
    end)
    frame:SetScript("OnUpdate", function(_, elapsed)
        lastUpdate = lastUpdate + elapsed
        if lastUpdate < UPDATE_DELAY then
            return
        end
        lastUpdate = 0
        self:InitialOnUpdate()
    end)
    self:ScheduleInit()
    return self
end

CrosshairsPlus.RC = RangeCheck:Activate()
