--!strict
-- The pattern spec's fairness rules on a run's steps: every step reachable in time from every
-- tile the dancer may be standing on (the reach rule), never asking for the tile they stand on
-- unless it is a hold (readability rule 6). The chart generator applies the same rules; this
-- checks a chart again after passes have reshaped it.
local Tiers = require(script.Parent.Difficulty.Tiers)

local Reach = {}

type Tile = { x: number, y: number }

local function tilesOf(step: any): { Tile }
	return step.zone or { { x = step.x, y = step.y } }
end

local function distance(a: Tile, b: Tile): number
	return math.abs(a.x - b.x) + math.abs(a.y - b.y)
end

-- After a step the dancer stands on the tile it asked for, or the nearest one of its set.
local function landed(stand: { Tile }, step: any): { Tile }
	local tiles = tilesOf(step)

	if step.type == "all" or #tiles == 1 then
		return tiles
	end

	local result = {}

	for _, from in stand do
		local best = math.huge

		for _, tile in tiles do
			best = math.min(best, distance(from, tile))
		end

		for _, tile in tiles do
			if distance(from, tile) == best and not table.find(result, tile) then
				table.insert(result, tile)
			end
		end
	end

	return result
end

-- Why the step cannot follow from where the dancer may stand and when they are free, or nil.
function Reach.problem(stand: { Tile }, freeAt: number, step: any, tier: Tiers.Tier, bpm: number): string?
	local tiles = tilesOf(step)

	if step.type ~= "hold" then
		for _, from in stand do
			for _, tile in tiles do
				if from.x == tile.x and from.y == tile.y then
					return "on a tile the dancer may stand on"
				end
			end
		end
	end

	local gap = step.beat - freeAt

	if gap == math.huge then
		return nil
	end

	local worst = 0

	for _, from in stand do
		local nearest = math.huge

		for _, tile in tiles do
			nearest = math.min(nearest, distance(from, tile))
		end

		worst = math.max(worst, nearest)
	end

	return if Tiers.reaches(tier, worst, gap, bpm) then nil else "out of reach"
end

-- Each step's problem by its index, walking the chart from the start tile.
function Reach.check(steps: { any }, difficulty: string, bpm: number, start: Tile?): { [number]: string }
	local tier = Tiers.get(difficulty)
	local stand: { Tile } = { start or { x = 3, y = 3 } }
	local freeAt = -math.huge
	local problems = {}

	for index, step in steps do
		if step.type == "danger" or step.type == "item" then
			continue
		end

		local problem = Reach.problem(stand, freeAt, step, tier, bpm)

		if problem ~= nil then
			problems[index] = problem
		end

		stand = landed(stand, step)
		freeAt = step.beat + (if step.holdSeconds ~= nil then step.holdSeconds * bpm / 60 else 0)
	end

	return problems
end

return Reach
