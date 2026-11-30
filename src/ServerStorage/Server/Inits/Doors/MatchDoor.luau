--!strict
-- Asking for a play mode, a party or a rematch.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local MatchHarness = require(Server.Harnesses.MatchHarness)

local MatchDoor = {}

function MatchDoor.Start()
	NetworkController.On("RequestMode", function(player: Player, payload: any)
		MatchHarness.Service:setPreferredMode(player, payload.modeId)
	end)

	NetworkController.On("RequestParty", function(player: Player, payload: any)
		MatchHarness.Service:requestParty(player, payload.code)
	end)

	NetworkController.On("RequestRematch", function(player: Player)
		MatchHarness.Service:requestRematch(player)
	end)
end

return MatchDoor
