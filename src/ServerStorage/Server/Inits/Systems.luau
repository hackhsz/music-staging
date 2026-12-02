--!strict
-- Starts the server's systems: each Core service and the match and progression harnesses
-- subscribe to the player and profile signals they need. Every start adopts the players already here, so
-- the order does not matter.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Core = Server.Core
local Analytics = require(Core.Analytics)
local Leaderboards = require(Core.Leaderboards)
local Market = require(Core.Market)
local Onboarding = require(Core.Onboarding)
local ProfileView = require(Core.ProfileView)
local Rewards = require(Core.Rewards)
local Shop = require(Core.Shop)
local World = require(Core.World)
local MatchHarness = require(Server.Harnesses.MatchHarness)
local ProgressionHarness = require(Server.Harnesses.ProgressionHarness)

local Systems = {}

function Systems.Start()
	local systems = {
		Rewards,
		Analytics,
		Onboarding,
		ProfileView,
		Shop,
		World,
		Leaderboards,
		Market,
		MatchHarness,
		ProgressionHarness,
	}

	for _, system in systems do
		system.Start()
	end

	print("[DanceDanceStep] Server systems started")
end

return Systems
