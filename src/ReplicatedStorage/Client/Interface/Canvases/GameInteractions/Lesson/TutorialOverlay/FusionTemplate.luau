--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local Children = Fusion.Children
local OnEvent = Fusion.OnEvent
local Colors = UiKit.Colors

-- Off a run the card sits up top, clear of the lobby's bottom hints.
local CARD_TOP = 0.13
local DEMO_GRID = 3
local TEXT_LABELS = { "Step", "Title", "Body", "Hint" }
local PIP_COLORS: { [string]: Color3 } = {
	landed = Colors.Green,
	missed = Colors.Red,
	pending = Colors.Track,
}

export type Props = {
	OnSkip: () -> (),
	OnAction: () -> (),
	OnTap: () -> (),
}

export type Nodes = {
	card: GuiObject?,
	-- The ring a lesson puts around the button it points at, authored disabled on the Card.
	highlight: UIStroke?,
	scale: UIScale?,
	hintScale: UIScale?,
	dancer: GuiObject?,
	tapScale: UIScale?,
}

type Scope = Fusion.Scope<typeof(Fusion)>

local function bindCard(scope: Scope, card: GuiObject, values: Values.Values)
	local anchor, position = card.AnchorPoint, card.Position

	scope:Hydrate(card)({
		Visible = values.CardShown,
		AnchorPoint = scope:Computed(function(use)
			return if use(values.Low) == false then Vector2.new(0.5, 0) else anchor
		end),
		Position = scope:Computed(function(use)
			return if use(values.Low) == false then UDim2.fromScale(0.5, CARD_TOP) else position
		end),
	})
end

-- Without the demo, the card's text moves over into its place.
local function bindTexts(scope: Scope, card: GuiObject, demo: GuiObject?, values: Values.Values)
	local step = UiKit.authored(card, "Step", "TextLabel")
	local shift = if step ~= nil and demo ~= nil then step.Position.X.Scale - demo.Position.X.Scale else 0

	for _, name in TEXT_LABELS do
		local label = UiKit.authored(card, name, "TextLabel")

		if label == nil then
			continue
		end

		local home = label.Position

		scope:Hydrate(label)({
			Position = scope:Computed(function(use)
				return if use(values.DemoKind) ~= nil then home else home - UDim2.fromScale(shift, 0)
			end),
		})
	end
end

local function bindHint(scope: Scope, hint: TextLabel?, values: Values.Values)
	Bind.text(scope, hint, values.Hint)
	Bind.authored(scope, hint, "TextColor3", values.HintColor)
end

local function bindAction(scope: Scope, action: TextButton?, values: Values.Values, onAction: () -> ())
	if action == nil then
		return
	end

	Button.bindSounds(action)
	scope:Hydrate(action)({
		Visible = scope:Computed(function(use)
			return use(values.ActionText) ~= nil
		end),
		[OnEvent("Activated")] = onAction,
	})

	-- The button's art is a child, so its words sit in a Label above it.
	Bind.text(scope, UiKit.child(action, "Label", "TextLabel") or action, values.ActionText)
end

local function bindTries(scope: Scope, tries: GuiObject?, values: Values.Values)
	local pip = UiKit.authored(tries, "Pip", "GuiObject")

	if tries == nil or pip == nil then
		return
	end

	scope:Hydrate(pip)({ Visible = false })

	local pips = scope:ForPairs(values.Tries, function(_use, inner, index: number, result: string)
		return index, inner:Hydrate(pip:Clone())({
			Name = tostring(index),
			LayoutOrder = index,
			BackgroundColor3 = PIP_COLORS[result] or Colors.Track,
			Visible = true,
		})
	end)

	scope:Hydrate(tries)({
		Visible = scope:Computed(function(use)
			return #use(values.Tries) > 0
		end),
		[Children] = pips,
	})
end

