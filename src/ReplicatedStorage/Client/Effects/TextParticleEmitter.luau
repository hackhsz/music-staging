-- A ParticleEmitter for words, ported from AB Testing Place's Client.Rendering.TextParticleEmitter:
-- text that pops out on its host, rises a little, turns and fades. The words of one emitter
-- share one BillboardGui, parented to and adorned on the host (a BasePart or an Attachment), so
-- they ride it as LockedToPart does. Labels are pooled and moved by TweenService, so no Lua runs
-- per frame per word; Rate is one shared Stepper at 10 Hz, and Rate 0 pops only on Emit.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stepper = require(Shared.Utility.Stepper)

local Spawner = Stepper.new(10)

--  How many word-heights a label is wide: room for a short status name.
local WordWidth = 6

--  A word pops in from this share of its size.
local PopFrom = 0.5

local Defaults = {
	Text = "",
	Color = Color3.new(1, 1, 1),
	StrokeColor = Color3.new(0, 0, 0),
	FontFace = Font.fromEnum(Enum.Font.GothamBlack),
	StrokeThickness = nil, -- a share of the glyphs (a ScaledSize UIStroke); nil uses the plain text stroke
	Size = 0.4, -- studs, one word's height
	Rate = 2, -- words a second; 0 pops only on Emit
	Lifetime = NumberRange.new(0.8, 1.1),
	Speed = NumberRange.new(0.8, 1.3), -- studs a second, upward
	Area = Vector2.new(1.5, 0), -- studs: where words spawn, centred on the host
	MaxParticles = 4,
	MaxDistance = 120,
	FadeIn = 0.12,
	Depth = 1.2, -- studs toward the camera, so a word spawned inside its host draws in front of it
	Rotation = NumberRange.new(-18, 18), -- degrees a word starts at
	RotSpeed = NumberRange.new(-25, 25), -- degrees a second it turns while up
	LightInfluence = 0.6, -- shaded by the world's light, as a ParticleEmitter is
	Brightness = 1.6, -- and lifted so the shading reads as depth rather than as dark
	Enabled = true,
}

export type Options = {
	Text: string?,
	Color: Color3?,
	StrokeColor: Color3?,
	FontFace: Font?,
	StrokeThickness: number?,
	Size: number?,
	Rate: number?,
	Lifetime: NumberRange?,
	Speed: NumberRange?,
	Area: Vector2?,
	MaxParticles: number?,
	MaxDistance: number?,
	FadeIn: number?,
	Depth: number?,
	Rotation: NumberRange?,
	RotSpeed: NumberRange?,
	LightInfluence: number?,
	Brightness: number?,
	Enabled: boolean?,
	Parent: Instance?, -- a BasePart or an Attachment
}

local TextParticleEmitter = {}
TextParticleEmitter.__index = TextParticleEmitter

local function Pick(Range: NumberRange): number
	return Range.Min + (Range.Max - Range.Min) * math.random()
end

function TextParticleEmitter.new(Given: Options?)
	local self = setmetatable({}, TextParticleEmitter)

	local Options = table.clone(Defaults)

	for Key, Value in Given or {} do
		Options[Key] = Value
	end

	self.Options = Options

	--  The first word comes soon, at a different moment for each emitter, so two
	--  on one host do not pop in lockstep.
	self.Credit = 0.6 + math.random() * 0.39
	self.Live = 0
	self.Idle = {}
	self.Labels = {}
	self.Tweens = {}
	self.Destroyed = false

	local Board = Instance.new("BillboardGui")
	Board.Name = "TextParticles"
	Board.StudsOffset = Vector3.new(0, 0, Options.Depth)
	Board.LightInfluence = Options.LightInfluence
	Board.Brightness = Options.Brightness
	Board.MaxDistance = Options.MaxDistance
	Board.ResetOnSpawn = false
	Board.ClipsDescendants = false
	Board.Active = false

	self.Board = Board

	self:SetArea(Options.Area)
	self:SetParent(Options.Parent)
	self:SetEnabled(Options.Enabled)

	return self
