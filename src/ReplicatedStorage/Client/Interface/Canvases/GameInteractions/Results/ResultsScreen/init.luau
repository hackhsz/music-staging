--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local Stepper = require(Shared.Utility.Stepper)
local TickClock = require(Shared.Utility.TickClock)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local Format = require(Client.Interface.Utils.Format)
local UiKit = require(Client.Interface.Utils.UiKit)

local POP_NAME = "Pop"
local SLASH_IN_SECONDS = 0.5
local SLASH_FROM = UDim2.fromScale(-0.6, 0)
local SLASH_TILT = -8
local BANNER_DELAY = 0.25
local COUNT_DELAY = 0.3
local COUNT_SECONDS = 1.1
local RANK_DELAY = 1.0
local RANK_FROM_SCALE = 3
local RANK_SPIN = -30
local RANK_SECONDS = 0.45
local STATS_DELAY = 1.15
local XP_DELAY = 1.3
local XP_FILL_SECONDS = 0.9
local XP_REFILL_SECONDS = 0.5
local GAINS_DELAY = 1.2
-- A tap this soon after the song ends is the player still dancing, not a skip.
local SKIP_GUARD_SECONDS = 0.4
local BUTTONS_DELAY = 1.35
local BUTTON_STAGGER = 0.08
local BUTTON_RISE = 0.25
local POP_SECONDS = 0.35
-- After the reveal: the rank sways and the way on breathes, so the screen never sits dead.
local RANK_SWAY_DEGREES = 4
local RANK_SWAY_SPEED = 1.6
local NEXT_PULSE = 0.04
local NEXT_PULSE_SPEED = 3
local CLOSE_SECONDS = 0.3

export type Summary = Values.Summary

type Scope = Fusion.Scope<typeof(Fusion)>
type RevealStep = { run: () -> (), done: boolean }
type Later = (number, () -> ()) -> ()

type Fields = {
	scope: Scope,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	-- Where each moving piece rests, read once at construction.
	homes: { [GuiObject]: UDim2 },
	tilts: { [GuiObject]: number },
	counter: NumberValue,
	counterTween: Tween?,
	revealSteps: { RevealStep }?,
	revealStarted: number,
	finalScore: number,
	showing: boolean,
	photoMode: boolean,
	revealToken: number,
	idle: (() -> ())?,
	nextHovered: boolean,
	RevealDone: Signal.Signal<>,
	BackAsked: Signal.Signal<>,
	Replayed: Signal.Signal<>,
	NextAsked: Signal.Signal<>,
}

-- The run's results: score, rank, grade counts, XP and the ways on, revealed one beat after
-- another. Everything is found by name, and a missing piece is skipped rather than breaking the screen.
local ResultsScreen = {}
ResultsScreen.__index = ResultsScreen

export type ResultsScreen = typeof(setmetatable({} :: Fields, ResultsScreen))

-- The badge's sway and the button's pulse are slow, so 30 Hz draws them smoothly.
local idleClock = Stepper.new(30)

local function tween(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
)
	local info = TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)

	TweenService:Create(instance, info, goal):Play()
end

