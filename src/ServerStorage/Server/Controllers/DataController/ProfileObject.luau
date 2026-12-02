--!strict
-- One player's loaded profile. Its own reads and writes come from Metamethods.__index__
-- (object:Set, object:Get, object:OnSet...), and every other module in Metamethods is mounted at
-- object.Methods.<Name>, each the only writer of the roots it owns, as in Methods.Wallet:Add(50, reason).
-- A module may have OnStart(object), run in name order once the profile is registered and before
-- it is announced loaded, and OnRelease(object), run as the player leaves, before the final save.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Utility"):WaitForChild("Signal"))
local Hooks = require(script.Parent.Hooks)
local Template = require(script.Parent.Template)

local Metamethods = script.Parent.Metamethods
local __index__ = require(Metamethods:WaitForChild("__index__")) :: any

-- Anything still inside an OnRelease by then is abandoned: the profile is released regardless.
local RELEASE_TIMEOUT = 3
local DESTROY_DELAY = 3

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
	assert(ProfileObject[name] == nil, `__index__.{name} collides with a ProfileObject method`)
	ProfileObject[name] = method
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

local function publicView(data: { [string]: any }): { [string]: any }
	local view = {}

	for key, value in data do
		if not Template.Private[key] then
			view[key] = value
		end
	end

	return view
end

function ProfileObject.new(player: Player, profile: any)
	local self = setmetatable({}, ProfileObject) :: any

	self.Player = player
	self.Profile = profile
	self.Data = profile.Data
	self.Public = publicView(profile.Data)
	self.Replica = nil
	self.Methods = {}
	self.Connections = {}
	self.DestroyDelay = DESTROY_DELAY

	self.Loaded = Signal.new()
	self.Released = Signal.new()
	self.Destroying = Signal.new()

	-- Ready is the Loaded moment as a fact, for anyone who arrives after it fired.
	self.Ready = false
	self.Releasing = false
	self.Destroyed = false
	-- Set by MarkForReset and read once as the session ends: the save is then a fresh template.
	self.ResetOnRelease = false
	-- Written since the last save; the controller's autosave saves only these.
	self.Dirty = false
	self._ChangeQueued = false

	self._Listeners = { Exact = {}, Wildcard = {} }

	return self
end

-- Every write lands here. Saving is sooner for a dirty profile, and the profile view, the arena
-- and the leaderstats hear one change a frame however many writes it had.
function ProfileObject._Changed(self: any)
	self.Dirty = true

	if self._ChangeQueued then
		return
	end

	self._ChangeQueued = true

	task.defer(function()
		self._ChangeQueued = false

		if not self.Destroyed then
			Hooks.OnProfileChanged(self.Player)
		end
	end)
end

-- Wipe this profile when it is released: everything written on the way out still lands on the
-- old data, then the session ends on a fresh template. Ending the session (a kick) is the
-- caller's.
function ProfileObject.MarkForReset(self: any)
	self.ResetOnRelease = true

	return self
end

function ProfileObject.IsActive(self: any): boolean
	return not self.Destroyed and self.Profile ~= nil and self.Profile:IsActive()
end

-- Loaded, prepared and not on its way out.
function ProfileObject.IsReady(self: any): boolean
	return self.Ready and not self.Releasing and self:IsActive()
end

function ProfileObject.FinishLoading(self: any)
	if self.Ready or self.Destroyed then
		return
	end

	self.Ready = true
	self.Loaded:Fire()
end

function ProfileObject.WaitForReadyAsync(self: any, timeout: number?): boolean
	local deadline = os.clock() + (timeout or 30)

	while not self.Ready and os.clock() < deadline do
		if self.Destroyed or self.Releasing or self.Player.Parent ~= Players then
			break
		end

		task.wait()
	end

	return self:IsReady()
end

function ProfileObject.CreateConnections(self: any)
	-- OnSessionEnd fires for this server's own EndSession too, so it is only a takeover when the
	-- controller has not already flagged the release.
	table.insert(
		self.Connections,
		self.Profile.OnSessionEnd:Connect(function()
			self.Released:Fire(if self.Releasing then "Released" else "SessionEnded")
		end)
	)
end

function ProfileObject.MountMethods(self: any)
	for name, module in mounted do
		self.Methods[name] = bindMethods(self, module)
	end
end

-- Sequential: a module that yields to finish setting up delays Loaded, which is the point. A
-- failure leaves the profile half-prepared, so the caller ends the load.
function ProfileObject.StartMethods(self: any): (boolean, string?, string?)
	for _, name in order do
		local start = mounted[name].OnStart

		if type(start) == "function" then
			local ok, err = xpcall(start, debug.traceback, self)

			if not ok then
				return false, name, tostring(err)
			end
		end
	end

	return true, nil, nil
end

-- Concurrent: independent final writes, and the player is already leaving. Whatever has not
-- finished by the deadline is abandoned and reported.
function ProfileObject.ReleaseMethods(self: any, timeout: number?): (boolean, { string })
	local pending: { [string]: boolean } = {}

	for _, name in order do
		local release = mounted[name].OnRelease

		if type(release) == "function" then
			pending[name] = true

			task.spawn(function()
				local ok, err = xpcall(release, debug.traceback, self)

				if not ok then
					warn(`[DanceDanceStep] {self.Player.Name}: {name}.OnRelease failed\n{err}`)
				end

				pending[name] = nil
			end)
		end
	end

	local deadline = os.clock() + (timeout or RELEASE_TIMEOUT)

	while next(pending) ~= nil and os.clock() < deadline do
		task.wait()
	end

	local abandoned = {}

	for name in pending do
		table.insert(abandoned, name)
	end

	table.sort(abandoned)

	return #abandoned == 0, abandoned
end

function ProfileObject.Destroy(self: any)
	if self.Destroyed then
		return
	end

	self.Destroyed = true
	self.Destroying:Fire()

	for _, connection in self.Connections do
		connection:Disconnect()
	end

	table.clear(self.Connections)
	table.clear(self.Methods)
	table.clear(self._Listeners.Exact)
	table.clear(self._Listeners.Wildcard)

	self.Loaded:DisconnectAll()
	self.Released:DisconnectAll()
	self.Destroying:DisconnectAll()

	self.Replica = nil
	self.Profile = nil
end

return ProfileObject
