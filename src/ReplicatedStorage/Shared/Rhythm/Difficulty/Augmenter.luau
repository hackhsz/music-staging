--!strict
-- Runs a RunProfile's passes on a compiled chart, then checks the result against the reach and
-- readability rules: a step a pass made unfair goes back to the chart as written.
local Passes = require(script.Parent.Passes)
local Reach = require(script.Parent.Parent.Reach)

local Augmenter = {}

-- The map to play: the same table when there is nothing to run, else a copy with new steps.
function Augmenter.apply(map: any, profile: any): any
	local passes = Passes.ordered(profile.passes)

	if #passes == 0 then
		return map
	end

	local context = { bpm = map.bpm, difficulty = profile.difficulty, profile = profile }
	local steps = map.steps

	for _, pass in passes do
		steps = pass.apply(steps, context)
	end

	if #steps == #map.steps then
		local start = map.startTile
		local written = Reach.check(map.steps, profile.difficulty, map.bpm, start)

		for index in Reach.check(steps, profile.difficulty, map.bpm, start) do
			if written[index] == nil then
				steps[index] = map.steps[index]
			end
		end
	end

	local result = table.clone(map)
	result.steps = steps
	result.amplifiers = profile.amplifiers

	return result
end

return Augmenter
