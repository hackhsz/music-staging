--!strict
-- The server's one listener for every client_to_server remote and its one sender for
-- every server_to_client remote. An ask is rate limited and checked against its
-- RemoteContract payload here, so a handler bound with On only ever sees a table that
-- matches; one that fails is dropped and announced on Network.OnRejected.
--
-- It also sends the ByteNet packets in Shared.Network.Packets, which carry only
-- ObjectScope's field writes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local RemoteContract = require(Shared.Network.RemoteContract)
local Signal = require(Shared.Utility.Signal)
local RateLimiter = require(Server.Services.RateLimiter)
local Signals = require(script.Parent.Signals).Server

local NetworkController = {}

local started = false
local remotes: { [string]: RemoteEvent } = {}
local requests: { [string]: any } = {}
local rateLimiter = RateLimiter.new()
local resolver: any = nil
local packets: any = nil

local function eventOf(name: string, direction: string): any
	local event = (RemoteContract.Events :: any)[name]

	if event == nil or event.direction ~= direction then
		error(`[DanceDanceStep] {name} is not a {direction} event in RemoteContract`, 3)
	end

	return event
end

local function requestSignal(name: string): any
	local request = requests[name]

	if request == nil then
		request = Signal.new()
		requests[name] = request
	end

	return request
end

local function remoteFor(name: string, direction: string): RemoteEvent
	eventOf(name, direction)

	local remote = remotes[name]

	if remote == nil then
		error(`[DanceDanceStep] NetworkController sent {name} before it started`, 3)
	end

	return remote
end

local function packetFor(path: string): any
	if packets == nil then
		error(`[DanceDanceStep] NetworkController sent the {path} packet before it started`, 3)
	end

	return packets[resolver:AssertDirection(path, "ToClient")]
end

local function listen(name: string, remote: RemoteEvent, limit: number)
	local request = requestSignal(name)

	remote.OnServerEvent:Connect(function(player: Player, payload: any)
		if not rateLimiter:allow(player, name, limit) then
			return
		end

		local ok, reason = RemoteContract.validate(name, payload)

		if not ok then
			Signals:Fire("Network.OnRejected", player, name, reason)
			return
		end

		request:Fire(player, if payload == nil then {} else payload)
	end)
end

function NetworkController.Start()
	if started then
		return
	end

	started = true

	local folder = ReplicatedStorage:FindFirstChild(RemoteContract.FolderName)

	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = RemoteContract.FolderName
		folder.Parent = ReplicatedStorage
	end

	for name, event in RemoteContract.Events :: { [string]: any } do
		local remote = folder:FindFirstChild(event.name) :: RemoteEvent?

		if remote == nil then
			local created = Instance.new("RemoteEvent")
			created.Name = event.name
			created.Parent = folder
			remote = created
		end

		remotes[name] = remote :: RemoteEvent

		if event.direction == "client_to_server" then
			listen(name, remote :: RemoteEvent, event.rateLimitPerSecond)
		end
	end

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		rateLimiter:clear(player)
	end)

	-- Required here rather than at module scope: ByteNet creates its remotes and
	-- storage the moment it loads on the server, and the Edit DataModel must not
	-- get them.
	resolver = require(Shared.Network.Resolver)
	packets = require(Shared.Network.Namespace)

	print("[DanceDanceStep] Remote contract bootstrapped")
end

-- The handler gets (player, payload) with the payload already checked.
function NetworkController.On(name: string, handler: (Player, any) -> ()): any
	eventOf(name, "client_to_server")

	return requestSignal(name):Connect(handler)
end

function NetworkController.SendTo(player: Player, name: string, payload: any?)
	remoteFor(name, "server_to_client"):FireClient(player, payload)
end

function NetworkController.SendAll(name: string, payload: any?)
	remoteFor(name, "server_to_client"):FireAllClients(payload)
end

function NetworkController.SendPacketTo(player: Player, path: string, data: any)
	packetFor(path).sendTo(data, player)
end

function NetworkController.SendPacketAll(path: string, data: any)
	packetFor(path).sendToAll(data)
end

return NetworkController
