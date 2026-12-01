--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Moods = require(script.Parent.Moods)

local DEFAULT_COLOR = Color3.fromRGB(240, 60, 80)

export type Look = { name: string, color: Color3? }

type Scope = Fusion.Scope<typeof(Fusion)>

export type Values = {
	-- nil while there is no rival, which hides the card.
	Rival: Fusion.Value<Look?>,
	-- nil until the first update after a new rival, avatar or reaction, which keeps the authored look.
	Mood: Fusion.Value<Moods.Mood?>,
	-- The rival's own colour, or the default red.
	Color: Fusion.Computed<Color3>,
}

local Values = {}

function Values.new(scope: Scope): Values
	local rival = scope:Value(nil :: Look?)

	return {
		Rival = rival,
		Mood = scope:Value(nil :: Moods.Mood?),
		Color = scope:Computed(function(use): Color3
			local look = use(rival)

			return if look ~= nil and look.color ~= nil then look.color else DEFAULT_COLOR
		end),
	}
end

return Values
