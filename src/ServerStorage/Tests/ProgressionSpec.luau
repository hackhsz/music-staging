--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Stages = require(Shared:WaitForChild("Configurations"):WaitForChild("Stages"))
local Progression = Shared:WaitForChild("Progression")
local Outcomes = require(Progression:WaitForChild("Outcomes"))
local RunResult = require(Progression:WaitForChild("RunResult"))
local RunTags = require(Progression:WaitForChild("RunTags"))

local function firstLevel(): Stages.Level
	return Stages.GetLevels((Stages.First() :: Stages.Stage).Id)[1]
end

return {
	["a tag is built only with its declared fields"] = function()
		local tag = RunTags.New("Keeper", { Stage = "A", Keeper = "HANA", Grade = "B" })

		assert(tag.Kind == "Keeper" and tag.Grade == "B", "the tag carries its fields")
		assert(table.isfrozen(tag), "a tag cannot change once made")
		assert(not pcall(RunTags.New, "Keeper", { Stage = "A", Keeper = "HANA" }), "a missing field is refused")
		local extra = { Stage = "A", Keeper = "HANA", Grade = "B", Extra = 1 }

		assert(not pcall(RunTags.New, "Keeper", extra), "an extra field too")
		assert(not pcall(RunTags.New, "Nope", {}), "an undeclared kind is refused")
	end,

	["tags are found by kind"] = function()
		local tags = { RunTags.New("StageLevel", { Stage = "A", Level = "x:Easy" }) }

		assert(RunTags.Has(tags, "StageLevel") and not RunTags.Has(tags, "Keeper"), "only the kinds carried")
		assert(RunTags.Find(nil, "StageLevel") == nil, "no tags find nothing")
	end,

	["a finished run knows the stage level its chart is"] = function()
		local level = firstLevel()
		local result = RunResult.FromSummary({
			songId = level.ChartId,
			rank = "A",
			score = 1234,
			accuracy = 0.9,
			maxCombo = 40,
			cleared = true,
			suspicious = {},
		}, {})

		assert(result.Stage == level.Stage and result.Level == level.Key, "the level is found from the chart")
		assert(result.Grade == "A" and result.Score == 1234 and result.Cleared, "the run's numbers are kept")
		assert(not result.Flagged and not result.Simulated, "a clean, played run")
		assert(table.isfrozen(result), "a result cannot change once made")
	end,

	["anything anti-cheat counted flags the run"] = function()
		assert(RunResult.IsFlagged({ impossible_tile_travel = 2 }), "a count flags it")
		assert(not RunResult.IsFlagged({ impossible_tile_travel = 0 }), "a zero count does not")
		assert(not RunResult.IsFlagged(nil), "and neither does none")
	end,

	["a failed run and a chart outside the stages"] = function()
		local failed = RunResult.FromSummary({ songId = firstLevel().ChartId, rank = "-", cleared = false }, {})
		local outside = RunResult.FromSummary({ songId = "not-a-chart", rank = "S", cleared = true }, {})

		assert(not failed.Cleared and failed.Grade == "-", "a failed run is not cleared")
		assert(outside.Stage == nil and outside.Level == nil, "a chart no stage plays has no level")
	end,

	["an outcome is a declared kind with its stage"] = function()
		local outcome = Outcomes.New("KeeperBeaten", { Stage = "A", Grade = "S" })

		assert(outcome.Kind == "KeeperBeaten" and outcome.Grade == "S", "the outcome carries its fields")
		assert(Outcomes.SignalOf("KeeperBeaten") == "Progress.OnKeeperBeaten", "and names its signal")
		assert(not pcall(Outcomes.New, "Nope", { Stage = "A" }), "an undeclared kind is refused")
		assert(not pcall(Outcomes.New, "KeeperBeaten", {}), "an outcome needs its stage")
	end,

	["stage A's second clear gives a small item"] = function()
		local first = Stages.First() :: Stages.Stage

		assert(first.ClearRewards ~= nil and first.ClearRewards[2] ~= nil, "Stage A has a reward at two clears")
	end,
}
