--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- One bar or label: whether it shows, and its words (nil keeps the designer's).
export type Slot = {
	Shown: Fusion.Value<boolean>,
	Text: Fusion.Value<string?>,
	Rich: Fusion.Value<boolean?>,
}

export type Values = {
	Hint: Slot,
	Onboarding: Slot,
	RunHint: Slot,
	RunOnboarding: Slot,
}

local Values = {}

local function slot(scope: Fusion.Scope<typeof(Fusion)>): Slot
	return {
		Shown = scope:Value(false),
		Text = scope:Value(nil :: string?),
		Rich = scope:Value(nil :: boolean?),
	}
end

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	return {
		Hint = slot(scope),
		Onboarding = slot(scope),
		RunHint = slot(scope),
		RunOnboarding = slot(scope),
	}
end

return Values
