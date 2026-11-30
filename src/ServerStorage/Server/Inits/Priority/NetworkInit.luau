--!strict
-- Creates every RemoteEvent in RemoteContract, builds the ByteNet packets and starts
-- ObjectScope, before any other init loads, so a module can bind or send on
-- NetworkController and create objects from its Start.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local NetworkController = require(Server.Network.NetworkController)
local ObjectScope = require(Shared.Packages.ObjectScope)

local NetworkInit = {}

function NetworkInit.Init(): boolean
	NetworkController.Start()
	ObjectScope.Start()

	return true
end

return NetworkInit
