--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- The tile grid while the pad mirrors the floor, with the label on each button, column by column.
export type Grid = { columns: number, rows: number, labels: { string }? }

type Scope = Fusion.Scope<typeof(Fusion)>

export type Values = {
	Visible: Fusion.Value<boolean>,
	-- nil shows the WASD keys.
	Grid: Fusion.Value<Grid?>,
	-- The CLAP key only shows where claps are charted: the dance pad.
	ClapEnabled: Fusion.Value<boolean>,
	-- The key the player rebound each action to ("up", "down", "left", "right", "clap").
	Letters: Fusion.Value<{ [string]: string }>,
	-- Whether the keys carry their letters, which a touch screen has no use for; nil until the first fit.
	ShowLetters: Fusion.Value<boolean?>,
}

local Values = {}

function Values.new(scope: Scope): Values
	return {
		Visible = scope:Value(false),
		Grid = scope:Value(nil :: Grid?),
		ClapEnabled = scope:Value(false),
		Letters = scope:Value({} :: { [string]: string }),
		ShowLetters = scope:Value(nil :: boolean?),
	}
end

return Values
