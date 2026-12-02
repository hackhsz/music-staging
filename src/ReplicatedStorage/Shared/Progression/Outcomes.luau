--!strict
-- What ingesting a run can produce. Each kind is declared with the server signal it is fired on
-- (Server.Network.Signals, payload (player, outcome)); a run's outcomes are also written to its Run
-- object, which is how the client hears them.
local Types = require(script.Parent.Types)

local Outcomes = {}

Outcomes.Kinds = table.freeze({
	-- A level cleared for the first time: Stage, Level, Grade, and the meter after it (Cleared, Total).
	LevelCleared = "Progress.OnLevelCleared",
	-- The stage's last level cleared: the stage gets its star. Stage.
	StageCompleted = "Progress.OnStageCompleted",
	-- The meter reached the Keeper threshold. Stage.
	KeeperOpened = "Progress.OnKeeperOpened",
	-- The Keeper's grade reached on the Keeper's level. Stage, Grade.
	KeeperBeaten = "Progress.OnKeeperBeaten",
	-- A Keeper run that did not beat it. Stage, Grade, Need, Reason ("Failed", "Flagged" or "Grade").
	KeeperFailed = "Progress.OnKeeperFailed",
	-- The stage is the player's now. Stage.
	StageOpened = "Progress.OnStageOpened",
	-- A cosmetic given. Stage, Reward (its id), Reason ("Keeper" or "Clears").
	RewardGiven = "Progress.OnRewardGiven",
})

function Outcomes.New(kind: string, fields: { [string]: any }): Types.Outcome
	if Outcomes.Kinds[kind] == nil then
		error(`[DanceDanceStep] {kind} is not a declared outcome`, 2)
	elseif type(fields.Stage) ~= "string" then
		error(`[DanceDanceStep] outcome {kind} needs its Stage`, 2)
	end

	local outcome = table.clone(fields)
	outcome.Kind = kind

	return outcome :: Types.Outcome
end

function Outcomes.SignalOf(kind: string): string
	return Outcomes.Kinds[kind]
end

return Outcomes
