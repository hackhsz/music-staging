--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

type Scope = Fusion.Scope<typeof(Fusion)>

export type Values = {
	-- The lanes show while a highway run is on.
	Shown: Fusion.Value<boolean>,
}

local Values = {}

function Values.new(scope: Scope): Values
	return {
		Shown = scope:Value(false),
	}
end

return Values
