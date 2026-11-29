--  ReplicatedStorage.Game.Shared.Network.ObjectScope
--
--  A single, permanent, root-level scope that replicates OOP objects field by
--  field. Server creates an object, the client builds the matching class from
--  the ObjectMap, and every declared field flows through Replicator:Set.

local Classes = require(script.Classes)
local Connector = require(script.Connector)
local External = require(script.External)
local Log = require(script.Log)
local Replicator = require(script.Replicator)
local Resolver = require(script.Resolver)
local Transforms = require(script.Transforms)
local Types = require(script.Types)
local Wire = require(script.Wire)

----------------------------------------------------------

local PathUtil = External.Path
local LemonSignal = External.LemonSignal

----------------------------------------------------------

local TOKEN_NAME = "ObjectScope"
local CLASS_KEY = "Class"
local VALUES_KEY = "Values"
local NID_KEY = "Nid"

export type Replicator = Replicator.Replicator

local ObjectScope = {}

ObjectScope.Types = Types
ObjectScope.ObjectAdded = LemonSignal.new()
ObjectScope.ObjectRemoved = LemonSignal.new()

local Started = false
local NextUniqueId = 0

--  Monotonic and never recycled. A reused id could be claimed by a new object
--  while a write for the old one is still in flight on the other transport.
local NextNid = 0

----------------------------------------------------------
-- Internal
----------------------------------------------------------

local function Register(Address: string, UniqueID: string, ClassDefinition, Node): Replicator
	local Handle = Replicator.new(Address, UniqueID, ClassDefinition, Node)

	--  Registered before its references are indexed so an object that names itself,
	--  or a pair that name each other, resolve on the first pass.
	Resolver.Register(Handle)
	Handle:_BindAll()

	Handle.Removing:Connect(function()
		Resolver.Unregister(Handle)
		ObjectScope.ObjectRemoved:Fire(Handle)
	end)

	return Handle
end

--  A wire write can outrun the object's creation, which travels on the legacy
--  transport with no ordering guarantee against ByteNet. Dropping it is safe:
--  the server wrote the value into its authoritative table before sending, so
--  the creation payload carries it.
local function ApplyWire(ObjectId: number, FieldIndex: number, Value: any)
	local Handle = Resolver.FromNid(ObjectId)

	if Handle == nil then
		return
	end

	Handle:_InboundWire(FieldIndex, Value)
end

local function Construct(UniqueID: string, Node: {[any]: any}): Replicator?
	local Existing = Resolver.FromUniqueID(UniqueID)

	if Existing ~= nil then
		return Existing
	end

	local Entry = Classes.FromId(Node[CLASS_KEY])

	if Entry == nil then
		Log.Warn(
			`object "%s" arrived with unknown class id %s -- this client's ObjectMap does not match the server's`,
			UniqueID,
			tostring(Node[CLASS_KEY])
		)
		return nil
	end

	local Handle = Register(Entry.Address, UniqueID, Entry.Definition, Node)
	Handle.Object = Entry.Class.new(Handle)

	ObjectScope.ObjectAdded:Fire(Handle)

	return Handle
end

local function HandleChange(Action: string, Path: {any}, Param1: any, Param2: any)
	local UniqueID = Path[1]

	if UniqueID == nil then
		return
	end

	if Action == "Set" and #Path == 1 then
		if Param1 == nil then
			local Handle = Resolver.FromUniqueID(UniqueID)

			if Handle ~= nil then
				Handle:_Teardown(false)
			end
		else
			Construct(UniqueID, Param1)
		end

		return
	end

	local Handle = Resolver.FromUniqueID(UniqueID)

	if Handle == nil or Path[2] ~= VALUES_KEY then
		return
	end

	if Action == "Set" then
		Handle:_Inbound(PathUtil.ToString(PathUtil.Slice(Path, 3)), Param1, Param2)
		return
	end

	if Action == "SetValues" then
		local Prefix = PathUtil.Slice(Path, 3)

		for Leaf, Value in pairs(Param1) do
			Handle:_Inbound(PathUtil.ToString(PathUtil.Push(Prefix, Leaf)), Value, nil)
		end
	end
end

local function OnReplicaAttached(Replica)
	for UniqueID, Node in pairs(Replica.Data) do
		Construct(UniqueID, Node)
	end

	Connector.OnChange(HandleChange)
end

----------------------------------------------------------
-- Lifecycle
----------------------------------------------------------

