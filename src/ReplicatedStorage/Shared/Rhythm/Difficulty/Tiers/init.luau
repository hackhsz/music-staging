--!strict
-- What each difficulty asks of a chart: the spec's difficulty table, which the chart generator
-- places patterns by, and the reach rule it and the run both check. scripts/music reads the
-- child modules directly. The run's own timing dials stay in Timing, which owns every window.
local Tiers = {}

export type Bucket = { kinds: { string }, share: number }
export type Tier = {
	id: string,
	order: number,
	stepsPerBeat: { number },
	peakPer4: number,
	peakPer4Fast: number?,
	fastBpm: number?,
	minGap: number,
	medianTiles: { number },
	share: { Bucket },
	rests: { count: number, per: number },
	reach: { msPerTile: number, slackMs: number },
}

Tiers.Order = { "easy", "normal", "hard" }
Tiers.Default = "normal"

local byId: { [string]: Tier } = {}

for _, module in script:GetChildren() do
	if module:IsA("ModuleScript") then
		local tier = require(module) :: any
		byId[tier.id] = tier
	end
end

function Tiers.get(id: string?): Tier
	return byId[id or Tiers.Default] or byId[Tiers.Default]
end

function Tiers.has(id: string?): boolean
	return id ~= nil and byId[id] ~= nil
end

function Tiers.peakPer4(tier: Tier, bpm: number): number
	if tier.fastBpm ~= nil and bpm > tier.fastBpm then
		return tier.peakPer4Fast or tier.peakPer4
	end

	return tier.peakPer4
end

-- The spec's reach rule: d tiles in a gap of g beats is fair when d * m <= g * 60000 / bpm - s.
function Tiers.reaches(tier: Tier, tiles: number, gapBeats: number, bpm: number): boolean
	return tiles * tier.reach.msPerTile <= gapBeats * 60000 / bpm - tier.reach.slackMs
end

return Tiers
