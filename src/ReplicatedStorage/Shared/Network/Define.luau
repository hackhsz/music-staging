--!strict
-- Declares a ByteNet packet for Packets, ported from AB Testing Place.
local Define = {}

export type Direction = "ToServer" | "ToClient"

export type PacketProps = {
	Value: () -> any,
	Direction: Direction | { Direction },
	Reliability: ("reliable" | "unreliable")?,
}

Define.ToServer = "ToServer" :: Direction
Define.ToClient = "ToClient" :: Direction

local function toSet(direction: any): { [string]: boolean }
	local set = {}

	if type(direction) == "string" then
		set[direction] = true
	elseif type(direction) == "table" then
		for _, name in direction do
			set[name] = true
		end
	end

	assert(set.ToServer or set.ToClient, "Define.Packet requires Direction of ToServer and/or ToClient")

	return set
end

-- Value is a thunk, not a value: ByteNet's composite types (struct, array, map,
-- optional) register themselves against the namespace being built and read their
-- ids from it, so they only work inside the defineNamespace callback.
function Define.Packet(props: PacketProps)
	assert(type(props.Value) == "function", "Define.Packet expects Value to be a function returning a ByteNet type")

	return {
		__Packet = true,
		Value = props.Value,
		Direction = toSet(props.Direction),
		Reliability = props.Reliability,
	}
end

return Define
