--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stepper = require(Shared.Utility.Stepper)
local Motion = require(script.Parent.Motion)
local Title = require(script.Parent.Title)
local UiKit = require(Client.Interface.Utils.UiKit)

local BEAT_BUMP = 0.06
local BADGE_HOVER = 0.08
local CONTINUE_HOVER = 0.06
local MARQUEE_LOOP_SECONDS = 26
local MARQUEE_WIDTH = 1.2
local SPARKLE_SPIN = 25
-- SELECT's letters bounce in a wave every other beat; the selected row's number
-- shimmers and its lit stars take turns to twinkle; PREVIEW blinks on the beat
-- like a recording light; the A SONG tag wobbles.
local SELECT_BOUNCE = 0.14
local SELECT_WAVE_STEP = 0.08
local NUMBER_SHIMMER = 0.35
local STAR_TWINKLE = 0.35
local PREVIEW_BLINK = 0.55
local TAG_WOBBLE_DEGREES = 4
local PANEL_ROCK_DEGREES = 1.5
local BADGE_ROCK_DEGREES = 5
local BACKDROP_DRIFT = 0.35
-- With the preview playing, the bars are its loudness: the newest level in the
-- middle, older ones rippling out to the sides, measured against a slowly
-- falling peak so quiet and loud songs both fill the box.
local LEVEL_SAMPLE_SECONDS = 1 / 30
local LEVEL_PEAK_DECAY = 0.995
local LEVEL_MIN_PEAK = 40
local LEVEL_ATTACK = 0.6
local LEVEL_RELEASE = 0.18
-- Above 1 the quiet stretches sit low and the hits stand out.
local LEVEL_CONTRAST = 1.7
-- The outer bars reach this much less than the middle, a meter's even shape.
local LEVEL_EDGE_FALLOFF = 0.4
-- A jump in the preview's level this big is a hit: the preview box jolts and
-- two backdrop stars burst. Hits closer together than the gap are one hit.
local KICK_JUMP = 0.22
local KICK_GAP_SECONDS = 0.15
local KICK_SCALE = 1.04
local KICK_SECONDS = 0.22
local SPARKLE_POP = 1.8
local BAR_REST = 0.08
local BAR_KICK = 0.75
local BAR_SNARE = 0.55
local BAR_SHIMMER = 0.1

-- The picker's beat bumps and scrolling marquees, at 60 Hz however fast the screen refreshes.
local motionClock = Stepper.new(60)

export type Parts = {
	continueButton: GuiButton?,
	preview: GuiObject?,
	previewLabel: TextLabel?,
	songTag: GuiObject?,
	backdropGradient: UIGradient?,
	badges: { GuiButton },
	selectLetters: { GuiObject },
	marquees: { GuiObject },
	sparkles: { GuiObject },
	bars: { GuiObject },
	-- The panels that rock slowly, each to its own swing: the song's info, its best and CONTINUE.
	panels: { GuiObject? },
	title: Title.Title,
}

-- The highlighted row's number and stars.
export type Shimmer = { numberGradient: UIGradient?, starScales: { UIScale } }

-- What the loop follows, read on every step.
export type Beat = {
	bpm: number,
	-- The picked chart's badge and its stars; nil with nothing listed.
	picked: number?,
	lit: number,
	row: Shimmer?,
	continueHover: boolean,
	badgeHover: number?,
	-- The launch has the panels, so they stop rocking.
	launching: boolean,
	-- The playing preview's beat on its own grid, nil without one, and its loudness.
	beats: number?,
	loudness: number,
}

type Fields = {
	parts: Parts,
	read: () -> Beat,
	continueScale: UIScale?,
	kickScale: UIScale?,
	badgeScales: { UIScale },
	selectScales: { UIScale },
	step: (() -> ())?,
	openedAt: number,
	lastBeat: number,
	levelPeak: number,
	level: number,
	levels: { number },
	levelAt: number,
	lastKick: number,
	lastLevel: number,
}

-- While open the picker breathes with the highlighted song: CONTINUE and the picked badge bump on
-- its beat, the letters bounce, the backdrop drifts and twinkles, and the bars follow the preview.
local BeatLoop = {}
BeatLoop.__index = BeatLoop

export type BeatLoop = typeof(setmetatable({} :: Fields, BeatLoop))

