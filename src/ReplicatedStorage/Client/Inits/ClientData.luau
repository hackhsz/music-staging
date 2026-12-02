--!strict
-- Starts the local data controller at boot, so the profile is asked for early, and hands it out.
-- The loader spawns inits concurrently, so a reader may arrive before Start has run; every getter
-- starts it first.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Core = ReplicatedStorage:WaitForChild("Client"):WaitForChild("Core")
local LocalDataController = require(Core:WaitForChild("LocalDataController"))

local ClientData = {}

local controller: any = nil

function ClientData.Start()
	if controller ~= nil then
		return
	end

	controller = LocalDataController.new()
	controller:Start()
end

function ClientData.GetController(): any
	ClientData.Start()

	return controller
end

-- The local profile, or nil until it arrives.
function ClientData.GetLocalProfileObject(): any
	return ClientData.GetController():GetProfileObject()
end

function ClientData.WaitForDataAsync(timeout: number?): any
	return ClientData.GetController():WaitForDataAsync(timeout)
end

return ClientData
