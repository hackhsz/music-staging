--  ReplicatedStorage.Game.Shared.Network.ObjectScope.Transforms
--
--  A field whose stored form is not its read form. The wire carries something
--  small and stable -- an id -- and each side turns that back into whatever the
--  reader actually wants.
--
--  Encode and Decode are the two halves of that. Bind and Unbind exist because a
--  decoded value can outlive a single read: an object reference has to watch for
--  its target arriving, and whatever it holds has to be released when the field
--  is rewritten or the object is torn down.
--
--  Decode is handed the field's bound entry as well as the stored value, so a
--  transform whose read form is per-field state can answer without reaching into
--  the replicator, and can tell a current value from a stale one.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(script.Parent.Log)
local Resolver = require(script.Parent.Resolver)
local Types = require(script.Parent.Types)

local persistentcollector = require(ReplicatedStorage.Shared.Packages.persistentcollector)

----------------------------------------------------------

--  Zero is the absent reference. Nid counts from one, so it can never collide
--  with a real object, and UInt32 has no way to carry nil.
local NO_REFERENCE = 0

local Registry = {}
local Transforms = {}

----------------------------------------------------------
-- Object references
----------------------------------------------------------

local ObjectTransform = {}

function ObjectTransform.Encode(Value: any): number
	if Value == nil then
		return NO_REFERENCE
	end

	local Target = Types.AsReplicator(Value)

	return if Target ~= nil then Target.Nid else NO_REFERENCE
end

function ObjectTransform.Decode(_Owner: any, _Field: any, Stored: any, _Entry: any): any
	return Resolver.FromNid(Stored)
end

--  The watcher is what makes a forward reference work: a listener that saw nil
--  because the target had not arrived is fired again when it does.
function ObjectTransform.Bind(Owner: any, Field: any, Stored: any): any
	local Target = if type(Stored) == "number" and Stored ~= NO_REFERENCE then Stored else nil

	if Target == nil then
		return nil
	end

	local Dispose = Resolver.Watch(Target, function(Handle)
		Owner:_Fire(Field, if Handle ~= nil then Target else NO_REFERENCE, nil)
	end)

	--  Linked after the watcher so a reader woken by the link already sees it.
	Resolver.Link(Owner, Field.Key, Target)

	return {Nid = Target, Dispose = Dispose}
end

function ObjectTransform.Unbind(Owner: any, Field: any, State: any)
	Resolver.Unlink(Owner, Field.Key, State.Nid)
	State.Dispose()
end

Registry.Object = ObjectTransform

----------------------------------------------------------
-- Instances, carried as a collector id
----------------------------------------------------------

local NO_INSTANCE = ""

local CollectedTransform = {}

--  Accepts the instance or an already-wrapped handle, the same way the object
--  transform accepts a replicator or anything holding one.
function CollectedTransform.Encode(Value: any): string
	if Value == nil then
		return NO_INSTANCE
	end

	if typeof(Value) == "Instance" then
		return persistentcollector.wrap(Value).Id
	end

	if type(Value) == "table" and type(Value.Id) == "string" then
		return Value.Id
	end

	return NO_INSTANCE
end

--  Only the value the field currently holds resolves to the live handle. A stale
--  one reads nil rather than being handed a handle that was already destroyed,
--  which is what an OnSet listener sees as the old value.
function CollectedTransform.Decode(_Owner: any, _Field: any, Stored: any, Entry: any): any
	if Entry == nil or Entry.Stored ~= Stored then
		return nil
	end

	return Entry.State
end

function CollectedTransform.Bind(_Owner: any, _Field: any, Stored: any): any
	if type(Stored) ~= "string" or Stored == NO_INSTANCE then
		return nil
	end

	--  Resolves immediately on the server, where the instance is already here, and
	--  whenever it streams in on a client. Same handle either way.
	return persistentcollector.resolve(Stored)
end

function CollectedTransform.Unbind(_Owner: any, _Field: any, State: any)
	State:Destroy()
end

Registry.CollectedInstance = CollectedTransform

----------------------------------------------------------

--  Nil means a plain field, which is most of them, so this is the cheap answer
--  on the hot path rather than a lookup.
function Transforms.Get(Name: string?)
	if Name == nil then
		return nil
	end

	local Found = Registry[Name]

	if Found == nil then
		Log.Error(`"%s" is not a registered transform. Registered: %s`, Name, table.concat(Transforms.Names(), ", "))
	end

	return Found
end

function Transforms.Names(): {string}
	local Names = {}

	for Name in Registry do
		table.insert(Names, Name)
	end

	table.sort(Names)

	return Names
end

----------------------------------------------------------

return Transforms
