--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local FusionTemplate = require(script.FusionTemplate)
local Moods = require(script.Moods)
local Values = require(script.Values)
local AvatarPuppet = require(Client.Interface.Master.AvatarPuppet)
local PadHud = require(Client.Interface.Canvases.HUD.Run.Pad.PadHud)

local peek = Fusion.peek

-- The card and its puppet move at 30 Hz, like the rest of the pad block; every puppet pose
-- re-renders its ViewportFrame.
local UPDATE_INTERVAL = 1 / 30
local FIT_MIN = 0.55
local FIT_GAP = 8
local CAMERA_DISTANCE = 7.6
local CAMERA_LIFT = 0.15
local LOOK_DROP = 0.7
-- How quickly the camera follows the head as the dance moves it, per second.
local FOLLOW_RATE = 6
local REACT_SECONDS = 0.7
local CHEER_SECONDS = 1.4
-- The rival's share of the combined score past which they look ahead or behind.
local LEAD_SHARE = 0.55
local BOP = 0.05
local BOP_SECONDS = 0.25
local NOD_DEGREES = 12
local SHAKE_DEGREES = 16
local SHAKE_HZ = 5
local HOP_STUDS = 0.45
local HOP_HZ = 2.5
local TILT_DEGREES = 9
local BUBBLE_POP = 1.3
local BUBBLE_POP_SECONDS = 0.18
local BUBBLE_SHAKE_DEGREES = 8
local BUBBLE_SHAKE_HZ = 7
local BUBBLE_SHAKE_SECONDS = 0.35

export type Look = Values.Look

type Mood = Moods.Mood
type Scope = Fusion.Scope<typeof(Fusion)>
-- A card, with the rival's puppet in it and where its camera looks.
type Card = {
	nodes: FusionTemplate.Card,
	puppet: AvatarPuppet.AvatarPuppet?,
	aim: Vector3,
	fit: number,
}

type Fields = {
	scope: Scope,
	values: Values.Values,
	cards: { Card },
	share: number,
	moodAt: number,
	reaction: Mood?,
	reactionEnds: number,
	userId: number?,
	lastBeat: number,
	beatAt: number,
	lastFrame: number,
}

-- The rival's avatar in the RivalCard of each pad layout, at the top right of the pad run, dancing
-- along with the rival. It reacts to the rival's own grades and, between them, shows who is ahead:
-- a word bubble, the ring's colour, a nod, shake or hop, and the face itself on a dynamic head.
local RivalPortrait = {}
RivalPortrait.__index = RivalPortrait

export type RivalPortrait = typeof(setmetatable({} :: Fields, RivalPortrait))

-- A posed rig faces -Z, so the camera stands in front of it on that side.
local function aimCamera(card: Card)
	local aim = card.aim

	card.nodes.camera.CFrame =
		CFrame.lookAt(aim + Vector3.new(0, CAMERA_LIFT, -CAMERA_DISTANCE), aim - Vector3.new(0, LOOK_DROP, 0))
end

local function clearAvatar(card: Card)
	if card.puppet ~= nil then
		card.puppet:destroy()
	end

	card.puppet = nil
	card.nodes.headshot.Visible = false
	card.nodes.headshot.Image = ""
end

-- gui is the PadHud layer; without it the portrait draws nothing.
function RivalPortrait.new(gui: ScreenGui?): RivalPortrait
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local cards: { Card } = {}

	for _, layoutName in PadHud.Layouts do
		local layout = if gui ~= nil then gui:FindFirstChild(layoutName) else nil
		local nodes = if layout ~= nil and layout:IsA("GuiObject")
			then FusionTemplate.Card(scope, layout, values)
			else nil

		if nodes ~= nil then
			table.insert(cards, { nodes = nodes, puppet = nil, aim = Vector3.zero, fit = 1 })
		end
	end

	local fields: Fields = {
		scope = scope,
		values = values,
		cards = cards,
		share = 0.5,
		moodAt = 0,
		reaction = nil,
		reactionEnds = 0,
		userId = nil,
		lastBeat = -1,
		beatAt = -math.huge,
		lastFrame = os.clock(),
	}

	return setmetatable(fields, RivalPortrait)
