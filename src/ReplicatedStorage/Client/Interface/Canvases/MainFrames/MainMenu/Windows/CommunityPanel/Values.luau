--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

export type Social = { id: string, rewardText: string, claimed: boolean }
export type Gift = { ready: boolean, rewardText: string, stateText: string }

-- nil until the controller sends them, so the designer's words show first.
export type Values = {
	Socials: Fusion.Value<{ [string]: Social }?>,
	GroupPerks: Fusion.Value<string?>,
	Gift: Fusion.Value<Gift?>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	return {
		Socials = scope:Value(nil :: { [string]: Social }?),
		GroupPerks = scope:Value(nil :: string?),
		Gift = scope:Value(nil :: Gift?),
	}
end

return Values