function BeatLoop.new(parts: Parts, read: () -> Beat): BeatLoop
	local badgeScales = {}
	local selectScales = {}

	for _, badge in parts.badges do
		table.insert(badgeScales, UiKit.scaleOf(badge, "Beat"))
	end

	for _, letter in parts.selectLetters do
		local label = letter:FindFirstChildOfClass("TextLabel")

		if label ~= nil then
			table.insert(selectScales, UiKit.scaleOf(label, "Beat"))
		end
	end

	local fields: Fields = {
		parts = parts,
		read = read,
		continueScale = if parts.continueButton ~= nil then UiKit.scaleOf(parts.continueButton, "Beat") else nil,
		kickScale = if parts.preview ~= nil then UiKit.scaleOf(parts.preview, "Kick") else nil,
		badgeScales = badgeScales,
		selectScales = selectScales,
		step = nil,
		openedAt = 0,
		lastBeat = -1,
		levelPeak = LEVEL_MIN_PEAK,
		level = 0,
		levels = {},
		levelAt = 0,
		lastKick = 0,
		lastLevel = 0,
	}

	return setmetatable(fields, BeatLoop)
end

-- The picker opened: without a preview, the beat counts from here.
function BeatLoop.open(self: BeatLoop)
	self.openedAt = os.clock()
end

function BeatLoop.start(self: BeatLoop)
	if self.step ~= nil then
		return
	end

	self.step = motionClock:Add(function()
		self:_step()
	end)
end

function BeatLoop.stop(self: BeatLoop)
	if self.step ~= nil then
		motionClock:Remove(self.step)
		self.step = nil
	end
end

local function pop(scale: UIScale, from: number, seconds: number)
	scale.Scale = from
	Motion.tween(scale, seconds, { Scale = 1 }, Enum.EasingStyle.Quad)
end

