--!strict
-- The analytics funnels (FunnelService): onboarding, runs and the shop. A player's
-- onboarding funnel starts when their profile loads.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local Signals = require(Server.Network.Signals).Server
local FunnelService = require(Server.Services.FunnelService)

local Funnels = {}

Funnels.Service = FunnelService.new(DataInit.Get())

local started = false

function Funnels.Start()
	if started then
		return
	end

	started = true

	DataInit.ObserveLoaded(function(player: Player)
		Funnels.Service:onboarding(player, "joined")
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		Funnels.Service:clear(player)
	end)
end

return Funnels
