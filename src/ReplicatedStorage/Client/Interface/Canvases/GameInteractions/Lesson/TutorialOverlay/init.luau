--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local TickClock = require(Shared.Utility.TickClock)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local UiKit = require(Client.Interface.Utils.UiKit)

local Colors = UiKit.Colors
local POP_SECONDS = 0.25
local HIGHLIGHT_THICKNESS = 4
local HIGHLIGHT_PULSE_SECONDS = 0.6
local TAP_POP = 1.15
local CALLOUT_POP = 1.15
local CALLOUT_POP_SECONDS = 0.2
-- The floor's own colours for each kind of step, so the demo matches the pad.
local KIND_COLORS: { [string]: Color3 } = {
	tap = Colors.Pink,
	shape = Colors.Cyan,
	hold = Colors.Purple,
	clap = Colors.Yellow,
	danger = Colors.Red,
}
local DEMO_BEAT_SECONDS = 0.55
local DEMO_GRID = 3
local DEMO_HOME = Vector2.new(2, 2)

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	demoToken: number,
	highlightScope: Scope?,
	onAction: (() -> ())?,
	Skipped: Signal.Signal<>,
	Tapped: Signal.Signal<>,
}

-- The first-join cards: a lesson drill's card with a looping demo of its move and a pip
-- per try, the timing check's tap pad, a card with one action (PLAY), and the tips, which
-- can ring a lobby button. Drawing only; OnboardingController drives it.
local TutorialOverlay = {}
TutorialOverlay.__index = TutorialOverlay

export type TutorialOverlay = typeof(setmetatable({} :: Fields, TutorialOverlay))

export type Card = {
	title: string,
	text: string,
	hint: string?,
	progress: string?,
	demo: string?,
	action: string?,
	onAction: (() -> ())?,
	skippable: boolean?,
	low: boolean?,
	tries: { total: number, landed: { [number]: boolean } }?,
}

-- gui is the Lesson layer, holding the authored Card and TapPad.
function TutorialOverlay.new(gui: ScreenGui?): TutorialOverlay
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields = {
		scope = scope,
		values = values,
		demoToken = 0,
		highlightScope = nil,
		onAction = nil,
		Skipped = Signal.new(),
		Tapped = Signal.new(),
	}
	local self = setmetatable(fields :: any, TutorialOverlay) :: TutorialOverlay

	self.nodes = FusionTemplate(scope, gui, values, {
		OnSkip = function()
			self.Skipped:Fire()
		end,
		OnAction = function()
			if self.onAction ~= nil then
				self.onAction()
			end
		end,
		OnTap = function()
			self.Tapped:Fire()
		end,
	})

	return self
end

function TutorialOverlay.bindSkip(self: TutorialOverlay, callback: () -> ())
	self.Skipped:Connect(callback)
end

function TutorialOverlay.bindTap(self: TutorialOverlay, callback: () -> ())
	self.Tapped:Connect(callback)
end

local function pop(scale: UIScale?, from: number, info: TweenInfo)
	if scale == nil then
		return
	end

	scale.Scale = from
	TweenService:Create(scale, info, { Scale = 1 }):Play()
end

function TutorialOverlay.show(self: TutorialOverlay, card: Card)
	local values = self.values
	local changed = not Fusion.peek(values.CardShown) or Fusion.peek(values.Title) ~= card.title

	values.Title:set(card.title)
	values.Body:set(card.text)
	values.Hint:set(card.hint or "")
	values.HintColor:set(nil)
	values.Step:set(card.progress or "")
	values.SkipShown:set(card.skippable ~= false)
	values.ActionText:set(card.action)
	values.Low:set(card.low == true)
	self.onAction = card.onAction
	self:_playDemo(card.demo)
	self:setTries(if card.tries ~= nil then card.tries.total else 0, if card.tries ~= nil then card.tries.landed else {})
	values.CardShown:set(true)

	if changed then
		pop(self.nodes.scale, 0.85, TweenInfo.new(POP_SECONDS, Enum.EasingStyle.Back))
	end
end

-- One pip per try of a drill: green landed, red missed, dim still to come.
function TutorialOverlay.setTries(self: TutorialOverlay, total: number, landed: { [number]: boolean })
	local tries = table.create(total)

	for index = 1, total do
		local result = landed[index]
		tries[index] = if result == true then "landed" elseif result == false then "missed" else "pending"
	end

	self.values.Tries:set(tries)
end

function TutorialOverlay.stopDemo(self: TutorialOverlay)
	if Fusion.peek(self.values.DemoKind) ~= nil then
		self:_playDemo(nil)
	end
end

-- The call-out after each try, in the hint's place: green for a hit, red for a miss.
function TutorialOverlay.setHint(self: TutorialOverlay, text: string, good: boolean)
	self.values.Hint:set(text)
	self.values.HintColor:set(if good then Colors.Green else Colors.Red)
	pop(self.nodes.hintScale, CALLOUT_POP, TweenInfo.new(CALLOUT_POP_SECONDS, Enum.EasingStyle.Back))
end

function TutorialOverlay.hide(self: TutorialOverlay)
	self.values.CardShown:set(false)
	self.onAction = nil
	self:_playDemo(nil)
	self:showTapPad(false)
	self:highlight(nil)
end

-- The pause menu and the lobby windows cover the card's spot, so it steps aside
-- until they close.
function TutorialOverlay.setPaused(self: TutorialOverlay, paused: boolean)
	self.values.Paused:set(paused)
