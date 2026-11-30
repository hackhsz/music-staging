--!strict
-- Onboarding steps and the funnel steps only the client sees.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local Funnels = require(Server.Core.Funnels)
local Onboarding = require(Server.Core.Onboarding)

local OnboardingDoor = {}

function OnboardingDoor.Start()
	NetworkController.On("CompleteOnboardingStep", function(player: Player, payload: any)
		Onboarding.Service:completeStep(player, payload.step)
	end)

	NetworkController.On("ReportFunnelStep", function(player: Player, payload: any)
		Funnels.Service:report(player, payload.funnel, payload.step)
	end)
end

return OnboardingDoor
