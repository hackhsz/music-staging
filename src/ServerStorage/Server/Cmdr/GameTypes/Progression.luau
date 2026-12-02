--!strict
-- stageId, stageDifficulty and grade: a registered stage, a stage difficulty and a ScoreSummary
-- grade, offered as the operator types.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stages = require(Shared:WaitForChild("Configurations"):WaitForChild("Stages"))

return function(registry: any)
	local stageIds = {}

	for _, stage in Stages.GetAll() do
		table.insert(stageIds, stage.Id)
	end

	local util = registry.Cmdr.Util

	registry:RegisterType("stageId", util.MakeEnumType("stageId", stageIds))
	registry:RegisterType("stageDifficulty", util.MakeEnumType("stageDifficulty", table.clone(Stages.Difficulties)))
	registry:RegisterType("grade", util.MakeEnumType("grade", { "S", "A", "B", "C", "-" }))
end
