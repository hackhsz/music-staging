--!strict
-- The player's own choices: play mode, the stage reveals seen, the ability loadout, the Settings
-- window and the timing offset. Each setter checks what it is given and answers whether the
-- profile changed.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AbilityCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("AbilityCatalog"))
local PlayerSettings = require(Shared:WaitForChild("Configurations"):WaitForChild("PlayerSettings"))
local RankCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("RankCatalog"))

local STAGE_SEEN_KEYS = { reveal = "stageRevealSeen", notice = "stageNoticeSeen" }

local Preferences = {}

function Preferences.SetPlayMode(self: any, modeId: string): boolean
	if not RankCatalog.PlayModes[modeId] or self:Get("playMode") == modeId then
		return false
	end

	return self:Set("playMode", modeId)
end

-- Only the stage the player is on can be marked, so a client cannot skip a later reveal.
function Preferences.MarkStageSeen(self: any, what: string, rank: number): boolean
	local key = STAGE_SEEN_KEYS[what]

	if key == nil or rank ~= RankCatalog.clampRank(self:Get("rank")) or (tonumber(self:Get(key)) or 0) >= rank then
		return false
	end

	return self:Set(key, rank)
end

function Preferences.SetAbilityLoadout(self: any, abilityIds: any): boolean
	local loadout = AbilityCatalog.sanitizeLoadout(abilityIds)

	self:Update("abilityLoadout", function()
		return loadout
	end)

	return true
end

-- A preference only: nothing here changes a grade.
function Preferences.SetSetting(self: any, settingId: string, value: any): boolean
	local sanitized = PlayerSettings.sanitize(settingId, value)

	if sanitized == nil then
		return false
	end

	return self:Set({ "settings", settingId }, sanitized)
end

-- A calibration the player chose; device defaults are never saved.
function Preferences.SetTimingOffset(self: any, offsetSeconds: number)
	self:SetValues("settings", { timingOffsetSeconds = offsetSeconds, timingOffsetCalibrated = true })
end

return Preferences
