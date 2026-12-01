--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- The stages snapshot the rank strip reads, so it says what the setlist board says.
export type Stages = {
	rank: number?,
	name: string?,
	xp: number?,
	threshold: number?,
	toChallenge: number?,
	challenger: { name: string?, state: string? }?,
	ranks: { { name: string? } }?,
	nextOpens: { string }?,
}
export type Daily = { name: string?, done: boolean?, value: number?, target: number? }

export type Values = {
	Name: Fusion.Value<string?>,
	Avatar: Fusion.Value<string?>,
	-- nil until the first value arrives, so the designer's sample shows until then.
	Coins: Fusion.Value<number?>,
	Stages: Fusion.Value<Stages?>,
	Daily: Fusion.Value<{ Daily }?>,
	-- The card's button swaps the daily challenges for the player's stats.
	StatsOpen: Fusion.Value<boolean>,
	-- Each stats row's figure, by the row's name (BestScore, ScoreRank...).
	Stats: Fusion.Value<{ [string]: string }>,
	-- The red dots, by the name of the button they sit on.
	Dots: Fusion.Value<{ [string]: boolean }>,
	-- No run is going on; the HUD is only for the lobby and results.
	Idle: Fusion.Value<boolean>,
	PhotoMode: Fusion.Value<boolean>,
	-- An open window brings its own rail, so this one steps aside.
	MenuOpen: Fusion.Value<boolean>,
	Shown: Fusion.Computed<boolean>,
	-- How full the rank bar is; nil before the first snapshot.
	RankShare: Fusion.Computed<number?>,
}

local Values = {}

-- The stage after this one, if there is one.
function Values.following(stages: Stages): { name: string? }?
	return if stages.ranks ~= nil then stages.ranks[(tonumber(stages.rank) or 0) + 1] else nil
end

-- A challenger is waiting to be beaten (not still being practised).
function Values.challengeReady(stages: Stages): boolean
	local challenger = stages.challenger

	return challenger ~= nil and challenger.state ~= "PRACTICE"
end

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	local idle = scope:Value(true)
	local photoMode = scope:Value(false)
	local menuOpen = scope:Value(false)
	local stages = scope:Value(nil :: Stages?)

	return {
		Name = scope:Value(nil :: string?),
		Avatar = scope:Value(nil :: string?),
		Coins = scope:Value(nil :: number?),
		Stages = stages,
		Daily = scope:Value(nil :: { Daily }?),
		StatsOpen = scope:Value(false),
		Stats = scope:Value({} :: { [string]: string }),
		Dots = scope:Value({} :: { [string]: boolean }),
		Idle = idle,
		PhotoMode = photoMode,
		MenuOpen = menuOpen,
		Shown = scope:Computed(function(use): boolean
			return use(idle) and not use(photoMode) and not use(menuOpen)
		end),
		RankShare = scope:Computed(function(use): number?
			local current = use(stages)

			if current == nil then
				return nil
			end

			local threshold = tonumber(current.threshold)

			return if threshold ~= nil then math.clamp((tonumber(current.xp) or 0) / math.max(threshold, 1), 0, 1) else 1
		end),
	}
end

return Values
