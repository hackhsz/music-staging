--!strict
--  ReplicatedStorage.Game.Shared.Network.ObjectScope.Types
--
--  Type descriptors for ReplicatedValue declarations. Two jobs: give the
--  declaration site something autocompletable, and reject at the write
--  boundary anything a Replica remote would mangle or drop.

----------------------------------------------------------

--  Wire names the ByteNet packet that carries this type. Nil means there is no
--  compact encoding for it, and writes fall back to the legacy Replica remote.
--
--  Transform names an entry in ObjectScope.Transforms and marks a field whose
--  stored form is not its read form -- an id on the wire, something resolved on
--  the way out. Kept as a name rather than the implementation so this module
--  keeps requiring nothing, which is what lets the shape-describing modules load
--  without a transport.
export type Descriptor = {
	Name: string,
	Default: any,
	Optional: boolean?,
	Wire: string?,
	Transform: string?,
	ObjectAddress: string?,
	Description: string?,
	Check: (Value: any) -> (boolean, string?),
}

local Types = {}

----------------------------------------------------------
-- Replication safety
----------------------------------------------------------

--  Mirrors what the Replica remotes actually accept. Metatables and functions
--  are the two that bite hardest: the first silently arrives as a plain table,
--  the second throws inside FireClient far from the code that caused it.
local function Inspect(Value: any, Seen: {[any]: boolean}, Trail: string): (boolean, string?)
	local Kind = typeof(Value)

	if Kind == "function" or Kind == "thread" then
		return false, `{Trail} holds a {Kind}, which cannot cross a remote`
	end

	if Kind ~= "table" then
		return true
	end

	if Seen[Value] then
		return false, `{Trail} is cyclic`
	end

	if getmetatable(Value :: any) ~= nil then
		return false, `{Trail} has a metatable, which does not survive replication`
	end

	Seen[Value] = true

	local NumericCount = 0
	local HighestIndex = 0
	local HasStringKey = false

	for Key, Child in pairs(Value) do
		local KeyKind = typeof(Key)

		if KeyKind == "number" then
			NumericCount += 1
			HighestIndex = math.max(HighestIndex, Key)
		elseif KeyKind == "string" then
			HasStringKey = true
		else
			return false, `{Trail} has a {KeyKind} key, which cannot replicate`
		end

		local Ok, Reason = Inspect(Child, Seen, `{Trail}.{tostring(Key)}`)

		if not Ok then
			return false, Reason
		end
	end

	if NumericCount > 0 and HasStringKey then
		return false, `{Trail} mixes array and dictionary keys, which does not replicate reliably`
	end

	if NumericCount > 0 and HighestIndex ~= NumericCount then
		return false, `{Trail} is a numeric table with gaps, which cannot replicate`
	end

	Seen[Value] = nil

	return true
end

function Types.IsReplicable(Value: any): (boolean, string?)
	return Inspect(Value, {}, "value")
end

----------------------------------------------------------
-- Primitives
----------------------------------------------------------

local function Primitive(Name: string, TypeName: string, Default: any, Wire: string?, Description: string): Descriptor
	return {
		Name = Name,
		Default = Default,
		Wire = Wire,
		Description = Description,
		Check = function(Value: any): (boolean, string?)
			if typeof(Value) == TypeName then
				return true
			end

			return false, `expected {Name}, got {typeof(Value)}`
		end,
	}
end

--  Range is enforced, not just integer-ness: a value that overflows its wire
--  width would be truncated silently by ByteNet rather than rejected.
local function Sized(Name: string, Minimum: number, Maximum: number, Bytes: number): Descriptor
	return {
		Name = Name,
		Default = 0,
		Wire = Name,
		Description = `whole number {Minimum} to {Maximum} | ByteNet, {Bytes} byte(s)`,
		Check = function(Value: any): (boolean, string?)
			if type(Value) ~= "number" then
				return false, `expected {Name}, got {typeof(Value)}`
			end

			if Value % 1 ~= 0 then
				return false, `expected {Name}, got the fractional {Value}`
			end

			if Value < Minimum or Value > Maximum then
				return false, `{Value} is outside {Name} range {Minimum} to {Maximum}`
			end

			return true
		end,
	}
