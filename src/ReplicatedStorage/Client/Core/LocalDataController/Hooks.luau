--!strict
-- Where the local data controller's moments leave it: each fires its signal on
-- Client.Network.Signals.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signals = require(ReplicatedStorage:WaitForChild("Client"):WaitForChild("Network"):WaitForChild("Signals")).Client

local Hooks = {}

function Hooks.OnProfileLoaded(object: any)
	Signals:Fire("Data.OnProfileLoaded", object)
end

function Hooks.OnProfileReleased()
	Signals:Fire("Data.OnProfileReleased")
end

return Hooks