end

function RivalPortrait.isShown(self: RivalPortrait): boolean
	return peek(self.values.Rival) ~= nil
end

-- look nil means no rival, and the card hides. Returns whether the rival changed.
function RivalPortrait.setRival(self: RivalPortrait, look: Look?): boolean
	local current = peek(self.values.Rival)
	local name = if look ~= nil then look.name else nil

	if (current ~= nil) == (look ~= nil) and (if current ~= nil then current.name else nil) == name then
		return false
	end

	self.share = 0.5
	self.reaction = nil
	self.userId = nil
	self.values.Mood:set(nil)
	self.values.Rival:set(if look ~= nil then table.clone(look) else nil)

	for _, card in self.cards do
		clearAvatar(card)
	end

	return true
end

-- source is copied, never moved. With no model, a userId shows the headshot.
function RivalPortrait.setAvatar(self: RivalPortrait, source: Model?, userId: number?)
	self.userId = userId

	for _, card in self.cards do
		clearAvatar(card)

		local puppet = if source ~= nil then AvatarPuppet.new(source, card.nodes.world) else nil

		if puppet ~= nil then
			card.puppet = puppet
			card.aim = puppet.focus
			aimCamera(card)
		end
	end

	-- The face is only set on a mood change, so a new avatar forces one.
	self.values.Mood:set(nil)

	if source == nil and userId ~= nil then
		self:_loadHeadshot(userId)
	end
end

-- Thumbnails are a web request, so the face fills in when it arrives.
function RivalPortrait._loadHeadshot(self: RivalPortrait, userId: number)
	task.spawn(function()
		local ok, content = pcall(function()
			return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
		end)

		if not ok or self.userId ~= userId then
			return
		end

		for _, card in self.cards do
			if card.puppet == nil then
				card.nodes.headshot.Image = content
				card.nodes.headshot.Visible = true
			end
		end
	end)
end

function RivalPortrait.setLead(self: RivalPortrait, ownScore: number, rivalScore: number)
	local total = ownScore + rivalScore

	self.share = if total > 0 then rivalScore / total else 0.5
end

function RivalPortrait._startReaction(self: RivalPortrait, mood: Mood, seconds: number)
	self.reaction = mood
	self.reactionEnds = os.clock() + seconds
	self.values.Mood:set(nil)
end

-- grade is the rival's own; milestone marks a combo worth cheering.
function RivalPortrait.react(self: RivalPortrait, grade: string, milestone: boolean?)
	if milestone then
		self:_startReaction("cheer", CHEER_SECONDS)
		return
	end

	local mood: Mood? = if grade == "Miss"
		then "shocked"
		elseif grade == "Perfect" or grade == "Great" then "happy"
		else nil

	if mood ~= nil and (self.reaction ~= "cheer" or mood == "shocked") then
		self:_startReaction(mood, REACT_SECONDS)
	end
end

-- The player's own milestone: the rival is impressed, unless busy cheering.
function RivalPortrait.impressed(self: RivalPortrait)
	if self.reaction ~= "cheer" then
		self:_startReaction("impressed", CHEER_SECONDS)
	end
end

-- Pixels from originY to the bottom of the card showing, or 0 when hidden.
function RivalPortrait.bottom(self: RivalPortrait, originY: number): number
	if not self:isShown() then
		return 0
	end

	for _, card in self.cards do
		local root = card.nodes.root

		if card.nodes.layout.Visible then
			return root.AbsolutePosition.Y + root.AbsoluteSize.Y - originY
		end
	end

	return 0
end

-- limitY is the lowest absolute pixel row the card may reach: the top of the CLAP key or ability cards.
function RivalPortrait.fit(self: RivalPortrait, limitY: number)
	for _, card in self.cards do
		local root = card.nodes.root
		local height = root.AbsoluteSize.Y / math.max(card.nodes.scale.Scale, 0.01)

		if card.nodes.layout.Visible and height > 0 then
			card.fit = math.clamp((limitY - FIT_GAP - root.AbsolutePosition.Y) / height, FIT_MIN, 1)
		end
	end
end

