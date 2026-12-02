--!strict
-- The first-join lesson and the tips after it (OnboardingService), pushed to the client
-- once its profile has loaded and the client has had a moment to listen.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local OnboardingService = require(Server.Services.OnboardingService)
local Analytics = require(script.Parent.Analytics)

local JOIN_PUSH_SECONDS = 1

local Onboarding = {}

Onboarding.Service = OnboardingService.new(DataInit.Get(), Analytics.Funnels)

local started = false

function Onboarding.Start()
	if started then
		return
	end

	started = true

	DataInit.ObserveLoaded(function(player: Player)
		task.delay(JOIN_PUSH_SECONDS, function()
			if player.Parent == Players then
				Onboarding.Service:push(player)
			end
		end)
	end)
end

return Onboarding
