--!strict
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CullingOptimizer = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Utility"):WaitForChild("CullingOptimizer"))

-- Tag a ParticleEmitter or Beam, or a part or model holding some, with StreamedVFX
-- and it only runs while the player is within NEAR_DISTANCE; it stops again past
-- FAR_DISTANCE. Untagged VFX are never touched.
local TAG = "StreamedVFX"
local NEAR_DISTANCE = 120
local FAR_DISTANCE = 160
local CHECKS_PER_SECOND = 2.5

local FarVFXCuller = {}

local optimizer = CullingOptimizer.new(CHECKS_PER_SECOND)
local tracked: { [Instance]: { state: any, set: (on: boolean) -> () } } = {}

local function collectEmitters(inst: Instance): { Instance }
	if inst:IsA("ParticleEmitter") or inst:IsA("Beam") then
		return { inst }
	end

	local list = {}

	for _, descendant in inst:GetDescendants() do
		if descendant:IsA("ParticleEmitter") or descendant:IsA("Beam") then
			table.insert(list, descendant)
		end
	end

	return list
end

local function anchorPart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end

	local ancestor = inst:FindFirstAncestorWhichIsA("BasePart")

	if ancestor ~= nil then
		return ancestor
	end

	return inst:FindFirstChildWhichIsA("BasePart", true)
end

local function track(inst: Instance)
	if tracked[inst] ~= nil then
		return
	end

	local emitters = collectEmitters(inst)
	local anchor = anchorPart(inst)

	if #emitters == 0 or anchor == nil then
		return
	end

	local authored: { [Instance]: boolean } = {}

	for _, emitter in emitters do
		authored[emitter] = (emitter :: any).Enabled == true
	end

	local function set(on: boolean)
		for _, emitter in emitters do
			if emitter.Parent ~= nil then
				(emitter :: any).Enabled = on and authored[emitter]
			end
		end
	end

	set(false)

	local state = optimizer
		:CreateCullerState(anchor, NEAR_DISTANCE)
		:SetRelatives("Character")
		:SetDebounceMargin(FAR_DISTANCE - NEAR_DISTANCE)
		:Connect(function()
			set(true)
		end, function()
			set(false)
		end)

	state:Update(true)
	tracked[inst] = { state = state, set = set }
end

local function untrack(inst: Instance)
	local entry = tracked[inst]

	if entry == nil then
		return
	end

	tracked[inst] = nil
	entry.state:Destroy()
	entry.set(true)
end

function FarVFXCuller.Start()
	for _, inst in CollectionService:GetTagged(TAG) do
		track(inst)
	end

	CollectionService:GetInstanceAddedSignal(TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(untrack)
end

return FarVFXCuller