end

----------------------------------------------------------
-- ByteNet-backed
----------------------------------------------------------

--- Whole number 0 to 255. ByteNet, 1 byte.
Types.UInt8 = Sized("UInt8", 0, 255, 1)

--- Whole number 0 to 65535. ByteNet, 2 bytes.
Types.UInt16 = Sized("UInt16", 0, 65535, 2)

--- Whole number 0 to 4294967295. ByteNet, 4 bytes.
Types.UInt32 = Sized("UInt32", 0, 4294967295, 4)

--- Whole number -128 to 127. ByteNet, 1 byte.
Types.Int8 = Sized("Int8", -128, 127, 1)

--- Whole number -32768 to 32767. ByteNet, 2 bytes.
Types.Int16 = Sized("Int16", -32768, 32767, 2)

--- Whole number -2147483648 to 2147483647. ByteNet, 4 bytes.
Types.Int32 = Sized("Int32", -2147483648, 2147483647, 4)

--- Number, roughly 7 significant digits. ByteNet, 4 bytes.
Types.Float32 = Primitive("Float32", "number", 0, "Float32", "single-precision number | ByteNet, 4 bytes")

--- Number, full precision. ByteNet, 8 bytes.
Types.Float64 = Primitive("Float64", "number", 0, "Float64", "double-precision number | ByteNet, 8 bytes")

--- Any number, no declared width. Sent as Float64. ByteNet, 8 bytes.
Types.Number = Primitive("Number", "number", 0, "Float64", "unsized number, sent as Float64 | ByteNet, 8 bytes -- declare a sized type to shrink it")

--- Text. ByteNet, length-prefixed.
Types.String = Primitive("String", "string", "", "String", "text | ByteNet, length-prefixed")

--- true or false. ByteNet, 1 byte.
Types.Boolean = Primitive("Boolean", "boolean", false, "Boolean", "true or false | ByteNet, 1 byte")

--- Vector2. ByteNet, 8 bytes.
Types.Vector2 = Primitive("Vector2", "Vector2", Vector2.zero, "Vector2", "Vector2 | ByteNet, 8 bytes")

--- Vector3. ByteNet, 12 bytes.
Types.Vector3 = Primitive("Vector3", "Vector3", Vector3.zero, "Vector3", "Vector3 | ByteNet, 12 bytes")

--- CFrame. ByteNet.
Types.CFrame = Primitive("CFrame", "CFrame", CFrame.identity, "CFrame", "CFrame | ByteNet")

--- Whole number, 4 bytes signed. ByteNet.
Types.Integer = Sized("Int32", -2147483648, 2147483647, 4)

--- Instance reference. ByteNet, but it rides the reference table, capped at 255 per frame.
--- A hard reference: a client that has not streamed the instance in gets nil and is
--- never told when it arrives. Use CollectedInstance for anything that streams.
Types.Instance = Primitive("Instance", "Instance", nil, "Instance", "Instance reference | ByteNet reference table, max 255 per frame -- does not survive streaming")

--- Instance carried as a collector id rather than a reference, so it resolves
--- whenever it streams in and reads the same on both sides. ByteNet, length-prefixed
--- string. Reads back as a collector handle: :Get() for the instance, :OnChange()
--- for the moment it arrives.
Types.CollectedInstance = {
	Name = "CollectedInstance",
	Default = "",
	Optional = true,
	Wire = "String",
	Transform = "CollectedInstance",
	Description = "instance by collector id | ByteNet string -- resolves whenever it streams in",
	Check = function(Value: any): (boolean, string?)
		if Value == nil or typeof(Value) == "Instance" then
			return true
		end

		if type(Value) == "table" and type((Value :: any).Id) == "string" then
			return true
		end

		return false, `expected an Instance or a collector handle, got {typeof(Value)}`
	end,
} :: Descriptor

----------------------------------------------------------
-- Named composites -- ByteNet-backed
----------------------------------------------------------

--  Packets builds one packet per wire kind and a packet's struct is fixed, so a
--  composite can only ride the wire under a concrete named kind. Types.Map and
--  friends stay legacy because they are constructors: they describe unlimited
--  shapes, and there is no single packet any one of them maps to.
--
--  Adding one of these is two edits, and the assert in Packets keeps them honest:
--  a kind declared here with no encoding there fails at load.

