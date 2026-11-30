--!strict
-- A part tagged BandSwitch turns its parent's Active attribute on and off when a
-- player walks onto it; the music rings on the island (Client/Inits/BandRings) spin
-- and pulse while it is on.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local TAG = "BandSwitch"
local ACTIVE = "Active"
local DEBOUNCE_SECONDS = 1

local BandSwitch = {}

local function bind(switch: Instance)
	local target = switch.Parent

	if not switch:IsA("BasePart") or target == nil then
		return
	end

	target:SetAttribute(ACTIVE, false)

	local cooling = false

	switch.Touched:Connect(function(otherPart: BasePart)
		local character = otherPart.Parent
		local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil

		if cooling or humanoid == nil or humanoid.Health <= 0 or Players:GetPlayerFromCharacter(character) == nil then
			return
		end

		cooling = true
		target:SetAttribute(ACTIVE, not target:GetAttribute(ACTIVE))
		task.delay(DEBOUNCE_SECONDS, function()
			cooling = false
		end)
	end)
end

function BandSwitch.Start()
	for _, switch in CollectionService:GetTagged(TAG) do
		bind(switch)
	end

	CollectionService:GetInstanceAddedSignal(TAG):Connect(bind)
end

return BandSwitch
