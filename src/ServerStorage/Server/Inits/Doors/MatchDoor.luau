--!strict
-- Asking for a play mode, a party or a rematch.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local BackendInit = require(Server.Inits.Backend)

local MatchDoor = {}

function MatchDoor.Start()
	BackendInit.Observe(function(backend: any)
		NetworkController.On("RequestMode", function(player: Player, payload: any)
			backend.Multiplayer:setPreferredMode(player, payload.modeId)
		end)

		NetworkController.On("RequestParty", function(player: Player, payload: any)
			backend.Multiplayer:requestParty(player, payload.code)
		end)

		NetworkController.On("RequestRematch", function(player: Player)
			backend.Multiplayer:requestRematch(player)
		end)
	end)
end

return MatchDoor