end

function TutorialOverlay.setCovered(self: TutorialOverlay, covered: boolean)
	self.values.Covered:set(covered)
end

function TutorialOverlay.isShowing(self: TutorialOverlay): boolean
	return self.nodes.card ~= nil and Fusion.peek(self.values.CardShown)
end

function TutorialOverlay.showTapPad(self: TutorialOverlay, visible: boolean)
	self.values.TapPadShown:set(visible)
end

function TutorialOverlay.setTapCount(self: TutorialOverlay, text: string)
	self.values.TapCount:set(text)
end

-- The tap pad swells on each beat it asks for.
function TutorialOverlay.pulseTap(self: TutorialOverlay, counting: boolean)
	self.values.TapCounting:set(counting)
	pop(self.nodes.tapScale, TAP_POP, TweenInfo.new(0.2))
end

-- Rings one button in yellow; nil takes the ring off.
function TutorialOverlay.highlight(self: TutorialOverlay, target: GuiObject?)
	if self.highlightScope ~= nil then
		Fusion.doCleanup(self.highlightScope)
		self.highlightScope = nil
	end

	if target == nil then
		return
	end

	local scope = self.scope:innerScope()
	local stroke = scope:New("UIStroke")({
		Name = "TutorialHighlight",
		Thickness = HIGHLIGHT_THICKNESS,
		StrokeSizingMode = Enum.StrokeSizingMode.FixedSize,
		BorderStrokePosition = Enum.BorderStrokePosition.Outer,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
		BorderOffset = UDim.new(0, 0),
		Color = Colors.Yellow,
		Transparency = 0,
		ZIndex = 1,
		Enabled = true,
		Parent = target,
	})
	local pulse = TweenService:Create(
		stroke,
		TweenInfo.new(HIGHLIGHT_PULSE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = 0.8 }
	)

	table.insert(scope, function()
		pulse:Cancel()
	end)
	pulse:Play()
	self.highlightScope = scope
end

function TutorialOverlay._moveDancer(self: TutorialOverlay, x: number, y: number, seconds: number)
	local dancer = self.nodes.dancer

	if dancer == nil then
		return
	end

	local cell = 1 / DEMO_GRID
	local goal = UDim2.fromScale((x - 0.5) * cell, (y - 0.5) * cell)

	if seconds <= 0 then
		dancer.Position = goal
	else
		TweenService:Create(dancer, TweenInfo.new(seconds, Enum.EasingStyle.Quad), { Position = goal }):Play()
	end
end

-- One pass of a move on the mini floor: the target lights and counts down, the
-- dot dances it, and the label says what happened. Loops until the card changes.
function TutorialOverlay._demoPass(self: TutorialOverlay, kind: string, token: number)
	local values = self.values
	local beat = DEMO_BEAT_SECONDS
	local color = KIND_COLORS[kind] or Colors.Pink
	local home = DEMO_HOME
	local target = Vector2.new(2, 1)
	local other = Vector2.new(3, 1)

	local function alive(): boolean
		return self.demoToken == token
	end

	local function tile(at: Vector2): number
		return (at.Y - 1) * DEMO_GRID + at.X
	end

	local function paint(at: Vector2, tint: Color3)
		values.DemoTileColors[tile(at)]:set(tint)
	end

	for index, tileColor in values.DemoTileColors do
		tileColor:set(Colors.Track)
		values.DemoTileFades[index]:set(0)
	end

	self:_moveDancer(home.X, home.Y, 0)
	values.DemoLabel:set("")

	if kind == "clap" then
		target = home
	elseif kind == "danger" then
		paint(home, Colors.Red)
	end

	paint(target, color)

	if kind == "shape" then
		paint(other, color)
	end

	for count = 3, 1, -1 do
		values.DemoLabel:set(if kind == "danger" and count == 1 then "MOVE!" else tostring(count))
		TickClock.Wait(beat)

		if not alive() then
			return
		end

		if count == 2 and kind ~= "clap" then
			self:_moveDancer(target.X, target.Y, beat * 0.9)
		end
	end

	if kind == "clap" then
		values.DemoLabel:set("CLAP!")
	elseif kind == "danger" then
		values.DemoLabel:set("DODGED!")
		paint(home, Colors.Track)
	elseif kind == "hold" then
		for left = 3, 1, -1 do
			values.DemoLabel:set("STAY " .. left)
			values.DemoTileFades[tile(target)]:set((3 - left) / 3)
			TickClock.Wait(beat)

			if not alive() then
				return
			end
		end

		values.DemoTileFades[tile(target)]:set(0)
		values.DemoLabel:set("PERFECT!")
	else
		values.DemoLabel:set("PERFECT!")
	end

	TickClock.Wait(beat * 2)
end

function TutorialOverlay._playDemo(self: TutorialOverlay, kind: string?)
	self.demoToken += 1
	self.values.DemoKind:set(kind)

	if kind == nil then
		return
	end

	local token = self.demoToken

	task.spawn(function()
		while self.demoToken == token do
			self:_demoPass(kind, token)
		end
	end)
end

function TutorialOverlay.Destroy(self: TutorialOverlay)
	self.demoToken += 1
	self:highlight(nil)
	self.Skipped:Destroy()
	self.Tapped:Destroy()
	Fusion.doCleanup(self.scope)
end

return TutorialOverlay
