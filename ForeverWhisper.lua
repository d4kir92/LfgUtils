local _, LfgUtils = ...

local Whisper = {}
LfgUtils.ForeverWhisper = Whisper
local MAX_MESSAGE_BYTES = 255
local ROLE_FALLBACK_NAMES = {["TANK"] = "Tank", ["HEALER"] = "Healer", ["DAMAGER"] = "Damage"}
local ADDED_DATE = "2026-12-13"
local controlGroups = {}

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end

local function IsResultSecret(resultInfo)
    return resultInfo ~= nil and (IsSecret(resultInfo.hasSelf) or IsSecret(resultInfo.numMembers) or IsSecret(resultInfo.leaderName))
end

local function GetRoleName(role)
    return _G[role] or ROLE_FALLBACK_NAMES[role] or ""
end

local function GetShortName(leaderName)
    if type(leaderName) ~= "string" or IsSecret(leaderName) then return "" end

    return string.match(leaderName, "^([^%-]+)") or leaderName
end

local function GetPlayerRole()
    if C_LFGList and C_LFGList.GetRoles then
        local ok, roles = pcall(C_LFGList.GetRoles)
        if ok and type(roles) == "table" then
            local names = {}
            if roles.tank then table.insert(names, GetRoleName("TANK")) end
            if roles.healer then table.insert(names, GetRoleName("HEALER")) end
            if roles.dps then table.insert(names, GetRoleName("DAMAGER")) end
            if #names > 0 then return table.concat(names, "/") end
        end
    end

    if UnitGroupRolesAssigned then
        local assigned = UnitGroupRolesAssigned("player")
        if assigned and ROLE_FALLBACK_NAMES[assigned] then return GetRoleName(assigned) end
    end

    if GetLFGRoles then
        local ok, _, isTank, isHealer, isDPS = pcall(GetLFGRoles)
        if ok then
            local names = {}
            if isTank then table.insert(names, GetRoleName("TANK")) end
            if isHealer then table.insert(names, GetRoleName("HEALER")) end
            if isDPS then table.insert(names, GetRoleName("DAMAGER")) end
            if #names > 0 then return table.concat(names, "/") end
        end
    end

    if GetSpecialization and GetSpecializationRole then
        local spec = GetSpecialization()
        if spec then
            local role = GetSpecializationRole(spec)
            if role and ROLE_FALLBACK_NAMES[role] then return GetRoleName(role) end
        end
    end

    return ""
end

local function GetActivityName(searchResultInfo, browseFrame)
    local activeSet = {}
    if C_LFGList and C_LFGList.GetActiveEntryInfo then
        local ok, entry = pcall(C_LFGList.GetActiveEntryInfo)
        if ok and type(entry) == "table" and type(entry.activityIDs) == "table" then
            for _, activityID in ipairs(entry.activityIDs) do
                activeSet[activityID] = true
            end
        end
    end

    local selectedSet = {}
    local selectedValues = browseFrame and browseFrame.ActivityDropdown and browseFrame.ActivityDropdown.selectedValues
    if type(selectedValues) == "table" then
        for _, activityID in ipairs(selectedValues) do
            selectedSet[activityID] = true
        end
    end

    local chosenID = nil
    local resultIDs = searchResultInfo and searchResultInfo.activityIDs
    if type(resultIDs) == "table" then
        for _, activityID in ipairs(resultIDs) do
            if activeSet[activityID] then
                chosenID = activityID
                break
            end
        end

        if not chosenID then
            for _, activityID in ipairs(resultIDs) do
                if selectedSet[activityID] then
                    chosenID = activityID
                    break
                end
            end
        end

        if not chosenID then chosenID = resultIDs[1] end
    end

    if not chosenID and type(selectedValues) == "table" then chosenID = selectedValues[1] end
    if not chosenID or not C_LFGList or not C_LFGList.GetActivityInfoTable then return "" end
    local info = C_LFGList.GetActivityInfoTable(chosenID)
    if not info then return "" end
    if type(info.fullName) == "string" and info.fullName ~= "" then return info.fullName end
    if type(info.shortName) == "string" and info.shortName ~= "" then return info.shortName end

    return ""
end

local function TruncateUTF8(text, maxBytes)
    if #text <= maxBytes then return text end
    local cut = maxBytes
    local nextByte = string.byte(text, cut + 1)
    if nextByte and nextByte >= 128 and nextByte < 192 then
        while cut > 0 do
            local b = string.byte(text, cut)
            cut = cut - 1
            if b < 128 or b >= 192 then break end
        end
    end

    return string.sub(text, 1, cut)
end

local function CleanMessage(text)
    if type(text) ~= "string" then return "" end
    text = string.gsub(text, "[\r\n]+", " ")
    text = string.gsub(text, "%s*%(%s*%)", "")
    text = string.gsub(text, "%s*%[%s*%]", "")
    text = string.gsub(text, "%s+", " ")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")

    return TruncateUTF8(text, MAX_MESSAGE_BYTES)
end

