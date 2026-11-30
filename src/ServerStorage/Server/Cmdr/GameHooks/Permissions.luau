--!strict
-- Every command runs only in Studio or for a tester (Shared/Configurations/Testers); the
-- client panel stays shut for everyone else, but this is the check that counts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Testers = require(Shared.Configurations.Testers)

return function(registry: any)
	registry:RegisterHook("BeforeRun", function(context: any): string?
		if RunService:IsStudio() or context.Executor:GetAttribute(Testers.Attribute) == true then
			return nil
		end

		return "Only testers can run commands."
	end)
end
