--  ReplicatedStorage.Game.Shared.Network.ObjectScope.Replicator
--
--  The handle mounted on one OOP object. Declared fields live here, never on
--  the object itself, so there is nothing to mutate behind the scope's back.

local RunService = game:GetService("RunService")

local Connector = require(script.Parent.Connector)
local Definition = require(script.Parent.Definition)
local External = require(script.Parent.External)
local Log = require(script.Parent.Log)
local Resolver = require(script.Parent.Resolver)
local Transforms = require(script.Parent.Transforms)
local Types = require(script.Parent.Types)
local Wire = require(script.Parent.Wire)

----------------------------------------------------------

local PathUtil = External.Path
local LemonSignal = External.LemonSignal

----------------------------------------------------------

local VALUES_KEY = "Values"
local IS_STUDIO = RunService:IsStudio()


export type Replicator = typeof(setmetatable({} :: {
	Address: string,
	UniqueID: string,
	Object: any,
	Definition: any,
	Destroyed: boolean,
	Removing: any,
}, {} :: {__index: any}))

local Replicator = {}
Replicator.__index = Replicator

----------------------------------------------------------
-- Dispatch
----------------------------------------------------------

--  One reused coroutine instead of a thread per callback per write (stravant's
--  pattern, the same one ReplicaShared.Signal and ReplicaClient use). A handler
--  that does not yield hands the thread straight back, so a burst of writes
--  allocates nothing; only a handler that actually yields forces a new thread.
--
--  An erroring handler kills its thread and leaves FreeThread nil, so the next
--  dispatch builds a fresh one. That is deliberate -- errors stay isolated to
--  the handler that raised them.
local FreeThread: thread? = nil

local function Acquire(Callback, ...)
	local Thread = FreeThread
	FreeThread = nil

	Callback(...)

	FreeThread = Thread
end

local function Runner(...)
	Acquire(...)

	while true do
		Acquire(coroutine.yield())
	end
end

----------------------------------------------------------

local function Spawn(Callback, ...)
	if FreeThread == nil then
		FreeThread = coroutine.create(Runner)
	end

	task.spawn(FreeThread :: thread, Callback, ...)
end

----------------------------------------------------------
-- Class mixin
----------------------------------------------------------

--  Written onto the class table once, never onto instances, so an object pays
--  nothing for them. Each reads self.Replicator, so one shared function serves
--  every instance of every class.
--
--  Destroy is deliberately absent: a class almost always has its own, and the
--  framework already calls it during teardown.
local Mixin = {}

function Mixin:Get(PathValue: External.PathValue?): any
	return self.Replicator:Get(PathValue)
end

function Mixin:Set(PathValue: External.PathValue, Value: any): boolean
	return self.Replicator:Set(PathValue, Value)
end

function Mixin:SetMany(Values: {[string]: any}): boolean
	return self.Replicator:SetMany(Values)
end

function Mixin:Stream(PathValue: External.PathValue?): boolean
	return self.Replicator:Stream(PathValue)
end

function Mixin:OnSet(PathValue: External.PathValue, Callback: (any, any, string) -> ())
	return self.Replicator:OnSet(PathValue, Callback)
end

function Mixin:IsAlive(): boolean
	local Handle = self.Replicator
	return Handle ~= nil and Handle:IsAlive()
end

--  A class that already defines one of these keeps its own.
function Replicator.Mount(Class: any, Address: string)
	if type(Class) ~= "table" then
		Log.Error(`"%s" must be a table to mount replicator methods onto`, Address)
	end

	--  Instances reach the mixin through the class table, so a class that routes
	--  lookups anywhere else would never see it.
	if IS_STUDIO and rawget(Class, "__index") ~= Class then
		Log.Warn(`"%s" does not use itself as __index, so :Get/:Set will not resolve on its instances`, Address)
	end

	for Name, Delegate in pairs(Mixin) do
		if Class[Name] == nil then
			Class[Name] = Delegate
		end
	end

	return Class
