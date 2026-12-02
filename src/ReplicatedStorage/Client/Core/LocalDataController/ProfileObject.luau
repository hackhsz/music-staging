--!strict
-- The local player's profile: the public half the server replicates. Its reads come from
-- Metamethods.__index__ (object:Get, object:OnSet, object:Observe...), and every other module in
-- Metamethods is mounted at object.Methods.<Name>, the reading twin of the server's module of
-- the same name. Nothing here writes to the server: a change is asked for by a controller.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Path = require(Shared:WaitForChild("Utility"):WaitForChild("Path"))
local Signal = require(Shared:WaitForChild("Utility"):WaitForChild("Signal"))

local Metamethods = script.Parent.Metamethods
local __index__ = require(Metamethods:WaitForChild("__index__")) :: any

local ProfileObject = {}
ProfileObject.__index = ProfileObject

local mounted: { [string]: any } = {}
local order: { string } = {}

for _, module in Metamethods:GetChildren() do
	if module:IsA("ModuleScript") and module.Name ~= "__index__" then
		mounted[module.Name] = require(module) :: any
		table.insert(order, module.Name)
	end
end

-- GetChildren order is not guaranteed, and OnStart runs in it.
table.sort(order)

for name, method in __index__ do
	if string.sub(name, 1, 1) ~= "_" then
		assert(ProfileObject[name] == nil, `__index__.{name} collides with a ProfileObject method`)
		ProfileObject[name] = method
	end
end

local function bindMethods(self: any, module: any): { [string]: any }
	local bound = {}

	for name, method in module do
		if type(method) == "function" then
			bound[name] = function(_, ...)
				return method(self, ...)
			end
		end
	end

	return bound
end

-- Signal connections and Replica connections dispose under different names.
local function dispose(connection: any)
	if type(connection) ~= "table" then
		return
	end

	if type(connection.Disconnect) == "function" then
		connection:Disconnect()
	elseif type(connection.Destroy) == "function" then
		connection:Destroy()
	end
end

function ProfileObject.new(player: Player, replica: any)
	local self = setmetatable({}, ProfileObject) :: any

	self.Player = player
	self.Replica = replica
	self.Public = replica.Data
	self.Methods = {}
	self.Connections = {}
	self.Destroyed = false

	self.Loaded = Signal.new()
	self.Released = Signal.new()

	self._Listeners = { Exact = {}, Wildcard = {} }

	return self
end

function ProfileObject.IsActive(self: any): boolean
	return not self.Destroyed and self.Replica ~= nil and self.Replica:IsActive()
end

-- The server's writes are replayed through the listeners a local Set uses, so a reader cannot
-- tell the two apart.
function ProfileObject.CreateConnections(self: any)
	table.insert(
		self.Connections,
		self.Replica:OnChange(function(action: string, changed: any, param1: any, param2: any)
			local segments = Path.Normalize(changed)

			if action == "Set" then
				__index__._NotifyTree(self, segments, param1, param2)
			elseif action == "SetValues" then
				for key, value in param1 do
					__index__._NotifyTree(self, Path.Push(segments, key), value, nil)
				end
			else
				-- TableInsert and TableRemove both land as a change on the array itself.
				__index__._NotifyTree(self, segments, Path.GetRaw(self.Public, segments), nil)
			end
		end)
	)

	table.insert(
		self.Connections,
		self.Replica.Maid:Add(function()
			self.Released:Fire("ReplicaDestroyed")
		end)
	)
end

function ProfileObject.MountMethods(self: any)
	for name, module in mounted do
		self.Methods[name] = bindMethods(self, module)
	end
end

-- Every module still starts when one fails: a client has nothing to abort into.
function ProfileObject.StartMethods(self: any): (boolean, { string })
	local failed = {}

	for _, name in order do
		local start = mounted[name].OnStart

		if type(start) == "function" then
			local ok, err = xpcall(start, debug.traceback, self)

			if not ok then
				table.insert(failed, name)
				warn(`[DanceDanceStep] LocalData {name}.OnStart failed\n{err}`)
			end
		end
	end

	return #failed == 0, failed
end

function ProfileObject.Destroy(self: any)
	if self.Destroyed then
		return
	end

	self.Destroyed = true

	for _, name in order do
		local release = mounted[name].OnRelease

		if type(release) == "function" then
			local ok, err = xpcall(release, debug.traceback, self)

			if not ok then
				warn(`[DanceDanceStep] LocalData {name}.OnRelease failed\n{err}`)
			end
		end
	end

	for _, connection in self.Connections do
		dispose(connection)
	end

	table.clear(self.Connections)
	table.clear(self.Methods)
	table.clear(self._Listeners.Exact)
	table.clear(self._Listeners.Wildcard)

	self.Loaded:DisconnectAll()
	self.Released:DisconnectAll()

	self.Replica = nil
	self.Public = nil
end

return ProfileObject
