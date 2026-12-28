local _, LfgUtils = ...
local ICON = LfgUtils:GetAddonIcon()
local DEFAULT_WIDTH = 660
local DEFAULT_HEIGHT = 460
local ADDED = "2026-12-28"
local settingsWindow = nil

local function AddCheckbox(key, default)
	settingsWindow:AddCheckbox({
		["label"] = "LID_" .. key,
		["search"] = key,
		["value"] = LfgUtils:GetConfig(key, default or false),
		["func"] = function(value) LfgUtils:SetConfig(key, value) end
	})
end

local function BuildLayoutNodes(layout)
	local nodes = {}
	for _, key in ipairs(LfgUtils:GetFilterSectionOrder(layout)) do
		tinsert(
			nodes,
			{
				["key"] = key,
				["label"] = layout.sectionsByKey[key].label,
				["checked"] = LfgUtils:IsFilterSectionShown(layout, key)
			}
		)
	end

	return nodes
end

local function AddLayoutList(layout, label)
	settingsWindow:AddOrderList({
		["label"] = label,
		["search"] = "FILTERCATEGORIES",
		["items"] = BuildLayoutNodes(layout),
		["func"] = function(nodes) LfgUtils:SetFilterLayout(layout, nodes) end
	})
end

local function AddFilterLayouts()
	local layouts = LfgUtils.filterLayouts
	if #layouts == 0 then return end
	settingsWindow:AddCategory({
		["label"] = "LID_FILTERCATEGORIES",
		["key"] = "FILTERCATEGORIES",
		["search"] = "FILTERCATEGORIES",
		["level"] = 1,
		["navIcon"] = "Interface\\Icons\\INV_Misc_Spyglass_03",
		["navSection"] = "LID_NAV_FILTERS"
	})
	if #layouts == 1 then
		AddLayoutList(layouts[1], "LID_FILTERCATEGORIES")

		return
	end

	for _, layout in ipairs(layouts) do
		local label = LfgUtils:GetFilterLayoutLabel(layout)
		settingsWindow:AddCategory({
			["label"] = label,
			["key"] = "FILTERCATEGORIES_" .. layout.key,
			["search"] = "FILTERCATEGORIES",
			["level"] = 2
		})
		AddLayoutList(layout, label)
	end
end

function LfgUtils:ToggleSettings()
	if settingsWindow then settingsWindow:Toggle() end
end

function LfgUtils:ShowSettings()
	if not settingsWindow then return end
	settingsWindow:Show()
	settingsWindow:Raise()
end

