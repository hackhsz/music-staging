--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

export type Values = {
	-- nil keeps the designer's text.
	Title: Fusion.Value<string?>,
	Detail: Fusion.Value<string?>,
	Shown: Fusion.Value<boolean>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	return {
		Title = scope:Value(nil :: string?),
		Detail = scope:Value(nil :: string?),
		Shown = scope:Value(false),
	}
end

return Values