end

-- // Where words spawn: Area studs wide and tall, centred on the host. The
-- // board is sized to hold that plus the highest rise.
function TextParticleEmitter:SetArea(Area: Vector2)
	local Options = self.Options

	Options.Area = Area

	self.Rise = Options.Speed.Max * Options.Lifetime.Max
	self.Width = Area.X + Options.Size * WordWidth
	self.Height = Area.Y + self.Rise + Options.Size

	self.Board.Size = UDim2.new(self.Width, 0, self.Height, 0)
	self.Board.StudsOffsetWorldSpace = Vector3.new(0, self.Rise / 2, 0)

	self.LabelSize = UDim2.fromScale(Options.Size * WordWidth / self.Width, Options.Size / self.Height)

	for _, Label in self.Labels do
		Label.Size = self.LabelSize
	end

	return self
end

function TextParticleEmitter:_Label(): TextLabel
	local Label = table.remove(self.Idle)

	if Label ~= nil then
		return Label
	end

	local Options = self.Options

	Label = Instance.new("TextLabel")
	Label.BackgroundTransparency = 1
	Label.AnchorPoint = Vector2.new(0.5, 0.5)
	Label.Size = self.LabelSize
	Label.TextScaled = true
	Label.FontFace = Options.FontFace
	Label.TextStrokeTransparency = 1

	Instance.new("UIScale").Parent = Label

	--  Every property stated: a stroke's defaults draw a different stroke.
	if Options.StrokeThickness ~= nil then
		local Stroke = Instance.new("UIStroke")
		Stroke.Thickness = Options.StrokeThickness
		Stroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
		Stroke.BorderStrokePosition = Enum.BorderStrokePosition.Outer
		Stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		Stroke.LineJoinMode = Enum.LineJoinMode.Round
		Stroke.BorderOffset = UDim.new(0, 0)
		Stroke.Color = Options.StrokeColor
		Stroke.Transparency = 1
		Stroke.ZIndex = 1
		Stroke.Enabled = true
		Stroke.Parent = Label
	end

	Label.Parent = self.Board

	table.insert(self.Labels, Label)

	return Label
end

function TextParticleEmitter:_Play(Tween: Tween): Tween
	self.Tweens[Tween] = true
	Tween:Play()

	return Tween
end

