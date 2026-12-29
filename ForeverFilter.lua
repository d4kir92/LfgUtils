local _, LfgUtils = ...

local FILTER_WIDTH = 250
local FILTER_MIN_WIDTH = 200
local FILTER_MAX_WIDTH = 600
local FILTER_HEIGHT_FALLBACK = 512
local FILTER_TAB_GAP = 2
local FILTER_OVERLAP = 8
local STRATA_ORDER = {"BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP"}
local MAX_LEVEL = 60
local ROLES = {"TANK", "HEALER", "DAMAGER"}
local ROLE_FALLBACK_NAMES = {["TANK"] = "Tank", ["HEALER"] = "Healer", ["DAMAGER"] = "Damage"}
local LFG_ROLE_KEYS = {["TANK"] = "tank", ["HEALER"] = "healer", ["DAMAGER"] = "dps"}
local PLAYSTYLES = {1, 2, 3, 4}
local PLAYSTYLE_FALLBACK_NAMES = {"Learning", "Relaxed", "Competitive", "Carry Offered"}
local ROLE_ATLASES = {["TANK"] = "groupfinder-icon-role-micro-tank", ["HEALER"] = "groupfinder-icon-role-micro-heal", ["DAMAGER"] = "groupfinder-icon-role-micro-dps"}
local LAYOUT = {
    ["key"] = "FOREVER",
    ["label"] = FILTER or "Filter",
    ["sections"] = {
        {["key"] = "LANGUAGE", ["label"] = "LID_FILTERLANGUAGE"},
        {["key"] = "PLAYSTYLE", ["label"] = GROUP_FINDER_FILTER_PLAYSTYLE or "Playstyle"},
        {["key"] = "ROLES", ["label"] = ROLE or "Role"},
        {["key"] = "CLASSES", ["label"] = CLASS or "Class"},
        {["key"] = "LEVEL", ["label"] = LEVEL or "Level"},
        {["key"] = "LOCATION", ["label"] = "LID_FILTERLOCATION"},
        {["key"] = "COMMENT", ["label"] = "LID_FILTERCOMMENT"},
        {["key"] = "SORTING", ["label"] = "LID_FILTERSORTING"},
        {["key"] = "WHISPER", ["label"] = "LID_WHISPERSECTION", ["hidden"] = true}
    }
}
local SORT_DROPDOWN_WIDTH = 100
local SORT_CHOICES = {
    {["value"] = "NEAR", ["label"] = "LID_FILTERSORTNEARBY"},
    {["value"] = "LEVEL", ["label"] = LEVEL or "Level"}
}
local ZONE_ICON_ATLAS = "Waypoint-MapPin-ChatIcon"
local ZONE_ICON_FALLBACK = "Interface\\Icons\\INV_Misc_Map_01"
local COMMENT_ICON_TEXTURE = "Interface\\GossipFrame\\GossipGossipIcon"
local ZONE_TOOLTIP_ICON_SIZE = 16
local ZONE_TOOLTIP_BOTTOM = 12
local ZONE_TOOLTIP_MAX_WIDTH = 320
local INSTANCE_ZONE_AREAS = {
    [389] = {1637},
    [36] = {40},
    [43] = {17},
    [33] = {130},
    [34] = {1519},
    [48] = {331},
    [90] = {1},
    [47] = {17},
    [189] = {85},
    [129] = {17, 400},
    [70] = {3},
    [209] = {440},
    [349] = {405},
    [109] = {8},
    [230] = {25, 51, 46},
    [229] = {25, 51, 46},
    [409] = {25, 51, 46},
    [469] = {25, 51, 46},
    [429] = {357},
    [289] = {28},
    [329] = {139},
    [309] = {33},
    [509] = {1377},
    [531] = {1377},
    [249] = {15},
    [533] = {139},
    [2999] = {1497, 85},
    [3065] = {1537},
    [2998] = {11},
    [2959] = {36, 267, 130, 279},
    [2970] = {33},
    [3039] = {16591},
    [2994] = {15},
    [2974] = {16},
    [3001] = {490}
}
local instanceZoneNames = {}
local filterWindow = nil
local toggleButton = nil
local browseFrame = nil
local browseOverlay = nil
local minLevelControl = nil
local maxLevelControl = nil
local sectionHeaders = {}
local hooked = false
local tooltipHooked = false
local roleColorHooked = false
local browseState = {
    ["unfilteredResults"] = nil,
    ["filteredResults"] = {},
    ["overlayActive"] = false,
    ["restricted"] = false,
    ["languageSearching"] = false,
    ["searchQuery"] = "",
    ["searchBox"] = nil
}
local configuredEntries = setmetatable({}, {["__mode"] = "k"})
local Filter = {}
LfgUtils.ForeverFilter = Filter
local ApplyFilters
local RenderOverlay
local SetOverlayActive
local UpdateOverlayButtons
local ValidateOverlaySelection

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end

local function IsResultSecret(resultInfo)
    return resultInfo ~= nil and (IsSecret(resultInfo.hasSelf) or IsSecret(resultInfo.numMembers))
end

local function AreResultsSecret(results)
    for _, resultID in ipairs(results or {}) do
        if IsSecret(resultID) then return true end
        local info = C_LFGList.GetSearchResultInfo(resultID)
        if info then return IsResultSecret(info) end
    end

    return false
end

local function GetAvailableClasses()
    return {"WARRIOR", "PALADIN", "SHAMAN", "HUNTER", "ROGUE", "PRIEST", "MAGE", "WARLOCK", "DRUID"}
end

local function GetClassName(classFilename)
    if LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFilename] then
        return LOCALIZED_CLASS_NAMES_MALE[classFilename]
    end

    return classFilename
end

local function GetRoleName(role)
    return _G[role] or ROLE_FALLBACK_NAMES[role]
end

local function GetAtlasMarkup(atlas)
    if CreateAtlasMarkup then return CreateAtlasMarkup(atlas, 16, 16) end

    return "|A:" .. atlas .. ":16:16|a"
end

local function GetClassLabel(classFilename)
    local name = GetClassName(classFilename)
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFilename]
    if color then
        name = string.format("|cff%02x%02x%02x%s|r", math.floor(color.r * 255), math.floor(color.g * 255), math.floor(color.b * 255), name)
    end

    return GetAtlasMarkup("groupfinder-icon-class-" .. string.lower(classFilename)) .. " " .. name
end

local function GetRoleLabel(role)
    return GetAtlasMarkup(ROLE_ATLASES[role]) .. " " .. GetRoleName(role)
end

local function GetPlaystyleLabel(playstyle)
    local name = GetGeneralPlaystyleString and GetGeneralPlaystyleString(playstyle)
    if not name or name == "" then name = _G["GROUP_FINDER_GENERAL_PLAYSTYLE" .. playstyle] or PLAYSTYLE_FALLBACK_NAMES[playstyle] end

    return name
end

local function IsRoleEnabled(role)
    return LfgUtils:GetConfig("FOREVER_ROLE_" .. role, true)
end

local function IsRoleFilterActive()
    for _, role in ipairs(ROLES) do
        if not IsRoleEnabled(role) then return true end
    end

    return false
end

local function MatchesRole(memberInfo, isSolo)
    if isSolo then
        local lfgRoles = memberInfo.lfgRoles
        if not lfgRoles then return false end
        for _, role in ipairs(ROLES) do
            if lfgRoles[LFG_ROLE_KEYS[role]] and IsRoleEnabled(role) then return true end
        end

        return false
    end

    local role = memberInfo.assignedRole
    return LFG_ROLE_KEYS[role] ~= nil and IsRoleEnabled(role)
end

local function CopyResults(results)
    local copy = {}
    for index, resultID in ipairs(results or {}) do
        copy[index] = resultID
    end

    return copy
end

local function MatchesMember(memberInfo, state, isSolo)
    if not memberInfo then return false end
    if state.checkClasses then
        local classFilename = memberInfo.classFilename
        if not classFilename or not LfgUtils:GetConfig("FOREVER_CLASS_" .. classFilename, true) then return false end
    end

    if state.checkRoles and not MatchesRole(memberInfo, isSolo) then return false end
    if not state.checkLevel then return true end
    local level = tonumber(memberInfo.level)

    return level ~= nil and level >= state.minLevel and level <= state.maxLevel
end

