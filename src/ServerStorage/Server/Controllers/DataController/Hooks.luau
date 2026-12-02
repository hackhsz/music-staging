--!strict
-- Where the data controller's moments leave it: each fires its signal on Server.Network.Signals.
local ServerStorage = game:GetService("ServerStorage")

local Signals = require(ServerStorage:WaitForChild("Server").Network.Signals).Server

local Hooks = {}

function Hooks.OnProfileLoaded(player: Player, object: any)
	Signals:Fire("Data.OnProfileLoaded", player, object)
end

function Hooks.OnProfileChanged(player: Player)
	Signals:Fire("Data.OnProfileChanged", player)
end

function Hooks.OnProfileReleased(player: Player)
	Signals:Fire("Data.OnProfileReleased", player)
end

return Hooks
