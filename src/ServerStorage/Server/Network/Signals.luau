--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Utility.Signal)
local SignalRegistry = require(Shared.Utility.SignalRegistry)

return {
	Server = SignalRegistry.new({
		Player = {
			-- (player) once per visit, fired by Inits/Priority/CoreInit.
			OnPlayerAdded = Signal.new(),
			OnPlayerRemoving = Signal.new(),

			Character = {
				-- (player, character)
				OnCharacterAdded = Signal.new(),
				OnCharacterRemoving = Signal.new(),
			},
		},
	}),
}
