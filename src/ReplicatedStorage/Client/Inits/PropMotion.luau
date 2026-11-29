--!strict
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Utility = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Utility")
local CullingOptimizer = require(Utility:WaitForChild("CullingOptimizer"))
local Stepper = require(Utility:WaitForChild("Stepper"))

-- A part or model tagged PropMotion turns about its own Y axis, or the world's with SpinWorld
-- (SpinSpeed, degrees a second), and bobs (BobHeight studs at BobSpeed radians a second), on this
-- client only, and only while it is near the camera and on screen. One schedule for every prop,
-- in place of a Heartbeat script each.
local TAG = "PropMotion"
local NEAR_DISTANCE = 250
local MARGIN = 25
local CHECKS_PER_SECOND = 4
local MOTION_HZ = 30

type Tracked = { state: any, step: () -> () }

local PropMotion = {}

local optimizer = CullingOptimizer.new(CHECKS_PER_SECOND)
local mover = Stepper.new(MOTION_HZ)
local tracked: { [Instance]: Tracked } = {}

local function number(inst: Instance, name: string): number
	local value = inst:GetAttribute(name)

	return if type(value) == "number" then value else 0
end

local function track(inst: Instance)
	if tracked[inst] ~= nil or not inst:IsA("PVInstance") then
		return
	end

	local prop = inst :: PVInstance
	local base = prop:GetPivot()
	local spin = math.rad(number(prop, "SpinSpeed"))
	local height = number(prop, "BobHeight")
	local speed = number(prop, "BobSpeed")
	local world = prop:GetAttribute("SpinWorld") == true
	local size = if prop:IsA("BasePart") then prop.Size elseif prop:IsA("Model") then prop:GetExtentsSize() else Vector3.one

	-- Driven by the clock, not by steps, so a prop that comes back into view is where it would have been.
	local function step()
		local now = os.clock()
		local bob = Vector3.yAxis * math.sin(now * speed) * height
		local turn = CFrame.Angles(0, now * spin, 0)

		prop:PivotTo(if world then CFrame.new(base.Position + bob) * turn * base.Rotation else CFrame.new(bob) * base * turn)
	end

	local state = optimizer
		:CreateCullerState(prop, NEAR_DISTANCE)
		:SetDebounceMargin(MARGIN)
		:SetViewRadius(size.Magnitude / 2)
		:Connect(function()
			mover:Add(step)
		end, function()
			mover:Remove(step)
		end)

	tracked[inst] = { state = state, step = step }
	state:Update(true)
end

local function untrack(inst: Instance)
	local entry = tracked[inst]

	if entry == nil then
		return
	end

	tracked[inst] = nil
	mover:Remove(entry.step)
	entry.state:Destroy()
end

function PropMotion.Start()
	for _, inst in CollectionService:GetTagged(TAG) do
		track(inst)
	end

	CollectionService:GetInstanceAddedSignal(TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(untrack)
end

return PropMotion
