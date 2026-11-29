--!strict
-- The client's one way onto the network: Send fires a client_to_server ask, On hears
-- each server_to_client moment from now on, and Observe also gets the latest payload
-- already heard, for state the server pushes once (the profile, boards, onboarding).
-- Main hands it to each controller as deps.network; nothing else touches a remote.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RemoteContract = require(Shared.Network.RemoteContract)

-- A remote event queued before anyone listens goes only to its first connection, so
-- the join-time pushes are heard from Start and kept for whoever observes them later.
local JOIN_PUSHES = { "ProfileSync", "LeaderboardData", "LeagueState", "OnboardingState", "StallState" }

local NetworkController = {}

local folder: Instance? = nil
local remotes: { [string]: RemoteEvent } = {}
local listeners: { [string]: { (any) -> () } } = {}
local latest: { [string]: any } = {}

local function check(name: string, direction: string)
	local event = (RemoteContract.Events :: any)[name]

	if event == nil or event.direction ~= direction then
		error(`[DanceDanceStep] {name} is not a {direction} event in RemoteContract`, 3)
	end
end

local function remoteOf(name: string): RemoteEvent
	local remote = remotes[name]

	if remote ~= nil then
		return remote
	end

	if folder == nil then
		folder = ReplicatedStorage:WaitForChild(RemoteContract.FolderName)
	end

	local found = (folder :: Instance):WaitForChild((RemoteContract.Events :: any)[name].name) :: RemoteEvent
	remotes[name] = found

	return found
end

local function track(name: string): { (any) -> () }
	local list = listeners[name]

	if list ~= nil then
		return list
	end

	local created: { (any) -> () } = {}
	listeners[name] = created

	remoteOf(name).OnClientEvent:Connect(function(payload: any)
		latest[name] = payload

		for _, callback in created do
			task.spawn(callback, payload)
		end
	end)

	return created
end

function NetworkController.Start()
	for _, name in JOIN_PUSHES do
		track(name)
	end
end

function NetworkController.Send(name: string, payload: any?)
	check(name, "client_to_server")
	remoteOf(name):FireServer(payload)
end

function NetworkController.On(name: string, callback: (any) -> ())
	check(name, "server_to_client")
	table.insert(track(name), callback)
end

function NetworkController.Observe(name: string, callback: (any) -> ())
	check(name, "server_to_client")
	table.insert(track(name), callback)

	if latest[name] ~= nil then
		task.spawn(callback, latest[name])
	end
end

export type Network = typeof(NetworkController)

return NetworkController
