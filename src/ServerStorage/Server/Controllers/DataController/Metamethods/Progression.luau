--!strict
-- Stage progress: XP, the stage (rank), the day the first-run XP bonus was last paid, and the
-- tries at each stage's challenger with the best score, keyed by the rank being left. What a
-- run earns and when a stage is passed are RewardService's; this keeps the record.
local Progression = {}

function Progression.Xp(self: any): number
	return tonumber(self:Get("xp")) or 0
end

function Progression.Rank(self: any): number
	return tonumber(self:Get("rank")) or 1
end

function Progression.AddXp(self: any, amount: number): number
	local xp = math.max(0, Progression.Xp(self) + amount)

	self:Set("xp", xp)

	return xp
end

function Progression.SetRank(self: any, rank: number): boolean
	return self:Set("rank", math.max(1, math.floor(rank)))
end

function Progression.MarkXpBonusDay(self: any, dayKey: number): boolean
	return self:Set("lastXpBonusDay", dayKey)
end

-- One more try at the challenger of the stage being left, keeping the best score. Returns how
-- many tries there have been.
function Progression.RecordChallengeAttempt(self: any, rank: number, score: number): number
	local key = tostring(rank)
	local challenge = self:Update("challenge", function(challenge: any)
		challenge = if type(challenge) == "table" then challenge else {}
		challenge.attempts = if type(challenge.attempts) == "table" then challenge.attempts else {}
		challenge.best = if type(challenge.best) == "table" then challenge.best else {}
		challenge.attempts[key] = (tonumber(challenge.attempts[key]) or 0) + 1
		challenge.best[key] = math.max(tonumber(challenge.best[key]) or 0, score)

		return challenge
	end)

	return challenge.attempts[key]
end

return Progression