local function GetInstanceZoneNames(mapID)
    if not mapID or mapID <= 0 then return nil end
    if instanceZoneNames[mapID] then return instanceZoneNames[mapID] end
    local names = {}
    local instanceName = GetRealZoneText and GetRealZoneText(mapID)
    if instanceName and instanceName ~= "" then names[instanceName] = true end
    for _, areaID in ipairs(INSTANCE_ZONE_AREAS[mapID] or {}) do
        local areaName = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(areaID)
        if areaName and areaName ~= "" then names[areaName] = true end
    end

    instanceZoneNames[mapID] = names

    return names
end

local function GetMembersInActivityZone(resultID, resultInfo)
    local members = {}
    if not resultInfo or IsResultSecret(resultInfo) or resultInfo.hasSelf then return members end
    local zoneNames = {}
    local hasZone = false
    for _, activityID in ipairs(resultInfo.activityIDs or {}) do
        local activityInfo = C_LFGList.GetActivityInfoTable(activityID)
        local names = activityInfo and GetInstanceZoneNames(activityInfo.mapID)
        if names then
            for name in pairs(names) do
                zoneNames[name] = true
                hasZone = true
            end
        end
    end

    if not hasZone then return members end
    for memberIndex = 1, resultInfo.numMembers or 1 do
        local memberInfo = C_LFGList.GetSearchResultPlayerInfo(resultID, memberIndex)
        if memberInfo and memberInfo.areaName and zoneNames[memberInfo.areaName] then table.insert(members, memberInfo) end
    end

    return members
end

local function ParseSearchTerms(text)
    if IsSecret(text) or type(text) ~= "string" or text == "" then return nil end
    local terms = {}
    for term in string.gmatch(string.lower(text), "%S+") do
        table.insert(terms, term)
    end

    if #terms == 0 then return nil end

    return terms
end

local function TextContains(value, term)
    if IsSecret(value) or type(value) ~= "string" or value == "" then return false end

    return string.find(string.lower(value), term, 1, true) ~= nil
end

local function HasComment(resultInfo)
    if not resultInfo or IsResultSecret(resultInfo) then return false end
    local comment = resultInfo.comment
    if IsSecret(comment) or type(comment) ~= "string" then return false end

    return comment ~= ""
end

local function MatchesSearchTerm(resultID, resultInfo, term, members)
    if TextContains(resultInfo.leaderName, term) then return true end
    if C_LFGList.GetSearchResultLeaderInfo then
        local leaderInfo = C_LFGList.GetSearchResultLeaderInfo(resultID)
        if leaderInfo and (TextContains(leaderInfo.name, term) or TextContains(leaderInfo.areaName, term)) then return true end
    end

    for _, memberInfo in ipairs(members) do
        if TextContains(memberInfo.name, term) or TextContains(memberInfo.areaName, term) then return true end
    end

    if C_LFGList.GetActivityInfoTable then
        for _, activityID in ipairs(resultInfo.activityIDs or {}) do
            local activityInfo = C_LFGList.GetActivityInfoTable(activityID)
            if activityInfo and (TextContains(activityInfo.fullName, term) or TextContains(activityInfo.shortName, term)) then return true end
        end
    end

    return false
end

local function MatchesSearch(resultID, resultInfo, terms, members)
    for _, term in ipairs(terms) do
        if not MatchesSearchTerm(resultID, resultInfo, term, members) then return false end
    end

    return true
end

local function GetFilterState()
    return {
        ["checkPlaystyle"] = LfgUtils:IsFilterSectionShown(LAYOUT, "PLAYSTYLE"),
        ["checkRoles"] = LfgUtils:IsFilterSectionShown(LAYOUT, "ROLES") and IsRoleFilterActive(),
        ["checkClasses"] = LfgUtils:IsFilterSectionShown(LAYOUT, "CLASSES"),
        ["checkLevel"] = LfgUtils:IsFilterSectionShown(LAYOUT, "LEVEL"),
        ["minLevel"] = LfgUtils:GetConfig("FOREVER_LEVEL_MIN", 1),
        ["maxLevel"] = LfgUtils:GetConfig("FOREVER_LEVEL_MAX", MAX_LEVEL),
        ["nearOnly"] = LfgUtils:IsFilterSectionShown(LAYOUT, "LOCATION") and LfgUtils:GetConfig("FOREVER_NEARONLY", false),
        ["hasCommentOnly"] = LfgUtils:IsFilterSectionShown(LAYOUT, "COMMENT") and LfgUtils:GetConfig("FOREVER_HASCOMMENT", false),
        ["searchTerms"] = ParseSearchTerms(browseState.searchQuery)
    }
end

local function GetResultLevel(resultID, resultInfo)
    local memberInfo = resultInfo.numMembers == 1 and C_LFGList.GetSearchResultPlayerInfo(resultID, 1) or C_LFGList.GetSearchResultLeaderInfo(resultID)

    return memberInfo and tonumber(memberInfo.level) or 0
end

local function GetSortContext(resultID, index, blockRanks)
    local resultInfo = C_LFGList.GetSearchResultInfo(resultID)
    if not resultInfo then return {["block"] = 0, ["near"] = false, ["level"] = 0, ["order"] = index} end
    local block = 0
    if not resultInfo.hasSelf then
        block = resultInfo.numMembers == 1 and "SOLO" or "GROUP"
        blockRanks.count = blockRanks.count or 0
        if not blockRanks[block] then
            blockRanks.count = blockRanks.count + 1
            blockRanks[block] = blockRanks.count
        end

        block = blockRanks[block]
    end

    return {
        ["block"] = block,
        ["near"] = #GetMembersInActivityZone(resultID, resultInfo) > 0,
        ["level"] = GetResultLevel(resultID, resultInfo),
        ["order"] = index
    }
end

local function CompareSort(contextA, contextB, sort)
    if sort == "NEAR" and contextA.near ~= contextB.near then return contextA.near end
    if sort == "LEVEL" and contextA.level ~= contextB.level then return contextA.level > contextB.level end

    return nil
end

local function SortResults(results)
    if not LfgUtils:IsFilterSectionShown(LAYOUT, "SORTING") then return end
    local primary = LfgUtils:GetConfig("FOREVER_SORT", "NEAR")
    local secondary = LfgUtils:GetConfig("FOREVER_THEN", "LEVEL")
    if primary == "NONE" then return end
    local contexts = {}
    local blockRanks = {}
    for index, resultID in ipairs(results) do
        contexts[resultID] = GetSortContext(resultID, index, blockRanks)
    end

    table.sort(
        results,
        function(a, b)
            local contextA = contexts[a]
            local contextB = contexts[b]
            if contextA.block ~= contextB.block then return contextA.block < contextB.block end
            local result = CompareSort(contextA, contextB, primary)
            if result ~= nil then return result end
            if secondary ~= "NONE" then
                result = CompareSort(contextA, contextB, secondary)
                if result ~= nil then return result end
            end

            return contextA.order < contextB.order
        end
    )
end

local function MatchesResult(resultID, state)
    local resultInfo = C_LFGList.GetSearchResultInfo(resultID)
    if not resultInfo or IsResultSecret(resultInfo) then return true end
    if resultInfo.hasSelf and (resultInfo.isDelisted or (C_LFGList.HasActiveEntryInfo and not C_LFGList.HasActiveEntryInfo())) then return false end
    local playstyle = tonumber(resultInfo.generalPlaystyle) or 0
    if state.checkPlaystyle and not resultInfo.hasSelf and playstyle > 0 and not LfgUtils:GetConfig("FOREVER_PLAYSTYLE_" .. playstyle, true) then return false end
    if state.nearOnly and not resultInfo.hasSelf and #GetMembersInActivityZone(resultID, resultInfo) == 0 then return false end
    if state.hasCommentOnly and not resultInfo.hasSelf and not HasComment(resultInfo) then return false end
    local numMembers = resultInfo.numMembers or 1
    local isSolo = numMembers == 1
    local members = state.searchTerms and {} or nil
    local foundMember = false
    local matchedMember = false
    for memberIndex = 1, numMembers do
        local memberInfo = C_LFGList.GetSearchResultPlayerInfo(resultID, memberIndex)
        if memberInfo then
            foundMember = true
            if members then table.insert(members, memberInfo) end
            if not matchedMember and MatchesMember(memberInfo, state, isSolo) then
                matchedMember = true
                if not members then return true end
            end
        end
    end

    if foundMember and not matchedMember then return false end
    if state.searchTerms and not resultInfo.hasSelf and not MatchesSearch(resultID, resultInfo, state.searchTerms, members) then return false end

    return true
