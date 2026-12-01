--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

local DEMO_TILES = 9

-- A nil text, colour or fade keeps what the designer authored.
export type Values = {
	CardShown: Fusion.Value<boolean>,
	-- The card sits where it was authored when low, else up top; nil until the first card.
	Low: Fusion.Value<boolean?>,
	Step: Fusion.Value<string?>,
	Title: Fusion.Value<string?>,
	Body: Fusion.Value<string?>,
	Hint: Fusion.Value<string?>,
	HintColor: Fusion.Value<Color3?>,
	SkipShown: Fusion.Value<boolean>,
	-- The card's one action; nil hides the button.
	ActionText: Fusion.Value<string?>,
	-- One entry per try of a drill: "landed", "missed" or "pending".
	Tries: Fusion.Value<{ string }>,
	DemoKind: Fusion.Value<string?>,
	DemoLabel: Fusion.Value<string?>,
	DemoTileColors: { Fusion.Value<Color3?> },
	DemoTileFades: { Fusion.Value<number?> },
	TapPadShown: Fusion.Value<boolean>,
	TapCount: Fusion.Value<string?>,
	TapCounting: Fusion.Value<boolean?>,
	Paused: Fusion.Value<boolean>,
	Covered: Fusion.Value<boolean>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	local colors, fades = {}, {}

	for index = 1, DEMO_TILES do
		colors[index] = scope:Value(nil :: Color3?)
		fades[index] = scope:Value(nil :: number?)
	end

	return {
		CardShown = scope:Value(false),
		Low = scope:Value(nil :: boolean?),
		Step = scope:Value(nil :: string?),
		Title = scope:Value(nil :: string?),
		Body = scope:Value(nil :: string?),
		Hint = scope:Value(nil :: string?),
		HintColor = scope:Value(nil :: Color3?),
		SkipShown = scope:Value(true),
		ActionText = scope:Value(nil :: string?),
		Tries = scope:Value({} :: { string }),
		DemoKind = scope:Value(nil :: string?),
		DemoLabel = scope:Value(nil :: string?),
		DemoTileColors = colors,
		DemoTileFades = fades,
		TapPadShown = scope:Value(false),
		TapCount = scope:Value(nil :: string?),
		TapCounting = scope:Value(nil :: boolean?),
		Paused = scope:Value(false),
		Covered = scope:Value(false),
	}
end

return Values
