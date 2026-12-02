--!strict
-- The profile's replica: its public half, subscribed to its owner alone. A profile can load
-- before its client has asked Replica for data, so a replica made early is subscribed when the
-- player becomes ready.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local ReplicaServer = require(ServerStorage:WaitForChild("Server").Packages.ReplicaServer)

local WRITE_LIB = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Network"):WaitForChild("PlayerDataWrites")

-- Only one token may exist per name, so it is made once here, never per player.
local TOKEN = ReplicaServer.Token("PlayerData")

local ReplicaConnector = {}

local waiting: { [Player]: any } = {}
local started = false

function ReplicaConnector.Start()
	if started then
		return
	end

	started = true

	ReplicaServer.NewReadyPlayer:Connect(function(player: Player)
		local replica = waiting[player]

		waiting[player] = nil

		if replica ~= nil then
			replica:Subscribe(player)
		end
	end)
end

-- data is held by reference: a Set on the replica is a write to the profile.
function ReplicaConnector.SetupReplica(player: Player, data: { [string]: any }): any
	local replica = ReplicaServer.New({
		Token = TOKEN,
		Tags = { UserId = player.UserId },
		Data = data,
		WriteLib = WRITE_LIB,
	})

	if ReplicaServer.ReadyPlayers[player] then
		replica:Subscribe(player)
	else
		waiting[player] = replica
	end

	return replica
end

-- Every method on a destroyed replica throws, IsActive included, so this guards with pcall.
function ReplicaConnector.DestroyReplica(player: Player, replica: any)
	if waiting[player] == replica then
		waiting[player] = nil
	end

	if replica ~= nil then
		pcall(function()
			replica:Destroy()
		end)
	end
end

return ReplicaConnector