end

ApplyFilters = function()
    if not browseFrame or not browseOverlay then return end
    local unfiltered = browseState.unfilteredResults
    if AreResultsSecret(unfiltered) then
        browseState.restricted = true
        SetOverlayActive(false)

        return
    end

    browseState.restricted = false
    SetOverlayActive(true)
    local filtered = {}
    if unfiltered then
        local state = GetFilterState()
        for _, resultID in ipairs(unfiltered) do
            if MatchesResult(resultID, state) then table.insert(filtered, resultID) end
        end
        SortResults(filtered)
    end

    browseState.filteredResults = filtered
    RenderOverlay()
end

local function AreAllEnabled(prefix, tokens)
    for _, token in ipairs(tokens) do
        if not LfgUtils:GetConfig(prefix .. token, true) then return false end
    end

    return true
end

local function AddToggleGroup(prefix, tokens, getLabel)
    local checks = {}
    local allCheck = filterWindow:AddCheckbox({
        ["label"] = ALL or "All",
        ["value"] = AreAllEnabled(prefix, tokens),
        ["func"] = function(value)
            for _, token in ipairs(tokens) do
                LfgUtils:SetConfig(prefix .. token, value)
                checks[token]:SetChecked(value)
            end

            ApplyFilters(browseFrame)
        end
    })

    for _, token in ipairs(tokens) do
        local current = token
        checks[current] = filterWindow:AddCheckbox({
            ["label"] = getLabel(current),
            ["value"] = LfgUtils:GetConfig(prefix .. current, true),
            ["func"] = function(value)
                LfgUtils:SetConfig(prefix .. current, value)
                allCheck:SetChecked(AreAllEnabled(prefix, tokens))
                ApplyFilters(browseFrame)
            end
        })
    end
end

local function DecorateTooltipMember(frame, classFilename)
    if not frame or not frame.Name or not classFilename then return end
    if not frame.LfgUtilsClassIcon then
        frame.LfgUtilsClassIcon = frame:CreateTexture(nil, "ARTWORK")
        frame.LfgUtilsClassIcon:SetSize(14, 14)
    end
    frame.LfgUtilsClassIcon:ClearAllPoints()
    frame.LfgUtilsClassIcon:SetPoint("LEFT", frame, "LEFT", 0, 0)
    frame.LfgUtilsClassIcon:SetAtlas("groupfinder-icon-class-" .. string.lower(classFilename), false)
    frame.LfgUtilsClassIcon:Show()
    frame.Name:ClearAllPoints()
    frame.Name:SetPoint("TOPLEFT", frame.LfgUtilsClassIcon, "TOPRIGHT", 2, 0)
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFilename]
    if color then frame.Name:SetTextColor(color.r, color.g, color.b) end
end

local function UpdateTooltipMembers(tooltip, resultID)
    if not tooltip or not resultID or not tooltip.memberPool then return end
    local resultInfo = C_LFGList.GetSearchResultInfo(resultID)
    if not resultInfo or IsResultSecret(resultInfo) then return end
    local leaderInfo = C_LFGList.GetSearchResultLeaderInfo(resultID)
    if leaderInfo then DecorateTooltipMember(tooltip.Leader, leaderInfo.classFilename) end
    local classesByName = {}
    for memberIndex = 1, resultInfo.numMembers or 1 do
        local memberInfo = C_LFGList.GetSearchResultPlayerInfo(resultID, memberIndex)
        if memberInfo and memberInfo.name and not memberInfo.isLeader then
            classesByName[memberInfo.name] = memberInfo.classFilename
        end
    end
    for frame in tooltip.memberPool:EnumerateActive() do
        DecorateTooltipMember(frame, classesByName[frame.Name:GetText()])
    end
    tooltip:SetWidth(tooltip:GetWidth() + 18)
end

local function HookTooltip()
    if tooltipHooked or not LFGBrowseSearchEntryTooltip_UpdateAndShow then return end
    tooltipHooked = true
    hooksecurefunc("LFGBrowseSearchEntryTooltip_UpdateAndShow", UpdateTooltipMembers)
end

local function SetRoleIconClassColor(icon, classFilename, disabled)
    if not icon then return end
    icon:SetVertexColor(1, 1, 1)
    icon:SetDesaturated(disabled)
    if disabled or not classFilename then return end
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFilename]
    if not color then return end
    icon:SetDesaturated(true)
    icon:SetVertexColor(color.r, color.g, color.b)
end

local function UpdateSearchEntryRoleColors(entry)
    if not entry or not entry.resultID or not entry.DataDisplay then return end
    local resultInfo = C_LFGList.GetSearchResultInfo(entry.resultID)
    if not resultInfo or IsResultSecret(resultInfo) then return end
    local disabled = resultInfo.isDelisted == true
    local solo = entry.DataDisplay.Solo
    if solo and solo.Roles then
        for _, icon in ipairs(solo.Roles) do
            SetRoleIconClassColor(icon, nil, disabled)
        end
    end
    local enumerate = entry.DataDisplay.Enumerate
    if enumerate and enumerate.Icons then
        for _, icon in ipairs(enumerate.Icons) do
            SetRoleIconClassColor(icon, nil, disabled)
        end
    end
    if resultInfo.numMembers == 1 then
        local memberInfo = C_LFGList.GetSearchResultPlayerInfo(entry.resultID, 1)
        if memberInfo and solo and solo.Roles then
            for _, icon in ipairs(solo.Roles) do
                if icon:IsShown() then SetRoleIconClassColor(icon, memberInfo.classFilename, disabled) end
            end
        end
        return
    end
    local displayType, maxNumPlayers = LFGBrowseUtil_GetBestDisplayTypeForActivityIDs(resultInfo.activityIDs)
    if displayType ~= Enum.LFGListDisplayType.RoleEnumerate or not enumerate or not enumerate.Icons then return end
    local membersByRole = {TANK = {}, HEALER = {}, DAMAGER = {}}
    for memberIndex = 1, resultInfo.numMembers or 1 do
        local memberInfo = C_LFGList.GetSearchResultPlayerInfo(entry.resultID, memberIndex)
        if memberInfo and membersByRole[memberInfo.assignedRole] then
            table.insert(membersByRole[memberInfo.assignedRole], memberInfo)
        end
    end
    local iconIndex = maxNumPlayers
    for _, role in ipairs(ROLES) do
        for _, memberInfo in ipairs(membersByRole[role]) do
            SetRoleIconClassColor(enumerate.Icons[iconIndex], memberInfo.classFilename, disabled)
            iconIndex = iconIndex - 1
        end
    end
end

local function SetZoneIconTexture(texture)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(ZONE_ICON_ATLAS) then
        texture:SetAtlas(ZONE_ICON_ATLAS, false)
    else
        texture:SetTexture(ZONE_ICON_FALLBACK)
    end
end

local function UpdateSearchEntryZoneIcon(entry)
    if not entry or not entry.resultID or not entry.ActivityName then return end
    local resultInfo = C_LFGList.GetSearchResultInfo(entry.resultID)
    if IsResultSecret(resultInfo) or #GetMembersInActivityZone(entry.resultID, resultInfo) == 0 then
        if entry.LfgUtilsZoneIcon then entry.LfgUtilsZoneIcon:Hide() end

        return
    end

    if not entry.LfgUtilsZoneIcon then
        entry.LfgUtilsZoneIcon = entry:CreateTexture(nil, "OVERLAY")
        entry.LfgUtilsZoneIcon:SetSize(14, 14)
        entry.LfgUtilsZoneIcon:SetPoint("LEFT", entry.ActivityName, "RIGHT", 2, 0)
        SetZoneIconTexture(entry.LfgUtilsZoneIcon)
    end

    entry.LfgUtilsZoneIcon:SetDesaturated(resultInfo.isDelisted == true)
    entry.LfgUtilsZoneIcon:Show()
end

