--!strict
-- A model or folder tagged LoopAnimation plays its Animation child on its
-- AnimationController on a loop, on this client, while its RootPart is near the camera
-- and on screen; out of view the track holds still where it is.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CullingOptimizer = require(Shared.Utility.CullingOptimizer)

local TAG = "LoopAnimation"
local NEAR_DISTANCE = 300
local MARGIN = 25
local CHECKS_PER_SECOND = 4
local CHILD_WAIT_SECONDS = 10

local LoopAnimations = {}

local optimizer = CullingOptimizer.new(CHECKS_PER_SECOND)
local tracked: { [Instance]: { state: any, track: AnimationTrack } } = {}

local function track(holder: Instance)
	if tracked[holder] ~= nil then
		return
	end

	-- A tagged holder can replicate before its children do.
	local controller = holder:WaitForChild("AnimationController", CHILD_WAIT_SECONDS)
	local animator = if controller ~= nil then controller:WaitForChild("Animator", CHILD_WAIT_SECONDS) else nil
	local animation = holder:WaitForChild("Animation", CHILD_WAIT_SECONDS)
	local root = holder:WaitForChild("RootPart", CHILD_WAIT_SECONDS)

	if tracked[holder] ~= nil or holder.Parent == nil then
		return
	end

	if animator == nil or not animator:IsA("Animator") or animation == nil or not animation:IsA("Animation") or root == nil or not root:IsA("BasePart") then
		warn(`[DanceDanceStep] LoopAnimation {holder:GetFullName()} needs an AnimationController with an Animator, an Animation and a RootPart`)
		return
	end

	local loop = (animator :: Animator):LoadAnimation(animation :: Animation)
	loop.Looped = true
	loop:Play()

	local state = optimizer
		:CreateCullerState(root :: BasePart, NEAR_DISTANCE)
		:SetDebounceMargin(MARGIN)
		:SetViewRadius((root :: BasePart).Size.Magnitude)
		:Connect(function()
			loop:AdjustSpeed(1)
		end, function()
			loop:AdjustSpeed(0)
		end)

	tracked[holder] = { state = state, track = loop }
	state:Update(true)
end

local function untrack(holder: Instance)
	local entry = tracked[holder]

	if entry == nil then
		return
	end

	tracked[holder] = nil
	entry.track:Stop()
	entry.state:Destroy()
end

function LoopAnimations.Start()
	for _, holder in CollectionService:GetTagged(TAG) do
		task.spawn(track, holder)
	end

	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(holder: Instance)
		task.spawn(track, holder)
	end)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(untrack)
end

return LoopAnimations