local function AttachTooltip(frame, tooltipKey)
    if not frame or not frame.HookScript then return end
    local function HideTooltip(sel)
        if GameTooltip and GameTooltip:GetOwner() == sel then GameTooltip:Hide() end
    end

    frame:HookScript(
        "OnEnter",
        function(sel)
            if not GameTooltip then return end
            GameTooltip:SetOwner(sel, "ANCHOR_RIGHT")
            GameTooltip:SetText(LfgUtils:Trans(tooltipKey), 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    )
    frame:HookScript("OnLeave", HideTooltip)
    frame:HookScript("OnHide", HideTooltip)
end

function Whisper:IsEnabled()
    return LfgUtils:GetConfig("FOREVER_WHISPER_ENABLED", false) == true
end

function Whisper:IsInsteadOfInvite()
    return LfgUtils:GetConfig("FOREVER_WHISPER_INSTEAD_INVITE", false) == true
end

function Whisper:GetDefaultTemplate(isSolo)
    return LfgUtils:Trans(isSolo and "LID_WHISPERSOLODEFAULT" or "LID_WHISPERGROUPDEFAULT")
end

function Whisper:GetTemplate(isSolo)
    local key = isSolo and "FOREVER_WHISPER_SOLO" or "FOREVER_WHISPER_GROUP"
    local stored = LfgUtilsGlobalDB and LfgUtilsGlobalDB[key]
    if stored ~= nil then return tostring(stored) end

    return self:GetDefaultTemplate(isSolo)
end

function Whisper:NotifyChanged()
    if LfgUtils.ForeverFilter and LfgUtils.ForeverFilter.OnWhisperSettingsChanged then
        LfgUtils.ForeverFilter:OnWhisperSettingsChanged()
    end
end

function Whisper:SyncControls()
    local enabled = self:IsEnabled()
    local instead = self:IsInsteadOfInvite()
    local solo = self:GetTemplate(true)
    local group = self:GetTemplate(false)
    for _, controls in ipairs(controlGroups) do
        if controls.enableCheck and controls.enableCheck:GetChecked() ~= enabled then controls.enableCheck:SetChecked(enabled) end
        if controls.insteadCheck and controls.insteadCheck:GetChecked() ~= instead then controls.insteadCheck:SetChecked(instead) end
        if controls.soloBox and controls.soloBox.value ~= solo then controls.soloBox:SetValue(solo) end
        if controls.groupBox and controls.groupBox.value ~= group then controls.groupBox:SetValue(group) end
    end
end

function Whisper:SetEnabled(value)
    LfgUtils:SetConfig("FOREVER_WHISPER_ENABLED", value == true)
    self:SyncControls()
    self:NotifyChanged()
end

function Whisper:SetInsteadOfInvite(value)
    LfgUtils:SetConfig("FOREVER_WHISPER_INSTEAD_INVITE", value == true)
    self:SyncControls()
    self:NotifyChanged()
end

function Whisper:SetTemplate(isSolo, value)
    local key = isSolo and "FOREVER_WHISPER_SOLO" or "FOREVER_WHISPER_GROUP"
    LfgUtils:SetConfig(key, tostring(value or ""))
    self:SyncControls()
    self:NotifyChanged()
end

function Whisper:CanWhisperResult(searchResultInfo)
    if not searchResultInfo or IsResultSecret(searchResultInfo) or searchResultInfo.hasSelf then return false end

    return type(searchResultInfo.leaderName) == "string" and searchResultInfo.leaderName ~= ""
end

function Whisper:FormatMessage(searchResultInfo, browseFrame)
    if not self:CanWhisperResult(searchResultInfo) then return "" end
    local isSolo = (searchResultInfo.numMembers or 1) <= 1
    local template = self:GetTemplate(isSolo)
    if type(template) ~= "string" or template == "" then return "" end
    local className = UnitClass and select(1, UnitClass("player")) or ""
    local level = UnitLevel and UnitLevel("player") or ""
    local values = {
        ["name"] = GetShortName(searchResultInfo.leaderName),
        ["level"] = tostring(level),
        ["class"] = tostring(className),
        ["role"] = GetPlayerRole(),
        ["activity"] = GetActivityName(searchResultInfo, browseFrame)
    }
    local text = string.gsub(template, "{([%a]+)}", function(key) return values[string.lower(key)] end)

    return CleanMessage(text)
end

function Whisper:OpenTell(leaderName)
    if type(leaderName) ~= "string" or leaderName == "" or IsSecret(leaderName) then return false end
    if ChatFrameUtil and ChatFrameUtil.SendTell then
        ChatFrameUtil.SendTell(leaderName)

        return true
    end

    if ChatFrame_SendTell then
        ChatFrame_SendTell(leaderName)

        return true
    end

    return false
end

function Whisper:SendForResult(resultID, browseFrame, searchResultInfo)
    local info = searchResultInfo or (resultID and C_LFGList and C_LFGList.GetSearchResultInfo and C_LFGList.GetSearchResultInfo(resultID))
    if not self:CanWhisperResult(info) then return false end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        self:OpenTell(info.leaderName)

        return false
    end

    local message = self:FormatMessage(info, browseFrame)
    if message == "" then
        self:OpenTell(info.leaderName)

        return false
    end

    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then
        self:OpenTell(info.leaderName)

        return false
    end

    local ok = pcall(send, message, "WHISPER", nil, info.leaderName)
    if not ok then
        self:OpenTell(info.leaderName)

        return false
    end

    return true
end

function Whisper:HandleSendMessage(resultID, browseFrame, searchResultInfo)
    local info = searchResultInfo or (resultID and C_LFGList and C_LFGList.GetSearchResultInfo and C_LFGList.GetSearchResultInfo(resultID))
    if not self:CanWhisperResult(info) then return false end
    if self:IsEnabled() and not (IsShiftKeyDown and IsShiftKeyDown()) then
        return self:SendForResult(resultID, browseFrame, info)
    end

    return self:OpenTell(info.leaderName)
end

function Whisper:HandleInvite(resultID, inviteFunc, browseFrame, searchResultInfo)
    local info = searchResultInfo or (resultID and C_LFGList and C_LFGList.GetSearchResultInfo and C_LFGList.GetSearchResultInfo(resultID))
    if self:IsInsteadOfInvite() and not (IsShiftKeyDown and IsShiftKeyDown()) and self:CanWhisperResult(info) then
        local message = self:FormatMessage(info, browseFrame)
        if message ~= "" then return self:SendForResult(resultID, browseFrame, info) end
        if inviteFunc then
            inviteFunc()

            return true
        end

        return self:OpenTell(info.leaderName)
    end

    if inviteFunc then
        inviteFunc()

        return true
    end

    return false
end

function Whisper:ShowButtonTooltip(button, resultID, browseFrame, isInviteButton)
    if not GameTooltip or not button then return end
    if isInviteButton and not self:IsInsteadOfInvite() then return end
    if not isInviteButton and not self:IsEnabled() then return end
    local info = resultID and C_LFGList and C_LFGList.GetSearchResultInfo and C_LFGList.GetSearchResultInfo(resultID)
    if not self:CanWhisperResult(info) then return end
    local message = self:FormatMessage(info, browseFrame)
    if message == "" then return end
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:SetText(LfgUtils:Trans("LID_WHISPERSECTION"), 1, 0.82, 0)
    GameTooltip:AddLine(message, 1, 1, 1, true)
    if isInviteButton then
        if button.inviteFunc then GameTooltip:AddLine(LfgUtils:Trans("LID_WHISPERHINTINVITE"), 0.7, 0.7, 0.7, true) end
    else
        GameTooltip:AddLine(LfgUtils:Trans("LID_WHISPERHINTMANUAL"), 0.7, 0.7, 0.7, true)
    end
    GameTooltip:Show()
end

function Whisper:AddOptions(win, isSettings)
    local added = isSettings and ADDED_DATE or nil
    local search = isSettings and "WHISPER" or nil
    local enableCheck = win:AddCheckbox({
        ["label"] = "LID_WHISPERENABLED",
        ["tooltip"] = "LID_WHISPERENABLEDDESC",
        ["search"] = search,
        ["added"] = added,
        ["value"] = self:IsEnabled(),
        ["func"] = function(value) self:SetEnabled(value) end
    })
    local insteadCheck = win:AddCheckbox({
        ["label"] = "LID_WHISPERINSTEADINVITE",
        ["tooltip"] = "LID_WHISPERINSTEADINVITEDESC",
        ["search"] = search,
        ["added"] = added,
        ["value"] = self:IsInsteadOfInvite(),
        ["func"] = function(value) self:SetInsteadOfInvite(value) end
    })
    local soloBox = win:AddEditbox({
        ["label"] = "LID_WHISPERSOLOTEMPLATE",
        ["search"] = search,
        ["added"] = added,
        ["maxLetters"] = MAX_MESSAGE_BYTES,
        ["value"] = self:GetTemplate(true),
        ["func"] = function(value) self:SetTemplate(true, value) end
    })
    local groupBox = win:AddEditbox({
        ["label"] = "LID_WHISPERGROUPTEMPLATE",
        ["search"] = search,
        ["added"] = added,
        ["maxLetters"] = MAX_MESSAGE_BYTES,
        ["value"] = self:GetTemplate(false),
        ["func"] = function(value) self:SetTemplate(false, value) end
    })
    AttachTooltip(soloBox, "LID_WHISPERPLACEHOLDERSDESC")
    AttachTooltip(soloBox and soloBox.control, "LID_WHISPERPLACEHOLDERSDESC")
    AttachTooltip(groupBox, "LID_WHISPERPLACEHOLDERSDESC")
    AttachTooltip(groupBox and groupBox.control, "LID_WHISPERPLACEHOLDERSDESC")
    table.insert(
        controlGroups,
        {
            ["enableCheck"] = enableCheck,
            ["insteadCheck"] = insteadCheck,
            ["soloBox"] = soloBox,
            ["groupBox"] = groupBox
        }
    )
end
