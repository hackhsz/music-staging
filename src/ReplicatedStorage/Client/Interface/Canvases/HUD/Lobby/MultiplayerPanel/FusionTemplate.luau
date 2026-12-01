--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)
local UILoader = require(Client.Interface.UILoader)

-- With the run HUD up, the free gap on the left between the combo burst and the ability cards.
local STAGE_STATUS_ANCHOR = Vector2.new(0, 0)
local STAGE_STATUS_POSITION = UDim2.fromScale(0.015, 0.6)

type Scope = Fusion.Scope<typeof(Fusion)>

export type Props = {
	OnModeToggle: () -> (),
}

-- Binds the match status in the Lobby layer and the solo/duo mode button, which sits in the PLAY
-- menu (the Stages layer) or, without one, in the lobby's Actions.
local function FusionTemplate(scope: Scope, gui: ScreenGui?, values: Values.Values, props: Props)
	local status = UiKit.authored(gui, "Status", "TextLabel")
	local stages = UILoader.Layer("Stages")
	local inMenu = if stages ~= nil then stages:FindFirstChild("ModeButton", true) else nil
	local modeButton = if inMenu ~= nil and inMenu:IsA("GuiButton")
		then inMenu
		else UiKit.authored(gui, "Actions.ModeButton", "GuiButton")

	if status ~= nil then
		local lobbyAnchor, lobbyPosition = status.AnchorPoint, status.Position

		Bind.props(scope, status, {
			Text = scope:Computed(function(use)
				return Values.statusText(use(values.Status))
			end),
			Visible = scope:Computed(function(use)
				return use(values.Wanted) and use(values.InMatch)
			end),
			AnchorPoint = scope:Computed(function(use)
				return if use(values.StageLayout) then STAGE_STATUS_ANCHOR else lobbyAnchor
			end),
			Position = scope:Computed(function(use)
				return if use(values.StageLayout) then STAGE_STATUS_POSITION else lobbyPosition
			end),
		})
	end

	Button.hydrate(scope, modeButton, { OnActivated = props.OnModeToggle })
	Bind.authored(scope, modeButton, "Visible", scope:Computed(function(use): boolean?
		local wanted, covered = use(values.ModeWanted), use(values.Covered)

		return if covered then false elseif wanted == nil then nil else wanted
	end))
	Bind.text(scope, UiKit.authored(modeButton, "ModeLabel", "TextLabel"), values.ModeText)
end

return FusionTemplate
