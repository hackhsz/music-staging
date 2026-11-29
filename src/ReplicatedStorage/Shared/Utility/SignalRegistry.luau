--!strict
-- A set of named signals, declared once as a nested table and addressed by dotted
-- path ("Player.OnPlayerAdded"). Server.Network.Signals and Client.Network.Signals
-- are the two registries; the declaration is the list of what can happen.
local Path = require(script.Parent.Path)
local Signal = require(script.Parent.Signal)

export type Registry = {
	Get: (self: Registry, path: Path.PathValue) -> any,
	On: (self: Registry, path: Path.PathValue, callback: (...any) -> ()) -> any,
	Fire: (self: Registry, path: Path.PathValue, ...any) -> (),
	Paths: (self: Registry) -> { string },
}

local SignalRegistry = {}
SignalRegistry.__index = SignalRegistry

local function flatten(node: { [any]: any }, prefix: string, into: { [string]: any }): { [string]: any }
	for key, value in node do
		local address = if prefix == "" then tostring(key) else `{prefix}.{key}`

		-- A signal is a table too, so the two are told apart by what they can do.
		if type(value) == "table" and type(value.Connect) ~= "function" then
			flatten(value, address, into)
		else
			into[address] = value
		end
	end

	return into
end

function SignalRegistry.new(declared: { [string]: any }): Registry
	return setmetatable({ signals = flatten(declared, "", {}) }, SignalRegistry) :: any
end

function SignalRegistry.Get(self: any, path: Path.PathValue): any
	local key = Path.ToString(path)
	local signal = self.signals[key]

	if signal == nil then
		warn(`[DanceDanceStep] No signal is declared at {key}; declare it before listening to it`)
		signal = Signal.new()
		self.signals[key] = signal
	end

	return signal
end

function SignalRegistry.On(self: any, path: Path.PathValue, callback: (...any) -> ()): any
	return self:Get(path):Connect(callback)
end

function SignalRegistry.Fire(self: any, path: Path.PathValue, ...: any)
	local signal = self.signals[Path.ToString(path)]

	if signal ~= nil then
		signal:Fire(...)
	end
end

function SignalRegistry.Paths(self: any): { string }
	local paths = {}

	for key in self.signals do
		table.insert(paths, key)
	end

	table.sort(paths)

	return paths
end

return SignalRegistry
