--!strict
-- The local player's profile view, replicated by the server's ProfileViewService.
-- Observe hands a callback the whole view now, if it has arrived, and again after
-- every change, at most once a frame. Each change is a fresh copy shared by every
-- listener, so a reader may keep the previous one to compare against.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ReplicaClient = require(Shared.Packages.ReplicaClient)

local TOKEN = "PlayerProfile"

local ClientProfile = {}

local started = false
local replica: any = nil
local latest: any = nil
local queued = false
local listeners: { (any) -> () } = {}

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end

	local result = {}

	for key, child in value do
		result[key] = copy(child)
	end

	return result
end

local function publish()
	queued = false

	if replica == nil then
		return
	end

	latest = copy(replica.Data)

	for _, callback in listeners do
		task.spawn(callback, latest)
	end
end

local function schedule()
	if not queued then
		queued = true
		task.defer(publish)
	end
end

function ClientProfile.Start()
	if started then
		return
	end

	started = true

	ReplicaClient.OnNew(TOKEN, function(created: any)
		replica = created
		created:OnChange(schedule)
		schedule()
	end)

	ReplicaClient.RequestData()
end

function ClientProfile.Get(): any?
	return latest
end

function ClientProfile.Observe(callback: (any) -> ())
	ClientProfile.Start()
	table.insert(listeners, callback)

	if latest ~= nil then
		task.spawn(callback, latest)
	end
end

return ClientProfile
