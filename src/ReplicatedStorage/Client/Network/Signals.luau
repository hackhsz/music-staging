--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Utility.Signal)
local SignalRegistry = require(Shared.Utility.SignalRegistry)

return {
	Client = SignalRegistry.new({
		Character = {
			-- (character) the local player's, fired by Inits/Priority/CoreInit.
			OnCharacterAdded = Signal.new(),
			OnCharacterRemoving = Signal.new(),
		},

		Data = {
			-- (object) the local profile arrived. Fired by Core/LocalDataController.
			OnProfileLoaded = Signal.new(),
			OnProfileReleased = Signal.new(),
		},
	}),
}
