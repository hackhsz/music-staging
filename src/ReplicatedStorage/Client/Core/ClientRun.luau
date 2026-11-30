--!strict
-- The local player's run as the client sees it: follows their Run object, which the
-- server writes, and hands its fields to whoever listens. Read only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ObjectScope = require(Shared.Packages.ObjectScope)
local RunObject = require(Shared.Objects.Run.RunObject)
local Signal = require(Shared.Utility.Signal)

local ADDRESS = "Run.RunObject"

type Watcher = { path: string, callback: (any, any) -> (), connection: any? }

local ClientRun = {}

-- Fires with the new run, or nil when the run ends without another starting.
ClientRun.Changed = Signal.new()

local started = false
local current: any = nil
local watchers: { Watcher } = {}

local function unbind(watcher: Watcher)
	if watcher.connection ~= nil then
		watcher.connection:Disconnect()
		watcher.connection = nil
	end
end

local function bindWatcher(watcher: Watcher)
	if current == nil then
		return
	end

	watcher.connection = current:OnSet(watcher.path, watcher.callback)
	task.spawn(watcher.callback, current:Get(watcher.path), nil)
end

local function setCurrent(run: any)
	if run == current then
		return
	end

	current = run

	for _, watcher in watchers do
		unbind(watcher)
		bindWatcher(watcher)
	end

	ClientRun.Changed:Fire(run)
end

local function isOwn(handle: any): boolean
	return handle.Address == ADDRESS and handle.UniqueID == RunObject.IdFor(Players.LocalPlayer)
end

function ClientRun.Start()
	if started then
		return
	end

	started = true

	ObjectScope.ObjectAdded:Connect(function(handle: any)
		if isOwn(handle) then
			setCurrent(handle.Object)
		end
	end)

	ObjectScope.ObjectRemoved:Connect(function(handle: any)
		if isOwn(handle) and current ~= nil and handle.Object == current then
			setCurrent(nil)
		end
	end)

	local existing = ObjectScope.Get(RunObject.IdFor(Players.LocalPlayer))

	if existing ~= nil then
		setCurrent(existing.Object)
	end
end

function ClientRun.Get(): any?
	return current
end

-- Calls back with the field's value now, then with (new, old) on every change, and
-- again with the first value of each run that follows.
function ClientRun.Watch(path: string, callback: (any, any) -> ()): () -> ()
	local watcher = { path = path, callback = callback }
	table.insert(watchers, watcher)
	bindWatcher(watcher)

	return function()
		local index = table.find(watchers, watcher)

		if index ~= nil then
			table.remove(watchers, index)
			unbind(watcher)
		end
	end
end

return ClientRun
