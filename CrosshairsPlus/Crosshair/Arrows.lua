local _, CPlusNS = ...
local state = CPlusNS.state
local CONST = CPlusNS.CONST

local RAD = math.pi / 180
local sin, cos = math.sin, math.cos

local core, arrowTop, arrowRight, arrowBottom, arrowLeft

function CPlusNS.RefreshRotationCache()
    if CPlusNS.db then
        state.cachedSpeed = CPlusNS.db.arrowRotationSpeed
        state.cachedRadius = CPlusNS.db.arrowDistance
        state.cachedCounterClockwise = CPlusNS.db.arrowsRotateCounterClockwise
    end
end

local function CenterArrows(frame)
    core = frame.Core
    arrowTop, arrowRight, arrowBottom, arrowLeft = frame.ArrowTop, frame.ArrowRight, frame.ArrowBottom, frame.ArrowLeft
    arrowTop:ClearAllPoints()
    arrowRight:ClearAllPoints()
    arrowBottom:ClearAllPoints()
    arrowLeft:ClearAllPoints()
end

function CPlusNS.UpdateArrowRotation(elapsed)
    if not arrowTop then
        local frame = state.frame
        if not frame or not frame.ArrowTop or not frame.Core then
            CPlusNS.Debug("UpdateArrowRotation: frame or arrows not found")
            return
        end
        CenterArrows(frame)
    end

    local rotAngle
    if state.cachedCounterClockwise then
        rotAngle = (state.rotationAngle - elapsed * state.cachedSpeed) % 360
    else
        rotAngle = (state.rotationAngle + elapsed * state.cachedSpeed) % 360
    end
    state.rotationAngle = rotAngle

    local radians = rotAngle * RAD
    local radius = state.cachedRadius
    local x = radius * sin(radians)
    local y = radius * cos(radians)

    arrowTop:SetPoint("CENTER", core, "CENTER", x, y)
    arrowTop:SetRotation((180 - rotAngle) * RAD)
    arrowRight:SetPoint("CENTER", core, "CENTER", y, -x)
    arrowRight:SetRotation((90 - rotAngle) * RAD)
    arrowBottom:SetPoint("CENTER", core, "CENTER", -x, -y)
    arrowBottom:SetRotation(-rotAngle * RAD)
    arrowLeft:SetPoint("CENTER", core, "CENTER", -y, x)
    arrowLeft:SetRotation((-90 - rotAngle) * RAD)
end

function CPlusNS.UpdateArrowStyle()
    local frame = state.frame
    if not frame then
        return
    end

    local arrowStyle = CPlusNS.db.arrowStyle

    local texturePath
    if arrowStyle == "none" then
        for i = 1, #CONST.ARROW_KEYS do
            local key = CONST.ARROW_KEYS[i]
            if frame[key] then frame[key]:Hide() end
        end
        return
    elseif arrowStyle:match("^arrow%d+$") then
        local arrowNum = arrowStyle:match("^arrow(%d+)$")
        texturePath = "Interface\\AddOns\\CrosshairsPlus\\Assets\\Arrow" .. arrowNum
    else
        texturePath = "Interface\\AddOns\\CrosshairsPlus\\Assets\\Arrow0"
    end

    local arrowSize = CPlusNS.db.arrowSize

    for i = 1, #CONST.ARROW_KEYS do
        local key = CONST.ARROW_KEYS[i]
        if frame[key] then
            frame[key]:SetTexture(texturePath)
            frame[key]:SetSize(arrowSize, arrowSize)
            frame[key]:Show()
        end
    end

    if not CPlusNS.db.arrowsRotate then
        state.rotationAngle = 0

        local distance = CPlusNS.db.arrowDistance

        for i = 1, #CONST.ARROW_DATA do
            local data = CONST.ARROW_DATA[i]
            if frame[data.key] then
                frame[data.key]:ClearAllPoints()
                frame[data.key]:SetPoint("CENTER", frame.Core, "CENTER", data.sx * distance, data.sy * distance)
                frame[data.key]:SetRotation(math.rad(data.rotationOffset))
            end
        end

        CPlusNS.Debug("UpdateArrowStyle: Rotation DISABLED, set static positions")
    else
        CPlusNS.Debug("UpdateArrowStyle: Rotation ENABLED, angle=" .. tostring(state.rotationAngle))
    end
end
