--!strict
-- What a run plays by: its RunProfile, the difficulty's dials from Tiers, Timing and LifeGauge,
-- and the passes to run on its chart, the tier's own and then the amplifiers the run asked for.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Timing = require(Shared.Core.Timing)
local LifeGauge = require(Shared.Gameplay.LifeGauge)
local Tiers = require(script.Parent.Tiers)
local Passes = require(script.Parent.Passes)

local Resolver = {}

export type RunProfile = {
	difficulty: string,
	tier: Tiers.Tier,
	stepSeconds: number,
	warnBeats: number,
	windows: { perfectWindow: number, greatWindow: number },
	life: any,
	passes: { string },
	amplifiers: { string },
}

export type Options = { amplifiers: { string }? }

function Resolver.resolve(map: any, options: Options?): RunProfile
	local difficulty = if Tiers.has(map.difficulty) then map.difficulty else Tiers.Default
	local tier = Tiers.get(difficulty)
	local amplifiers = {}

	for _, id in (options and options.amplifiers) or {} do
		local pass = Passes.get(id)

		if pass ~= nil and pass.amplifier == true then
			table.insert(amplifiers, id)
		end
	end

	local passes = table.clone((tier :: any).passes or {})
	table.move(amplifiers, 1, #amplifiers, #passes + 1, passes)

	return {
		difficulty = difficulty,
		tier = tier,
		stepSeconds = Timing.getStepSeconds(difficulty),
		warnBeats = Timing.getTravelWindowBeats(difficulty),
		windows = Timing.getOnBeatWindows(difficulty),
		life = LifeGauge.getProfile(difficulty),
		passes = passes,
		amplifiers = amplifiers,
	}
end

return Resolver
