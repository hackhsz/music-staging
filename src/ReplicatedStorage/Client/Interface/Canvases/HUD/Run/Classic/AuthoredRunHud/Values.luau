--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

type Scope = Fusion.Scope<typeof(Fusion)>

export type Values = {
	Idle: Fusion.Value<boolean>,
	Photo: Fusion.Value<boolean>,
	PadActive: Fusion.Value<boolean>,
	HighwayActive: Fusion.Value<boolean>,
	-- nil keeps the authored text until the first song.
	SongTitle: Fusion.Value<string?>,
	SongArtist: Fusion.Value<string?>,
	SongDifficulty: Fusion.Value<string?>,
	-- The counted score, which ticks up to the server's; nil keeps the authored text.
	Score: Fusion.Value<number?>,
	Combo: Fusion.Value<number?>,
	ComboShown: Fusion.Value<boolean>,
	Judgement: Fusion.Value<string>,
	Timing: Fusion.Value<string>,
	JudgementShown: Fusion.Value<boolean>,
	NewRecord: Fusion.Value<boolean>,
	Multiplier: Fusion.Value<number>,
	ShieldReady: Fusion.Value<boolean>,
	-- The highway and the pad show the song bar in place of the run column's progress.
	SongBarShown: Fusion.Computed<boolean>,
	RunShown: Fusion.Computed<boolean>,
	FrameShown: Fusion.Computed<boolean>,
	ProgressShown: Fusion.Computed<boolean>,
	-- The run frame's panels give way to the pad's top block.
	PanelsShown: Fusion.Computed<boolean>,
	ScoreText: Fusion.Computed<string?>,
	ComboText: Fusion.Computed<string?>,
	SongTitleText: Fusion.Computed<string?>,
	SongDifficultyText: Fusion.Computed<string?>,
	MultiplierText: Fusion.Computed<string>,
	MultiplierShown: Fusion.Computed<boolean>,
}

local Values = {}

function Values.comma(value: number): string
	local out = tostring(math.floor(value))
	local count

	repeat
		out, count = string.gsub(out, "^(-?%d+)(%d%d%d)", "%1,%2")
	until count == 0

	return out
end

-- hasPad: whether the place has the pad's top block for the panels to give way to.
function Values.new(scope: Scope, hasPad: boolean): Values
	local idle = scope:Value(true)
	local photo = scope:Value(false)
	local padActive = scope:Value(false)
	local highwayActive = scope:Value(false)
	local songTitle = scope:Value(nil :: string?)
	local songDifficulty = scope:Value(nil :: string?)
	local score = scope:Value(nil :: number?)
	local combo = scope:Value(nil :: number?)
	local multiplier = scope:Value(1)
	local songBarShown = scope:Computed(function(use)
		return use(highwayActive) or use(padActive)
	end)

	local function upper(source: Fusion.Value<string?>): Fusion.Computed<string?>
		return scope:Computed(function(use): string?
			local text = use(source)

			return if text ~= nil then string.upper(text) else nil
		end)
	end

	return {
		Idle = idle,
		Photo = photo,
		PadActive = padActive,
		HighwayActive = highwayActive,
		SongTitle = songTitle,
		SongArtist = scope:Value(nil :: string?),
		SongDifficulty = songDifficulty,
		Score = score,
		Combo = combo,
		ComboShown = scope:Value(false),
		Judgement = scope:Value(""),
		Timing = scope:Value(""),
		JudgementShown = scope:Value(false),
		NewRecord = scope:Value(false),
		Multiplier = multiplier,
		ShieldReady = scope:Value(false),
		SongBarShown = songBarShown,
		RunShown = scope:Computed(function(use)
			return not use(idle)
		end),
		FrameShown = scope:Computed(function(use)
			return not use(idle) and not use(photo)
		end),
		ProgressShown = scope:Computed(function(use)
			return not use(idle) and not use(songBarShown)
		end),
		PanelsShown = scope:Computed(function(use)
			return not (hasPad and use(padActive))
		end),
		ScoreText = scope:Computed(function(use): string?
			local current = use(score)

			return if current ~= nil then Values.comma(current) else nil
		end),
		ComboText = scope:Computed(function(use): string?
			local current = use(combo)

			return if current ~= nil then tostring(current) else nil
		end),
		SongTitleText = upper(songTitle),
		SongDifficultyText = upper(songDifficulty),
		MultiplierText = scope:Computed(function(use)
			return "x" .. tostring(use(multiplier))
		end),
		MultiplierShown = scope:Computed(function(use)
			return use(multiplier) > 1
		end),
	}
end

return Values
