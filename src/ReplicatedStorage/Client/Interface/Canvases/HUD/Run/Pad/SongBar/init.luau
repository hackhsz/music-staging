--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local PadHud = require(script.Parent.PadHud)
local UiKit = require(Client.Interface.Utils.UiKit)

local peek = Fusion.peek

local ICON_BOP = 0.2
local ICON_BOP_SECONDS = 0.25
local SPLIT_RATE = 6
local SPLIT_MIN = 0.06
local LOSING_TINT = Color3.fromRGB(120, 120, 130)
local RANK_POP = 1.6
local RANK_POP_SECONDS = 0.3
local FEVER_GOLD = UiKit.Colors.Amber
local FEVER_PINK = UiKit.Colors.Fever
local FEVER_PULSE_HZ = 4
local FEVER_GLOW_TRANSPARENCY = 0.35
-- The fever's pulse thickens every outline by up to this many pixels.
local FEVER_STROKE_GROW = 1.5

type Scope = Fusion.Scope<typeof(Fusion)>
type Icon = FusionTemplate.Icon
-- An outline as the art has it, which the fever's pulse hands back.
type StrokeRest = { stroke: UIStroke, color: Color3, thickness: number }

type Fields = {
	scope: Scope,
	values: Values.Values,
	parts: FusionTemplate.Parts?,
	strokeRest: StrokeRest?,
	clockColor: Color3,
	iconOffset: number,
	thinScope: Scope?,
	thinRest: { StrokeRest },
	rankAt: number,
	feverEndsAt: number,
	onPlayerRival: ((boolean) -> ())?,
	thinLines: { PadHud.Lines },
	thinIcons: { { own: Icon, rival: Icon } },
	split: number,
	targetSplit: number,
	lastBeat: number,
	beatAt: number,
	lastFrame: number,
}

-- The highway's top bar, after Friday Night Funkin's: a time bar with the
-- song's clock, and in a 1v1 the tug-of-war bar under it, where the split
-- between the two players' colours follows the score and both faces ride it.
-- On the pad the bar gives way to PadHud's thin time and versus lines, so the
-- screen's top belongs to the combo.
local SongBar = {}
SongBar.__index = SongBar

export type SongBar = typeof(setmetatable({} :: Fields, SongBar))

