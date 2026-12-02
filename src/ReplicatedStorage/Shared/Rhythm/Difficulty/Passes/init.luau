--!strict
-- Passes reshape a compiled chart for one run, between the compiler and the session. A tier's
-- own passes and a player's amplifiers are both passes, one module each in this folder, run by
-- the Augmenter in stage order: placement (where steps sit), step (what each step asks), rules
-- (how it is judged) and rewards (what it pays). A pass returns new steps and never edits the
-- ones it is given, so a run can always fall back to the chart as written.
local Passes = {}

export type Context = { bpm: number, difficulty: string, profile: any }
export type Pass = {
	id: string,
	stage: string,
	amplifier: boolean?,
	apply: (steps: { any }, context: Context) -> { any },
}

Passes.Stages = { "placement", "step", "rules", "rewards" }

local byId: { [string]: Pass } = {}

for _, module in script:GetChildren() do
	if module:IsA("ModuleScript") then
		local pass = require(module) :: any
		assert(table.find(Passes.Stages, pass.stage), ("pass %s has an unknown stage"):format(tostring(pass.id)))
		byId[pass.id] = pass
	end
end

function Passes.get(id: string): Pass?
	return byId[id]
end

-- The given ids as passes, unknown ones left out, in stage order (stable within a stage).
function Passes.ordered(ids: { string }): { Pass }
	local list: { Pass } = {}

	for _, id in ids do
		local pass = byId[id]

		if pass ~= nil and not table.find(list, pass) then
			table.insert(list, pass)
		end
	end

	local rank: { [Pass]: number } = {}

	for position, pass in list do
		rank[pass] = (table.find(Passes.Stages, pass.stage) :: number) * 1000 + position
	end

	table.sort(list, function(a, b)
		return rank[a] < rank[b]
	end)

	return list
end

return Passes