local function UpdateSearchEntryCommentIcon(entry)
    if not entry or not entry.resultID or not entry.ActivityName then return end
    local resultInfo = C_LFGList.GetSearchResultInfo(entry.resultID)
    if not HasComment(resultInfo) then
        if entry.LfgUtilsCommentIcon then entry.LfgUtilsCommentIcon:Hide() end

        return
    end

    if not entry.LfgUtilsCommentIcon then
        entry.LfgUtilsCommentIcon = entry:CreateTexture(nil, "OVERLAY")
        entry.LfgUtilsCommentIcon:SetSize(14, 14)
        entry.LfgUtilsCommentIcon:SetTexture(COMMENT_ICON_TEXTURE)
    end

    local anchor = entry.LfgUtilsZoneIcon and entry.LfgUtilsZoneIcon:IsShown() and entry.LfgUtilsZoneIcon or entry.ActivityName
    entry.LfgUtilsCommentIcon:ClearAllPoints()
    entry.LfgUtilsCommentIcon:SetPoint("LEFT", anchor, "RIGHT", 3, 0)
    entry.LfgUtilsCommentIcon:SetDesaturated(resultInfo.isDelisted == true)
    entry.LfgUtilsCommentIcon:Show()
end

local function GetZoneTooltipText(resultInfo, members)
    local text = LfgUtils:Trans("LID_NEARDUNGEON")
    if (resultInfo.numMembers or 1) == 1 then return text end
    local names = {}
    for _, memberInfo in ipairs(members) do
        local name = memberInfo.name or ""
        local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[memberInfo.classFilename]
        if color then name = string.format("|cff%02x%02x%02x%s|r", math.floor(color.r * 255), math.floor(color.g * 255), math.floor(color.b * 255), name) end
        table.insert(names, name)
    end

    return text .. ": " .. table.concat(names, ", ")
end

local function UpdateTooltipZone(tooltip, resultID)
    if not tooltip or not resultID then return end
    local resultInfo = C_LFGList.GetSearchResultInfo(resultID)
    local members = GetMembersInActivityZone(resultID, resultInfo)
    if IsResultSecret(resultInfo) or #members == 0 then
        if tooltip.LfgUtilsZoneIcon then
            tooltip.LfgUtilsZoneIcon:Hide()
            tooltip.LfgUtilsZoneText:Hide()
        end

        return
    end

    if not tooltip.LfgUtilsZoneIcon then
        tooltip.LfgUtilsZoneIcon = tooltip:CreateTexture(nil, "ARTWORK")
        tooltip.LfgUtilsZoneIcon:SetSize(ZONE_TOOLTIP_ICON_SIZE, ZONE_TOOLTIP_ICON_SIZE)
        tooltip.LfgUtilsZoneIcon:SetPoint("BOTTOMLEFT", tooltip, "BOTTOMLEFT", 11, ZONE_TOOLTIP_BOTTOM)
        SetZoneIconTexture(tooltip.LfgUtilsZoneIcon)
        tooltip.LfgUtilsZoneText = tooltip:CreateFontString(nil, "ARTWORK", "GameFontGreen")
        tooltip.LfgUtilsZoneText:SetJustifyH("LEFT")
        tooltip.LfgUtilsZoneText:SetPoint("TOPLEFT", tooltip.LfgUtilsZoneIcon, "TOPRIGHT", 4, -1)
    end

    local zoneText = tooltip.LfgUtilsZoneText
    local textOffset = 11 + ZONE_TOOLTIP_ICON_SIZE + 4
    zoneText:SetWidth(0)
    zoneText:SetText(GetZoneTooltipText(resultInfo, members))
    local width = math.max(tooltip:GetWidth(), math.min(zoneText:GetStringWidth() + textOffset + 11, ZONE_TOOLTIP_MAX_WIDTH))
    tooltip:SetWidth(width)
    zoneText:SetWidth(width - textOffset - 11)
    local lineHeight = math.max(ZONE_TOOLTIP_ICON_SIZE, zoneText:GetStringHeight() + 1)
    tooltip.LfgUtilsZoneIcon:SetPoint("BOTTOMLEFT", tooltip, "BOTTOMLEFT", 11, ZONE_TOOLTIP_BOTTOM + lineHeight - ZONE_TOOLTIP_ICON_SIZE)
    tooltip:SetHeight(tooltip:GetHeight() + lineHeight + 8)
    tooltip.LfgUtilsZoneIcon:SetDesaturated(resultInfo.isDelisted == true)
    tooltip.LfgUtilsZoneIcon:Show()
    zoneText:Show()
end

local function HookRoleColors()
    if roleColorHooked or not LFGBrowseSearchEntry_Update then return end
    roleColorHooked = true
    hooksecurefunc("LFGBrowseSearchEntry_Update", UpdateSearchEntryRoleColors)
    hooksecurefunc("LFGBrowseSearchEntry_Update", UpdateSearchEntryZoneIcon)
    hooksecurefunc("LFGBrowseSearchEntry_Update", UpdateSearchEntryCommentIcon)
    if LFGBrowseSearchEntryTooltip_UpdateAndShow then hooksecurefunc("LFGBrowseSearchEntryTooltip_UpdateAndShow", UpdateTooltipZone) end
end

local function GetSideTabShift()
    local frameRight = LFGParentFrame:GetRight()
    if not frameRight then return 0 end
    local shift = 0
    for _, key in ipairs({"ListingTab", "BrowsingTab", "WhoListingTab"}) do
        local tab = LFGParentFrame[key]
        local tabRight = tab and tab:IsShown() and tab:GetRight()
        if tabRight then shift = math.max(shift, tabRight - frameRight) end
    end

    if shift <= 0 then return 0 end

    return math.ceil(shift * LFGParentFrame:GetEffectiveScale() / filterWindow:GetEffectiveScale() + FILTER_TAB_GAP)
end

local function GetStrataBelow(strata)
    for index, name in ipairs(STRATA_ORDER) do
        if name == strata then return STRATA_ORDER[math.max(1, index - 1)] end
    end

    return "LOW"
end

local function DockFilterWindow()
    filterWindow:ClearAllPoints()
    filterWindow:SetPoint("TOPLEFT", LFGParentFrame, "TOPRIGHT", -FILTER_OVERLAP, 0)
    filterWindow:SetPoint("BOTTOMLEFT", LFGParentFrame, "BOTTOMRIGHT", -FILTER_OVERLAP, 0)
    local shift = GetSideTabShift()
    filterWindow:SetLeftShift(shift)
    filterWindow:SetWidth(LfgUtils:GetFilterWidth(FILTER_WIDTH) + FILTER_OVERLAP + shift)
    filterWindow:SetFrameStrata(GetStrataBelow(LFGParentFrame:GetFrameStrata()))
end

local function UpdateVisibility()
    if not filterWindow or not browseFrame then return end
    local browsing = LFGParentFrame and LFGParentFrame:IsShown() and browseFrame:IsShown()
    if toggleButton then toggleButton:SetShown(browsing) end
    if browsing and LfgUtils:IsFilterShown() then
        DockFilterWindow()
        filterWindow:Show()
    else
        if browseState.searchBox then browseState.searchBox:ClearFocus() end
        filterWindow:Hide()
    end
end

local function ApplyLayout()
    filterWindow:SuspendLayout()
    LfgUtils:ApplyFilterLayout(filterWindow, LAYOUT, sectionHeaders)
    filterWindow:ResumeLayout()
end

local function AddSection(key)
    sectionHeaders[key] = filterWindow:AddCategory({
        ["label"] = LAYOUT.sectionsByKey[key].label,
        ["key"] = LAYOUT.key .. "_" .. key
    })
end

local function AddSortDropdown(label, key, default, noneValue, noneLabel)
    local choices = {{["value"] = noneValue, ["label"] = noneLabel}}
    for _, choice in ipairs(SORT_CHOICES) do
        table.insert(choices, choice)
    end

    return filterWindow:AddDropdown({
        ["label"] = label,
        ["value"] = LfgUtils:GetConfig(key, default),
        ["width"] = SORT_DROPDOWN_WIDTH,
        ["choices"] = choices,
        ["func"] = function(value)
            LfgUtils:SetConfig(key, value)
            ApplyFilters(browseFrame)
        end
    })
end

