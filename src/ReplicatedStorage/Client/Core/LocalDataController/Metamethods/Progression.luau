--!strict
-- Stage progress, read: XP, the stage (rank) and the challenger tries.
local Progression = {}

function Progression.Xp(self: any): number
	return tonumber(self:Get("xp")) or 0
end

function Progression.Rank(self: any): number
	return tonumber(self:Get("rank")) or 1
end

-- Tries and the best score at the challenger of the stage being left.
function Progression.Challenge(self: any, rank: number): (number, number)
	local key = tostring(rank)

	local attempts = tonumber(self:Get({ "challenge", "attempts", key })) or 0
	local best = tonumber(self:Get({ "challenge", "best", key })) or 0

	return attempts, best
end

-- Callback(rank) now and whenever the stage changes.
function Progression.ObserveRank(self: any, callback: (number) -> ()): any
	return self:Observe("rank", function(rank: any)
		callback(tonumber(rank) or 1)
	end)
end

-- Callback(xp) now and on every change.
function Progression.ObserveXp(self: any, callback: (number) -> ()): any
	return self:Observe("xp", function(xp: any)
		callback(tonumber(xp) or 0)
	end)
end

return Progression
