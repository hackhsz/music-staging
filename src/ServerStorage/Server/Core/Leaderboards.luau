--!strict
-- Who is ahead: the song and XP boards (LeaderboardService), the weekly league
-- (LeagueService), the lobby podium (PodiumService) and the player-list stats
-- (LeaderstatsService). The boards refresh on TickClock and go to every player.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local TickClock = require(Shared.Utility.TickClock)
local DataInit = require(Server.Inits.Priority.DataInit)
local NetworkController = require(Server.Network.NetworkController)
local Signals = require(Server.Network.Signals).Server
local LeaderboardService = require(Server.Services.LeaderboardService)
local LeagueService = require(Server.Services.LeagueService)
local LeaderstatsService = require(Server.Services.LeaderstatsService)
local PodiumService = require(Server.Services.PodiumService)

local REFRESH_SECONDS = 60
local JOIN_PUSH_SECONDS = 1

local Leaderboards = {}

Leaderboards.Boards = LeaderboardService.new()
Leaderboards.League = LeagueService.new(DataInit.Get(), Leaderboards.Boards)

local podium = PodiumService.new()
local leaderstats = LeaderstatsService.new(DataInit.Get())
local snapshot: any = nil
local started = false

-- Reads league boards, so it yields; callers spawn it.
local function sendLeague(player: Player)
	local league = Leaderboards.League:snapshot(player)

	if league ~= nil and player.Parent == Players then
		NetworkController.SendTo(player, "LeagueState", league)
	end
end

local function sendBoards(player: Player)
	if snapshot ~= nil then
		NetworkController.SendTo(
			player,
			"LeaderboardData",
			Leaderboards.Boards:buildPlayerPayload(snapshot, player, DataInit.Get():GetData(player))
		)
	end
end

-- The lobby's leaderboard wall: every board, top ten plus each player's own place.
local function refresh()
	snapshot = Leaderboards.Boards:buildSnapshot()
	podium:update(snapshot)

	for _, player in Players:GetPlayers() do
		sendBoards(player)
		task.spawn(sendLeague, player)
	end
end

function Leaderboards.RecordXp(player: Player)
	local profile = DataInit.Get():GetData(player)

	if profile ~= nil then
		Leaderboards.Boards:recordXp(player, profile.xp or 0)
	end
end

-- A run that ranks: its song board, and its league week.
function Leaderboards.RecordRun(player: Player, summary: any)
	Leaderboards.Boards:recordSongSummary(player, summary)
	task.spawn(function()
		Leaderboards.League:recordRun(player, tostring(summary.songId), tonumber(summary.score) or 0)
		sendLeague(player)
	end)
end

function Leaderboards.Start()
	if started then
		return
	end

	started = true

	DataInit.ObserveLoaded(function(player: Player)
		leaderstats:add(player)

		-- A new week settles the last one (place, tier move, coins) before the first push.
		task.spawn(function()
			Leaderboards.League:refresh(player)
			task.wait(JOIN_PUSH_SECONDS)

			if player.Parent == Players then
				sendLeague(player)
			end
		end)

		task.delay(JOIN_PUSH_SECONDS, function()
			if player.Parent == Players then
				sendBoards(player)
				Leaderboards.RecordXp(player)
			end
		end)
	end)

	Signals:On("Data.OnProfileChanged", function(player: Player)
		if DataInit.IsLoaded(player) then
			leaderstats:refresh(player)
		end
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		Leaderboards.Boards:clear(player)
		leaderstats:clear(player)
		Leaderboards.League:clear(player)
	end)

	task.spawn(refresh)
	TickClock.Every(REFRESH_SECONDS, refresh)
end

return Leaderboards
