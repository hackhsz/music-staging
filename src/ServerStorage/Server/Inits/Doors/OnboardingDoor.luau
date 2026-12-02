--!strict
-- Onboarding steps and the funnel steps only the client sees.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local Analytics = require(Server.Core.Analytics)
local Onboarding = require(Server.Core.Onboarding)

local OnboardingDoor = {}

function OnboardingDoor.Start()
	NetworkController.On("CompleteOnboardingStep", function(player: Player, payload: any)
		Onboarding.Service:completeStep(player, payload.step)
	end)

	NetworkController.On("ReportFunnelStep", function(player: Player, payload: any)
		Analytics.Funnels:ClientStep(player, payload.funnel, payload.step)
	end)
end

return OnboardingDoor
