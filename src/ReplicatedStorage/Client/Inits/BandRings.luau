--!strict
-- A part tagged BandRing spins and pulses on this client while the nearest Active
-- attribute at or above it is on (BandSwitch flips it), and hides while it is off. Its
-- RingStyle attribute picks the pulse: Glow brightens at the peak, Soft fades toward it.
-- One Stepper serves every ring, only while it is near the camera and on screen.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CullingOptimizer = require(Shared.Utility.CullingOptimizer)
local Stepper = require(Shared.Utility.Stepper)

local TAG = "BandRing"
local ACTIVE = "Active"
local NEAR_DISTANCE = 300
local MARGIN = 25
local CHECKS_PER_SECOND = 4
local MOTION_HZ = 30
local ROTATE_DEGREES_PER_SECOND = 15
-- Every ring shares one period so the two rings of a band pulse together.
local PULSE_PERIOD = 3

type Style = { pulse: number, minTransparency: number, maxTransparency: number, fadeCurve: number?, brightAtPeak: boolean }

local STYLES: { [string]: Style } = {
	Glow = { pulse = 0.3, minTransparency = 0.4, maxTransparency = 1, brightAtPeak = true },
	Soft = { pulse = 0.15, minTransparency = 0.4, maxTransparency = 0.93, fadeCurve = 0.35, brightAtPeak = false },
}

type Tracked = { state: any, step: (number) -> (), switch: Instance, connection: RBXScriptConnection }

local BandRings = {}

local optimizer = CullingOptimizer.new(CHECKS_PER_SECOND)
local mover = Stepper.new(MOTION_HZ)
local tracked: { [Instance]: Tracked } = {}

local function switchFor(ring: Instance): Instance?
	local node: Instance? = ring

	while node ~= nil and node ~= workspace do
		if node:GetAttribute(ACTIVE) ~= nil then
			return node
		end

		node = node.Parent
	end

	return nil
end

local function track(inst: Instance)
	if tracked[inst] ~= nil or not inst:IsA("BasePart") then
		return
	end

	local ring = inst :: BasePart
	local style = STYLES[tostring(ring:GetAttribute("RingStyle"))] or STYLES.Glow
	local switch = switchFor(ring) or ring
	local baseSize = ring.Size

	local function hide()
		ring.Transparency = 1
		ring.Size = baseSize
	end

	local function step(deltaTime: number)
		ring.CFrame *= CFrame.Angles(0, math.rad(ROTATE_DEGREES_PER_SECOND) * deltaTime, 0)

		local phase = math.sin(time() * (2 * math.pi / PULSE_PERIOD)) * 0.5 + 0.5
		local fade = if style.fadeCurve ~= nil then phase ^ style.fadeCurve else phase
		local span = style.maxTransparency - style.minTransparency

		ring.Size = baseSize * (1 + phase * style.pulse)
		ring.Transparency = if style.brightAtPeak then style.maxTransparency - fade * span else style.minTransparency + fade * span
	end

	local state = optimizer
		:CreateCullerState(ring, NEAR_DISTANCE)
		:SetDebounceMargin(MARGIN)
		:SetViewRadius(ring.Size.Magnitude / 2)
		:AddActivationFunction(function(): boolean
			return switch:GetAttribute(ACTIVE) == true
		end)
		:Connect(function()
			mover:Add(step)
		end, function()
			mover:Remove(step)

			if switch:GetAttribute(ACTIVE) ~= true then
				hide()
			end
		end)

	local connection = switch:GetAttributeChangedSignal(ACTIVE):Connect(function()
		state:Update(true)
	end)

	if switch:GetAttribute(ACTIVE) ~= true then
		hide()
	end

	tracked[ring] = { state = state, step = step, switch = switch, connection = connection }
	state:Update(true)
end

local function untrack(inst: Instance)
	local entry = tracked[inst]

	if entry == nil then
		return
	end

	tracked[inst] = nil
	mover:Remove(entry.step)
	entry.connection:Disconnect()
	entry.state:Destroy()
end

function BandRings.Start()
	for _, inst in CollectionService:GetTagged(TAG) do
		track(inst)
	end

	CollectionService:GetInstanceAddedSignal(TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(untrack)
end

return BandRings
