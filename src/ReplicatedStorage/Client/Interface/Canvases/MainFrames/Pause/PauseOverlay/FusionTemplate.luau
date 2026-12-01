--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local OnEvent = Fusion.OnEvent
local POP_NAME = "Pop"

export type Props = {
	OnToggle: () -> (),
	OnRestart: () -> (),
	OnLeave: () -> (),
	OnSettings: () -> (),
}

export type Nodes = {
	overlay: GuiObject?,
	overlayRest: number,
	cardScale: UIScale?,
	releaseHovers: { () -> () },
}

type Scope = Fusion.Scope<typeof(Fusion)>

-- The key hint after a button's words; empty without a keyboard.
local function hinted(button: GuiButton?, hint: string): string?
	return if button ~= nil and button:IsA("TextButton") then button.Text .. UiKit.keyHint(hint) else nil
end

local function bindButton(scope: Scope, button: GuiButton?, hint: string?, onActivated: () -> (), extra: Fusion.PropertyTable?): (() -> ())?
	if button == nil then
		return nil
	end

	local props: Fusion.PropertyTable = extra or {}
	props[OnEvent("Activated")] = onActivated

	if hint ~= nil and button:IsA("TextButton") then
		props.Text = hinted(button, hint)
	end

	scope:Hydrate(button)(props)

	return Button.bindHover(button)
end

-- Binds the GameHud layer's Pause overlay and PauseButton. The overlay's fade and the card's
-- pop are animated by the screen.
return function(scope: Scope, gui: ScreenGui?, values: Values.Values, props: Props): Nodes
	local overlay = UiKit.authored(gui, "Pause", "GuiObject")
	local card = UiKit.authored(overlay, "Card", "GuiObject")
	local keyHint = UiKit.authored(card, "KeyHint", "TextLabel")
	local pauseButton = UiKit.authored(gui, "PauseButton", "GuiButton")
	local leaveButton = if card ~= nil then card:FindFirstChild("LeaveButton") :: GuiButton? else nil
	local releaseHovers = {}

	Bind.props(scope, overlay, { Visible = values.OverlayShown })
	Bind.props(scope, keyHint, { Text = if keyHint ~= nil then UiKit.keyHint(keyHint.Text) else nil })
	Bind.props(scope, pauseButton, {
		Visible = scope:Computed(function(use)
			return use(values.RunActive) and not use(values.ButtonReplaced)
		end),
		Text = if pauseButton ~= nil and pauseButton:IsA("TextButton") then hinted(pauseButton, " (P)") else nil,
		[OnEvent("Activated")] = props.OnToggle,
	})

	for _, release in {
		bindButton(scope, UiKit.authored(card, "ResumeButton", "GuiButton"), " (P)", props.OnToggle),
		bindButton(scope, UiKit.authored(card, "RestartButton", "GuiButton"), " (R)", props.OnRestart),
		bindButton(scope, UiKit.authored(card, "SettingsButton", "GuiButton"), " (O)", props.OnSettings),
		bindButton(scope, leaveButton, nil, props.OnLeave, { Visible = values.LeaveShown }),
	} do
		table.insert(releaseHovers, release)
	end

	return {
		overlay = overlay,
		overlayRest = if overlay ~= nil then overlay.BackgroundTransparency else 1,
		cardScale = if card ~= nil then UiKit.scaleOf(card, POP_NAME) else nil,
		releaseHovers = releaseHovers,
	}
end
