--!strict
-- The local player's profile on the client (AB Testing Place's LocalDataController, ported):
-- adopts the PlayerData replica the server's DataController makes and wraps it in a
-- ProfileObject. Built once by Inits/ClientData and reached through it: WaitForDataAsync() gives the
-- profile, read with profile:Observe("softCurrency", fn) or a twin such as Methods.Progression:Rank().
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ReplicaClient = require(Shared:WaitForChild("Packages"):WaitForChild("ReplicaClient"))
local Signal = require(Shared:WaitForChild("Utility"):WaitForChild("Signal"))
local Hooks = require(script.Hooks)
local ProfileObject = require(script.ProfileObject)

local TOKEN = "PlayerData"
local WAIT_TIMEOUT = 30

local LocalDataController = {}
LocalDataController.__index = LocalDataController

function LocalDataController.new()
	local self = setmetatable({}, LocalDataController) :: any

	self.DataLoaded = Signal.new()
	self.Connections = {}
	self.Object = nil
	self.Started = false
	self.Destroyed = false

	return self
end

function LocalDataController._Adopt(self: any, replica: any)
	if self.Object ~= nil or self.Destroyed then
		return
	end

	-- The server subscribes only the owner; a foreign replica would show another player's data
	-- as this player's.
	local tags = replica.Tags or {}

	if tags.UserId ~= nil and tags.UserId ~= Players.LocalPlayer.UserId then
		warn(`[DanceDanceStep] Ignoring a {TOKEN} replica that belongs to {tags.UserId}`)
		return
	end

	local object = ProfileObject.new(Players.LocalPlayer, replica)

	object:CreateConnections()
	object:MountMethods()

	-- Before Loaded, so anything waiting finds every module already set up.
	object:StartMethods()

	self.Object = object

	object.Released:Connect(function()
		Hooks.OnProfileReleased()
	end)

	object.Loaded:Fire()
	self.DataLoaded:Fire(object)
	Hooks.OnProfileLoaded(object)
end

function LocalDataController.Start(self: any)
	if self.Started then
		return
	end

	self.Started = true

	-- OnNew replays replicas that arrived before it, so this covers both cases.
	table.insert(
		self.Connections,
		ReplicaClient.OnNew(TOKEN, function(replica: any)
			self:_Adopt(replica)
		end)
	)

	ReplicaClient.RequestData()
end

function LocalDataController.GetProfileObject(self: any): any
	return self.Object
end

function LocalDataController.WaitForDataAsync(self: any, timeout: number?): any
	local deadline = os.clock() + (timeout or WAIT_TIMEOUT)

	while self.Object == nil and not self.Destroyed and os.clock() < deadline do
		task.wait()
	end

	if self.Object == nil and not self.Destroyed then
		warn(`[DanceDanceStep] Timed out after {timeout or WAIT_TIMEOUT}s waiting for the {TOKEN} replica`)
	end

	return self.Object
end

function LocalDataController.Destroy(self: any)
	if self.Destroyed then
		return
	end

	self.Destroyed = true

	for _, connection in self.Connections do
		connection:Disconnect()
	end

	table.clear(self.Connections)

	if self.Object ~= nil then
		self.Object:Destroy()
		self.Object = nil
	end

	self.DataLoaded:DisconnectAll()
end

return LocalDataController
