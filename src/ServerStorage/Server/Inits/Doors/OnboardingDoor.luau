--!strict
-- Onboarding steps and the funnel steps only the client sees.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local BackendInit = require(Server.Inits.Backend)

local OnboardingDoor = {}

function OnboardingDoor.Start()
	BackendInit.Observe(function(backend: any)
		NetworkController.On("CompleteOnboardingStep", function(player: Player, payload: any)
			backend.Onboarding:completeStep(player, payload.step)
		end)

		NetworkController.On("ReportFunnelStep", function(player: Player, payload: any)
			backend.Funnels:report(player, payload.funnel, payload.step)
		end)
	end)
end

return OnboardingDoor
