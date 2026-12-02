--!strict
-- Player data (AB Testing Place's DataController, ported onto this game's store). Loads each
-- player's profile into a session-locked ProfileStore session as they join, replicates its public
-- half to them, and ends the session once every other system has let go of a leaving player.
-- Built once by Inits/Priority/DataInit and reached through DataInit.Get(). Get(player) is the
-- player's ProfileObject (nil until it loads): writes go through its record modules, as in
-- object.Methods.Wallet:Add(50, reason), and reads through object:Get(path) or GetData(player).
-- Every write is saved and replicated by the same call; nothing marks a profile dirty by hand.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ProfileStore = require(Server.Packages.ProfileStore)
local Signals = require(Server.Network.Signals).Server
local TickClock = require(Shared.Utility.TickClock)
local Hooks = require(script.Hooks)
local Migration = require(script.Migration)
local ProfileObject = require(script.ProfileObject)
local ReplicaConnector = require(script.ReplicaConnector)
local Template = require(script.Template)

-- The live store. Never rename it: every player's data is in it.
local STORE_NAME = "DanceDanceStepProfiles"
local KICK_LOAD_FAILED = "Your progress could not be loaded. Please rejoin in a moment."
local KICK_SESSION_ENDED = "Your progress was opened on another server. Please rejoin."
local KICK_START_FAILED = "Your progress could not be prepared (%s). Please rejoin, and report this to the developers."
local AUTOSAVE_SECONDS = 60
-- Roblox allows about 30 s for BindToClose before it closes the server.
local RELEASE_TIMEOUT = 25

local DataController = {}
DataController.__index = DataController

export type DataController = typeof(setmetatable(
	{} :: {
		Profiles: { [Player]: any },
		Loading: { [Player]: boolean },
		Releasing: { [any]: boolean },
		Store: any,
		Initialized: boolean,
		Closing: boolean,
	},
	DataController
))

function DataController.new(): DataController
	return setmetatable({
		Profiles = {},
		Loading = {},
		Releasing = {},
		Store = nil,
		Initialized = false,
		Closing = false,
	}, DataController)
end

local function present(player: Player): boolean
	return player.Parent == Players
end

-- observe is CoreInit.ObservePlayers, handed over by DataInit, so this module never connects to
-- Players itself; their leaving comes from the same registry.
function DataController.Init(self: DataController, observe: ((Player) -> ()) -> any)
	if self.Initialized then
		return
	end

	self.Initialized = true

	local store = ProfileStore.New(STORE_NAME, Template.Default)

	-- Studio keeps play tests on a fresh profile: the mock store never touches a DataStore.
	self.Store = if RunService:IsStudio() then store.Mock else store

	ProfileStore.OnError:Connect(function(message, storeName, key)
		warn(`[DanceDanceStep] Data {storeName} / {key}: {message}`)
	end)

	ReplicaConnector.Start()

	observe(function(player: Player)
		task.spawn(function()
			self:LoadPlayerAsync(player)
		end)
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		local object = self.Profiles[player]

		if object ~= nil then
			object.Releasing = true
		end

		-- Deferred, so every system clearing this player still finds the profile.
		task.defer(function()
			self:RemovePlayerAsync(player)
		end)
	end)

	TickClock.Every(AUTOSAVE_SECONDS, function()
		self:SaveAll()
	end)

	game:BindToClose(function()
		self:ReleaseAll()
	end)
end

function DataController.Get(self: DataController, player: Player): any
	return self.Profiles[player]
end

-- The saved table, public and private keys alike, for reading. Writes go through Get(player).
function DataController.GetData(self: DataController, player: Player): any
	local object = self.Profiles[player]

	return if object ~= nil then object.Data else nil
end

function DataController.GetAll(self: DataController): { [Player]: any }
	return self.Profiles
end

-- Loaded, prepared and not leaving.
function DataController.IsReady(self: DataController, player: Player): boolean
	local object = self.Profiles[player]

	return object ~= nil and object:IsReady()
end

-- The profile once every module has set it up, or nil if the player leaves or time runs out.
function DataController.WaitForReady(self: DataController, player: Player, timeout: number?): any
	local deadline = os.clock() + (timeout or 30)

	while os.clock() < deadline and present(player) do
		local object = self.Profiles[player]

		if object ~= nil then
			return if object:WaitForReadyAsync(math.max(deadline - os.clock(), 0)) then object else nil
		end

		task.wait()
	end

	return nil
end

function DataController.GetDefaultProfile(_self: DataController): { [string]: any }
	return Migration.DeepCopy(Template.Default)
end

