--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local AbilityCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("AbilityCatalog"))

export type Values = {
	-- "all" or an ability group's id.
	Group: Fusion.Value<string>,
	Loadout: Fusion.Value<{ string }>,
	-- The slot the next pick fills.
	Selected: Fusion.Value<number>,
	-- The ability the detail side describes; nil until one is.
	Described: Fusion.Value<string?>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	return {
		Group = scope:Value("all"),
		Loadout = scope:Value(table.clone(AbilityCatalog.DefaultLoadout)),
		Selected = scope:Value(1),
		Described = scope:Value(nil :: string?),
	}
end

return Values
