--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)

local FADE_SECONDS = 0.2
local RISE_PIXELS = 12
-- The authored results fill the bottom with the XP bar and the buttons; the top
-- centre is the clear strip.
local RESULTS_HINT_POSITION = UDim2.fromScale(0.5, 0.17)

type SlotName = "Hint" | "Onboarding" | "RunHint" | "RunOnboarding"
type Pair = { values: Values.Slot, nodes: FusionTemplate.Slot? }

type Fields = {
	scope: Fusion.Scope<typeof(Fusion)>,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	lobbyHintHome: UDim2?,
	isSmall: boolean,
	isTouch: boolean,
	isPhone: boolean,
	runLayout: boolean,
	resultsLayout: boolean,
}

-- The controls hint and the onboarding tip: during a run the labels in the GameHud's
-- RunHint, in the lobby and on the results screen the Lobby layer's bars.
local HintBar = {}
HintBar.__index = HintBar

export type HintBar = typeof(setmetatable({} :: Fields, HintBar))

-- Fades a slot in and lifts it into place, or fades it out and hides it.
local function fade(pair: Pair, show: boolean)
	local slot = pair.nodes

	if slot == nil then
		return
	end

	local label, root = slot.label, slot.root
	local stroke = root:FindFirstChildWhichIsA("UIStroke")
	local info = TweenInfo.new(FADE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local shown = Fusion.peek(pair.values.Shown)

	if show and slot.muted then
		show = false
	end

	if show then
		if not shown then
			label.TextTransparency = 1
			root.BackgroundTransparency = 1
			root.Position = slot.home + UDim2.fromOffset(0, RISE_PIXELS)

			if slot.image ~= nil then
				(root :: ImageLabel).ImageTransparency = 1
			end
		end

		pair.values.Shown:set(true)
		TweenService:Create(label, info, { TextTransparency = 0 }):Play()
		TweenService:Create(root, info, { BackgroundTransparency = slot.background, Position = slot.home }):Play()

		if slot.image ~= nil then
			TweenService:Create(root, info, { ImageTransparency = slot.image }):Play()
		end

		if stroke ~= nil then
			TweenService:Create(stroke, TweenInfo.new(FADE_SECONDS), { Transparency = slot.stroke }):Play()
		end

		return
	end

	if not shown then
		return
	end

	local goal: { [string]: any } = { BackgroundTransparency = 1 }

	if slot.image ~= nil then
		goal.ImageTransparency = 1
	end

	local tween = TweenService:Create(root, TweenInfo.new(FADE_SECONDS), goal)

	tween.Completed:Connect(function(state: Enum.PlaybackState)
		if state == Enum.PlaybackState.Completed then
			pair.values.Shown:set(false)
		end
	end)
	tween:Play()
	TweenService:Create(label, TweenInfo.new(FADE_SECONDS), { TextTransparency = 1 }):Play()

	if stroke ~= nil then
		TweenService:Create(stroke, TweenInfo.new(FADE_SECONDS), { Transparency = 1 }):Play()
	end
end

-- runHint is the GameHud's RunHint; lobby is the Lobby layer.
function HintBar.new(runHint: Instance?, lobby: Instance?): HintBar
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local nodes = FusionTemplate(scope, runHint, lobby, values)
	local fields: Fields = {
		scope = scope,
		values = values,
		nodes = nodes,
		lobbyHintHome = if nodes.Hint ~= nil then nodes.Hint.home else nil,
		isSmall = false,
		isTouch = false,
		isPhone = false,
		runLayout = false,
		resultsLayout = false,
	}

	return setmetatable(fields, HintBar)
end

function HintBar._pair(self: HintBar, name: SlotName): Pair
	return { values = self.values[name], nodes = self.nodes[name] }
end

function HintBar._hintPair(self: HintBar): Pair
	return self:_pair(if self.runLayout and self.nodes.RunHint ~= nil then "RunHint" else "Hint")
end

function HintBar._onboardingPair(self: HintBar): Pair
	return self:_pair(if self.runLayout and self.nodes.RunOnboarding ~= nil then "RunOnboarding" else "Onboarding")
end

-- A phone's screen has no room for either bar beside the pad and its keys, so
-- during a run they stay hidden there.
function HintBar._muted(self: HintBar): boolean
	return self.runLayout and self.isPhone
end

-- Only the lobby hint moves, out of the results' way; the run's labels stay where the
-- designer put them.
function HintBar.applyLayout(self: HintBar, isSmall: boolean, isTouch: boolean, isPhone: boolean?)
	self.isSmall = isSmall
	self.isTouch = isTouch
	self.isPhone = isPhone == true

	if self:_muted() then
		for _, slot in self.values do
			slot.Shown:set(false)
		end
	end

	local hint = self.nodes.Hint

	if hint ~= nil and self.lobbyHintHome ~= nil then
		hint.home = if self.resultsLayout then RESULTS_HINT_POSITION else self.lobbyHintHome
		hint.root.Position = hint.home
	end
end

-- Swapping between the run's labels and the lobby's hides the set going away;
-- the controllers set fresh text for the new one straight after.
function HintBar.setRunLayout(self: HintBar, active: boolean)
	if self.runLayout ~= active then
		self:_hintPair().values.Shown:set(false)
		self:_onboardingPair().values.Shown:set(false)
	end

	self.runLayout = active
	self:applyLayout(self.isSmall, self.isTouch, self.isPhone)
end

function HintBar.setResultsLayout(self: HintBar, active: boolean)
	self.resultsLayout = active
	self:applyLayout(self.isSmall, self.isTouch, self.isPhone)
end

-- rich marks text that carries UiKit.tint colour tags; plain hints stay plain
-- so a song title with an ampersand is not read as markup.
function HintBar.setHint(self: HintBar, text: string?, rich: boolean?)
	local pair = self:_hintPair()
	local show = text ~= nil and text ~= ""

	if show then
		pair.values.Rich:set(rich == true)
		pair.values.Text:set(text)
	end

	fade(pair, show and not self:_muted())
end

-- Sets the text without changing whether the bar is showing.
function HintBar.setControlsHint(self: HintBar, text: string?)
	if text ~= nil and text ~= "" then
		local pair = self:_hintPair()
		pair.values.Rich:set(false)
		pair.values.Text:set(text)
	end
end

function HintBar.showOnboarding(self: HintBar, text: string?)
	local pair = self:_onboardingPair()
	local show = text ~= nil and text ~= ""

	if show then
		pair.values.Text:set(text)
	end

	fade(pair, show and not self:_muted())
end

function HintBar.Destroy(self: HintBar)
	Fusion.doCleanup(self.scope)
end

return HintBar