local function AddSearchHeader(win)
    local header = win:AddHeader({["height"] = 32})
    local box = CreateFrame("EditBox", "LfgUtilsForeverFilterSearch", header, "InputBoxTemplate")
    box:SetPoint("LEFT", header, "LEFT", 9, 1)
    box:SetPoint("RIGHT", header, "RIGHT", -3, 1)
    box:SetHeight(24)
    for _, region in pairs({box:GetRegions()}) do
        if region:IsObjectType("Texture") then region:SetHeight(24) end
    end

    box:SetAutoFocus(false)
    box:SetMaxLetters(100)
    if box.SetTextInsets then box:SetTextInsets(0, 18, 0, 0) end
    box.Hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    box.Hint:SetPoint("LEFT", box, "LEFT", 4, 0)
    box.Hint:SetText(LfgUtils:Trans("LID_SEARCH"))
    local clearButton = CreateFrame("Button", nil, box)
    clearButton:SetSize(16, 16)
    clearButton:SetPoint("RIGHT", box, "RIGHT", -4, 0)
    clearButton:Hide()
    local clearIcon = clearButton:CreateTexture(nil, "ARTWORK")
    clearIcon:SetSize(12, 12)
    clearIcon:SetPoint("CENTER")
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("common-search-clearbutton") then
        clearIcon:SetAtlas("common-search-clearbutton", false)
    else
        clearIcon:SetTexture("Interface\\FriendsFrame\\ClearBroadcastIcon")
    end

    clearIcon:SetAlpha(0.65)
    clearButton:SetScript("OnEnter", function() clearIcon:SetAlpha(1) end)
    clearButton:SetScript("OnLeave", function() clearIcon:SetAlpha(0.65) end)
    clearButton:SetScript(
        "OnClick",
        function()
            box:SetText("")
            box:ClearFocus()
        end
    )
    box.ClearButton = clearButton
    local function HideTooltip(sel)
        if GameTooltip and GameTooltip:GetOwner() == sel then GameTooltip:Hide() end
    end

    box:SetScript(
        "OnEnter",
        function(sel)
            if not GameTooltip then return end
            GameTooltip:SetOwner(sel, "ANCHOR_RIGHT")
            GameTooltip:SetText(LfgUtils:Trans("LID_SEARCH"), 1, 1, 1)
            GameTooltip:AddLine(LfgUtils:Trans("LID_FILTERSEARCHDESC"), nil, nil, nil, true)
            GameTooltip:Show()
        end
    )
    box:SetScript("OnLeave", HideTooltip)
    box:SetScript("OnHide", HideTooltip)
    box:SetScript(
        "OnTextChanged",
        function(sel)
            local text = sel:GetText() or ""
            box.Hint:SetShown(text == "")
            clearButton:SetShown(text ~= "")
            if text == browseState.searchQuery then return end
            browseState.searchQuery = text
            ApplyFilters()
        end
    )
    box:SetScript(
        "OnEscapePressed",
        function(sel)
            sel:SetText("")
            sel:ClearFocus()
        end
    )
    box:SetScript("OnEnterPressed", function(sel) sel:ClearFocus() end)
    browseState.searchBox = box

    return box
end

local function CreateFilterWindow()
    if filterWindow or not LFGParentFrame or not LFGBrowseFrame then return end
    browseFrame = LFGBrowseFrame
    local savedMinLevel = math.max(1, math.min(MAX_LEVEL, LfgUtils:GetConfig("FOREVER_LEVEL_MIN", 1)))
    local savedMaxLevel = math.max(1, math.min(MAX_LEVEL, LfgUtils:GetConfig("FOREVER_LEVEL_MAX", MAX_LEVEL)))
    if savedMinLevel > savedMaxLevel then savedMinLevel = savedMaxLevel end
    LfgUtils:SetConfig("FOREVER_LEVEL_MIN", savedMinLevel)
    LfgUtils:SetConfig("FOREVER_LEVEL_MAX", savedMaxLevel)
    filterWindow = LfgUtils:CreateUIWindow({
        ["name"] = "LfgUtilsForeverFilter",
        ["modern"] = true,
        ["design"] = LfgUtils.GetDesign and LfgUtils:GetDesign() or "modern",
        ["parent"] = UIParent,
        ["pTab"] = {"TOPLEFT", LFGParentFrame, "TOPRIGHT", -FILTER_OVERLAP, 0},
        ["width"] = LfgUtils:GetFilterWidth(FILTER_WIDTH) + FILTER_OVERLAP,
        ["height"] = FILTER_HEIGHT_FALLBACK,
        ["resizable"] = "width",
        ["minWidth"] = FILTER_MIN_WIDTH + FILTER_OVERLAP,
        ["maxWidth"] = FILTER_MAX_WIDTH + FILTER_OVERLAP,
        ["onResize"] = function(width) LfgUtils:SetConfig("FILTERWIDTH", width - FILTER_OVERLAP - (filterWindow.leftShift or 0)) end,
        ["movable"] = false,
        ["escClose"] = false,
        ["getCollapsed"] = function(key) return LfgUtils:GetCollapsed(key) end,
        ["setCollapsed"] = function(key, value) LfgUtils:SetCollapsed(key, value) end,
        ["title"] = FILTER or "Filter"
    })
    if filterWindow.CloseButton then filterWindow.CloseButton:Hide() end
    AddSearchHeader(filterWindow)
    LfgUtils:AddSettingsFooter(filterWindow)
    filterWindow:SuspendLayout()
    AddSection("LANGUAGE")
    LfgUtils.ForeverLanguage:AddOptions(filterWindow, function() return LfgUtils:IsFilterSectionShown(LAYOUT, "LANGUAGE") end)
    AddSection("PLAYSTYLE")
    AddToggleGroup("FOREVER_PLAYSTYLE_", PLAYSTYLES, GetPlaystyleLabel)
    AddSection("ROLES")
    AddToggleGroup("FOREVER_ROLE_", ROLES, GetRoleLabel)
    AddSection("CLASSES")
    AddToggleGroup("FOREVER_CLASS_", GetAvailableClasses(), GetClassLabel)
    AddSection("LEVEL")
    minLevelControl = filterWindow:AddSlider({
        ["label"] = MINIMUM or "Minimum",
        ["min"] = 1,
        ["max"] = MAX_LEVEL,
        ["step"] = 1,
        ["value"] = savedMinLevel,
        ["func"] = function(value)
            if maxLevelControl and value > maxLevelControl.value then maxLevelControl.slider:SetValue(value) end
            LfgUtils:SetConfig("FOREVER_LEVEL_MIN", value)
            ApplyFilters(browseFrame)
        end
    })
    maxLevelControl = filterWindow:AddSlider({
        ["label"] = MAXIMUM or "Maximum",
        ["min"] = 1,
        ["max"] = MAX_LEVEL,
        ["step"] = 1,
        ["value"] = savedMaxLevel,
        ["func"] = function(value)
            if minLevelControl and value < minLevelControl.value then minLevelControl.slider:SetValue(value) end
            LfgUtils:SetConfig("FOREVER_LEVEL_MAX", value)
            ApplyFilters(browseFrame)
        end
    })
    AddSection("LOCATION")
    filterWindow:AddCheckbox({
        ["label"] = "LID_FILTERNEARONLY",
        ["value"] = LfgUtils:GetConfig("FOREVER_NEARONLY", false),
        ["func"] = function(value)
            LfgUtils:SetConfig("FOREVER_NEARONLY", value)
            ApplyFilters(browseFrame)
        end
    })
    AddSection("COMMENT")
    filterWindow:AddCheckbox({
        ["label"] = "LID_FILTERHASCOMMENT",
        ["value"] = LfgUtils:GetConfig("FOREVER_HASCOMMENT", false),
        ["func"] = function(value)
            LfgUtils:SetConfig("FOREVER_HASCOMMENT", value)
            ApplyFilters(browseFrame)
        end
    })
    AddSection("SORTING")
    AddSortDropdown("LID_FILTERSORT", "FOREVER_SORT", "NEAR", "NONE", "LID_FILTERDEFAULT")
    AddSortDropdown("LID_FILTERTHENBY", "FOREVER_THEN", "LEVEL", "NONE", "LID_FILTERNONE")
    if LfgUtils.ForeverWhisper then
        AddSection("WHISPER")
        LfgUtils.ForeverWhisper:AddOptions(filterWindow, false)
    end
    LfgUtils:ApplyFilterLayout(filterWindow, LAYOUT, sectionHeaders)
    filterWindow:ResumeLayout()
    toggleButton = LfgUtils:CreateFilterToggle(LFGParentFrame, "LfgUtilsForeverFilterToggle", UpdateVisibility)
    LFGParentFrame:HookScript("OnShow", UpdateVisibility)
    LFGParentFrame:HookScript("OnHide", UpdateVisibility)
    browseFrame:HookScript("OnShow", UpdateVisibility)
    browseFrame:HookScript("OnHide", UpdateVisibility)
    UpdateVisibility()
