--  ReplicatedStorage.Game.Shared.Network.ObjectScope.Wire
--
--  ByteNet transport for field writes.
--
--  Lifecycle stays on the legacy Replica path deliberately. The server writes a
--  ByteNet-routed value straight into the same authoritative table Replica
--  serialises for a joining player, so join sync and creation ordering are
--  inherited rather than reimplemented -- a late joiner receives these fields
--  in the creation payload without this module doing anything.
--
--  Ordering holds per field, because a field is bound to one transport for its
--  whole life. Two fields on different transports have no ordering guarantee
--  relative to each other.
--
--  Sends and receives go through the project's NetworkController / Signals
--  boundary rather than packet.listen, which is append-only and must only ever
--  be called inside Network/.
--
--  One of the modules allowed to name things outside this folder: it owns the
--  ByteNet boundary the way Connector owns Replica's.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Log = require(script.Parent.Log)
local Types = require(script.Parent.Types)

----------------------------------------------------------

local PATH_PREFIX = "ObjectScope."

local IS_SERVER = RunService:IsServer()
local Shared = ReplicatedStorage.Shared

--  Requiring ByteNet yields forever outside a running game -- it waits on a
--  folder the server creates at startup. Everything that reaches it stays
--  behind these accessors so ObjectScope still loads in the Edit datamodel.
local SignalsModule = nil
local NetworkController = nil

local function GetSignals()
	if SignalsModule == nil then
		SignalsModule = require(Shared.Network.Signals)
	end

	return SignalsModule
end

local function GetController()
	if NetworkController == nil then
		NetworkController = require(ServerStorage.Server.Network.NetworkController)
	end

	return NetworkController
end

----------------------------------------------------------

local Wire = {}

local Supported: {[string]: boolean} = {}

for _, Kind in Types.WireKinds() do
	Supported[Kind] = true
end

local Connections = {}
local Started = false

----------------------------------------------------------

function Wire.Supports(Kind: string?): boolean
	return Kind ~= nil and Supported[Kind] == true
end

function Wire.Kinds(): {string}
	return Types.WireKinds()
end

function Wire.Start(Apply: (ObjectId: number, FieldIndex: number, Value: any) -> ())
	if Started then
		return
	end

	Started = true

	if IS_SERVER then
		return
	end

	local Signals = GetSignals()

	for _, Kind in Types.WireKinds() do
		table.insert(
			Connections,
			Signals.ByteNet:On(PATH_PREFIX .. Kind, function(Data)
				Apply(Data.Object, Data.Field, Data.Value)
			end)
		)
	end
end

function Wire.Send(Kind: string, ObjectId: number, FieldIndex: number, Value: any)
	if not IS_SERVER then
		Log.Error("Wire.Send is server-only")
	end

	GetController().SendPacketAll(PATH_PREFIX .. Kind, {
		Object = ObjectId,
		Field = FieldIndex,
		Value = Value,
	})
end

----------------------------------------------------------

return Wire
