--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

-- A label, the frame that shows and hides it (the label itself, or the authored bar it
-- sits in) and the look it fades back to.
export type Slot = {
	label: TextLabel,
	root: GuiObject,
	home: UDim2,
	background: number,
	stroke: number,
	image: number?,
	muted: boolean,
}

export type Nodes = {
	Hint: Slot?,
	Onboarding: Slot?,
	RunHint: Slot?,
	RunOnboarding: Slot?,
}

type Scope = Fusion.Scope<typeof(Fusion)>

local function bind(scope: Scope, root: GuiObject, label: TextLabel, values: Values.Slot)
	Bind.props(scope, root, { Visible = values.Shown })
	Bind.text(scope, label, values.Text)
	Bind.authored(scope, label, "RichText", values.Rich)
end

local function labelSlot(scope: Scope, label: TextLabel?, values: Values.Slot): Slot?
	if label == nil then
		return nil
	end

	local stroke = label:FindFirstChildWhichIsA("UIStroke")

	bind(scope, label, label, values)

	return {
		label = label,
		root = label,
		home = label.Position,
		background = label.BackgroundTransparency,
		stroke = if stroke ~= nil then stroke.Transparency else 1,
		muted = false,
	}
end

-- An authored bar with its text in a child label.
local function barSlot(scope: Scope, bar: GuiObject?, labelName: string, values: Values.Slot): Slot?
	local label = UiKit.authored(bar, labelName, "TextLabel")

	if bar == nil or label == nil then
		return nil
	end

	bind(scope, bar, label, values)

	return {
		label = label,
		root = bar,
		home = bar.Position,
		background = bar.BackgroundTransparency,
		stroke = 1,
		image = if bar:IsA("ImageLabel") then bar.ImageTransparency else nil,
		-- A designer can switch a bar off in Studio without touching the code.
		muted = bar:GetAttribute("Muted") == true,
	}
end

-- runHint is the GameHud's RunHint, holding the ControlsHint and Onboarding labels; lobby is
-- the Lobby layer, holding the Hint and Onboarding bars. Their fades are animated by the screen.
return function(scope: Scope, runHint: Instance?, lobby: Instance?, values: Values.Values): Nodes
	return {
		Hint = barSlot(scope, UiKit.authored(lobby, "Hint", "GuiObject"), "HintLabel", values.Hint),
		Onboarding = barSlot(scope, UiKit.authored(lobby, "Onboarding", "GuiObject"), "OnboardingLabel", values.Onboarding),
		RunHint = labelSlot(scope, UiKit.authored(runHint, "ControlsHint", "TextLabel"), values.RunHint),
		RunOnboarding = labelSlot(scope, UiKit.authored(runHint, "Onboarding", "TextLabel"), values.RunOnboarding),
	}
end
