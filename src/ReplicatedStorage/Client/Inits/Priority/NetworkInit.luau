--!strict
-- Starts the client's network and ObjectScope before any other init loads: every
-- packet listener is connected, and every object class registered, before the server
-- is asked for its objects.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local NetworkController = require(Client.Network.NetworkController)
local ObjectScope = require(Shared.Packages.ObjectScope)

local NetworkInit = {}

function NetworkInit.Init(): boolean
	NetworkController.Start()
	ObjectScope.Start()

	return true
end

return NetworkInit