end

----------------------------------------------------------

function Replicator.new(Address: string, UniqueID: string, ClassDefinition, Node: {[any]: any})
	local self = setmetatable({}, Replicator)

	self.Address = Address
	self.UniqueID = UniqueID
	self.Nid = Node.Nid
	self.Object = nil
	self.Definition = ClassDefinition
	self.Destroyed = false
	self.Removing = LemonSignal.new()

	--  Held by reference rather than walked from the replica root each read, so
	--  the final state stays readable through teardown after the root drops it.
	self._Node = Node

	--  Listeners bucketed by field index, resolved once at registration. The
	--  hot path is then an array walk instead of a wildcard path match per
	--  listener per write.
	self._Buckets = {}
	self._Stale = false
	self._Depth = 0

	--  [FieldKey] = {Stored, State} for every transformed field currently pointing
	--  somewhere. What State holds is the transform's business, not this module's.
	self._Bound = {}

	return self
end

----------------------------------------------------------
-- Internal
----------------------------------------------------------

function Replicator:_Values(): {[any]: any}?
	return self._Node and self._Node[VALUES_KEY]
end

function Replicator:_Field(PathValue: PathUtil.PathValue): Definition.Field
	local Key = PathUtil.ToString(PathValue)
	local Field = self.Definition:GetField(Key)

	if Field == nil then
		Log.Error(
			`"%s" is not a ReplicatedValue on "%s". Declared: %s`,
			Key,
			self.Address,
			self.Definition:KeyList()
		)
	end

	return Field :: any
end

function Replicator:_AssertWritable()
	if not Connector.IsServer then
		Log.Error(
			`"%s" writes are server-authoritative -- send an intent to the server instead of setting on the client`,
			self.Address
		)
	end

	if self.Destroyed then
		Log.Error(`"%s" (%s) was destroyed`, self.Address, self.UniqueID)
	end
end

function Replicator:_Validate(Field: Definition.Field, Value: any)
	if Value == nil and Field.Type.Optional ~= true then
		Log.Error(
			`"%s" on "%s" cannot be nil -- wrap it in Types.Optional, or remove the object with :Destroy()`,
			Field.Key,
			self.Address
		)
	end

	local Ok, Reason = Field.Type.Check(Value)

	if not Ok then
		Log.Error(`"%s" on "%s": %s`, Field.Key, self.Address, tostring(Reason))
	end

	--  A transformed value is a live thing -- a table with a metatable, cycling into
	--  everything. None of that crosses the wire; only what Encode makes of it does.
	if type(Value) == "table" and Field.Transform == nil then
		local Safe, Problem = Types.IsReplicable(Value)

		if not Safe then
			Log.Error(`"%s" on "%s": %s`, Field.Key, self.Address, tostring(Problem))
		end
	end

	--  Catches the one mistake the design cannot prevent outright: a field kept
	--  on the object as well, which then reads stale everywhere but the setter.
	if IS_STUDIO and self.Object ~= nil and rawget(self.Object :: any, Field.Path[1]) ~= nil then
		Log.Warn(
			`"%s" keeps a raw field "%s" that shadows a ReplicatedValue -- read it with :Get("%s")`,
			self.Address,
			tostring(Field.Path[1]),
			Field.Key
		)
	end
end