local function clock(seconds: number): string
	local whole = math.max(math.floor(seconds), 0)

	return string.format("%d:%02d", whole // 60, whole % 60)
end

-- Thumbnails are a web request, so the face fills in when it arrives. With no
-- user behind the name (a bot), the icon shows the name's initial instead.
local function restOf(stroke: UIStroke): StrokeRest
	return { stroke = stroke, color = stroke.Color, thickness = stroke.Thickness }
end

local function restore(rest: StrokeRest)
	rest.stroke.Color = rest.color
	rest.stroke.Thickness = rest.thickness
end

local function showFace(target: Icon, userId: number?, name: string?)
	target.initial.Visible = userId == nil
	target.initial.Text = if name ~= nil then string.upper(string.sub(name, 1, 1)) else ""

	if userId == nil then
		target.userId = nil
		target.image.Image = ""
		return
	end

	if userId == target.userId then
		return
	end

	target.userId = userId

	task.spawn(function()
		local ok, content = pcall(function()
			return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
		end)

		if ok and target.userId == userId then
			target.image.Image = content
		end
	end)
end

-- gui is the Built layer, where the bar is authored as SongBar.
function SongBar.new(gui: ScreenGui?): SongBar
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local parts = FusionTemplate.Bar(scope, UiKit.authored(gui, "SongBar", "Frame"), values)
	local fields: Fields = {
		scope = scope,
		values = values,
		parts = parts,
		strokeRest = if parts ~= nil then restOf(parts.timeStroke) else nil,
		clockColor = if parts ~= nil then parts.timeLabel.TextColor3 else Color3.new(1, 1, 1),
		iconOffset = if parts ~= nil then parts.ownIcon.frame.Size.X.Offset / 2 else 0,
		thinScope = nil,
		thinRest = {},
		rankAt = -math.huge,
		feverEndsAt = 0,
		onPlayerRival = nil,
		thinLines = {},
		thinIcons = {},
		split = 0.5,
		targetSplit = 0.5,
		lastBeat = -1,
		beatAt = -math.huge,
		lastFrame = os.clock(),
	}
	local self = setmetatable(fields, SongBar)

	if parts ~= nil then
		showFace(parts.ownIcon, Players.LocalPlayer.UserId)
	end

	return self
end

function SongBar.setVisible(self: SongBar, visible: boolean)
	self.values.Shown:set(visible)
	self.lastBeat = -1
	self.values.Stats:set(nil)
	self:_setFeverLook(false)
	self.feverEndsAt = 0
end

-- The authored thin lines, one set per PadHud layout.
function SongBar.bindThin(self: SongBar, lines: { PadHud.Lines })
	if self.thinScope ~= nil then
		Fusion.doCleanup(self.thinScope)
	end

	local thinScope = self.scope:innerScope()
	self.thinScope = thinScope
	self.thinLines = lines
	table.clear(self.thinIcons)
	table.clear(self.thinRest)
	FusionTemplate.Thin(thinScope, lines, self.values)

	for _, set in lines do
		if set.timeStroke ~= nil then
			table.insert(self.thinRest, restOf(set.timeStroke))
		end

		local own: Icon = {
			frame = set.ownIcon,
			image = set.ownFace,
			initial = set.ownInitial,
			scale = set.ownScale,
			userId = nil,
		}
		local rival: Icon = {
			frame = set.rivalIcon,
			image = set.rivalFace,
			initial = set.rivalInitial,
			scale = set.rivalScale,
			userId = nil,
		}
		table.insert(self.thinIcons, { own = own, rival = rival })
		showFace(own, Players.LocalPlayer.UserId)
	end
end

-- thin is the pad's look: the authored lines in place of the bar.
function SongBar.setThin(self: SongBar, thin: boolean)
	self.values.Thin:set(thin)
end

-- Pixels from the top of the HUD to the bar's lower edge, and to the clock's.
function SongBar.bottom(self: SongBar): number
	local parts = self.parts

	return if parts ~= nil then parts.root.Position.Y.Offset + parts.root.Size.Y.Offset else 0
end

function SongBar.clockBottom(self: SongBar): number
	local parts = self.parts

	return if parts ~= nil then parts.root.Position.Y.Offset + parts.time.Size.Y.Offset else 0
end

-- The server's own numbers for the run so far: accuracy 0..1 and its rank.
function SongBar.setStats(self: SongBar, accuracy: number, rank: string, misses: number)
	local was = peek(self.values.Stats)

	if was == nil or was.rank ~= rank then
		self.rankAt = os.clock()
	end

	self.values.Stats:set({ accuracy = accuracy, rank = rank, misses = misses })
end

-- fever is the server's snapshot; the bar burns until its time runs out.
function SongBar.setFever(self: SongBar, fever: any)
	local active = type(fever) == "table" and fever.active == true

	if not active then
		self.feverEndsAt = 0
		self:_setFeverLook(false)
		return
	end

	self.feverEndsAt = os.clock() + (tonumber(fever.remainingSeconds) or 0)
	self:_setFeverLook(true)
end

-- The fever's pulse moves the outlines and the clock's colour, so they are put back here.
function SongBar._setFeverLook(self: SongBar, active: boolean)
	if peek(self.values.Fever) == active then
		return
	end

	self.values.Fever:set(active)

	if self.parts ~= nil then
		self.parts.timeLabel.TextColor3 = self.clockColor
	end

	if self.strokeRest ~= nil then
		restore(self.strokeRest)
	end

	for _, rest in self.thinRest do
		restore(rest)
	end
end

function SongBar._pulseFever(self: SongBar, now: number)
	local remaining = self.feverEndsAt - now

	if remaining <= 0 then
		self:_setFeverLook(false)
		return false
	end

	local parts = self.parts
	local wave = 0.5 + 0.5 * math.sin(now * FEVER_PULSE_HZ * 2 * math.pi)
	local strokeColor = FEVER_PINK:Lerp(FEVER_GOLD, wave)
	local grow = FEVER_STROKE_GROW * wave

	if parts ~= nil and self.strokeRest ~= nil then
		parts.feverGlow.BackgroundTransparency = FEVER_GLOW_TRANSPARENCY + (1 - FEVER_GLOW_TRANSPARENCY) * 0.6 * wave
		parts.feverGlow.BackgroundColor3 = FEVER_GOLD:Lerp(FEVER_PINK, wave)
		parts.timeStroke.Color = strokeColor
		parts.timeStroke.Thickness = self.strokeRest.thickness + grow
		parts.timeLabel.TextColor3 = self.clockColor:Lerp(FEVER_GOLD, wave)
		parts.timeLabel.Text = string.format("FEVER!  %d", math.ceil(remaining))
	end

	for _, rest in self.thinRest do
		rest.stroke.Color = strokeColor
		rest.stroke.Thickness = rest.thickness + grow
	end

	return true
end

-- rivalName nil means no rival: the tug-of-war bar hides. On the pad only a
-- real player (one with a userId) gets the meter; the solo bot leaves the life bar.
function SongBar.setVersus(self: SongBar, ownScore: number, rivalScore: number, rivalName: string?, rivalUserId: number?)
	local values = self.values
	local playerRival = rivalName ~= nil and rivalUserId ~= nil
	local changed = playerRival ~= peek(values.PlayerRival)
	values.RivalName:set(rivalName)
	values.PlayerRival:set(playerRival)

	if changed and self.onPlayerRival ~= nil then
		self.onPlayerRival(playerRival)
	end

	if rivalName == nil then
		return
	end

	if self.parts ~= nil then
		showFace(self.parts.rivalIcon, rivalUserId, rivalName)
	end

	for _, icons in self.thinIcons do
		showFace(icons.rival, rivalUserId, rivalName)
	end

	local total = ownScore + rivalScore
	local rivalShare = if total > 0 then rivalScore / total else 0.5
	self.targetSplit = math.clamp(rivalShare, SPLIT_MIN, 1 - SPLIT_MIN)
end

local function tintIcons(own: Icon, rival: Icon, split: number, bop: number)
	local winning = split < 0.5
	own.scale.Scale = bop
	rival.scale.Scale = bop
	own.image.ImageColor3 = if winning or split == 0.5 then Color3.new(1, 1, 1) else LOSING_TINT
	rival.image.ImageColor3 = if winning then LOSING_TINT else Color3.new(1, 1, 1)
end

local function placeIcons(own: Icon, rival: Icon, split: number, bop: number, ownOffset: number, rivalOffset: number)
	own.frame.Position = UDim2.new(split, ownOffset, 0.5, 0)
	rival.frame.Position = UDim2.new(split, rivalOffset, 0.5, 0)
	tintIcons(own, rival, split, bop)
end

-- Called every frame of a run with the song clock and the beat (fractional).
function SongBar.update(self: SongBar, elapsed: number, duration: number?, beat: number)
	local parts = self.parts
	local now = os.clock()
	local dt = math.clamp(now - self.lastFrame, 0, 0.1)
	self.lastFrame = now

	local progress = if duration ~= nil and duration > 0 then math.clamp(elapsed / duration, 0, 1) else 0
	local fever = self:_pulseFever(now)
	local whole = math.floor(beat)

	if whole ~= self.lastBeat and beat >= 0 then
		self.lastBeat = whole
		self.beatAt = now
	end

	local bop = 1 + ICON_BOP * (1 - math.clamp((now - self.beatAt) / ICON_BOP_SECONDS, 0, 1)) ^ 2

	if parts ~= nil then
		local sinceRank = math.clamp((now - self.rankAt) / RANK_POP_SECONDS, 0, 1)
		parts.timeFill.Size = UDim2.fromScale(progress, 1)
		parts.head.Position = UDim2.fromScale(progress, 0.5)
		parts.rankScale.Scale = 1 + (RANK_POP - 1) * (1 - sinceRank) ^ 3
		parts.headScale.Scale = bop

		if not fever then
			local total = if duration ~= nil then " / " .. clock(duration) else ""
			parts.timeLabel.Text = clock(elapsed) .. total
		end
	end

	for _, lines in self.thinLines do
		lines.timeFill.Size = UDim2.fromScale(progress, 1)
		lines.head.Position = UDim2.fromScale(progress, 0.5)
		lines.headScale.Scale = bop

		if lines.elapsed ~= nil then
			lines.elapsed.Text = clock(elapsed)
		end

		if lines.total ~= nil then
			lines.total.Text = if duration ~= nil then clock(duration) else ""
		end
	end

	if peek(self.values.RivalName) == nil then
		return
	end

	self.split += (self.targetSplit - self.split) * (1 - math.exp(-SPLIT_RATE * dt))

	if parts ~= nil then
		parts.rivalFill.Size = UDim2.fromScale(self.split, 1)
		placeIcons(parts.ownIcon, parts.rivalIcon, self.split, bop, self.iconOffset, -self.iconOffset)
	end

	-- The authored icons sit at the meter's ends, where the layout put them.
	for index, lines in self.thinLines do
		lines.rivalFill.Size = UDim2.fromScale(self.split, 1)

		local icons = self.thinIcons[index]

		if icons ~= nil then
			tintIcons(icons.own, icons.rival, self.split, bop)
		end
	end
end

function SongBar.Destroy(self: SongBar)
	Fusion.doCleanup(self.scope)
end

return SongBar
