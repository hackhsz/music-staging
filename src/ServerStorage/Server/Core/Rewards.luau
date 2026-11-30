--!strict
-- Rewards: song payouts, achievements, XP, dailies, visit gifts, the stage pass and the
-- set road (RewardService), and codes (CodeService). Each player's visit clock starts when
-- their profile loads.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local Signals = require(Server.Network.Signals).Server
local RewardService = require(Server.Services.RewardService)
local CodeService = require(Server.Services.CodeService)

local Rewards = {}

Rewards.Service = RewardService.new(DataInit.Get())
Rewards.Codes = CodeService.new(DataInit.Get())

local started = false

function Rewards.Start()
	if started then
		return
	end

	started = true

	DataInit.ObserveLoaded(function(player: Player)
		Rewards.Service:startVisit(player)
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		Rewards.Service:clear(player)
	end)
end

return Rewards