-- The preview's level jumped: its box jolts and two backdrop stars burst.
function BeatLoop._kick(self: BeatLoop)
	local sparkles = self.parts.sparkles

	if self.kickScale ~= nil then
		pop(self.kickScale, KICK_SCALE, KICK_SECONDS)
	end

	for _ = 1, 2 do
		local sparkle: GuiObject? = sparkles[math.random(1, math.max(#sparkles, 1))]

		if sparkle ~= nil then
			pop(UiKit.scaleOf(sparkle, "Pop"), SPARKLE_POP, KICK_SECONDS * 2)
		end
	end
end

-- Once per beat a backdrop star pops in turn, and every few beats a title tile spins.
function BeatLoop._onBeat(self: BeatLoop, beat: number)
	local sparkles = self.parts.sparkles

	if #sparkles > 0 then
		pop(UiKit.scaleOf(sparkles[beat % #sparkles + 1], "Pop"), SPARKLE_POP, KICK_SECONDS * 2)
	end

	self.parts.title:spin(beat)
end

local function shimmer(row: Shimmer?, lit: number, beats: number)
	if row == nil then
		return
	end

	local turn = math.floor(beats) % lit + 1

	if row.numberGradient ~= nil then
		row.numberGradient.Offset = Vector2.new(0, math.sin(os.clock() * 2.2) * NUMBER_SHIMMER)
	end

	for index, scale in row.starScales do
		scale.Scale = if index == turn then 1 + STAR_TWINKLE * math.max(1 - (beats % 1) * 3, 0) else 1
	end
end

local function setHeight(bar: GuiObject, height: number)
	bar.Size = UDim2.new(bar.Size.X.Scale, bar.Size.X.Offset, math.clamp(height, BAR_REST * 0.5, 1), 0)
end

-- Without a preview the bars bounce to the song's BPM: the low bars on the beat, the high ones between.
function BeatLoop._paintBeat(self: BeatLoop, beats: number)
	local bars = self.parts.bars
	local count = #bars
	local kick = (1 - beats % 1) ^ 3
	local snare = (1 - (beats + 0.5) % 1) ^ 3

	for index, bar in bars do
		local along = if count > 1 then (index - 1) / (count - 1) else 0
		local weight = 0.6 + 0.4 * math.abs(math.sin(index * 1.7))
		local shimmering = math.sin(beats * math.pi * 2 + index * 0.9) * BAR_SHIMMER

		setHeight(bar, BAR_REST + (BAR_KICK * kick * (1 - along) + BAR_SNARE * snare * along) * weight + shimmering)
	end
end

function BeatLoop._paintLevels(self: BeatLoop, loudness: number)
	local now = os.clock()

	self.levelPeak = math.max(self.levelPeak * LEVEL_PEAK_DECAY, loudness, LEVEL_MIN_PEAK)

	local target = math.clamp(loudness / self.levelPeak, 0, 1) ^ LEVEL_CONTRAST
	local blend = if target > self.level then LEVEL_ATTACK else LEVEL_RELEASE

	self.level += (target - self.level) * blend

	if target - self.lastLevel >= KICK_JUMP and now - self.lastKick >= KICK_GAP_SECONDS then
		self.lastKick = now
		self:_kick()
	end

	self.lastLevel = target

	local bars = self.parts.bars
	local count = #bars
	local half = math.ceil(count / 2)

	if now - self.levelAt >= LEVEL_SAMPLE_SECONDS then
		self.levelAt = now
		table.insert(self.levels, 1, self.level)

		while #self.levels > half do
			table.remove(self.levels)
		end
	end

	local centre = (count + 1) / 2

	for index, bar in bars do
		local away = math.floor(math.abs(index - centre))
		local level = self.levels[away + 1] or 0
		local weight = 1 - LEVEL_EDGE_FALLOFF * away / math.max(half, 1)

		setHeight(bar, BAR_REST + (1 - BAR_REST) * level * weight)
	end
end

function BeatLoop._step(self: BeatLoop)
	local parts = self.parts
	local now = self.read()
	local elapsed = os.clock() - self.openedAt
	local beats = if now.beats ~= nil then now.beats else elapsed * now.bpm / 60
	local bump = (1 - beats % 1) ^ 3 * BEAT_BUMP

	if self.continueScale ~= nil then
		self.continueScale.Scale = 1 + bump + (if now.continueHover then CONTINUE_HOVER else 0)
	end

	for order, scale in self.badgeScales do
		local picked = if order == now.picked then bump else 0
		local hovered = if order == now.badgeHover then BADGE_HOVER else 0

		scale.Scale = 1 + picked + hovered
	end

	local drift = (elapsed / MARQUEE_LOOP_SECONDS) % 1

	for index, marquee in parts.marquees do
		local x = if index % 2 == 1 then -drift * MARQUEE_WIDTH else (drift - 1) * MARQUEE_WIDTH
		marquee.Position = UDim2.new(x, 0, marquee.Position.Y.Scale, marquee.Position.Y.Offset)
	end

	for index, sparkle in parts.sparkles do
		local twinkle = 0.5 + 0.5 * math.sin(elapsed * 2 + index * 1.3)

		if sparkle:IsA("ImageLabel") then
			sparkle.ImageTransparency = 0.15 + 0.7 * twinkle
		end

		sparkle.Rotation = elapsed * SPARKLE_SPIN * (if index % 2 == 0 then 1 else -1)
	end

	local beat = math.floor(beats)

	if beat ~= self.lastBeat then
		self.lastBeat = beat
		self:_onBeat(beat)
	end

	for index, scale in self.selectScales do
		local phase = (beats / 2 - (index - 1) * SELECT_WAVE_STEP) % 1
		scale.Scale = 1 + SELECT_BOUNCE * math.max(1 - phase * 4, 0) ^ 2
	end

	shimmer(now.row, now.lit, beats)

	if parts.previewLabel ~= nil then
		parts.previewLabel.TextTransparency = PREVIEW_BLINK * math.min((beats % 1) * 2, 1)
	end

	if parts.songTag ~= nil then
		parts.songTag.Rotation = math.sin(os.clock() * 1.8) * TAG_WOBBLE_DEGREES
	end

	parts.title:bounce(beats)

	for order, badge in parts.badges do
		badge.Rotation = if order == now.picked then 0 else math.sin(elapsed * 1.6 + order * 1.9) * BADGE_ROCK_DEGREES
	end

	for index, panel in parts.panels do
		if panel ~= nil and not now.launching then
			panel.Rotation = math.sin(elapsed * (1 + index * 0.25) + index) * PANEL_ROCK_DEGREES
		end
	end

	if parts.backdropGradient ~= nil then
		parts.backdropGradient.Offset = Vector2.new(math.sin(elapsed * 0.4) * BACKDROP_DRIFT, 0)
	end

	if now.beats ~= nil and #parts.bars > 0 then
		self:_paintLevels(now.loudness)
	else
		self:_paintBeat(beats)
	end
end

return BeatLoop