function Replicator:_WirePath(Segments: {string | number}): {any}
	local Wire = table.create(#Segments + 2)

	Wire[1] = self.UniqueID
	Wire[2] = VALUES_KEY
	table.move(Segments, 1, #Segments, 3, Wire)

	return Wire
end

--  A ByteNet-routed value is written straight into the authoritative table
--  rather than through Replica, so it still reaches a joining player inside the
--  creation payload without also firing Replica's per-write remote.
function Replicator:_Write(Field: Definition.Field, Value: any)
	if Wire.Supports(Field.Wire) then
		PathUtil.Set(self:_Values(), Field.Path, Value)
		Wire.Send(Field.Wire :: string, self.Nid, Field.Index, Value)
		return
	end

	Connector.Set(self:_WirePath(Field.Path), Value)
end

--  Buckets are never mutated while a dispatch is in flight, because a handler
--  is free to disconnect itself or to write, which would re-enter here.
function Replicator:_Compact()
	if not self._Stale or self._Depth > 0 then
		return
	end

	self._Stale = false

	for Index, Bucket in self._Buckets do
		local Kept = 0

		for Read = 1, #Bucket do
			local Entry = Bucket[Read]

			if Entry.Connected then
				Kept += 1
				Bucket[Kept] = Entry
			end
		end

		for Extra = #Bucket, Kept + 1, -1 do
			Bucket[Extra] = nil
		end

		if Kept == 0 then
			self._Buckets[Index] = nil
		end
	end
end

function Replicator:_Fire(Field: Definition.Field, NewValue: any, OldValue: any)
	if self._Buckets[Field.Index] == nil then
		return
	end

	if self._Stale then
		self:_Compact()
	end

	local Bucket = self._Buckets[Field.Index]

	if Bucket == nil then
		return
	end

	local Transform = Transforms.Get(Field.Transform)

	if Transform ~= nil then
		local Entry = self._Bound[Field.Key]

		NewValue = Transform.Decode(self, Field, NewValue, Entry)
		OldValue = Transform.Decode(self, Field, OldValue, Entry)
	end

	local Key = Field.Key

	self._Depth += 1

	for Index = 1, #Bucket do
		local Entry = Bucket[Index]

		if Entry ~= nil and Entry.Connected then
			Spawn(Entry.Callback, NewValue, OldValue, Key)
		end
	end

	self._Depth -= 1
end

--  Fields sharing a parent go out as one SetValues; that grouping is the only
--  batching ObjectScope does, and it is explicit rather than frame-deferred.
--  Force is for Stream, which resends state that has not changed.
function Replicator:_Commit(Entries: {{Field: Definition.Field, Value: any}}, Force: boolean?): boolean
	local Values = self:_Values()
	local Groups = {}
	local Order = {}
	local Written = false

	for _, Entry in Entries do
		local Existing = PathUtil.GetRaw(Values, Entry.Field.Path)

		if not Force and Existing == Entry.Value and type(Entry.Value) ~= "table" then
			continue
		end

		Written = true

		--  ByteNet coalesces everything sent in a frame into one buffer already,
		--  so a wire field gains nothing from grouping and skips it.
		if Wire.Supports(Entry.Field.Wire) then
			local Previous = PathUtil.GetRaw(Values, Entry.Field.Path)

			self:_Write(Entry.Field, Entry.Value)
			self:_Bind(Entry.Field, Entry.Value)
			self:_Fire(Entry.Field, Entry.Value, Previous)
			continue
		end

		local ParentPath, Leaf = PathUtil.Parent(Entry.Field.Path)
		local GroupKey = PathUtil.ToString(ParentPath)
		local Group = Groups[GroupKey]

		if Group == nil then
			Group = {Path = ParentPath, Values = {}, Fields = {}, Previous = {}}
			Groups[GroupKey] = Group
			table.insert(Order, GroupKey)
		end

		Group.Values[Leaf] = Entry.Value
		Group.Fields[Leaf] = Entry.Field
		Group.Previous[Leaf] = PathUtil.GetRaw(Values, Entry.Field.Path)
	end

	for _, GroupKey in Order do
		local Group = Groups[GroupKey]

		Connector.SetValues(self:_WirePath(Group.Path), Group.Values)

		for Leaf, Field in pairs(Group.Fields) do
			self:_Bind(Field, Group.Values[Leaf])
			self:_Fire(Field, Group.Values[Leaf], Group.Previous[Leaf])
		end
	end

	return Written
end

--  Called by ObjectScope when a change lands from the server.
function Replicator:_Inbound(Key: string, NewValue: any, OldValue: any)
	local Field = self.Definition:GetField(Key)

	if Field == nil then
		Log.Warn(
			`received "%s" for "%s" but it is not declared here -- server and client definitions disagree`,
			Key,
			self.Address
		)
		return
	end

	self:_Bind(Field, NewValue)
	self:_Fire(Field, NewValue, OldValue)
end

--  Keeps whatever a transformed field holds in step with what it now stores. The
--  transform decides what that is; this only decides when to let go of the old
--  one and take the new.
function Replicator:_Bind(Field: Definition.Field, Stored: any)
	local Transform = Transforms.Get(Field.Transform)

	if Transform == nil then
		return
	end

	local Key = Field.Key
	local Current = self._Bound[Key]

	if Current ~= nil and Current.Stored == Stored then
		return
	end

	if Current ~= nil then
		Transform.Unbind(self, Field, Current.State)
		self._Bound[Key] = nil
	end

	local State = Transform.Bind(self, Field, Stored)

	if State ~= nil then
		self._Bound[Key] = {Stored = Stored, State = State}
	end
end

--  Run once the node is in hand, because a creation payload arrives with its
--  transformed fields already filled in and nothing else would bind them.
function Replicator:_BindAll()
	if not self.Definition.HasTransforms then
		return
	end

	local Values = self:_Values()

	for _, Field in self.Definition:TransformFields() do
		self:_Bind(Field, PathUtil.GetRaw(Values, Field.Path))
	end
end

--  Client landing point for a ByteNet write, which identifies its field by
--  index rather than by path.
function Replicator:_InboundWire(FieldIndex: number, Value: any)
	local Field = self.Definition:GetFieldByIndex(FieldIndex)

	if Field == nil then
		Log.Warn(
			`received field index %d for "%s", which declares %d -- server and client definitions disagree`,
			FieldIndex,
			self.Address,
			#self.Definition:Fields()
		)
		return
	end

	local Values = self:_Values()

	if Values == nil then
		return
	end

	local Previous = PathUtil.GetRaw(Values, Field.Path)
	PathUtil.Set(Values, Field.Path, Value)

	self:_Bind(Field, Value)
	self:_Fire(Field, Value, Previous)
end

function Replicator:_Teardown(RemoveFromReplica: boolean)
	if self.Destroyed then
		return
	end

	self.Destroyed = true

	--  Fired while the node is still held, so an object's own cleanup can read
	--  its final replicated state before anything is dropped.
	self.Removing:Fire(self)

	if RemoveFromReplica then
		Connector.Set({self.UniqueID}, nil)
	end

	local Object = self.Object

	if Object ~= nil and type(Object.Destroy) == "function" then
		Object:Destroy()
	end

	for Key, Entry in pairs(self._Bound) do
		local Field = self.Definition:GetField(Key)
		local Transform = Field ~= nil and Transforms.Get(Field.Transform) or nil

		if Transform ~= nil then
			Transform.Unbind(self, Field, Entry.State)
		end
	end

	table.clear(self._Bound)
	table.clear(self._Buckets)

	self.Object = nil
	self._Node = nil
end

----------------------------------------------------------
-- Public
----------------------------------------------------------

--  A reference field resolves to the object it names. Get(nil) deliberately does
--  not: it hands back the raw replicated table, ids and all.
function Replicator:Get(PathValue: PathUtil.PathValue?): any
	local Values = self:_Values()

	if PathValue == nil then
		return Values
	end

	local Raw = PathUtil.GetRaw(Values, PathValue)

	--  Checked before resolving so a class whose fields are all plain pays one
	--  boolean rather than a path stringify and a field lookup on every read.
	if not self.Definition.HasTransforms then
		return Raw
	end

	local Field = self.Definition:GetField(PathUtil.ToString(PathValue))
	local Transform = Field ~= nil and Transforms.Get(Field.Transform) or nil

	if Transform ~= nil then
		return Transform.Decode(self, Field, Raw, self._Bound[Field.Key])
	end

	return Raw
end

function Replicator:Set(PathValue: PathUtil.PathValue, Value: any): boolean
	self:_AssertWritable()

	local Field = self:_Field(PathValue)
	self:_Validate(Field, Value)

	--  A transformed value is stored and compared as whatever Encode makes of it,
	--  never as the thing itself.
	local Transform = Transforms.Get(Field.Transform)
	local Stored = if Transform ~= nil then Transform.Encode(Value) else Value

	local Current = PathUtil.GetRaw(self:_Values(), Field.Path)

	--  Reference equality says nothing useful about a table, and skipping on it
	--  is exactly how an in-place mutation ends up never leaving the server.
	if Current == Stored and type(Stored) ~= "table" then
		return false
	end

	self:_Write(Field, Stored)
	self:_Bind(Field, Stored)
	self:_Fire(Field, Stored, Current)

	return true
end

function Replicator:SetMany(Values: {[string]: any}): boolean
	self:_AssertWritable()

	local Entries = {}

	for Key, Value in pairs(Values) do
		local Field = self:_Field(Key)
		self:_Validate(Field, Value)

		local Transform = Transforms.Get(Field.Transform)

		table.insert(Entries, {
			Field = Field,
			Value = if Transform ~= nil then Transform.Encode(Value) else Value,
		})
	end

	if #Entries == 0 then
		return false
	end

	return self:_Commit(Entries)
end

--  Resends current state even when unchanged. For pulling a client back in
--  line after a desync, not for batching.
function Replicator:Stream(PathValue: PathUtil.PathValue?): boolean
	self:_AssertWritable()

	local Values = self:_Values()
	local Entries = {}

	if PathValue ~= nil then
		local Field = self:_Field(PathValue)
		table.insert(Entries, {Field = Field, Value = PathUtil.GetRaw(Values, Field.Path)})
	else
		for _, Field in self.Definition:Fields() do
			table.insert(Entries, {Field = Field, Value = PathUtil.GetRaw(Values, Field.Path)})
		end
	end

	return self:_Commit(Entries, true)
end

function Replicator:OnSet(PathValue: PathUtil.PathValue, Callback: (any, any, string) -> ())
	if type(Callback) ~= "function" then
		Log.Error("OnSet expected a callback function")
	end

	local Segments = PathUtil.Normalize(PathValue)

	if #Segments == 0 then
		Log.Error(`OnSet needs a path -- use "**" to observe every field on "%s"`, self.Address)
	end

	self:_Compact()

	--  Matched once, here. The field set is frozen before any object exists, so
	--  a listener's targets cannot change after it registers.
	local Entry = {Callback = Callback, Connected = true}
	local Matched = 0

	for _, Field in self.Definition:Fields() do
		if not PathUtil.Match(Segments, Field.Path) then
			continue
		end

		local Bucket = self._Buckets[Field.Index]

		if Bucket == nil then
			Bucket = {}
			self._Buckets[Field.Index] = Bucket
		end

		Bucket[#Bucket + 1] = Entry
		Matched += 1
	end

	if IS_STUDIO and Matched == 0 then
		Log.Warn(
			`OnSet("%s") on "%s" matches no declared field, so it will never fire. Declared: %s`,
			PathUtil.ToString(Segments),
			self.Address,
			self.Definition:KeyList()
		)
	end

	local Owner = self
	local Connection = {Connected = true}

	function Connection:Disconnect()
		if not self.Connected then
			return
		end

		self.Connected = false
		Entry.Connected = false
		Owner._Stale = true
	end

	return Connection
end

function Replicator:IsAlive(): boolean
	return not self.Destroyed
end

function Replicator:Destroy()
	if self.Destroyed then
		return
	end

	if not Connector.IsServer then
		Log.Error(
			`"%s" cannot be destroyed on the client -- it tears down when the server destroys it`,
			self.Address
		)
	end

	self:_Teardown(true)
end

----------------------------------------------------------

return Replicator
