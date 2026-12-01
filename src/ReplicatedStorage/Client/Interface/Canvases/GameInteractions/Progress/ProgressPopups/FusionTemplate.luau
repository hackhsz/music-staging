--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

export type Nodes = {
	toast: GuiObject?,
}

-- Binds the Progress layer's Toast; its slide is animated by the screen, so Position is not bound.
return function(scope: Fusion.Scope<typeof(Fusion)>, gui: ScreenGui?, values: Values.Values): Nodes
	local toast = UiKit.authored(gui, "Toast", "GuiObject")

	if toast ~= nil then
		scope:Hydrate(toast)({ Visible = values.Shown })
	end

	Bind.text(scope, UiKit.authored(toast, "NameLabel", "TextLabel"), values.Title)
	Bind.text(scope, UiKit.authored(toast, "ProgressLabel", "TextLabel"), values.Detail)

	return { toast = toast }
end