--- Path -> absolute expiry timestamp. ByteNet map(string, float64).
--- Measured 25 bytes per entry at 16-character paths; the key is over half of it.
Types.CooldownMap = {
	Name = "CooldownMap",
	Wire = "CooldownMap",
	Description = "path -> expiry timestamp | ByteNet, map(string, float64), ~25 bytes per entry",
	Default = function()
		return {}
	end,
	Check = function(Value: any): (boolean, string?)
		if type(Value) ~= "table" then
			return false, `expected CooldownMap, got {typeof(Value)}`
		end

		for Key, Expiry in pairs(Value) do
			if type(Key) ~= "string" then
				return false, `CooldownMap keys must be normalized path strings, got {typeof(Key)}`
			end

			if type(Expiry) ~= "number" then
				return false, `CooldownMap value for "{Key}" must be a number, got {typeof(Expiry)}`
			end
		end

		return true
	end,
} :: Descriptor

--- Name -> flag. ByteNet map(string, bool).
--- A sparse SET with an explicit false: the absence of a key means "nothing said
--- about this one", which is what lets a reader fall back to whatever declares
--- the default, while a stored false overrides that default outright. A plain
--- set of names could not say the second thing.
Types.FlagMap = {
	Name = "FlagMap",
	Wire = "FlagMap",
	Description = "name -> flag | ByteNet, map(string, bool), ~18 bytes per entry",
	Default = function()
		return {}
	end,
	Check = function(Value: any): (boolean, string?)
		if type(Value) ~= "table" then
			return false, `expected FlagMap, got {typeof(Value)}`
		end

		for Key, Flag in pairs(Value) do
			if type(Key) ~= "string" then
				return false, `FlagMap keys must be strings, got {typeof(Key)}`
			end

			if type(Flag) ~= "boolean" then
				return false, `FlagMap value for "{Key}" must be a boolean, got {typeof(Flag)}`
			end
		end

		return true
	end,
} :: Descriptor

--- Attacker UserId -> total damage dealt. ByteNet map(string, float64).
--- The same wire shape as CooldownMap, and the reason a damage log stores one
--- number per attacker rather than a struct: a per-attacker record would be a
--- Map of Structs, which has no compact encoding and would ride the legacy remote.
Types.DamageMap = {
	Name = "DamageMap",
	Wire = "DamageMap",
	Description = "attacker UserId -> total dealt | ByteNet, map(string, float64), ~20 bytes per attacker",
	Default = function()
		return {}
	end,
	Check = function(Value: any): (boolean, string?)
		if type(Value) ~= "table" then
			return false, `expected DamageMap, got {typeof(Value)}`
		end

		for Key, Total in pairs(Value) do
			--  Stringified UserIds. A number key would arrive as a string anyway once
			--  it crossed, so it is rejected here rather than changing shape in flight.
			if type(Key) ~= "string" then
				return false, `DamageMap keys must be UserId strings, got {typeof(Key)}`
			end

			if type(Total) ~= "number" then
				return false, `DamageMap value for "{Key}" must be a number, got {typeof(Total)}`
			end
		end

		return true
	end,
} :: Descriptor

--- Key -> number, for a set of counters (Objects.Combat.PassiveCounter decides
--- the keys). The CooldownMap wire shape, so it rides that kind's packet: a
--- packet carries its object and field, never the descriptor, and a second kind
--- with the same encoding would only spend another packet id.
Types.CounterMap = {
	Name = "CounterMap",
	Wire = "CooldownMap",
	Description = "key -> number | ByteNet on the CooldownMap kind, map(string, float64), ~20 bytes per entry",
	Default = function()
		return {}
	end,
	Check = function(Value: any): (boolean, string?)
		if type(Value) ~= "table" then
			return false, `expected CounterMap, got {typeof(Value)}`
		end

		for Key, Number in pairs(Value) do
			if type(Key) ~= "string" then
				return false, `CounterMap keys must be strings, got {typeof(Key)}`
			end

			if type(Number) ~= "number" then
				return false, `CounterMap value for "{Key}" must be a number, got {typeof(Number)}`
			end
		end

		return true
	end,
} :: Descriptor

