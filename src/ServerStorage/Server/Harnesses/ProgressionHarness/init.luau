--!strict
-- Where players meet progression: one PlayerProgressionController per loaded profile, made as the
-- profile loads (and for any player a caller reaches first) and destroyed as the player leaves.
-- RunHarness asks for a starting run's tags (TagRun), RunResults hands over each finished run
-- (Ingest), ProgressionDoor and the Cmdr commands reach a player's controller through Get. The
-- rules are the one ProgressionController, built here. Started by Inits/Systems.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local Signals = require(Server.Network.Signals).Server
local ProgressionController = require(Server.Controllers.ProgressionController)
local PlayerProgressionController = require(script.PlayerProgressionController)

local ProgressionHarness = {}

local controller = ProgressionController.new()
local players: { [Player]: any } = {}
local started = false

local function adopt(player: Player, profile: any): any?
	local existing = players[player]

	if existing ~= nil or profile == nil or player.Parent ~= Players then
		return existing
	end

	local progression = PlayerProgressionController.new(player, profile, controller)

	players[player] = progression

	return progression
end

function ProgressionHarness.Start()
	if started then
		return
	end

	started = true

	DataInit.ObserveLoaded(adopt)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		local progression = players[player]

		players[player] = nil

		if progression ~= nil then
			progression:Destroy()
		end
	end)
end

-- The player's controller, or nil before their profile is ready.
function ProgressionHarness.Get(player: Player): any?
	return players[player] or (if DataInit.IsLoaded(player) then adopt(player, DataInit.Get():Get(player)) else nil)
end

function ProgressionHarness.GetController(): ProgressionController.ProgressionController
	return controller
end

function ProgressionHarness.TagRun(player: Player, chartId: string, tutorial: boolean): { any }
	local progression = ProgressionHarness.Get(player)

	return if progression ~= nil then progression:TagRun(chartId, tutorial) else {}
end

function ProgressionHarness.Ingest(player: Player, result: any): { any }
	local progression = ProgressionHarness.Get(player)

	return if progression ~= nil then progression:Ingest(result) else {}
end

return ProgressionHarness