function LfgUtils:InitSettings()
	if settingsWindow then return end
	LfgUtilsGlobalDB = LfgUtilsGlobalDB or {}
	LfgUtils:SetVersion()
	LfgUtils:SetAppendTab(LfgUtilsGlobalDB)
	LfgUtils:InitLanguage({
		["getDB"] = function()
			LfgUtilsGlobalDB = LfgUtilsGlobalDB or {}
			return LfgUtilsGlobalDB
		end
	})
	LfgUtils:InitAddonDesign({
		["getDB"] = function()
			LfgUtilsGlobalDB = LfgUtilsGlobalDB or {}
			return LfgUtilsGlobalDB
		end,
		["default"] = "modern"
	})
	local title = format("|T%s:16:16:0:0|t LFG Utils v%s", ICON, LfgUtils:GetAddonVersion())
	settingsWindow = LfgUtils:CreateUIWindow({
		["name"] = "LfgUtilsSettings",
		["modern"] = true,
		["pTab"] = {"CENTER"},
		["navigation"] = "pages",
		["navWidth"] = 192,
		["design"] = LfgUtils:GetDesign(),
		["width"] = math.max(LfgUtils:GetConfig("WINDOWWIDTH", DEFAULT_WIDTH), 580),
		["height"] = LfgUtils:GetConfig("WINDOWHEIGHT", DEFAULT_HEIGHT),
		["minWidth"] = 580,
		["minHeight"] = 300,
		["onResize"] = function(width, height)
			LfgUtils:SetConfig("WINDOWWIDTH", width)
			LfgUtils:SetConfig("WINDOWHEIGHT", height)
		end,
		["getCollapsed"] = function(key) return LfgUtils:GetCollapsed(key) end,
		["setCollapsed"] = function(key, value) LfgUtils:SetCollapsed(key, value) end,
		["title"] = title
	})

	LfgUtilsGlobalDB["WHATSNEW"] = LfgUtilsGlobalDB["WHATSNEW"] or {}
	LfgUtils.WhatsNew = LfgUtils:CreateUIWhatsNew({
		["name"] = "LfgUtilsWhatsNew",
		["title"] = title,
		["db"] = LfgUtilsGlobalDB["WHATSNEW"],
		["since"] = ADDED,
		["getSettings"] = function() return settingsWindow end
	})

	settingsWindow:SuspendLayout()
	settingsWindow:AddSearch()
	settingsWindow:AddDiscordFooter("https://discord.gg/nNeqnEyK6j")
	local hasLFGList = C_LFGList and C_LFGList.GetApplicantMemberInfo
	if hasLFGList then
		settingsWindow:AddCategory({
			["label"] = "LID_LOOKINGFORGROUP",
			["key"] = "LOOKINGFORGROUP",
			["search"] = "LOOKINGFORGROUP",
			["level"] = 1,
			["navIcon"] = "Interface\\Icons\\INV_Misc_GroupLooking",
			["navSection"] = "LID_NAV_FEATURES"
		})
		AddCheckbox("LFGSHOWLANGUAGEFLAG")
		AddCheckbox("LFGSHOWCLASSICON")
		if LfgUtils:GetWoWBuild() == "RETAIL" and not LfgUtils:IsForever() then AddCheckbox("LFGQUICKAPPLY", true) end
		local hasMythicScore = C_LFGList.GetApplicantDungeonScoreForListing and C_ChallengeMode and C_ChallengeMode.GetDungeonScoreRarityColor
		if hasMythicScore then
			settingsWindow:AddCategory({
				["label"] = "LID_FILTERRATING",
				["key"] = "LFG_SCORES",
				["search"] = "SCORE RATING KEY",
				["level"] = 2
			})
			AddCheckbox("LFGSHOWOVERALLSCORE")
			AddCheckbox("LFGSHOWDUNGEONSCORE")
			AddCheckbox("LFGSHOWDUNGEONKEY")
		end
	end
	if LfgUtils.ForeverWhisper then
		settingsWindow:AddCategory({
			["label"] = "LID_WHISPERSECTION",
			["key"] = "FOREVER_WHISPER_SETTINGS",
			["search"] = "WHISPER",
			["level"] = 1,
			["navIcon"] = "Interface\\Icons\\INV_Letter_15",
			["navSection"] = "LID_NAV_SOCIAL"
		})
		LfgUtils.ForeverWhisper:AddOptions(settingsWindow, true)
	end
	AddFilterLayouts()
	settingsWindow:AddCategory({
		["label"] = "LID_GENERAL",
		["key"] = "GENERAL",
		["search"] = "GENERAL",
		["level"] = 1,
		["navIcon"] = "Interface\\Icons\\Trade_Engineering",
		["navSection"] = "LID_NAV_ADDON"
	})
	settingsWindow:AddAddonGeneralSettings({
		["getDB"] = function()
			LfgUtilsGlobalDB = LfgUtilsGlobalDB or {}
			return LfgUtilsGlobalDB
		end,
		["designAdded"] = ADDED,
		["mmBtnName"] = "LfgUtils",
		["mmBtnKey"] = "MMBTN",
		["mmBtnAdded"] = ADDED,
		["compAdded"] = ADDED,
		["whatsNew"] = LfgUtils.WhatsNew,
		["whatsNewAdded"] = ADDED
	})
	settingsWindow:ResumeLayout()
	LfgUtils:CreateMinimapButton({
		["name"] = "LfgUtils",
		["icon"] = ICON,
		["dbtab"] = LfgUtilsGlobalDB,
		["dbkey"] = "MMBTN",
		["addoncompEnabled"] = LfgUtilsGlobalDB["ADDONCOMPARTMENT"] ~= false,
		["vTT"] = {
			{format("|T%s:16:16:0:0|t LFG Utils", ICON), "v" .. LfgUtils:GetAddonVersion()},
			{LfgUtils:Trans("LID_LEFTCLICK"), LfgUtils:Trans("LID_OPENSETTINGS")},
			{LfgUtils:Trans("LID_RIGHTCLICK"), LfgUtils:Trans("LID_OPENSETTINGS")},
			{LfgUtils:Trans("LID_SHIFTRIGHTCLICK"), LfgUtils:Trans("LID_HIDEMINIMAPBUTTON")}
		},
		["funcL"] = function() LfgUtils:ToggleSettings() end,
		["funcR"] = function() LfgUtils:ToggleSettings() end,
		["funcSR"] = function()
			LfgUtils:SetConfig("MMBTN", false)
			LfgUtils:HideMMBtn("LfgUtils")
			LfgUtils:MSG("Minimap Button is now hidden.")
		end
	})
	LfgUtils:AddSlash("lfgutils", function() LfgUtils:ToggleSettings() end)
	LfgUtils:After(2, function()
		if not InCombatLockdown() and LfgUtils.WhatsNew then LfgUtils.WhatsNew:ShowIfNew() end
	end, "LfgUtilsWhatsNew")
end

local loader = CreateFrame("Frame")
LfgUtils:RegisterEvent(loader, "PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
	LfgUtils:MigrateImproveAnySettings()
	LfgUtils:InitSettings()
end)
