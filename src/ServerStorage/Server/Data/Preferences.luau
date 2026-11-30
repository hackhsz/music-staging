--!strict
-- The player's own choices kept on the profile: play mode, stage reveals seen, the
-- ability loadout, the Settings window and the timing offset. Each setter checks what it
-- is given and answers whether the profile changed; the caller marks it dirty.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AbilityCatalog = require(Shared.Catalogs.AbilityCatalog)
local PlayerSettings = require(Shared.Configurations.PlayerSettings)
local RankCatalog = require(Shared.Catalogs.RankCatalog)

local STAGE_SEEN_KEYS = { reveal = "stageRevealSeen", notice = "stageNoticeSeen" }

local Preferences = {}

local function settingsOf(profile: any): { [string]: any }
	if type(profile.settings) ~= "table" then
		profile.settings = {}
	end

	return profile.settings
end

function Preferences.SetPlayMode(profile: any, modeId: string): boolean
	if not RankCatalog.PlayModes[modeId] or profile.playMode == modeId then
		return false
	end

	profile.playMode = modeId

	return true
end

-- Only the stage the player is on can be marked, so a client cannot skip a later reveal.
function Preferences.MarkStageSeen(profile: any, what: string, rank: number): boolean
	local key = STAGE_SEEN_KEYS[what]

	if key == nil or rank ~= RankCatalog.clampRank(profile.rank) or (tonumber(profile[key]) or 0) >= rank then
		return false
	end

	profile[key] = rank

	return true
end

function Preferences.SetAbilityLoadout(profile: any, abilityIds: any): boolean
	profile.abilityLoadout = AbilityCatalog.sanitizeLoadout(abilityIds)

	return true
end

-- A preference only: nothing here changes a grade.
function Preferences.SetSetting(profile: any, settingId: string, value: any): boolean
	local sanitized = PlayerSettings.sanitize(settingId, value)

	if sanitized == nil then
		return false
	end

	settingsOf(profile)[settingId] = sanitized

	return true
end

-- A calibration the player chose; device defaults are never saved.
function Preferences.SetTimingOffset(profile: any, offsetSeconds: number)
	local settings = settingsOf(profile)
	settings.timingOffsetSeconds = offsetSeconds
	settings.timingOffsetCalibrated = true
end

return Preferences
