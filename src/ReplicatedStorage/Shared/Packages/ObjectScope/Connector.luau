--  ReplicatedStorage.Game.Shared.Network.ObjectScope.Connector
--
--  The only module in ObjectScope that knows Replica exists. Everything above
--  it deals in paths and values; if the transport is ever swapped, this is the
--  file that changes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Log = require(script.Parent.Log)

----------------------------------------------------------

local IS_SERVER = RunService:IsServer()

local ReplicaServer = nil
local ReplicaClient = nil

if IS_SERVER then
	ReplicaServer = require(ServerStorage.Server.Packages.ReplicaServer)
else
	ReplicaClient = require(ReplicatedStorage.Shared.Packages.ReplicaClient)
end

----------------------------------------------------------

local Connector = {}

Connector.IsServer = IS_SERVER

local Active: any = nil

----------------------------------------------------------

function Connector.StartServer(TokenName: string)
	local Token = ReplicaServer.Token(TokenName)

	Active = ReplicaServer.New({
		Token = Token,
		Tags = {Scope = TokenName},
		Data = {},
	})

	--  Replicate() subscribes every present and future player and then locks
	--  Subscribe/Unsubscribe, which is exactly ObjectScope's guarantee: one
	--  permanent replica nobody can be detached from.
	Active:Replicate()
end

function Connector.StartClient(TokenName: string, OnAttach: (any) -> ())
	ReplicaClient.OnNew(TokenName, function(Replica)
		if Active == Replica then
			return
		end

		if Active ~= nil then
			Log.Warn("a second ObjectScope replica arrived -- the server created the scope more than once")
			return
		end

		Active = Replica
		OnAttach(Replica)
	end)

	ReplicaClient.RequestData()
end

----------------------------------------------------------

function Connector.IsActive(): boolean
	return Active ~= nil
end

function Connector.GetRoot(): {[any]: any}?
	return Active and Active.Data
end

function Connector.OnChange(Callback: (string, {any}, any, any) -> ())
	return Active:OnChange(Callback)
end

function Connector.Set(Path: {any}, Value: any)
	if not IS_SERVER then
		Log.Error("writes are server-authoritative")
	end

	if Active == nil then
		Log.Error("write attempted before Start")
	end

	Active:Set(Path, Value)
end

function Connector.SetValues(Path: {any}, Values: {[any]: any})
	if not IS_SERVER then
		Log.Error("writes are server-authoritative")
	end

	if Active == nil then
		Log.Error("write attempted before Start")
	end

	Active:SetValues(Path, Values)
end

----------------------------------------------------------

return Connector
