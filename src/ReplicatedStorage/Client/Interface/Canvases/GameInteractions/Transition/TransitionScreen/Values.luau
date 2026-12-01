--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

export type Values = {
	-- nil keeps the designer's caption.
	Caption: Fusion.Value<string?>,
	Shown: Fusion.Value<boolean>,
	-- Which floor tile is lit, 0 for none.
	LitTile: Fusion.Value<number>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	return {
		Caption = scope:Value(nil :: string?),
		Shown = scope:Value(false),
		LitTile = scope:Value(0),
	}
end

return Values
