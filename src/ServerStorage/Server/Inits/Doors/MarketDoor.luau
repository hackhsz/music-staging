--!strict
-- The creator market: stalls, listings and buying from one.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local BackendInit = require(Server.Inits.Backend)

local MarketDoor = {}

function MarketDoor.Start()
	BackendInit.Observe(function(backend: any)
		NetworkController.On("ClaimStall", function(player: Player, payload: any)
			backend.Stalls:reply(player, backend.Stalls:claim(player, payload.stallId))
		end)

		NetworkController.On("ReleaseStall", function(player: Player)
			backend.Stalls:reply(player, backend.Stalls:release(player))
		end)

		NetworkController.On("AddListing", function(player: Player, payload: any)
			local ok, reason = backend.Stalls:addListing(player, payload.assetId)

			backend.Stalls:reply(player, ok, reason, payload.assetId)
		end)

		NetworkController.On("RemoveListing", function(player: Player, payload: any)
			local ok, reason = backend.Stalls:removeListing(player, payload.assetId)

			backend.Stalls:reply(player, ok, reason, payload.assetId)
		end)

		NetworkController.On("ListCreations", function(player: Player)
			local creations = backend.Stalls:creationsOf(player)

			if creations == nil then
				backend.Stalls:reply(player, false, "lookup_failed")
				return
			end

			NetworkController.SendTo(player, "CreationsList", { items = creations })
		end)

		NetworkController.On("BuyListing", function(player: Player, payload: any)
			local ok, reason = backend.Stalls:buy(player, payload.assetId)

			if not ok then
				backend.Stalls:reply(player, ok, reason, payload.assetId)
			end
		end)
	end)
end

return MarketDoor
