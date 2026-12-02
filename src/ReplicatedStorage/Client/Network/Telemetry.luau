--!strict
local RunService = game:GetService("RunService")

local NetworkController = require(script.Parent.NetworkController)

local Telemetry = {}

-- A Studio trace only; what is measured goes through step and Shared/Analytics/Funnels.
function Telemetry.track(eventName: string, data: any?)
	if not RunService:IsStudio() then
		return
	end

	if data ~= nil then
		print(("[DanceDanceStep][Funnel] %s %s"):format(eventName, tostring(data)))
	else
		print(("[DanceDanceStep][Funnel] %s"):format(eventName))
	end
end

-- The server logs the step, if Shared/Analytics/Funnels marks it client.
function Telemetry.step(funnel: string, step: string)
	NetworkController.Send("ReportFunnelStep", { funnel = funnel, step = step })
end

return Telemetry