end

local function GetDividerKey(dividerType)
    return "FOREVER_BROWSE_COLLAPSED_" .. tostring(dividerType)
end

local function UpdateDividerIcons(button, collapsed)
    if button.ExpandIcon then button.ExpandIcon:SetShown(collapsed) end
    if button.CollapseIcon then button.CollapseIcon:SetShown(not collapsed) end
end

local function GetSelectedOverlayResultID()
    if not browseOverlay or not browseOverlay.selectionBehavior or not browseOverlay.selectionBehavior:HasSelection() then return nil end
    local selected = browseOverlay.selectionBehavior:GetSelectedElementData()
    local element = selected and selected[1]

    return element and element.data and element.data.resultID or nil
end

UpdateOverlayButtons = function()
    if not browseOverlay then return end
    local selectedResultID = GetSelectedOverlayResultID()
    local hasSelection = selectedResultID ~= nil
    local inviteText = GROUP_INVITE or "Invite"
    local inviteFunc = nil
    if LFGBrowseUtil_GetInviteActionForResult then
        inviteText, inviteFunc = LFGBrowseUtil_GetInviteActionForResult(selectedResultID)
    end

    local whisper = LfgUtils.ForeverWhisper
    local useWhisperInvite = whisper ~= nil and whisper:IsInsteadOfInvite()
    local searchResultInfo = hasSelection and C_LFGList and C_LFGList.GetSearchResultInfo and C_LFGList.GetSearchResultInfo(selectedResultID) or nil
    local canWhisper = whisper ~= nil and whisper:CanWhisperResult(searchResultInfo)

    if browseOverlay.GroupInviteButton then
        browseOverlay.GroupInviteButton.inviteFunc = inviteFunc
        if useWhisperInvite then
            browseOverlay.GroupInviteButton:SetText(LfgUtils:Trans("LID_WHISPERINVITEBUTTON"))
            browseOverlay.GroupInviteButton:SetEnabled(canWhisper or (hasSelection and inviteFunc ~= nil))
        else
            browseOverlay.GroupInviteButton:SetText(inviteText or GROUP_INVITE or "Invite")
            browseOverlay.GroupInviteButton:SetEnabled(hasSelection and inviteFunc ~= nil)
        end
    end

    if browseOverlay.SendMessageButton then
        browseOverlay.SendMessageButton:SetEnabled(hasSelection)
    end
end

ValidateOverlaySelection = function()
    if not browseOverlay or not browseOverlay.selectionBehavior then return end
    local selectedResultID = GetSelectedOverlayResultID()
    if not selectedResultID then return end
    local searchResultInfo = C_LFGList.GetSearchResultInfo(selectedResultID)
    if not searchResultInfo or IsResultSecret(searchResultInfo) or searchResultInfo.isDelisted then
        browseOverlay.selectionBehavior:ClearSelections()
    end

    UpdateOverlayButtons()
end

local function OpenOverlayEntryMenu(searchEntry)
    if not searchEntry or not searchEntry.resultID or not MenuUtil or not MenuUtil.CreateContextMenu then return end
    local searchResultInfo = C_LFGList.GetSearchResultInfo(searchEntry.resultID)
    if not searchResultInfo or IsResultSecret(searchResultInfo) then return end
    MenuUtil.CreateContextMenu(
        searchEntry,
        function(_, rootDescription)
            rootDescription:CreateTitle(searchResultInfo.leaderName)
            local whisper = LfgUtils.ForeverWhisper
            local sendMessageButton = rootDescription:CreateButton(
                SEND_MESSAGE,
                function()
                    if whisper then
                        whisper:HandleSendMessage(searchEntry.resultID, browseFrame, searchResultInfo)
                    elseif ChatFrameUtil and ChatFrameUtil.SendTell then
                        ChatFrameUtil.SendTell(searchResultInfo.leaderName)
                    end
                end
            )
            sendMessageButton:SetEnabled(searchResultInfo.leaderName ~= nil)
            local inviteText, inviteFunc = LFGBrowseUtil_GetInviteActionForResult(searchEntry.resultID)
            if whisper and whisper:IsInsteadOfInvite() then
                local canWhisper = whisper:CanWhisperResult(searchResultInfo)
                local inviteButton = rootDescription:CreateButton(
                    LfgUtils:Trans("LID_WHISPERINVITEBUTTON"),
                    function() whisper:HandleInvite(searchEntry.resultID, inviteFunc, browseFrame, searchResultInfo) end
                )
                inviteButton:SetEnabled(canWhisper or inviteFunc ~= nil)
            else
                local inviteButton = rootDescription:CreateButton(inviteText, inviteFunc)
                inviteButton:SetEnabled(inviteFunc ~= nil)
            end
            if LFGBrowseUtil_ReportListing then
                rootDescription:CreateButton(
                    LFG_LIST_REPORT_GROUP_FOR,
                    function() LFGBrowseUtil_ReportListing(searchEntry.resultID, searchResultInfo.leaderName) end
                )
            end

            if LFGBrowseUtil_ReportAdvertisement then
                rootDescription:CreateButton(
                    REPORT_GROUP_FINDER_ADVERTISEMENT,
                    function() LFGBrowseUtil_ReportAdvertisement(searchEntry.resultID, searchResultInfo.leaderName) end
                )
            end
        end
    )
end

local function OnOverlayEntryClick(entry, button)
    if entry.isDelisted or entry.hasSelf then return end
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    if button == "LeftButton" then
        if browseOverlay and browseOverlay.selectionBehavior then browseOverlay.selectionBehavior:ToggleSelect(entry) end
    elseif button == "RightButton" then
        OpenOverlayEntryMenu(entry)
    end
end

local function OnOverlayDelistClick()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    if C_LFGList.HasActiveEntryInfo() then C_LFGList.RemoveListing() end
end

local function ConfigureOverlayEntry(entry)
    if configuredEntries[entry] then return end
    configuredEntries[entry] = true
    if entry.UnregisterAllEvents then entry:UnregisterAllEvents() end
    entry:SetScript("OnEvent", nil)
    entry:SetScript("OnClick", OnOverlayEntryClick)
    local delist = entry.DataDisplay and entry.DataDisplay.DelistButton
    if delist then delist:SetScript("OnClick", OnOverlayDelistClick) end
end

local function SetNativeWidgetsSuppressed(suppressed)
    if not browseFrame then return end
    local alpha = suppressed and 0 or 1
    if browseFrame.ScrollBox then browseFrame.ScrollBox:SetShown(not suppressed) end
    if browseFrame.ScrollBar then browseFrame.ScrollBar:SetAlpha(alpha) end
    if browseFrame.NoResultsFound then browseFrame.NoResultsFound:SetAlpha(alpha) end
    if browseFrame.SearchingSpinner then browseFrame.SearchingSpinner:SetAlpha(alpha) end
    if browseFrame.SendMessageButton then browseFrame.SendMessageButton:SetAlpha(alpha) end
    if browseFrame.GroupInviteButton then browseFrame.GroupInviteButton:SetAlpha(alpha) end
end

SetOverlayActive = function(active)
    if not browseOverlay then return end
    browseState.overlayActive = active == true
    browseOverlay:SetShown(browseState.overlayActive)
    SetNativeWidgetsSuppressed(browseState.overlayActive)
    if not browseState.overlayActive then
        if browseOverlay.selectionBehavior then browseOverlay.selectionBehavior:ClearSelections() end
        if browseOverlay.ScrollBox then browseOverlay.ScrollBox:RemoveDataProvider() end
    end
end

local function IsSearching()
    return (browseFrame and browseFrame.searching == true) or browseState.languageSearching == true
end

