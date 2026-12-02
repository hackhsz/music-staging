--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

type Scope = Fusion.Scope<typeof(Fusion)>

-- The server's own numbers for the run so far: accuracy 0..1 and its rank.
export type Stats = { accuracy: number, rank: string, misses: number }

export type Values = {
	Shown: Fusion.Value<boolean>,
	-- The pad's look: PadHud's authored lines in place of the bar.
	Thin: Fusion.Value<boolean>,
	-- nil until the run's first numbers.
	Stats: Fusion.Value<Stats?>,
	Fever: Fusion.Value<boolean>,
	-- nil with no rival, which hides the tug-of-war.
	RivalName: Fusion.Value<string?>,
	-- On the pad only a real player gets the meter; the solo bot leaves the life bar.
	PlayerRival: Fusion.Value<boolean>,
	BarShown: Fusion.Computed<boolean>,
	StatsShown: Fusion.Computed<boolean>,
	VersusShown: Fusion.Computed<boolean>,
	ThinTimeShown: Fusion.Computed<boolean>,
	ThinVersusShown: Fusion.Computed<boolean>,
	AccuracyText: Fusion.Computed<string?>,
	MissText: Fusion.Computed<string?>,
	RankText: Fusion.Computed<string?>,
	RivalNameText: Fusion.Computed<string?>,
}

local Values = {}

function Values.new(scope: Scope): Values
	local shown = scope:Value(false)
	local thin = scope:Value(false)
	local stats = scope:Value(nil :: Stats?)
	local rivalName = scope:Value(nil :: string?)
	local playerRival = scope:Value(false)

	local function fromStats(read: (current: Stats) -> string): Fusion.Computed<string?>
		return scope:Computed(function(use): string?
			local current = use(stats)

			return if current ~= nil then read(current) else nil
		end)
	end

	return {
		Shown = shown,
		Thin = thin,
		Stats = stats,
		Fever = scope:Value(false),
		RivalName = rivalName,
		PlayerRival = playerRival,
		BarShown = scope:Computed(function(use)
			return use(shown) and not use(thin)
		end),
		StatsShown = scope:Computed(function(use)
			return use(stats) ~= nil and not use(thin)
		end),
		VersusShown = scope:Computed(function(use)
			return use(rivalName) ~= nil
		end),
		ThinTimeShown = scope:Computed(function(use)
			return use(shown) and use(thin)
		end),
		ThinVersusShown = scope:Computed(function(use)
			return use(shown) and use(thin) and use(playerRival)
		end),
		AccuracyText = fromStats(function(current)
			return string.format("%.1f%%", math.clamp(current.accuracy, 0, 1) * 100)
		end),
		MissText = fromStats(function(current)
			return if current.misses == 1 then "1 MISS" else string.format("%d MISSES", current.misses)
		end),
		RankText = fromStats(function(current)
			return current.rank
		end),
		RivalNameText = scope:Computed(function(use): string?
			local name = use(rivalName)

			return if name ~= nil then string.upper(name) else nil
		end),
	}
end

return Values
