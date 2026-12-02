--!strict
-- The weekly league: the week last played, the tier, each song's best score that week and the
-- points they add up to, and the last settled week's result. Settling a week and the boards are
-- LeagueService's.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalogs = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalogs")
local LeagueCatalog = require(Catalogs:WaitForChild("LeagueCatalog"))

local ROOT = "league"

local League = {}

-- The record made whole, read-only.
function League.State(self: any): any
	return self:Update(ROOT, function(state: any)
		state = if type(state) == "table" then state else { week = -1, tier = 1, best = {}, points = 0 }
		state.tier = LeagueCatalog.clampTier(state.tier)
		-- Older saves kept a plain list of scores; best is now keyed by song.
		state.best = if type(state.best) == "table" and #state.best == 0 then state.best else {}
		state.points = tonumber(state.points) or 0
		state.week = tonumber(state.week) or -1

		return state
	end)
end

-- A new week begins: its scores start empty. A settled week passes its result and the tier it
-- moved the player to.
function League.StartWeek(self: any, week: number, tier: number?, result: any?)
	self:Update(ROOT, function(state: any)
		state = if type(state) == "table" then state else { tier = 1 }
		state.week = week
		state.best = {}
		state.points = 0

		if tier ~= nil then
			state.tier = tier
			state.result = result
		end

		return state
	end)
end

function League.SetScores(self: any, best: { [string]: number }, points: number)
	self:SetValues(ROOT, { best = best, points = points })
end

return League
