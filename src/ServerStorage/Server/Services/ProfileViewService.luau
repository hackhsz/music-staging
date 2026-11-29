--!strict
-- Replicates each player's profile view (what Backend.syncProfile builds) to that
-- player through Replica. A push sends only the top-level keys that changed since the
-- last one, so a coin change no longer resends the stage list and the pass tiers.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local ReplicaServer = require(Server.Packages.ReplicaServer)

local TOKEN = ReplicaServer.Token("PlayerProfile")

local ProfileViewService = {}
ProfileViewService.__index = ProfileViewService

export type ProfileViewService = typeof(setmetatable({} :: { replicas: { [Player]: any } }, ProfileViewService))

-- The view shares tables with the live profile (stats, cosmetics...), which the services
-- change in place. Replica keeps what it is given, so it must hold copies, or an in-place
-- change would already be in its data and never look changed.
local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end

	local result = {}

	for key, child in value do
		result[key] = copy(child)
	end

	return result
end

local function same(a: any, b: any): boolean
	if a == b then
		return true
	end

	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end

	for key, value in a do
		if not same(value, b[key]) then
			return false
		end
	end

	for key in b do
		if a[key] == nil then
			return false
		end
	end

	return true
end

function ProfileViewService.new(): ProfileViewService
	local self = setmetatable({ replicas = {} }, ProfileViewService)

	-- A view can be built before the player's client has asked Replica for data.
	ReplicaServer.NewReadyPlayer:Connect(function(player: Player)
		local replica = self.replicas[player]

		if replica ~= nil then
			replica:Subscribe(player)
		end
	end)

	return self
end

function ProfileViewService.push(self: ProfileViewService, player: Player, view: { [string]: any })
	local replica = self.replicas[player]

	if replica == nil then
		replica = ReplicaServer.New({ Token = TOKEN, Data = copy(view) })
		self.replicas[player] = replica

		if ReplicaServer.ReadyPlayers[player] then
			replica:Subscribe(player)
		end

		return
	end

	local data = replica.Data
	local gone = {}

	for key in data do
		if view[key] == nil then
			table.insert(gone, key)
		end
	end

	for _, key in gone do
		replica:Set({ key }, nil)
	end

	for key, value in view do
		if not same(data[key], value) then
			replica:Set({ key }, copy(value))
		end
	end
end

function ProfileViewService.clear(self: ProfileViewService, player: Player)
	local replica = self.replicas[player]

	self.replicas[player] = nil

	if replica ~= nil then
		replica:Destroy()
	end
end

return ProfileViewService
