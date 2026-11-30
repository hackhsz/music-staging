--!strict
-- Starts the server's systems: each Core service and the match harness subscribe to the
-- player and profile signals they need. Every start adopts the players already here, so
-- the order does not matter.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Core = Server.Core
local Funnels = require(Core.Funnels)
local Leaderboards = require(Core.Leaderboards)
local Market = require(Core.Market)
local Onboarding = require(Core.Onboarding)
local ProfileView = require(Core.ProfileView)
local Rewards = require(Core.Rewards)
local Shop = require(Core.Shop)
local World = require(Core.World)
local MatchHarness = require(Server.Harnesses.MatchHarness)

local Systems = {}

function Systems.Start()
	for _, system in { Rewards, Funnels, Onboarding, ProfileView, Shop, World, Leaderboards, Market, MatchHarness } do
		system.Start()
	end

	print("[DanceDanceStep] Server systems started")
end

return Systems