RenderOverlay = function()
    if not browseOverlay or not browseState.overlayActive then return end
    browseOverlay.selectionBehavior:ClearSelections()
    browseOverlay.ScrollBox:RemoveDataProvider()
    if IsSearching() then
        if browseOverlay.SearchingSpinner then browseOverlay.SearchingSpinner:Show() end
        if browseOverlay.NoResultsFound then browseOverlay.NoResultsFound:Hide() end
        UpdateOverlayButtons()

        return
    end

    if browseOverlay.SearchingSpinner then browseOverlay.SearchingSpinner:Hide() end
    local results = browseState.filteredResults
    local searchFailed = browseFrame and browseFrame.searchFailed == true
    if #results == 0 or searchFailed then
        if browseOverlay.NoResultsFound then
            browseOverlay.NoResultsFound:Show()
            browseOverlay.NoResultsFound:SetText(searchFailed and LFG_LIST_SEARCH_FAILED or LFG_LIST_NO_RESULTS_FOUND)
        end

        UpdateOverlayButtons()

        return
    end

    if browseOverlay.NoResultsFound then browseOverlay.NoResultsFound:Hide() end
    local dataProvider = CreateTreeDataProvider()
    local currentSubtree = nil
    local currentCategory = nil
    for index = 1, #results do
        local resultID = results[index]
        local searchResultInfo = C_LFGList.GetSearchResultInfo(resultID)
        if searchResultInfo and not IsResultSecret(searchResultInfo) then
            local dividerCategory = nil
            if not searchResultInfo.hasSelf then
                if (searchResultInfo.numMembers or 1) <= 1 then
                    dividerCategory = LFGVanillaBrowseDividerType.CategorySolo
                else
                    dividerCategory = LFGVanillaBrowseDividerType.CategoryGroup
                end
            end

            if LFGVANILLA_SETTING_BROWSE_SHOW_COLLAPSIBLE_CATEGORIES and dividerCategory and dividerCategory ~= currentCategory then
                currentCategory = dividerCategory
                currentSubtree = dataProvider:Insert({["index"] = nil, ["dividerType"] = dividerCategory})
                if LfgUtils:GetConfig(GetDividerKey(dividerCategory), false) then currentSubtree:SetCollapsed(true, false, true) end
            end

            if currentSubtree then
                currentSubtree:Insert({["index"] = index, ["resultID"] = resultID, ["category"] = dividerCategory})
            else
                dataProvider:Insert({["index"] = index, ["resultID"] = resultID})
            end
        end
    end

    browseOverlay.ScrollBox:SetDataProvider(dataProvider, ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition)
    UpdateOverlayButtons()
end

local function CreateBrowseOverlay(frame)
    if browseOverlay or not frame or not frame.ScrollBox or not ScrollUtil or not CreateScrollBoxListTreeListView or not CreateTreeDataProvider then return end
    local overlay = CreateFrame("Frame", "LfgUtilsBrowseOverlay", frame)
    overlay:SetAllPoints(frame)
    overlay:SetFrameLevel(frame.ScrollBox:GetFrameLevel() + 5)
    overlay:EnableMouse(false)

    local scrollBox = CreateFrame("Frame", "LfgUtilsBrowseScrollBox", overlay, "WowScrollBoxList")
    scrollBox:EnableMouse(true)
    local leftOffset = frame.ScrollBox.AnchorOffsetLeft or 7
    local topOffset = frame.ScrollBox.AnchorOffsetTop or -112
    local rightOffset = frame.ScrollBox.AnchorOffsetRight or -6
    local bottomOffset = frame.ScrollBox.AnchorOffsetBottom or 40
    local scrollBarWidth = frame.ScrollBox.ScrollBarWidth or 16

    local scrollBarBlocker = CreateFrame("Frame", nil, overlay)
    if frame.ScrollBar then
        scrollBarBlocker:SetAllPoints(frame.ScrollBar)
        scrollBarBlocker:SetFrameLevel(math.max(overlay:GetFrameLevel(), frame.ScrollBar:GetFrameLevel() + 1))
        scrollBarBlocker:EnableMouse(true)
    end

    local scrollBar = CreateFrame("EventFrame", "LfgUtilsBrowseScrollBar", overlay, "MinimalScrollBar")
    scrollBar:SetFrameLevel(scrollBarBlocker:GetFrameLevel() + 2)
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 2, -4)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 0, 2)

    local view = CreateScrollBoxListTreeListView(0, 0, 0, 0, 0, 0)
    view:SetElementFactory(
        function(factory, elementData)
            local data = elementData.data
            if data.dividerType then
                factory(
                    "LFGBrowseSearchEntryGroupingTemplate",
                    function(entryFrame, elementNode)
                        if data.dividerType == LFGVanillaBrowseDividerType.CategorySolo then
                            entryFrame.CategoryLabel:SetText(LFG_LIST_CATEGORY_SOLO_PLAYERS)
                        elseif data.dividerType == LFGVanillaBrowseDividerType.CategoryGroup then
                            entryFrame.CategoryLabel:SetText(LFG_LIST_CATEGORY_GROUPS)
                        else
                            entryFrame.CategoryLabel:Hide()
                        end

                        UpdateDividerIcons(entryFrame, elementNode:IsCollapsed() == true)
                        entryFrame:SetScript(
                            "OnClick",
                            function(button)
                                elementNode:ToggleCollapsed(false, TreeDataProviderConstants and TreeDataProviderConstants.DoInvalidation)
                                local collapsed = elementNode:IsCollapsed() == true
                                UpdateDividerIcons(button, collapsed)
                                LfgUtils:SetConfig(GetDividerKey(data.dividerType), collapsed)
                            end
                        )
                    end
                )
            elseif data.category then
                factory(
                    "LFGBrowseNestedSearchEntryTemplate",
                    function(entryFrame, elementNode)
                        ConfigureOverlayEntry(entryFrame)
                        LFGBrowseSearchEntry_Init(entryFrame, elementNode.data, overlay)
                    end
                )
            else
                factory(
                    "LFGBrowseSearchEntryTemplate",
                    function(entryFrame, elementNode)
                        ConfigureOverlayEntry(entryFrame)
                        LFGBrowseSearchEntry_Init(entryFrame, elementNode.data, overlay)
                    end
                )
            end
        end
    )

    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
    local anchorsWithBar = {
        CreateAnchor("TOPLEFT", frame, "TOPLEFT", leftOffset, topOffset),
        CreateAnchor("BOTTOMRIGHT", frame, "BOTTOMRIGHT", rightOffset - scrollBarWidth, bottomOffset)
    }
    local anchorsWithoutBar = {
        anchorsWithBar[1],
        CreateAnchor("BOTTOMRIGHT", frame, "BOTTOMRIGHT", rightOffset, bottomOffset)
    }
    ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar, anchorsWithBar, anchorsWithoutBar)

    local selectionBehavior = ScrollUtil.AddSelectionBehavior(scrollBox, SelectionBehaviorFlags.Deselectable)
    selectionBehavior:RegisterCallback(
        SelectionBehaviorMixin.Event.OnSelectionChanged,
        function(_, elementData, selected)
            local entryFrame = scrollBox:FindFrame(elementData)
            if entryFrame and LFGBrowseSearchEntry_SetSelection then LFGBrowseSearchEntry_SetSelection(entryFrame, selected) end
            UpdateOverlayButtons()
        end,
        overlay
    )

    local noResults = overlay:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    noResults:SetWidth(240)
    if frame.BackgroundArt then
        noResults:SetPoint("TOP", frame.BackgroundArt, "TOP", 0, -40)
    else
        noResults:SetPoint("TOP", overlay, "TOP", 0, -120)
    end
    noResults:Hide()

    local spinner = nil
    if frame.SearchingSpinner then
        local spinnerTemplate = DoesTemplateExist and DoesTemplateExist("LoadingSpinnerTemplate") and "LoadingSpinnerTemplate" or nil
        spinner = CreateFrame("Frame", "LfgUtilsBrowseSpinner", overlay, spinnerTemplate)
        spinner:SetAllPoints(frame.SearchingSpinner)
        spinner.Label = spinner:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        spinner.Label:SetPoint("BOTTOM", spinner, "TOP", 0, 0)
        spinner.Label:SetText(SEARCHING or "Searching")
        spinner:Hide()
    end

    local sendButton = nil
    if frame.SendMessageButton then
        sendButton = CreateFrame("Button", "LfgUtilsSendMessageButton", overlay, "UIPanelButtonTemplate")
        sendButton:SetAllPoints(frame.SendMessageButton)
        sendButton:SetFrameLevel(math.max(overlay:GetFrameLevel(), frame.SendMessageButton:GetFrameLevel() + 3))
        sendButton:SetText(SEND_MESSAGE or "Send Message")
        sendButton:SetScript(
            "OnClick",
            function()
                local resultID = GetSelectedOverlayResultID()
                if not resultID then return end
                if LfgUtils.ForeverWhisper then
                    LfgUtils.ForeverWhisper:HandleSendMessage(resultID, frame)

                    return
                end

                local searchResultInfo = C_LFGList.GetSearchResultInfo(resultID)
                if searchResultInfo and not IsResultSecret(searchResultInfo) and searchResultInfo.leaderName and ChatFrameUtil and ChatFrameUtil.SendTell then
                    ChatFrameUtil.SendTell(searchResultInfo.leaderName)
                end
            end
        )
        sendButton:SetScript(
            "OnEnter",
            function(sel)
                if LfgUtils.ForeverWhisper then LfgUtils.ForeverWhisper:ShowButtonTooltip(sel, GetSelectedOverlayResultID(), frame, false) end
            end
        )
        sendButton:SetScript(
            "OnLeave",
            function(sel)
                if GameTooltip and GameTooltip:GetOwner() == sel then GameTooltip:Hide() end
            end
        )
        sendButton:SetScript(
            "OnHide",
            function(sel)
                if GameTooltip and GameTooltip:GetOwner() == sel then GameTooltip:Hide() end
            end
        )
    end

    local inviteButton = nil
    if frame.GroupInviteButton then
        inviteButton = CreateFrame("Button", "LfgUtilsGroupInviteButton", overlay, "UIPanelButtonTemplate")
        inviteButton:SetAllPoints(frame.GroupInviteButton)
        inviteButton:SetFrameLevel(math.max(overlay:GetFrameLevel(), frame.GroupInviteButton:GetFrameLevel() + 3))
        inviteButton:SetText(GROUP_INVITE or "Invite")
        inviteButton:SetScript(
            "OnClick",
            function(sel)
                local resultID = GetSelectedOverlayResultID()
                if LfgUtils.ForeverWhisper then
                    LfgUtils.ForeverWhisper:HandleInvite(resultID, sel.inviteFunc, frame)

                    return
                end

                if sel.inviteFunc then sel.inviteFunc() end
            end
        )
        inviteButton:SetScript(
            "OnEnter",
            function(sel)
                if LfgUtils.ForeverWhisper then LfgUtils.ForeverWhisper:ShowButtonTooltip(sel, GetSelectedOverlayResultID(), frame, true) end
            end
        )
        inviteButton:SetScript(
            "OnLeave",
            function(sel)
                if GameTooltip and GameTooltip:GetOwner() == sel then GameTooltip:Hide() end
            end
        )
        inviteButton:SetScript(
            "OnHide",
            function(sel)
                if GameTooltip and GameTooltip:GetOwner() == sel then GameTooltip:Hide() end
            end
        )
    end

    overlay.ScrollBox = scrollBox
    overlay.ScrollBar = scrollBar
    overlay.selectionBehavior = selectionBehavior
    overlay.NoResultsFound = noResults
    overlay.SearchingSpinner = spinner
    overlay.SendMessageButton = sendButton
    overlay.GroupInviteButton = inviteButton
    browseOverlay = overlay
    UpdateOverlayButtons()