function DataController.LoadPlayerAsync(self: DataController, player: Player): any
	if self.Profiles[player] or self.Loading[player] then
		return self.Profiles[player]
	end

	-- A session started during shutdown would leave a lock nothing releases.
	if self.Closing then
		return nil
	end

	self.Loading[player] = true

	local profile = self.Store:StartSessionAsync(tostring(player.UserId), {
		Cancel = function()
			return not present(player)
		end,
	})

	if profile == nil then
		self.Loading[player] = nil

		if present(player) then
			player:Kick(KICK_LOAD_FAILED)
		end

		return nil
	end

	-- StartSessionAsync yields; the player may be gone, and releasing now beats holding the
	-- lock until the steal timeout.
	if not present(player) then
		profile:EndSession()
		self.Loading[player] = nil
		return nil
	end

	if not RunService:IsStudio() and not Migration.ImportV1(player, profile.Data) then
		profile:EndSession()
		self.Loading[player] = nil
		player:Kick(KICK_LOAD_FAILED)
		return nil
	end

	profile:AddUserId(player.UserId)
	Migration.Migrate(profile.Data)

	local object = ProfileObject.new(player, profile)

	object.Replica = ReplicaConnector.SetupReplica(player, object.Public)
	object:CreateConnections()
	object:MountMethods()

	object.Released:Connect(function(reason: string?)
		if reason == "SessionEnded" and present(player) then
			player:Kick(KICK_SESSION_ENDED)
		end
	end)

	-- Registered before OnStart, so a module starting can reach the profile through here, and
	-- announced after it, so nothing hears of a profile a module is still preparing.
	self.Profiles[player] = object
	self.Loading[player] = nil

	local started, failed, err = object:StartMethods()

	if not started then
		warn(`[DanceDanceStep] {player.Name}: {failed}.OnStart failed\n{err}`)

		if present(player) then
			player:Kick(KICK_START_FAILED:format(tostring(failed)))
		end

		return nil
	end

	if not present(player) then
		return nil
	end

	object:FinishLoading()
	Hooks.OnProfileLoaded(player, object)

	return object
end

function DataController.RemovePlayerAsync(self: DataController, player: Player)
	local object = self.Profiles[player]

	if object == nil then
		self.Loading[player] = nil
		return
	end

	self.Profiles[player] = nil
	object.Releasing = true
	object.Released:Fire("Removed")

	-- Ahead of the replica and the session, which a last write inside an OnRelease still needs.
	local finished, abandoned = object:ReleaseMethods()

	if not finished then
		warn(`[DanceDanceStep] {player.Name}: released while {table.concat(abandoned, ", ")} still ran`)
	end

	ReplicaConnector.DestroyReplica(player, object.Replica)

	local profile = object.Profile

	if profile ~= nil then
		-- Tracked until its save lands, so ReleaseAll at shutdown waits for it.
		self.Releasing[profile] = true

		if object.ResetOnRelease then
			profile.Data = Migration.DeepCopy(Template.Default)
		end

		if profile:IsActive() then
			profile:EndSession()
		end

		task.spawn(function()
			while profile:IsActive() do
				task.wait()
			end

			self.Releasing[profile] = nil
		end)
	end

	task.delay(object.DestroyDelay, function()
		object:Destroy()
	end)

	Hooks.OnProfileReleased(player)
end

-- ProfileStore saves every session on its own timer; this is the sooner save for a profile
-- written since its last one, or any profile when forced (a purchase).
function DataController.Save(self: DataController, player: Player, force: boolean?): boolean
	local object = self.Profiles[player]

	if object == nil or not object:IsActive() or (not object.Dirty and not force) then
		return true
	end

	object.Dirty = false
	object.Profile:Save()

	return true
end

function DataController.SaveAll(self: DataController)
	for player in self.Profiles do
		self:Save(player)
	end
end

-- EndSession only spawns the final save, so a profile going inactive is the one honest signal
-- that it was written. ProfileStore's own BindToClose skips waiting in mock mode; this does not.
function DataController.ReleaseAll(self: DataController, timeout: number?): (number, number)
	self.Closing = true

	local deadline = os.clock() + (timeout or RELEASE_TIMEOUT)

	-- A load still in flight holds a session lock that would outlive the server.
	while next(self.Loading) ~= nil and os.clock() < deadline do
		task.wait()
	end

	local profiles: { [any]: boolean } = {}

	for player, object in self.Profiles do
		if object.Profile ~= nil then
			profiles[object.Profile] = true
		end

		task.spawn(function()
			self:RemovePlayerAsync(player)
		end)
	end

	for profile in self.Releasing do
		profiles[profile] = true
	end

	local released, pending = 0, 0

	for profile in profiles do
		while profile:IsActive() and os.clock() < deadline do
			task.wait()
		end

		if profile:IsActive() then
			pending += 1
		else
			released += 1
		end
	end

	if pending > 0 then
		warn(`[DanceDanceStep] Shutdown left {pending} profile(s) still saving`)
	end

	return released, pending
end

return DataController
