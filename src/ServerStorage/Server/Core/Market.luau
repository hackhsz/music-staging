--!strict
-- The market stalls (StallService): claiming one, listing UGC on it and buying from it.
-- Each player gets the stall state once their profile loads.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local Signals = require(Server.Network.Signals).Server
local StallService = require(Server.Services.StallService)

local JOIN_PUSH_SECONDS = 1

local Market = {}

Market.Stalls = StallService.new(DataInit.Get())

local started = false

function Market.Start()
	if started then
		return
	end

	started = true

	DataInit.ObserveLoaded(function(player: Player)
		task.delay(JOIN_PUSH_SECONDS, function()
			if player.Parent == Players then
				Market.Stalls:push(player)
			end
		end)
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		Market.Stalls:clear(player)
	end)

	MarketplaceService.PromptPurchaseFinished:Connect(function(player: Player, assetId: number, purchased: boolean)
		Market.Stalls:onPurchaseFinished(player, assetId, purchased)
	end)
end

return Market
