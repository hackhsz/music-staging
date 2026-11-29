--!strict
-- Creates every RemoteEvent in RemoteContract and starts listening, before any other
-- init loads, so a module can bind or send on NetworkController from its Start.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)

local NetworkInit = {}

function NetworkInit.Init(): boolean
	NetworkController.Start()

	return true
end

return NetworkInit
