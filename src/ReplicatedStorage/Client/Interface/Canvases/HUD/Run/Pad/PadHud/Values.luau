--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

type Scope = Fusion.Scope<typeof(Fusion)>

export type Values = {
	Title: Fusion.Value<string>,
	Difficulty: Fusion.Value<string>,
	Score: Fusion.Value<string>,
	BlockShown: Fusion.Value<boolean>,
	-- The life bar and the versus meter share a spot; a 1v1 takes it.
	LifeShown: Fusion.Value<boolean>,
	LineShown: Fusion.Value<boolean>,
	ComboShown: Fusion.Value<boolean>,
	-- COMBO, or a milestone while it is called out.
	ComboLabel: Fusion.Value<string>,
	-- nil until the first combo, which keeps the authored number.
	Number: Fusion.Value<number?>,
	Multiplier: Fusion.Value<number>,
	MultiplierShown: Fusion.Value<boolean>,
	ShieldReady: Fusion.Value<boolean>,
	TitleText: Fusion.Computed<string>,
	DifficultyText: Fusion.Computed<string>,
	PillShown: Fusion.Computed<boolean>,
	LifePanelShown: Fusion.Computed<boolean>,
	LineVisible: Fusion.Computed<boolean>,
	NumberText: Fusion.Computed<string?>,
	MultiplierText: Fusion.Computed<string>,
}

local Values = {}

function Values.new(scope: Scope): Values
	local title = scope:Value("")
	local difficulty = scope:Value("")
	local blockShown = scope:Value(false)
	local lifeShown = scope:Value(true)
	local lineShown = scope:Value(false)
	local number = scope:Value(nil :: number?)
	local multiplier = scope:Value(1)

	return {
		Title = title,
		Difficulty = difficulty,
		Score = scope:Value(""),
		BlockShown = blockShown,
		LifeShown = lifeShown,
		LineShown = lineShown,
		ComboShown = scope:Value(false),
		ComboLabel = scope:Value("COMBO"),
		Number = number,
		Multiplier = multiplier,
		MultiplierShown = scope:Value(false),
		ShieldReady = scope:Value(false),
		TitleText = scope:Computed(function(use)
			return string.upper(use(title))
		end),
		DifficultyText = scope:Computed(function(use)
			return string.upper(use(difficulty))
		end),
		PillShown = scope:Computed(function(use)
			return use(difficulty) ~= ""
		end),
		LifePanelShown = scope:Computed(function(use)
			return use(blockShown) and use(lifeShown)
		end),
		LineVisible = scope:Computed(function(use)
			return use(blockShown) and use(lineShown)
		end),
		NumberText = scope:Computed(function(use): string?
			local current = use(number)

			return if current ~= nil then tostring(current) else nil
		end),
		MultiplierText = scope:Computed(function(use)
			return "x" .. tostring(use(multiplier))
		end),
	}
end

return Values