local function pop(later: Later, gui: GuiObject?, delay: number, from: number?)
	if gui == nil then
		return
	end

	local scale = UiKit.scaleOf(gui, POP_NAME)
	scale.Scale = 0

	later(delay, function()
		scale.Scale = from or 0
		tween(scale, POP_SECONDS, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
end

local function maskOffset(share: number): Vector2
	return Vector2.new(share - 0.5, 0)
end

local function shareOf(progress: Values.RankProgress): number
	if progress.maxed == true then
		return 1
	end

	return math.clamp((tonumber(progress.into) or 0) / math.max(tonumber(progress.need) or 1, 1), 0, 1)
end

function ResultsScreen.new(screen: ScreenGui?): ResultsScreen
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local counter = Instance.new("NumberValue")
	local fields = {
		scope = scope,
		values = values,
		homes = {},
		tilts = {},
		counter = counter,
		counterTween = nil,
		revealSteps = nil,
		revealStarted = 0,
		finalScore = 0,
		showing = false,
		photoMode = false,
		revealToken = 0,
		idle = nil,
		nextHovered = false,
		RevealDone = Signal.new(),
		BackAsked = Signal.new(),
		Replayed = Signal.new(),
		NextAsked = Signal.new(),
	}
	local self = setmetatable(fields :: any, ResultsScreen) :: ResultsScreen
	local nodes = FusionTemplate(scope, screen, values, {
		OnBack = function()
			self.BackAsked:Fire()
		end,
		OnReplay = function()
			self.Replayed:Fire()
		end,
		OnNext = function()
			self.NextAsked:Fire()
		end,
		OnNextHover = function(hovered: boolean)
			self.nextHovered = hovered
		end,
	})

	self.nodes = nodes

	local moving: { GuiObject? } = { nodes.slash, nodes.counts, nodes.rankBadge, nodes.xpFrame }

	for _, gui in moving do
		if gui ~= nil then
			self.homes[gui] = gui.Position
			self.tilts[gui] = gui.Rotation
		end
	end

	for _, button in nodes.buttons do
		self.homes[button] = button.Position
		self.tilts[button] = button.Rotation
	end

	table.insert(scope, counter)
	table.insert(scope, counter.Changed:Connect(function(value: number)
		if nodes.scoreLabel ~= nil then
			nodes.scoreLabel.Text = Format.commas(value)
		end
	end))
	table.insert(scope, UserInputService.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType

		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			self:_skipReveal()
		end
	end))

	return self
end

-- The authored screen scales itself.
function ResultsScreen.applyLayout(_self: ResultsScreen, _isSmall: boolean) end

-- Runs once per results screen, when the reveal ends or the player skips it.
function ResultsScreen.bindRevealDone(self: ResultsScreen, callback: () -> ())
	self.RevealDone:Connect(callback)
end

function ResultsScreen.bindReplay(self: ResultsScreen, callback: () -> ())
	self.Replayed:Connect(callback)
end

function ResultsScreen.bindNext(self: ResultsScreen, callback: () -> ())
	self.NextAsked:Connect(callback)
end

function ResultsScreen.setBackLabel(self: ResultsScreen, text: string)
	self.values.BackLabel:set(text)
end

function ResultsScreen.bindBack(self: ResultsScreen, callback: () -> ())
	self.BackAsked:Connect(callback)
	self.values.BackBound:set(true)
end

function ResultsScreen.hasPhoto(self: ResultsScreen): boolean
	return self.showing
end

function ResultsScreen.hide(self: ResultsScreen)
	local onScreen = Fusion.peek(self.values.OnScreen)

	self.showing = false
	self.photoMode = false
	self.revealToken += 1
	self.revealSteps = nil
	self:_stopIdle()

	for _, release in self.nodes.releases do
		release()
	end

	if onScreen then
		self:_playClose()
	else
		self:_refresh()
	end
end

function ResultsScreen.setPhotoMode(self: ResultsScreen, active: boolean)
	self.photoMode = active
	self:_refresh()
end

function ResultsScreen.show(self: ResultsScreen, summary: Summary)
	local before = summary.rankBefore

	self.values.Summary:set(summary)
	self.values.LevelName:set(if before ~= nil then tostring(before.name) else "")
	self.showing = true
	self.photoMode = false
	self:_refresh()
	self:_reveal(summary)
end

-- Slash, banner, count, stamp, stats, XP, buttons: one beat after another, all
-- cancelled together if the screen closes early.
function ResultsScreen._reveal(self: ResultsScreen, summary: Summary)
	local nodes = self.nodes

	self.revealToken += 1

	local token = self.revealToken
	local steps: { RevealStep } = {}

	self.revealSteps = steps
	self.revealStarted = os.clock()

	local function later(delay: number, step: () -> ())
		local entry: RevealStep = { run = step, done = false }

		table.insert(steps, entry)
		TickClock.Delay(delay, function()
			if self.revealToken == token and self.showing and not entry.done then
				entry.done = true
				step()
			end
		end)
	end

	self:_stopIdle()

	local slash = nodes.slash

	if slash ~= nil then
		slash.Position = self.homes[slash] + SLASH_FROM
		slash.Rotation = self.tilts[slash] + SLASH_TILT
		local rest = { Position = self.homes[slash], Rotation = self.tilts[slash] }

		tween(slash, SLASH_IN_SECONDS, rest, Enum.EasingStyle.Back)
	end

	pop(later, nodes.banner, BANNER_DELAY, 1.4)

	self.counter.Value = 0
	self.finalScore = tonumber(summary.score) or 0
	later(COUNT_DELAY, function()
		local countInfo = TweenInfo.new(COUNT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local count = TweenService:Create(self.counter, countInfo, { Value = self.finalScore })

		self.counterTween = count
		count:Play()
	end)

	local badge = nodes.rankBadge

	if badge ~= nil then
		local scale = UiKit.scaleOf(badge, POP_NAME)
		scale.Scale = 0

		later(RANK_DELAY, function()
			scale.Scale = RANK_FROM_SCALE
			badge.Rotation = self.tilts[badge] + RANK_SPIN
			tween(scale, RANK_SECONDS, { Scale = 1 }, Enum.EasingStyle.Back)
			tween(badge, RANK_SECONDS, { Rotation = self.tilts[badge] }, Enum.EasingStyle.Back)
		end)
	end

	pop(later, nodes.rankTag, RANK_DELAY + 0.1, 2)

	local counts = nodes.counts

	if counts ~= nil then
		counts.Position = self.homes[counts] + UDim2.fromScale(0.5, 0)
		later(STATS_DELAY, function()
			tween(counts, POP_SECONDS, { Position = self.homes[counts] }, Enum.EasingStyle.Back)
		end)
	end

	pop(later, nodes.comboPanel, STATS_DELAY + 0.05)
	pop(later, nodes.accuracyPanel, STATS_DELAY + 0.12)
	pop(later, nodes.gainPanel, GAINS_DELAY)
	self:_fillXp(summary, later)

	-- A rank-up holds the buttons back, so Next can't skip past its card.
	local buttonsDelay = if summary.rankedUp == true then XP_DELAY + XP_FILL_SECONDS else BUTTONS_DELAY

	for index, button in nodes.buttons do
		local home = self.homes[button]

		button.Position = home + UDim2.fromScale(0, BUTTON_RISE)
		later(buttonsDelay + (index - 1) * BUTTON_STAGGER, function()
			tween(button, POP_SECONDS, { Position = home }, Enum.EasingStyle.Back)
		end)
	end

	later(buttonsDelay + 0.4, function()
		self:_startIdle()
	end)

	later(XP_DELAY + XP_FILL_SECONDS, function()
		self.revealSteps = nil
		self.RevealDone:Fire()
	end)
end

function ResultsScreen._skipReveal(self: ResultsScreen)
	local steps = self.revealSteps

	if steps == nil or not self.showing or os.clock() - self.revealStarted < SKIP_GUARD_SECONDS then
		return
	end

	self.revealSteps = nil

	if self.counterTween ~= nil then
		self.counterTween:Cancel()
	end

	for _, entry in steps do
		if not entry.done then
			entry.done = true
			entry.run()
		end
	end

	self.counter.Value = self.finalScore
end

-- The reveal played backwards and quicker; the screen only goes once it has.
function ResultsScreen._playClose(self: ResultsScreen)
	local nodes = self.nodes
	local token = self.revealToken
	local slash, counts = nodes.slash, nodes.counts
	local back, inward = Enum.EasingStyle.Back, Enum.EasingDirection.In

	if slash ~= nil then
		local away = { Position = self.homes[slash] + SLASH_FROM, Rotation = self.tilts[slash] + SLASH_TILT }

		tween(slash, CLOSE_SECONDS, away, back, inward)
	end

	if counts ~= nil then
		tween(counts, CLOSE_SECONDS, { Position = self.homes[counts] + UDim2.fromScale(0.5, 0) }, back, inward)
	end

	local popped: { GuiObject? } = {
		nodes.banner,
		nodes.rankBadge,
		nodes.rankTag,
		nodes.comboPanel,
		nodes.accuracyPanel,
		nodes.gainPanel,
	}

	for _, gui in popped do
		if gui ~= nil then
			tween(UiKit.scaleOf(gui, POP_NAME), CLOSE_SECONDS, { Scale = 0 }, back, inward)
		end
	end

	for _, button in nodes.buttons do
		tween(button, CLOSE_SECONDS, { Position = self.homes[button] + UDim2.fromScale(0, BUTTON_RISE) }, back, inward)
	end

	TickClock.Delay(CLOSE_SECONDS, function()
		if self.revealToken == token then
			self:_refresh()
		end
	end)
end

function ResultsScreen._fillXp(self: ResultsScreen, summary: Summary, later: Later)
	local mask = self.nodes.levelMask
	local before, after = summary.rankBefore, summary.rankAfter

	if mask == nil or before == nil or after == nil then
		return
	end

	local rankedUp = summary.rankedUp == true

	mask.Offset = maskOffset(shareOf(before))
	later(XP_DELAY, function()
		tween(mask, XP_FILL_SECONDS, { Offset = maskOffset(if rankedUp then 1 else shareOf(after)) })
	end)

	if rankedUp then
		later(XP_DELAY + XP_FILL_SECONDS, function()
			self.values.LevelName:set(tostring(after.name))
			mask.Offset = maskOffset(0)
			tween(mask, XP_REFILL_SECONDS, { Offset = maskOffset(shareOf(after)) })
		end)
	end
end

function ResultsScreen._startIdle(self: ResultsScreen)
	local badge, nextButton = self.nodes.rankBadge, self.nodes.nextButton
	local started = os.clock()
	local nextScale = if nextButton ~= nil then UiKit.scaleOf(nextButton, POP_NAME) else nil

	self.idle = idleClock:Add(function()
		local t = os.clock() - started

		if badge ~= nil then
			badge.Rotation = self.tilts[badge] + RANK_SWAY_DEGREES * math.sin(t * RANK_SWAY_SPEED)
		end

		if nextScale ~= nil and not self.nextHovered then
			nextScale.Scale = 1 + NEXT_PULSE * math.sin(t * NEXT_PULSE_SPEED)
		end
	end)
end

function ResultsScreen._stopIdle(self: ResultsScreen)
	if self.idle ~= nil then
		idleClock:Remove(self.idle)
		self.idle = nil
	end
end

function ResultsScreen._refresh(self: ResultsScreen)
	self.values.OnScreen:set(self.showing and not self.photoMode)
end

function ResultsScreen.Destroy(self: ResultsScreen)
	self:_stopIdle()

	for _, signal in { self.RevealDone, self.BackAsked, self.Replayed, self.NextAsked } do
		signal:Destroy()
	end

	Fusion.doCleanup(self.scope)
end

return ResultsScreen
