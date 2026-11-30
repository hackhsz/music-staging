--!strict
-- Every ByteNet packet, nested freely; Resolver flattens the tree into dotted paths.
-- ByteNet carries only ObjectScope's field writes here: asks and answers stay on the
-- RemoteEvents in RemoteContract.
--
-- Never branch this tree on RunService:IsServer(). Packet ids are keyed by name but
-- struct ids by creation order, so both sides must build the identical tree.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ByteNet = require(Shared.Packages.ByteNet)
local ObjectScopeTypes = require(Shared.Packages.ObjectScope.Types)
local Define = require(script.Parent.Define)

-- One packet per ObjectScope wire kind, so a field's value is encoded at its real
-- width. The kinds come from ObjectScope.Types, and one with no encoding here fails
-- at load instead of quietly riding Replica.
local OBJECT_SCOPE_KINDS = {
	UInt8 = ByteNet.uint8,
	UInt16 = ByteNet.uint16,
	UInt32 = ByteNet.uint32,
	Int8 = ByteNet.int8,
	Int16 = ByteNet.int16,
	Int32 = ByteNet.int32,
	Float32 = ByteNet.float32,
	Float64 = ByteNet.float64,
	String = ByteNet.string,
	Boolean = ByteNet.bool,
	Vector2 = ByteNet.vec2,
	Vector3 = ByteNet.vec3,
	CFrame = ByteNet.cframe,
	Instance = ByteNet.inst,
	-- A map is a count then key/value pairs and registers nothing, so unlike a struct
	-- it is safe to build outside the thunk.
	CooldownMap = ByteNet.map(ByteNet.string, ByteNet.float64),
	DamageMap = ByteNet.map(ByteNet.string, ByteNet.float64),
	FlagMap = ByteNet.map(ByteNet.string, ByteNet.bool),
}

local ObjectScope = {}

for _, kind in ObjectScopeTypes.WireKinds() do
	local valueType = (OBJECT_SCOPE_KINDS :: any)[kind]

	assert(valueType ~= nil, `[DanceDanceStep] ObjectScope wire kind "{kind}" has no ByteNet encoding`)

	ObjectScope[kind] = Define.Packet({
		Value = function()
			return ByteNet.struct({
				Object = ByteNet.uint32,
				Field = ByteNet.uint8,
				Value = valueType,
			})
		end,
		Direction = Define.ToClient,
	})
end

return {
	ObjectScope = ObjectScope,
}