function RivalPortrait._resting(self: RivalPortrait): Mood
	if self.share >= LEAD_SHARE then
		return "smug"
	elseif self.share <= 1 - LEAD_SHARE then
		return "worried"
	end

	return "idle"
end

function RivalPortrait._setMood(self: RivalPortrait, mood: Mood, now: number)
	if mood == peek(self.values.Mood) then
		return
	end

	self.moodAt = now
	self.values.Mood:set(mood)

	for _, card in self.cards do
		if card.puppet ~= nil then
			card.puppet:setFace(Moods.FaceKeys, Moods.Styles[mood].face)
		end
	end
end

-- The reaction's nod, shake or hop, turned about the head so it stays in frame.
local function pose(mood: Mood, since: number, focus: Vector3): CFrame
	local pitch, yaw, roll, lift = 0, 0, 0, 0
	local fade = math.max(1 - since / REACT_SECONDS, 0)

	if mood == "happy" then
		pitch = math.rad(NOD_DEGREES) * math.sin((1 - fade) * math.pi)
	elseif mood == "shocked" then
		yaw = math.rad(SHAKE_DEGREES) * math.sin(since * SHAKE_HZ * 2 * math.pi) * fade
		pitch = -math.rad(NOD_DEGREES / 2)
	elseif mood == "cheer" then
		lift = HOP_STUDS * math.abs(math.sin(since * HOP_HZ * math.pi))
		roll = math.rad(TILT_DEGREES) * math.sin(since * HOP_HZ * math.pi)
	elseif mood == "smug" then
		roll = math.rad(TILT_DEGREES)
		pitch = -math.rad(NOD_DEGREES / 3)
	elseif mood == "worried" then
		pitch = math.rad(NOD_DEGREES / 2)
	elseif mood == "impressed" then
		pitch = -math.rad(NOD_DEGREES) * math.min(since / BUBBLE_POP_SECONDS, 1)
	end

	return CFrame.new(focus + Vector3.new(0, lift, 0)) * CFrame.Angles(pitch, yaw, roll) * CFrame.new(-focus)
end

-- Called every frame of a run with the fractional song beat.
function RivalPortrait.update(self: RivalPortrait, beat: number)
	local now = os.clock()

	if not self:isShown() or now - self.lastFrame < UPDATE_INTERVAL then
		return
	end

	local dt = math.clamp(now - self.lastFrame, 0, 0.1)

	self.lastFrame = now

	if self.reaction ~= nil and now >= self.reactionEnds then
		self.reaction = nil
	end

	local mood = self.reaction or self:_resting()
	local whole = math.floor(beat)

	self:_setMood(mood, now)

	if whole ~= self.lastBeat and beat >= 0 then
		self.lastBeat = whole
		self.beatAt = now
	end

	local bop = 1 + BOP * (1 - math.clamp((now - self.beatAt) / BOP_SECONDS, 0, 1)) ^ 2
	local since = now - self.moodAt
	local pop = 1 + (BUBBLE_POP - 1) * (1 - math.clamp(since / BUBBLE_POP_SECONDS, 0, 1))
	local shake = math.sin(since * BUBBLE_SHAKE_HZ * 2 * math.pi)
		* BUBBLE_SHAKE_DEGREES
		* math.max(1 - since / BUBBLE_SHAKE_SECONDS, 0)

	for _, card in self.cards do
		local nodes = card.nodes
		local puppet = card.puppet

		nodes.scale.Scale = card.fit * bop
		nodes.bubbleScale.Scale = pop
		nodes.bubble.Rotation = shake

		if puppet == nil or not nodes.layout.Visible then
			continue
		end

		-- Only the dance's drift is followed; the reaction's nod and shake stay in view.
		local head = puppet:pose(pose(mood, since, puppet.focus))

		if head ~= nil then
			card.aim = card.aim:Lerp(head, 1 - math.exp(-FOLLOW_RATE * dt))
			aimCamera(card)
		end
	end
end

function RivalPortrait.Destroy(self: RivalPortrait)
	for _, card in self.cards do
		clearAvatar(card)
	end

	Fusion.doCleanup(self.scope)
end

return RivalPortrait
