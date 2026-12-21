local _, CPlusNS = ...
local state = CPlusNS.state

local rangeAddonAvailable = nil
local rangeDisabledRuntime = false

function CPlusNS.UpdateRangeDisplay()
    local frame = state.frame
    if not frame then return end

    if rangeDisabledRuntime or not CPlusNS.db.showRange or not state.activeUnit or not UnitExists(state.activeUnit) then
        if frame.RangeText and frame.RangeText:IsShown() then frame.RangeText:Hide() end
        return
    end

    if not CPlusNS.RC then
        if rangeAddonAvailable == nil then
            rangeAddonAvailable = C_AddOns.GetAddOnEnableState("CrosshairsPlus_Range") > 0
        end
        if not rangeAddonAvailable then
            rangeDisabledRuntime = true
            if frame.RangeText and frame.RangeText:IsShown() then frame.RangeText:Hide() end
            return
        end
        local loaded = C_AddOns.LoadAddOn("CrosshairsPlus_Range")
        local rc = CPlusNS.RC
        if loaded and type(rc) == "table" and type(rc.GetRange) == "function" then
            CPlusNS.Debug("Range estimate loaded on demand")
        else
            CPlusNS.RC = nil
            CPlusNS.Debug("CrosshairsPlus_Range did not load a range estimate; range display is off until /reload")
            rangeAddonAvailable = false
            rangeDisabledRuntime = true
            if frame.RangeText and frame.RangeText:IsShown() then frame.RangeText:Hide() end
            return
        end
    end

    local minRange, maxRange = CPlusNS.RC:GetRange(state.activeUnit)
    if not state.rangeTextValid or minRange ~= state.lastMinRange or maxRange ~= state.lastMaxRange then
        state.rangeTextValid = true
        state.lastMinRange = minRange
        state.lastMaxRange = maxRange
        local text
        if not minRange then
            text = "\226\128\148"
        elseif maxRange then
            text = tostring(maxRange)
        else
            text = tostring(minRange) .. "+"
        end
        frame.RangeText:SetText(text)
    end

    local r, g, b
    if CPlusNS.db.rangeUseTargetColor then
        r, g, b = state.lastUnitR, state.lastUnitG, state.lastUnitB
    else
        r, g, b = 1, 1, 1
    end
    if r ~= state.lastRangeR or g ~= state.lastRangeG or b ~= state.lastRangeB then
        frame.RangeText:SetTextColor(r, g, b)
        state.lastRangeR, state.lastRangeG, state.lastRangeB = r, g, b
    end

    if not frame.RangeText:IsShown() then frame.RangeText:Show() end
end

function CPlusNS.UpdateRangePosition()
    local frame = state.frame
    if not frame or not frame.RangeText then return end

    local db = CPlusNS.db
    local fontPath = CPlusNS.ResolveFont(db.rangeFont)
    frame.RangeText:SetFont(fontPath, db.rangeFontSize, "OUTLINE")
    CPlusNS.SetTextAnchor(frame.RangeText, frame.Core, db.rangePosition, db.rangeXOffset, db.rangeYOffset)
end
