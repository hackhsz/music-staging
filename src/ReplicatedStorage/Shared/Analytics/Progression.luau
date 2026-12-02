--!strict
-- The progression paths and custom events the game reports to Roblox Analytics.
-- Server/Services/ProgressionService sends them. Roblox keeps 100 custom event names, so the
-- names live here and loading fails past that; custom fields hold names from fixed lists only.
local Progression = {}

-- LogProgressionEvent paths. Stages: the stage challengers (level = the rank being earned).
-- StagePass: the season's tiers (level = the tier reached).
Progression.Paths = {
	Stages = "Stages",
	StagePass = "Stage Pass",
}

-- LogCustomEvent names, keyed by what code calls them.
Progression.Events = {
	AchievementUnlocked = "Achievement Unlocked",
	DailyChallengeClaimed = "Daily Challenge Claimed",
	PassRewardClaimed = "Stage Pass Reward Claimed",
	AbilitiesUsed = "Abilities Used In Run",
} :: { [string]: string }

-- Names the economy log uses for its join snapshots (Economy.SnapshotPrefix and a resource).
Progression.Reserved = 1

do
	local count = Progression.Reserved

	for _ in Progression.Events do
		count += 1
	end

	assert(count <= 100, "[Progression] Roblox keeps 100 custom event names")
end

return Progression