-- // Count words now, whether or not it is enabled -- Text and Color for these
-- // words only, the emitter's own otherwise. Past MaxParticles the rest drop.
function TextParticleEmitter:Emit(Count: number?, Text: string?, Color: Color3?)
	if self.Destroyed then
		return self
	end

	local Options = self.Options
	local Area = Options.Area

	for _ = 1, Count or 1 do
		if self.Live >= Options.MaxParticles then
			break
		end

		self.Live += 1

		local Label = self:_Label()
		local Scale = Label:FindFirstChildOfClass("UIScale")
		local Stroke = Label:FindFirstChildOfClass("UIStroke")
		local Life = Pick(Options.Lifetime)
		local Rise = Pick(Options.Speed) * Life

		--  Anywhere in the area, in the board's scale: x from the centre, y down from the top.
		local X = 0.5 + (math.random() - 0.5) * Area.X / self.Width
		local Y = (Area.Y / 2 + self.Rise + Options.Size / 2 - (math.random() - 0.5) * Area.Y) / self.Height
		local Turn = Pick(Options.Rotation)

		Label.Text = Text or Options.Text
		Label.TextColor3 = Color or Options.Color
		Label.TextTransparency = 1
		Label.Position = UDim2.fromScale(X, Y)
		Label.Rotation = Turn
		Scale.Scale = PopFrom
		Label.Visible = true

		local Shown = if Stroke ~= nil then {TextTransparency = 0} else {TextTransparency = 0, TextStrokeTransparency = 0.3}
		local Gone = if Stroke ~= nil then {TextTransparency = 1} else {TextTransparency = 1, TextStrokeTransparency = 1}
		local OutInfo = TweenInfo.new(Life * 0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, math.max(Life * 0.6 - Options.FadeIn, 0))

		local Tweens = {
			self:_Play(TweenService:Create(Label, TweenInfo.new(Options.FadeIn), Shown)),
			self:_Play(TweenService:Create(Scale, TweenInfo.new(Options.FadeIn * 2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1})),
			self:_Play(TweenService:Create(Label, TweenInfo.new(Life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.fromScale(X, Y - Rise / self.Height),
				Rotation = Turn + Pick(Options.RotSpeed) * Life,
			})),
		}

		local In, Out = Tweens[1], TweenService:Create(Label, OutInfo, Gone)
		local StrokeOut = nil

		self.Tweens[Out] = true
		table.insert(Tweens, Out)

		if Stroke ~= nil then
			Stroke.Transparency = 1
			table.insert(Tweens, self:_Play(TweenService:Create(Stroke, TweenInfo.new(Options.FadeIn), {Transparency = 0})))

			StrokeOut = TweenService:Create(Stroke, OutInfo, {Transparency = 1})
			self.Tweens[StrokeOut] = true
			table.insert(Tweens, StrokeOut)
		end

		--  Played once the fade-in is done: a second tween on the same property
		--  cancels the first the moment it plays, delay or not.
		In.Completed:Once(function(State)
			if State == Enum.PlaybackState.Completed and not self.Destroyed then
				Out:Play()

				if StrokeOut ~= nil then
					StrokeOut:Play()
				end
			end
		end)

		Out.Completed:Once(function()
			for _, Tween in Tweens do
				self.Tweens[Tween] = nil
				Tween:Destroy()
			end

			if self.Destroyed then
				return
			end

			Label.Visible = false
			self.Live -= 1
			table.insert(self.Idle, Label)
		end)
	end

	return self
end

--  The Stepper's call: Rate words a second, owed across its 10 Hz ticks.
function TextParticleEmitter:Step(DeltaTime: number)
	self.Credit += DeltaTime * self.Options.Rate

	if self.Credit >= 1 then
		local Count = math.floor(self.Credit)

		self.Credit -= Count
		self:Emit(Count)
	end
end

-- // Off stops the Rate; the words up finish their rise. Emit still pops.
function TextParticleEmitter:SetEnabled(Enabled: boolean)
	self.Options.Enabled = Enabled == true

	if self.Options.Enabled and not self.Destroyed and self.Options.Rate > 0 then
		Spawner:Add(self)
	else
		Spawner:Remove(self)
	end

	return self
end

function TextParticleEmitter:IsEnabled(): boolean
	return self.Options.Enabled
end

function TextParticleEmitter:SetText(Text: string)
	self.Options.Text = Text

	return self
end

function TextParticleEmitter:SetColor(Color: Color3)
	self.Options.Color = Color

	return self
end

function TextParticleEmitter:SetRate(Rate: number)
	self.Options.Rate = math.max(Rate, 0)

	return self:SetEnabled(self.Options.Enabled)
end

-- // The host words spawn on and ride: a BasePart or an Attachment (nil takes it off).
function TextParticleEmitter:SetParent(Host: Instance?)
	self.Board.Adornee = Host
	self.Board.Parent = Host

	return self
end

function TextParticleEmitter:Destroy()
	if self.Destroyed then
		return
	end

	self.Destroyed = true
	Spawner:Remove(self)

	for Tween in self.Tweens do
		Tween:Cancel()
		Tween:Destroy()
	end

	table.clear(self.Tweens)
	table.clear(self.Idle)
	table.clear(self.Labels)
	self.Board:Destroy()
end

return TextParticleEmitter
