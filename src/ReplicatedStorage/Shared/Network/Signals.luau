--!strict
-- The ByteNet signal registry: each packet path re-fired by the one listener in the
-- client's NetworkController, so code subscribes by path and never calls a packet's
-- append-only listen itself. A typo errors, naming the nearest real paths.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Utility.Signal)
local Resolver = require(script.Parent.Resolver)

local registry: { [string]: any } = {}

local ByteNetSignals = {}

function ByteNetSignals.Get(_self: any, pathValue: any): any
	local key = Resolver:Assert(pathValue)
	local signal = registry[key]

	if not signal then
		signal = Signal.new()
		registry[key] = signal
	end

	return signal
end

function ByteNetSignals.On(self: any, pathValue: any, callback: (...any) -> ()): any
	return self:Get(pathValue):Connect(callback)
end

return {
	ByteNet = ByteNetSignals,
}
