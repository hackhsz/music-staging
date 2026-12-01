--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- Where a player stands on the rank road, before or after the run.
export type RankProgress = {
	name: string?,
	into: number?,
	need: number?,
	maxed: boolean?,
	-- A challenger is waiting to be beaten.
	ready: boolean?,
	nextName: string?,
	rankUp: { challenger: string? }?,
}
-- What the run's XP is made of; finish is 0 when the run fell short of the XP threshold.
export type XpParts = {
	finish: number,
	grade: number,
	first: number,
	friend: number,
	scaled: number?,
	payClass: string?,
	doubled: boolean?,
}
-- The run's summary from the server.
export type Summary = {
	cleared: boolean?,
	rank: string?,
	score: number?,
	accuracy: number?,
	perfects: number?,
	greats: number?,
	goods: number?,
	bads: number?,
	misses: number?,
	maxCombo: number?,
	abilitiesUsed: number?,
	xpGained: number?,
	xpParts: XpParts?,
	rankBefore: RankProgress?,
	rankAfter: RankProgress?,
	rankedUp: boolean?,
	newBest: boolean?,
	previousBest: number?,
	coinsGained: number?,
	nextGoal: { grade: string, perfects: number }?,
	challenge: { beaten: boolean?, score: number?, target: number? }?,
}

export type Values = {
	-- nil until the first run ends, so the designer's sample shows until then.
	Summary: Fusion.Value<Summary?>,
	-- The level the XP bar fills; on a rank-up it turns over partway through the reveal.
	LevelName: Fusion.Value<string?>,
	BackLabel: Fusion.Value<string?>,
	-- The way back only shows once something listens to it.
	BackBound: Fusion.Value<boolean>,
	-- On screen: showing and not in photo mode, and kept through the close motion.
	OnScreen: Fusion.Value<boolean>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	return {
		Summary = scope:Value(nil :: Summary?),
		LevelName = scope:Value(nil :: string?),
		BackLabel = scope:Value(nil :: string?),
		BackBound = scope:Value(false),
		OnScreen = scope:Value(false),
	}
end

return Values
