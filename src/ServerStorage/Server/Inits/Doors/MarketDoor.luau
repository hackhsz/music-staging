--!strict
-- The creator market: stalls, listings and buying from one.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local Market = require(Server.Core.Market)

local MarketDoor = {}

function MarketDoor.Start()
	NetworkController.On("ClaimStall", function(player: Player, payload: any)
		Market.Stalls:reply(player, Market.Stalls:claim(player, payload.stallId))
	end)

	NetworkController.On("ReleaseStall", function(player: Player)
		Market.Stalls:reply(player, Market.Stalls:release(player))
	end)

	NetworkController.On("AddListing", function(player: Player, payload: any)
		local ok, reason = Market.Stalls:addListing(player, payload.assetId)

		Market.Stalls:reply(player, ok, reason, payload.assetId)
	end)

	NetworkController.On("RemoveListing", function(player: Player, payload: any)
		local ok, reason = Market.Stalls:removeListing(player, payload.assetId)

		Market.Stalls:reply(player, ok, reason, payload.assetId)
	end)

	NetworkController.On("ListCreations", function(player: Player)
		local creations = Market.Stalls:creationsOf(player)

		if creations == nil then
			Market.Stalls:reply(player, false, "lookup_failed")
			return
		end

		NetworkController.SendTo(player, "CreationsList", { items = creations })
	end)

	NetworkController.On("BuyListing", function(player: Player, payload: any)
		local ok, reason = Market.Stalls:buy(player, payload.assetId)

		if not ok then
			Market.Stalls:reply(player, ok, reason, payload.assetId)
		end
	end)
end

return MarketDoor
