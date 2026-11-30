--!strict
-- Players and matches: every player whose profile loads joins the matchmaker
-- (MultiplayerService) and leaves it when they go, and a waiting player is offered a
-- partner again when their run ends. The service fires Match.OnChanged and
-- Match.OnRematch for whoever needs them.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local Signals = require(Server.Network.Signals).Server
local MultiplayerService = require(Server.Services.MultiplayerService)

local MatchHarness = {}

MatchHarness.Service = MultiplayerService.new()

local started = false
local runWatchers: { [Player]: RBXScriptConnection } = {}

local function watchRun(player: Player)
	-- Deferred: a run replaced by the next one clears the attribute and sets it again in
	-- one step, and only a player still free after that may pair.
	runWatchers[player] = player:GetAttributeChangedSignal(MultiplayerService.InRunAttribute):Connect(function()
		task.defer(function()
			MatchHarness.Service:pairWaiting(player)
		end)
	end)
end

function MatchHarness.Start()
	if started then
		return
	end

	started = true

	DataInit.ObserveLoaded(function(player: Player)
		MatchHarness.Service:addPlayer(player)
		watchRun(player)
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		local watcher = runWatchers[player]
		runWatchers[player] = nil

		if watcher ~= nil then
			watcher:Disconnect()
		end

		MatchHarness.Service:clear(player)
	end)
end

return MatchHarness