local function bindDemo(scope: Scope, demo: GuiObject?, values: Values.Values)
	if demo == nil then
		return
	end

	scope:Hydrate(demo)({
		Visible = scope:Computed(function(use)
			return use(values.DemoKind) ~= nil
		end),
	})
	Bind.text(scope, UiKit.authored(demo, "Label", "TextLabel"), values.DemoLabel)

	for y = 1, DEMO_GRID do
		for x = 1, DEMO_GRID do
			local tile = UiKit.authored(demo, ("Tile%d%d"):format(x, y), "GuiObject")
			local index = (y - 1) * DEMO_GRID + x

			Bind.authored(scope, tile, "BackgroundColor3", values.DemoTileColors[index])
			Bind.authored(scope, tile, "BackgroundTransparency", values.DemoTileFades[index])
		end
	end
end

local function bindTapPad(scope: Scope, tapPad: GuiObject?, values: Values.Values, onTap: () -> ()): UIScale?
	local tap = UiKit.authored(tapPad, "Tap", "TextButton")

	if tapPad == nil or tap == nil then
		return nil
	end

	local idle = tap.BackgroundColor3

	scope:Hydrate(tapPad)({ Visible = values.TapPadShown })
	scope:Hydrate(tap)({
		BackgroundColor3 = scope:Computed(function(use)
			local counting = use(values.TapCounting)

			return if counting == nil then idle elseif counting then Colors.Track else Colors.Yellow
		end),
		[OnEvent("Activated")] = onTap,
	})
	Bind.text(scope, UiKit.authored(tapPad, "Count", "TextLabel"), values.TapCount)

	return UiKit.scaleOf(tap, "Pop")
end

-- Binds the Lesson layer: the Card (texts, tries, demo, skip and action) and the TapPad.
-- The pops, the dancer's moves and the highlight ring are animated by the screen.
return function(scope: Scope, gui: ScreenGui?, values: Values.Values, props: Props): Nodes
	local card = UiKit.authored(gui, "Card", "GuiObject")
	local demo = UiKit.authored(card, "Demo", "GuiObject")
	local hint = UiKit.authored(card, "Hint", "TextLabel")
	local skip = UiKit.authored(card, "Skip", "GuiButton")

	if gui ~= nil then
		local layer = gui
		local enabled = scope:Computed(function(use)
			return not (use(values.Paused) or use(values.Covered))
		end)

		-- The layer belongs to the loader, so it is driven rather than hydrated into this scope.
		scope:Observer(enabled):onBind(function()
			layer.Enabled = Fusion.peek(enabled)
		end)
	end

	if card ~= nil then
		bindCard(scope, card, values)
		bindTexts(scope, card, demo, values)
		Bind.text(scope, UiKit.authored(card, "Step", "TextLabel"), values.Step)
		Bind.text(scope, UiKit.authored(card, "Title", "TextLabel"), values.Title)
		Bind.text(scope, UiKit.authored(card, "Body", "TextLabel"), values.Body)
	end

	bindHint(scope, hint, values)
	bindAction(scope, UiKit.authored(card, "Action", "TextButton"), values, props.OnAction)
	bindTries(scope, UiKit.authored(card, "Tries", "GuiObject"), values)
	bindDemo(scope, demo, values)

	if skip ~= nil then
		Button.bindSounds(skip)
		scope:Hydrate(skip)({
			Visible = values.SkipShown,
			[OnEvent("Activated")] = props.OnSkip,
		})
	end

	return {
		card = card,
		highlight = UiKit.authored(card, "TutorialHighlight", "UIStroke"),
		scale = if card ~= nil then UiKit.scaleOf(card, "Pop") else nil,
		hintScale = if hint ~= nil then UiKit.scaleOf(hint, "Pop") else nil,
		dancer = UiKit.authored(demo, "Dancer", "GuiObject"),
		tapScale = bindTapPad(scope, UiKit.authored(gui, "TapPad", "GuiObject"), values, props.OnTap),
	}
end
