--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- A nil value keeps what the designer authored.
export type Values = {
	Shown: Fusion.Value<boolean>,
	Title: Fusion.Value<string?>,
	Color: Fusion.Value<Color3?>,
	Detail: Fusion.Value<string?>,
	Count: Fusion.Value<string?>,
	-- The strip's top and height in pixels from the top of the HUD.
	Top: Fusion.Value<number?>,
	Height: Fusion.Value<number?>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	return {
		Shown = scope:Value(false),
		Title = scope:Value(nil :: string?),
		Color = scope:Value(nil :: Color3?),
		Detail = scope:Value(nil :: string?),
		Count = scope:Value(nil :: string?),
		Top = scope:Value(nil :: number?),
		Height = scope:Value(nil :: number?),
	}
end

return Values
