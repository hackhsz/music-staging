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

		Network = {
			-- (player, eventName, reason) an ask whose payload did not match RemoteContract.
			OnRejected = Signal.new(),
		},

		Data = {
			-- (player) a service changed the player's profile outside a request, so the
			-- profile view should follow. Fired by OnboardingService.
			OnProfileChanged = Signal.new(),
		},

		Match = {
			-- (player) the player's match formed, changed or ended. Fired by MultiplayerService.
			OnChanged = Signal.new(),
			-- (players: { Player }) both players asked to play the same song again.
			OnRematch = Signal.new(),
		},

		Shop = {
			-- (player, itemId) a Robux purchase or pass was granted. Fired by PurchaseService.
			OnRobuxGranted = Signal.new(),
		},
	}),
}
