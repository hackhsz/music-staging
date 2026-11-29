--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InputStrategy = require(Shared:WaitForChild("Configurations"):WaitForChild("InputStrategy"))

local DeviceMode = {}

function DeviceMode.detect(): any
	return InputStrategy.getModeForCapabilities(
		UserInputService.TouchEnabled,
		UserInputService.KeyboardEnabled,
		UserInputService.GamepadEnabled
	)
end

return DeviceMode
