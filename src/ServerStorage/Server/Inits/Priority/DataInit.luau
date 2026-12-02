--!strict
-- Player data: builds the DataController, which loads each player's profile as they join,
-- replicates it, saves it on a timer and at shutdown, and ends the session once every other
-- system has let go of a leaving player. A priority init, so any module can use DataInit.Get()
-- from its first line.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataController = require(Server.Controllers.DataController)
local Signals = require(Server.Network.Signals).Server
local CoreInit = require(script.Parent.CoreInit)

local DataInit = {}

local controller = DataController.new()

function DataInit.Init(): boolean
	controller:Init(CoreInit.ObservePlayers)

	return true
end

function DataInit.Get(): DataController.DataController
	return controller
end

function DataInit.IsLoaded(player: Player): boolean
	return controller:IsReady(player)
end

-- Calls back with (player, object) for every profile already loaded, then for each one as it
-- loads, so a system that starts late misses nobody.
function DataInit.ObserveLoaded(callback: (Player, any) -> ()): any
	local connection = Signals:On("Data.OnProfileLoaded", callback)

	for player, object in controller:GetAll() do
		if object:IsReady() then
			task.spawn(callback, player, object)
		end
	end

	return connection
end

return DataInit
