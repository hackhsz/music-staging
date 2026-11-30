--!strict
-- Builds every packet in Packets into one ByteNet namespace. Ported from AB Testing
-- Place.
--
-- Separate from Resolver because it yields on the client until the server has
-- replicated the packet ids. A module body runs once even when it yields, so require
-- is the guard: defineNamespace must never run twice or every id shifts.
--
-- Iteration is over the sorted Resolver.Paths, never pairs(Definitions): ByteNet keys
-- packets by name but structs by creation order, so a different order on the client
-- would map struct fields to the wrong values without an error.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ByteNet = require(Shared.Packages.ByteNet)
local Resolver = require(script.Parent.Resolver)

local NAMESPACE_NAME = "Game"
-- Where ByteNet publishes a namespace's ids: a StringValue named after it, made by
-- the server's defineNamespace.
local STORAGE_NAME = "BytenetStorage"

-- ByteNet's client waits for the storage folder, then reads the namespace value with
-- a bare FindFirstChild, so a client that gets here before the server has defined its
-- side (every Studio session) would read nil. Waited for here, and for the value to
-- have been written: an empty one throws in ByteNet's JSONDecode just the same.
if RunService:IsClient() then
	local value = ReplicatedStorage:WaitForChild(STORAGE_NAME):WaitForChild(NAMESPACE_NAME) :: StringValue

	while value.Value == "" do
		value.Changed:Wait()
	end
end

return ByteNet.defineNamespace(NAMESPACE_NAME, function()
	local built = {}

	for _, key in Resolver.Paths do
		local definition = Resolver.Definitions[key]

		built[key] = ByteNet.definePacket({
			value = definition.Value(),
			reliabilityType = definition.Reliability,
		})
	end

	return built
end)