function ObjectScope.Start()
	if Started then
		Log.Error("Start was already called -- ObjectScope is a single root scope and must start exactly once per side")
	end

	Started = true

	--  Every class resolves before the client asks for data, otherwise a
	--  creation can land for a class that has no registered constructor yet.
	Classes.Load()

	for _, Entry in Classes.All() do
		Replicator.Mount(Entry.Class, Entry.Address)
	end

	--  Connected before data is requested so no wire write lands unheard.
	Wire.Start(ApplyWire)

	if Connector.IsServer then
		Connector.StartServer(TOKEN_NAME)
		return
	end

	Connector.StartClient(TOKEN_NAME, OnReplicaAttached)
end

function ObjectScope.IsStarted(): boolean
	return Started
end

----------------------------------------------------------
-- Objects
----------------------------------------------------------

function ObjectScope.CreateReplicator(Address: string, UniqueID: string?, Values: {[string]: any}?): Replicator
	if not Started then
		Log.Error("CreateReplicator called before Start")
	end

	if not Connector.IsServer then
		Log.Error("CreateReplicator is server-only -- clients build their objects from replicated creations")
	end

	local Entry = Classes.FromAddress(Address)

	if Entry == nil then
		Log.Error(`"%s" is not in the ObjectMap. Known addresses: %s`, Address, Classes.AddressList())
	end

	local Id = UniqueID

	if Id == nil then
		NextUniqueId += 1
		Id = tostring(NextUniqueId)
	elseif type(Id) ~= "string" then
		Log.Error(`UniqueID must be a string, got %s`, typeof(UniqueID))
	elseif string.find(Id, "[%./]") ~= nil then
		--  Ids are path segments, so a separator inside one would silently split.
		Log.Error(`UniqueID "%s" cannot contain "." or "/"`, Id)
	end

	local Taken = Resolver.FromUniqueID(Id)

	if Taken ~= nil then
		Log.Error(`UniqueID "%s" is already in use by "%s"`, Id, Taken.Address)
	end

	NextNid += 1

	local Node = {
		[CLASS_KEY] = Entry.Id,
		[NID_KEY] = NextNid,
		[VALUES_KEY] = Entry.Definition:BuildDefaults(),
	}

	--  Folded into the creation payload rather than written after it. A follow-up
	--  write is a separate message, so the client's constructor would otherwise run
	--  against defaults it is about to replace and have to gate on OnSet.
	if Values ~= nil then
		for Key, Value in pairs(Values) do
			local Field = Entry.Definition:GetField(Key)

			if Field == nil then
				Log.Error(
					`initial value "%s" is not a ReplicatedValue on "%s". Declared: %s`,
					Key,
					Address,
					Entry.Definition:KeyList()
				)
			end

			local Ok, Reason = Field.Type.Check(Value)

			if not Ok then
				Log.Error(`initial "%s" on "%s": %s`, Key, Address, tostring(Reason))
			end

			--  A transformed value is stored the same way here as in any later write, so
			--  the creation payload a client receives needs no special case.
			local Transform = Transforms.Get(Field.Transform)
			local Stored = if Transform ~= nil then Transform.Encode(Value) else Value

			PathUtil.Set(Node[VALUES_KEY], Field.Path, Stored)
		end
	end

	Connector.Set({Id}, Node)

	local Handle = Register(Entry.Address, Id, Entry.Definition, Node)
	Handle.Object = Entry.Class.new(Handle)

	ObjectScope.ObjectAdded:Fire(Handle)

	return Handle
end

function ObjectScope.Get(UniqueID: string): Replicator?
	return Resolver.FromUniqueID(UniqueID)
end

function ObjectScope.FromNid(Nid: number): Replicator?
	return Resolver.FromNid(Nid)
end

function ObjectScope.GetAll(): {[string]: Replicator}
	return Resolver.All()
end

function ObjectScope.GetByAddress(Address: string): {Replicator}
	return Resolver.ByAddress(Address)
end

--  Everything whose FieldKey reference points at this object. The cheap direction
--  for membership: a group reads its units without scanning every object.
function ObjectScope.GetReferrers(Target: any, FieldKey: string?, Address: string?): {Replicator}
	local Handle = Types.AsReplicator(Target)

	if Handle == nil then
		return {}
	end

	return Resolver.Referrers(Handle.Nid, FieldKey, Address)
end

----------------------------------------------------------

return ObjectScope
