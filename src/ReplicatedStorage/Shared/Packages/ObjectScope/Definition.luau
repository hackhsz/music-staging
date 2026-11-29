--  ReplicatedStorage.Game.Shared.Network.ObjectScope.Definition
--
--  A class declares its replicated shape once, at module scope, before any
--  instance exists. Per-instance declaration would let two objects of the same
--  class disagree, and the wire only carries field keys -- so the manifest has
--  to be identical on both sides by construction.

local External = require(script.Parent.External)
local Log = require(script.Parent.Log)
local Types = require(script.Parent.Types)

----------------------------------------------------------

local PathUtil = External.Path

----------------------------------------------------------

export type Field = {
	Key: string,
	Path: {string | number},
	Type: Types.Descriptor,
	Default: any,
	Index: number,
	Wire: string?,
	Transform: string?,
	ObjectAddress: string?,
}

local Definition = {}
Definition.__index = Definition

local Registry: {[string]: any} = {}

----------------------------------------------------------

function Definition.new(Address: string)
	if type(Address) ~= "string" or Address == "" then
		Log.Error("Definition.new expected a non-empty Address")
	end

	if Registry[Address] ~= nil then
		Log.Error(`"%s" is already defined -- a class declares its shape exactly once`, Address)
	end

	local self = setmetatable({}, Definition)

	self.Address = Address
	self.Frozen = false
	self.HasTransforms = false

	self._Fields = {}
	self._ByKey = {}

	Registry[Address] = self

	return self
end

function Definition.Get(Address: string)
	return Registry[Address]
end

function Definition.All(): {[string]: any}
	return table.clone(Registry)
end

----------------------------------------------------------

function Definition:ReplicatedValue(PathValue: External.PathValue, Type: Types.Descriptor, Default: any?)
	if self.Frozen then
		Log.Error(`"%s" is frozen -- declare every ReplicatedValue at module scope, before the scope starts`, self.Address)
	end

	if not Types.IsDescriptor(Type) then
		Log.Error(`"%s": ReplicatedValue needs a Types descriptor, got %s`, self.Address, typeof(Type))
	end

	local Segments = PathUtil.Normalize(PathValue)

	if #Segments == 0 then
		Log.Error(`"%s": ReplicatedValue path cannot be empty`, self.Address)
	end

	local Key = PathUtil.ToString(Segments)

	if self._ByKey[Key] ~= nil then
		Log.Error(`"%s": "%s" is declared twice`, self.Address, Key)
	end

	--  One field nested inside another means a write to the outer one silently
	--  replaces the inner one's storage, so the pair is rejected outright.
	for _, Existing in self._Fields do
		if PathUtil.IsPrefix(Existing.Path, Segments) or PathUtil.IsPrefix(Segments, Existing.Path) then
			Log.Error(`"%s": "%s" overlaps the already declared "%s"`, self.Address, Key, Existing.Key)
		end
	end

	if Default ~= nil then
		local Ok, Reason = Type.Check(Default)

		if not Ok then
			Log.Error(`"%s": default for "%s" %s`, self.Address, Key, tostring(Reason))
		end
	end

	local Field: Field = {
		Key = Key,
		Path = Segments,
		Type = Type,
		Default = Default,
		Index = 0,
		Wire = Type.Wire,
		Transform = Type.Transform,
		ObjectAddress = Type.ObjectAddress,
	}

	table.insert(self._Fields, Field)
	self._ByKey[Key] = Field

	return self
end

--  Sorted rather than left in declaration order: both sides run the same module
--  so the order already matches, but sorting means a conditional declaration
--  shows up as a missing key instead of shifting every field after it.
function Definition:Freeze()
	if self.Frozen then
		return self
	end

	self.Frozen = true

	table.sort(self._Fields, function(Left, Right)
		return Left.Key < Right.Key
	end)

	--  Index is the field's identity on the wire and is sent as a single byte.
	if #self._Fields > 255 then
		Log.Error(`"%s" declares %d ReplicatedValues; the wire field index is one byte, so 255 is the limit`, self.Address, #self._Fields)
	end

	--  Checked once so Replicator:Get can skip resolving entirely for a class whose
	--  fields are all plain, which is most of them.
	for Index, Field in self._Fields do
		Field.Index = Index

		if Field.Transform ~= nil then
			self.HasTransforms = true
		end
	end

	return self
end

----------------------------------------------------------

function Definition:GetField(Key: string): Field?
	return self._ByKey[Key]
end

--  Fields are sorted at Freeze, so Index is the array position.
function Definition:GetFieldByIndex(Index: number): Field?
	return self._Fields[Index]
end

function Definition:Fields(): {Field}
	return self._Fields
end

function Definition:TransformFields(): {Field}
	local Result = {}

	for _, Field in self._Fields do
		if Field.Transform ~= nil then
			table.insert(Result, Field)
		end
	end

	return Result
end

function Definition:KeyList(): string
	local Keys = table.create(#self._Fields)

	for Index, Field in self._Fields do
		Keys[Index] = Field.Key
	end

	if #Keys == 0 then
		return "(none declared)"
	end

	return table.concat(Keys, ", ")
end

--  Containers are always built, even when the leaf has no default, because
--  Replica:Set and Replica:SetValues both walk to an existing parent table.
function Definition:BuildDefaults(): {[any]: any}
	local Result = {}

	for _, Field in self._Fields do
		local Container = Result

		for Index = 1, #Field.Path - 1 do
			local Key = Field.Path[Index]
			local Next = Container[Key]

			if Next == nil then
				Next = {}
				Container[Key] = Next
			end

			Container = Next
		end

		local Default = if Field.Default ~= nil then Field.Default else Types.Default(Field.Type)

		if Default ~= nil then
			Container[Field.Path[#Field.Path]] = Default
		end
	end

	return Result
end

----------------------------------------------------------

return Definition
