--!strict
-- The season's Stage Pass: its points, the tiers taken on each row and whether the pass is owned.
-- Read through Current, which starts a new season's record when the season turns.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalogs = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalogs")
local StagePassCatalog = require(Catalogs:WaitForChild("StagePassCatalog"))

local ROOT = "stagePass"

local StagePass = {}

-- This season's record, read-only.
function StagePass.Current(self: any, now: number?): any
	return self:Update(ROOT, function(state: any)
		return StagePassCatalog.normalize(state, now or os.time())
	end)
end

-- The new point total.
function StagePass.AddPoints(self: any, points: number): number
	local state = StagePass.Current(self)
	local total = state.points + points

	self:Set({ ROOT, "points" }, total)

	return total
end

-- Studio only: lifts the points so tiers can be tried.
function StagePass.RaisePoints(self: any, points: number)
	local state = StagePass.Current(self)

	if points > state.points then
		self:Set({ ROOT, "points" }, points)
	end
end

function StagePass.MarkClaimed(self: any, tier: number, row: string): boolean
	StagePass.Current(self)

	return self:Set({ ROOT, if row == "free" then "claimedFree" else "claimedPass", tostring(tier) }, true)
end

function StagePass.Unlock(self: any): boolean
	StagePass.Current(self)

	return self:Set({ ROOT, "passOwned" }, true)
end

return StagePass
