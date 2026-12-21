local _, CPlusNS = ...

function CPlusNS.InitializeSettings()
    CPlusNS.Debug("InitializeSettings called (AceConfig)")

    local rangeAvailable = C_AddOns.GetAddOnEnableState("CrosshairsPlus_Range") > 0

    local options = {
        type = "group",
        name = "CrosshairsPlus",
        childGroups = "tab",
        args = {
            general = CPlusNS.BuildGeneralTab(),
            circle  = CPlusNS.BuildCircleTab(),
            lines   = CPlusNS.BuildLinesTab(),
            arrows  = CPlusNS.BuildArrowsTab(),
            range      = rangeAvailable and CPlusNS.BuildRangeTab() or nil,
            targetInfo = CPlusNS.BuildTargetInfoTab(),
            about      = CPlusNS.BuildAboutTab(),
        },
    }

    LibStub("AceConfig-3.0"):RegisterOptionsTable("CrosshairsPlus", options)
    CPlusNS.optionsFrame, CPlusNS.optionsCategoryID = LibStub("AceConfigDialog-3.0"):AddToBlizOptions("CrosshairsPlus", "CrosshairsPlus")

    CPlusNS.Debug("AceConfig options registered")
end

function CPlusNS.OpenSettings()
    Settings.OpenToCategory(CPlusNS.optionsCategoryID)
end
