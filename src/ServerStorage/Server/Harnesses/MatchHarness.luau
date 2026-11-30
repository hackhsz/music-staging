--!strict
-- Players and matches: every player whose profile loads joins the matchmaker
-- (MultiplayerService) and leaves it when they go. The service fires Match.OnChanged and
-- Match.OnRematch for whoever needs them.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local Signals = require(Server.Network.Signals).Server
local MultiplayerService = require(Server.Services.MultiplayerService)

local MatchHarness = {}

MatchHarness.Service = MultiplayerService.new()

local started = false

function MatchHarness.Start()
	if started then
		return
	end

	started = true

	DataInit.ObserveLoaded(function(player: Player)
		MatchHarness.Service:addPlayer(player)
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		MatchHarness.Service:clear(player)
	end)
end

return MatchHarness
