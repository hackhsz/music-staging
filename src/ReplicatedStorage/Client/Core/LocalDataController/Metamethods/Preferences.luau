--!strict
-- The player's own choices, read: play mode, the stage reveals seen and the saved settings.
local Preferences = {}

function Preferences.PlayMode(self: any): string
	return self:Get("playMode") or "StageChallenge"
end

function Preferences.StageSeen(self: any, what: string): number
	return tonumber(self:Get(if what == "notice" then "stageNoticeSeen" else "stageRevealSeen")) or 1
end

function Preferences.Setting(self: any, settingId: string): any
	return self:Get({ "settings", settingId })
end

return Preferences