----------------------------------------------------------
-- LEGACY only -- no compact encoding, routed over the Replica remote
----------------------------------------------------------

--- Anything replicable. LEGACY -- no compact encoding.
Types.Any = {
	Name = "Any",
	Default = nil,
	Optional = true,
	Description = "any replicable value | LEGACY, no compact encoding",
	Check = function(Value: any): (boolean, string?)
		return Types.IsReplicable(Value)
	end,
} :: Descriptor

--- Color3. LEGACY -- no compact encoding.
Types.Color3 = Primitive("Color3", "Color3", Color3.new(), nil, "Color3 | LEGACY, no compact encoding")

--- UDim2. LEGACY -- no compact encoding.
Types.UDim2 = Primitive("UDim2", "UDim2", UDim2.new(), nil, "UDim2 | LEGACY, no compact encoding")

--- EnumItem. LEGACY -- no compact encoding.
Types.EnumItem = Primitive("EnumItem", "EnumItem", nil, nil, "EnumItem | LEGACY, no compact encoding")

----------------------------------------------------------
-- Combinators
----------------------------------------------------------

--  Composites stay on the legacy remote. A ByteNet packet has a fixed struct,
--  so a variable-shape value would have to travel as `unknown`, which drops it
--  into the reference table and costs more than the legacy path it replaced.

--- Inner value or nil. LEGACY -- no compact encoding.
function Types.Optional(Inner: Descriptor): Descriptor
	--  Wrapping would drop the transform and silently turn a resolving field into a
	--  raw id. Every transformed type already accepts nil, so this is never needed.
	if Inner.Transform ~= nil then
		error(`[Types] {Inner.Name} already accepts nil; wrapping it in Optional would drop its transform`, 2)
	end

	return {
		Name = `Optional<{Inner.Name}>`,
		Default = nil,
		Optional = true,
		Description = `{Inner.Name} or nil | LEGACY, no compact encoding`,
		Check = function(Value: any): (boolean, string?)
			if Value == nil then
				return true
			end

			return Inner.Check(Value)
		end,
	}
end

--- Sequential list of Inner. LEGACY -- no compact encoding.
function Types.Array(Inner: Descriptor): Descriptor
	return {
		Name = `Array<{Inner.Name}>`,
		Description = `list of {Inner.Name} | LEGACY, no compact encoding`,
		Default = function()
			return {}
		end,
		Check = function(Value: any): (boolean, string?)
			if type(Value) ~= "table" then
				return false, `expected Array<{Inner.Name}>, got {typeof(Value)}`
			end

			local Count = 0

			for _ in pairs(Value) do
				Count += 1
			end

			if Count ~= #Value then
				return false, `expected Array<{Inner.Name}> but the table has non-sequential keys`
			end

			for Index, Item in ipairs(Value) do
				local Ok, Reason = Inner.Check(Item)

				if not Ok then
					return false, `index {Index}: {Reason}`
				end
			end

			return true
		end,
	}
end

--- String-keyed table of Inner. LEGACY -- no compact encoding.
function Types.Map(Inner: Descriptor): Descriptor
	return {
		Name = `Map<{Inner.Name}>`,
		Description = `string-keyed {Inner.Name} | LEGACY, no compact encoding`,
		Default = function()
			return {}
		end,
		Check = function(Value: any): (boolean, string?)
			if type(Value) ~= "table" then
				return false, `expected Map<{Inner.Name}>, got {typeof(Value)}`
			end

			for Key, Item in pairs(Value) do
				if type(Key) ~= "string" then
					return false, `Map keys must be strings, got {typeof(Key)}`
				end

				local Ok, Reason = Inner.Check(Item)

				if not Ok then
					return false, `key "{Key}": {Reason}`
				end
			end

			return true
		end,
	}
end

