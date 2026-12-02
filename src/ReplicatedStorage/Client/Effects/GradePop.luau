--!strict
-- A pad step's grade, popped in two words at most under the dancer's feet: PERFECT, GREAT EARLY,
-- GOOD LATE, MISS. One emitter a grade, so each keeps its own colour and outline; they ride an
-- attachment at the feet, made on the first pop after each spawn.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local CoreInit = require(Client.Inits.Priority.CoreInit)
local TextStyles = require(Client.Interface.Utils.TextStyles)
local TextParticleEmitter = require(script.Parent.TextParticleEmitter)

local ATTACHMENT_NAME = "GradePop"
local FEET_LIFT = 0.2
local R6_LEG_HEIGHT = 2
local FONT = Font.new("rbxassetid://12187360881", Enum.FontWeight.Bold, Enum.FontStyle.Italic)
local UNTIMED: { [string]: boolean } = { Perfect = true, Miss = true }
-- Quick and small, so a word is read in passing and never covers the next target.
local EMITTER: { [string]: any } = {
	Rate = 0,
	Size = 0.9,
	Lifetime = NumberRange.new(0.45, 0.55),
	Speed = NumberRange.new(1.2, 1.6),
	Area = Vector2.new(0.4, 0),
	MaxParticles = 3,
	-- The camera backs off to fit the floor on a tall screen; the player's own grade always draws.
	MaxDistance = math.huge,
	FadeIn = 0.06,
	Depth = 3,
	Rotation = NumberRange.new(-6, 6),
	RotSpeed = NumberRange.new(-10, 10),
	LightInfluence = 0,
	Brightness = 1,
	StrokeThickness = 0.15,
	FontFace = FONT,
}

local GradePop = {}
GradePop.__index = GradePop

type Fields = {
	character: Model?,
	attachment: Attachment?,
	emitters: { [string]: any },
	connection: any,
}

export type GradePop = typeof(setmetatable({} :: Fields, GradePop))

function GradePop.new(): GradePop
	local self = setmetatable({
		character = nil,
		attachment = nil,
		emitters = {},
		connection = nil,
	} :: Fields, GradePop)

	self.connection = CoreInit.ObserveCharacter(function(character)
		self:_clear()
		self.character = character
	end)

	return self
end

-- The grade, then EARLY or LATE when the step missed Perfect's timing.
function GradePop.textFor(grade: string, deltaMs: number?, note: string?): string
	local word = string.upper(grade)

	if UNTIMED[grade] then
		return word
	end

	if note == "stood_early" or (deltaMs ~= nil and deltaMs < 0) then
		return word .. " EARLY"
	end

	if deltaMs ~= nil and deltaMs > 0 then
		return word .. " LATE"
	end

	return word
end

function GradePop.show(self: GradePop, grade: string, deltaMs: number?, note: string?)
	local emitter = self:_emitter(grade)

	if emitter ~= nil then
		emitter:Emit(1, GradePop.textFor(grade, deltaMs, note))
	end
end

function GradePop._attachment(self: GradePop): Attachment?
	local attachment = self.attachment

	if attachment ~= nil and attachment.Parent ~= nil then
		return attachment
	end

	local character = self.character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil

	if root == nil or not root:IsA("BasePart") then
		return nil
	end

	local legs = if humanoid == nil
		then 0
		elseif humanoid.RigType == Enum.HumanoidRigType.R6 then R6_LEG_HEIGHT
		else humanoid.HipHeight

	attachment = Instance.new("Attachment")
	attachment.Name = ATTACHMENT_NAME
	attachment.Position = Vector3.new(0, FEET_LIFT - legs - root.Size.Y / 2, 0)
	attachment.Parent = root
	self.attachment = attachment

	return attachment
end

function GradePop._emitter(self: GradePop, grade: string): any
	local attachment = self:_attachment()

	if attachment == nil then
		return nil
	end

	local emitter = self.emitters[grade]

	if emitter ~= nil then
		return emitter
	end

	local style = TextStyles.Grades[grade] or TextStyles.Grades.Good
	local options = table.clone(EMITTER)
	options.Color = style.bottom
	options.StrokeColor = style.stroke
	options.Parent = attachment

	emitter = TextParticleEmitter.new(options)
	self.emitters[grade] = emitter

	return emitter
end

function GradePop._clear(self: GradePop)
	for _, emitter in self.emitters do
		emitter:Destroy()
	end

	table.clear(self.emitters)

	if self.attachment ~= nil then
		self.attachment:Destroy()
		self.attachment = nil
	end
end

function GradePop.destroy(self: GradePop)
	self:_clear()
	self.character = nil

	if self.connection ~= nil then
		self.connection:Disconnect()
		self.connection = nil
	end
end

return GradePop
