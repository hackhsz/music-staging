--!strict
-- The island's spark pad: a player who walks over the part named Sparks gets its
-- sparks on a foot, lit only while they move. One TickClock job checks everyone who
-- has them, and a tracker ends with its character.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signals = require(Server.Network.Signals).Server
local TickClock = require(Shared.Utility.TickClock)

local ATTACHMENT_NAME = "AttachedSparks"
local DEBOUNCE_SECONDS = 5
local MOVE_CHECK_SECONDS = 0.1
local MOVE_THRESHOLD = 0.5
local FOOT_OFFSET = Vector3.new(0, -0.5, 1)
local ROOT_OFFSET = Vector3.new(0, -3, 2)
local FEET = { "RightFoot", "LeftFoot", "Right Leg", "Left Leg" }

type Tracker = { character: Model, root: BasePart, emitter: ParticleEmitter, lastPosition: Vector3 }

local SparksAttach = {}

local trackers: { [Player]: Tracker } = {}
local debounce: { [Player]: boolean } = {}
local job: any = nil

local function findSparksPart(): BasePart?
	for _, descendant in Workspace:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name == "Sparks" and descendant:FindFirstChildWhichIsA("ParticleEmitter") then
			return descendant
		end
	end

	return nil
end

local function stopTracking(player: Player)
	trackers[player] = nil

	if next(trackers) == nil and job ~= nil then
		TickClock.Cancel(job)
		job = nil
	end
end

local function checkMovement()
	for player, tracker in trackers do
		if tracker.emitter.Parent == nil or tracker.character.Parent == nil or tracker.root.Parent == nil then
			stopTracking(player)
			continue
		end

		local position = tracker.root.Position
		tracker.emitter.Enabled = (position - tracker.lastPosition).Magnitude >= MOVE_THRESHOLD
		tracker.lastPosition = position
	end
end

local function footOf(character: Model): BasePart?
	for _, name in FEET do
		local part = character:FindFirstChild(name)

		if part ~= nil and part:IsA("BasePart") then
			return part
		end
	end

	return nil
end

local function onTouched(template: ParticleEmitter, otherPart: BasePart)
	local character = otherPart.Parent

	if character == nil or not character:IsA("Model") then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local player = Players:GetPlayerFromCharacter(character)
	local root = character:FindFirstChild("HumanoidRootPart")

	if humanoid == nil or humanoid.Health <= 0 or player == nil or root == nil or not root:IsA("BasePart") then
		return
	end

	if debounce[player] then
		return
	end

	debounce[player] = true
	task.delay(DEBOUNCE_SECONDS, function()
		debounce[player] = nil
	end)

	-- The sparks hang off a foot when there is one, so that is where an earlier pair
	-- is looked for; looking on the root let every touch add another emitter.
	local foot = footOf(character)
	local host: BasePart = foot or root

	if host:FindFirstChild(ATTACHMENT_NAME) ~= nil then
		return
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = ATTACHMENT_NAME
	attachment.Position = if foot ~= nil then FOOT_OFFSET else ROOT_OFFSET
	attachment.Parent = host

	local emitter = template:Clone()
	emitter.Name = "SparksEmitter"
	emitter.Enabled = false
	emitter.Parent = attachment

	trackers[player] = { character = character, root = root, emitter = emitter, lastPosition = root.Position }

	if job == nil then
		job = TickClock.Every(MOVE_CHECK_SECONDS, checkMovement)
	end
end

function SparksAttach.Start()
	local sparksPart = findSparksPart()

	if sparksPart == nil then
		warn("[DanceDanceStep] SparksAttach: no part named Sparks with a ParticleEmitter in Workspace")
		return
	end

	local template = sparksPart:FindFirstChild("Sparks")

	if template == nil or not template:IsA("ParticleEmitter") then
		warn("[DanceDanceStep] SparksAttach: the Sparks part has no ParticleEmitter named Sparks")
		return
	end

	sparksPart.Touched:Connect(function(otherPart: BasePart)
		onTouched(template, otherPart)
	end)

	Signals:On("Player.Character.OnCharacterRemoving", function(player: Player)
		stopTracking(player)
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		stopTracking(player)
		debounce[player] = nil
	end)
end

return SparksAttach