--- Fixed shape of named fields. LEGACY -- no compact encoding.
function Types.Struct(Shape: {[string]: Descriptor}): Descriptor
	local FieldNames = {}

	for Key in pairs(Shape) do
		table.insert(FieldNames, Key)
	end

	table.sort(FieldNames)

	return {
		Name = `Struct<{table.concat(FieldNames, ",")}>`,
		Description = `fixed shape of {#FieldNames} field(s) | LEGACY, no compact encoding`,
		Default = function()
			local Result = {}

			for Key, Inner in pairs(Shape) do
				Result[Key] = Types.Default(Inner)
			end

			return Result
		end,
		Check = function(Value: any): (boolean, string?)
			if type(Value) ~= "table" then
				return false, `expected a Struct, got {typeof(Value)}`
			end

			for Key, Inner in pairs(Shape) do
				local Ok, Reason = Inner.Check(Value[Key])

				if not Ok then
					return false, `field "{Key}": {Reason}`
				end
			end

			for Key in pairs(Value) do
				if Shape[Key] == nil then
					return false, `field "{tostring(Key)}" is not part of this Struct`
				end
			end

			return true
		end,
	}
end

----------------------------------------------------------

function Types.IsDescriptor(Value: any): boolean
	return type(Value) == "table" and type(Value.Name) == "string" and type(Value.Check) == "function"
end

----------------------------------------------------------
-- Object references
----------------------------------------------------------

--  Duck-typed rather than requiring Replicator, which would be a cycle. Accepts
--  a replicator or anything holding one, so a class instance passes as itself.
function Types.AsReplicator(Value: any)
	if type(Value) ~= "table" then
		return nil
	end

	if type(Value.UniqueID) == "string" and type(Value.Nid) == "number" then
		return Value
	end

	local Inner = Value.Replicator

	if type(Inner) == "table" and type(Inner.UniqueID) == "string" and type(Inner.Nid) == "number" then
		return Inner
	end

	return nil
end

--- Reference to another replicated object. ByteNet, 4 bytes -- only the id crosses.
--- Pass an Address to reject a reference to the wrong class at the write boundary.
function Types.Object(Address: string?): Descriptor
	return {
		Name = if Address ~= nil then `Object<{Address}>` else "Object",
		Default = nil,
		--  A reference is naturally unset, and zero is the absent id on the wire
		--  because Nid counts from one.
		Optional = true,
		Wire = "UInt32",
		Transform = "Object",
		ObjectAddress = Address,
		Description = `reference to {Address or "another replicated object"} | ByteNet, 4 bytes -- the id crosses, never the value`,
		Check = function(Value: any): (boolean, string?)
			if Value == nil then
				return true
			end

			local Replicator = Types.AsReplicator(Value)

			if Replicator == nil then
				return false, `expected a replicated object, got {typeof(Value)}`
			end

			if Address ~= nil and Replicator.Address ~= Address then
				return false, `expected {Address}, got {tostring(Replicator.Address)}`
			end

			return true
		end,
	}
end

----------------------------------------------------------

function Types.SupportsWire(Descriptor: Descriptor): boolean
	return Descriptor.Wire ~= nil
end

--  The canonical list of wire kinds, and the reason it lives here rather than
--  next to the packets: Packets builds one packet per entry and asserts it has
--  an encoding, so a type declaring a kind nothing can carry fails at load
--  instead of silently falling back to the legacy remote.
local WireKinds: {string}? = nil

function Types.WireKinds(): {string}
	if WireKinds ~= nil then
		return WireKinds
	end

	local Seen = {}
	local Result = {}

	for _, Value in pairs(Types) do
		if type(Value) ~= "table" or type((Value :: any).Check) ~= "function" then
			continue
		end

		local Kind = (Value :: any).Wire

		if Kind ~= nil and not Seen[Kind] then
			Seen[Kind] = true
			table.insert(Result, Kind)
		end
	end

	table.sort(Result)
	WireKinds = Result

	return Result
end

function Types.Describe(Descriptor: Descriptor): string
	return `{Descriptor.Name}: {Descriptor.Description or "no description"}`
end

--  Table defaults are declared as builders so every object gets its own copy
--  instead of sharing one table across every instance of the class.
function Types.Default(Descriptor: Descriptor): any
	local Value = Descriptor.Default

	if type(Value) == "function" then
		return Value()
	end

	return Value
end

----------------------------------------------------------

return Types
