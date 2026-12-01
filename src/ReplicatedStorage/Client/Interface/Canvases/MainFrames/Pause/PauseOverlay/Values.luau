--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

export type Values = {
	-- The overlay is on screen, including while it plays its close.
	OverlayShown: Fusion.Value<boolean>,
	RunActive: Fusion.Value<boolean>,
	-- The run HUD has its own pause button, so this one stays hidden.
	ButtonReplaced: Fusion.Value<boolean>,
	LeaveShown: Fusion.Value<boolean>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	return {
		OverlayShown = scope:Value(false),
		RunActive = scope:Value(false),
		ButtonReplaced = scope:Value(false),
		LeaveShown = scope:Value(false),
	}
end

return Values