end

local function SyncResultsFromBlizzard(frame)
    browseState.unfilteredResults = CopyResults(frame and frame.results)
    ApplyFilters()
end

local function CanSortWithBlizzard()
    if not LFGBrowseUtil_SortSearchResults then return false end
    if C_LFGListRoles and C_LFGListRoles.GetRoles then
        local ok, roles = pcall(C_LFGListRoles.GetRoles)
        if not ok or IsSecret(roles) or type(roles) ~= "table" then return false end
    end

    return true
end

local function SortResultsFallback(results)
    local inGroup = IsInGroup and IsInGroup() == true
    local meta = {}
    for index, resultID in ipairs(results) do
        local info = C_LFGList.GetSearchResultInfo(resultID)
        local readable = info ~= nil and not IsResultSecret(info)
        local hasSelf = readable and info.hasSelf == true
        local isSolo = readable and (info.numMembers or 1) == 1
        local age = readable and not IsSecret(info.age) and tonumber(info.age) or 0
        meta[resultID] = {
            ["group"] = hasSelf and 0 or ((isSolo == inGroup) and 1 or 2),
            ["age"] = age,
            ["order"] = index
        }
    end

    table.sort(
        results,
        function(a, b)
            local ma = meta[a]
            local mb = meta[b]
            if ma.group ~= mb.group then return ma.group < mb.group end
            if ma.age ~= mb.age then return ma.age > mb.age end

            return ma.order < mb.order
        end
    )
end

local function SortBlizzardResults(results)
    if #results <= 1 then return results end
    if CanSortWithBlizzard() then
        local sorted = CopyResults(results)
        if pcall(LFGBrowseUtil_SortSearchResults, sorted) then return sorted end
    end

    SortResultsFallback(results)

    return results
end

local function SyncResultsFromAPI()
    if not C_LFGList or not C_LFGList.GetFilteredSearchResults then return end
    local _, results = C_LFGList.GetFilteredSearchResults()
    if AreResultsSecret(results) then
        browseState.restricted = true
        SetOverlayActive(false)

        return
    end

    browseState.unfilteredResults = SortBlizzardResults(CopyResults(results))
    ApplyFilters()
end

function Filter:OnWhisperSettingsChanged()
    UpdateOverlayButtons()
end

function Filter:OnLanguageSearchStateChanged(searching)
    browseState.languageSearching = searching == true
    if browseState.languageSearching then
        browseState.unfilteredResults = {}
        browseState.filteredResults = {}
        RenderOverlay()
    else
        ApplyFilters()
    end
end

local function InstallOverlayEvents()
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    events:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
    events:RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    events:SetScript(
        "OnEvent",
        function(_, event, resultID)
            if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
                if browseState.overlayActive and browseOverlay and browseFrame and browseFrame:IsVisible() and not AreResultsSecret(browseState.unfilteredResults) then ApplyFilters() end

                return
            end

            if event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
                if not browseState.overlayActive or not browseOverlay or AreResultsSecret(browseState.unfilteredResults) then return end
                local updatedInfo = resultID ~= nil and C_LFGList.GetSearchResultInfo(resultID) or nil
                if updatedInfo and not IsResultSecret(updatedInfo) and updatedInfo.hasSelf and updatedInfo.isDelisted then
                    ApplyFilters()

                    return
                end

                ValidateOverlaySelection()
                browseOverlay.ScrollBox:ForEachFrame(
                    function(entryFrame)
                        if resultID ~= nil and entryFrame.resultID == resultID then LFGBrowseSearchEntry_Update(entryFrame) end
                    end
                )

                return
            end

            local probe = browseState.unfilteredResults
            if (not probe or #probe == 0) and browseFrame then probe = browseFrame.results end
            if AreResultsSecret(probe) then
                browseState.restricted = true
                SetOverlayActive(false)
            elseif browseState.restricted then
                browseState.restricted = false
                SyncResultsFromAPI()
            end
        end
    )
end

local function HookBrowseFrame()
    if hooked or not LFGBrowseMixin or not LFGBrowseFrame then return end
    hooked = true
    browseFrame = LFGBrowseFrame
    HookTooltip()
    HookRoleColors()
    CreateBrowseOverlay(LFGBrowseFrame)
    InstallOverlayEvents()
    hooksecurefunc(LFGBrowseFrame, "UpdateResultList", SyncResultsFromBlizzard)
    hooksecurefunc(
        LFGBrowseFrame,
        "UpdateResults",
        function(frame)
            if frame and frame.searching and browseState.overlayActive then RenderOverlay() end
        end
    )
    CreateFilterWindow()
    LfgUtils.ForeverLanguage:Install(LFGBrowseFrame)
    SyncResultsFromBlizzard(LFGBrowseFrame)
end

LAYOUT.onChange = function()
    if not filterWindow then return end
    ApplyLayout()
    ApplyFilters(browseFrame)
    LfgUtils.ForeverLanguage:UpdateButton()
end

LfgUtils:RegisterFilterLayout(LAYOUT)
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, event, addonName)
    if event == "PLAYER_LOGIN" or addonName == "Blizzard_GroupFinder_VanillaStyle" then HookBrowseFrame() end
end)
