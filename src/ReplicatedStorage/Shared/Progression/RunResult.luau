--!strict
-- A finished run as progression takes it, built once from the run's summary and its tags and then
-- frozen, so no ingestor can change what the next one reads.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stages = require(Shared:WaitForChild("Configurations"):WaitForChild("Stages"))
local ScoreSummary = require(Shared:WaitForChild("Core"):WaitForChild("ScoreSummary"))
local Types = require(script.Parent.Types)

local RunResult = {}

-- Anything anti-cheat counted (the run's suspicious table) flags the run.
function RunResult.IsFlagged(suspicious: any): boolean
	if type(suspicious) ~= "table" then
		return false
	end

	for _, count in suspicious do
		if (tonumber(count) or 0) > 0 then
			return true
		end
	end

	return false
end

local function build(chartId: string, fields: { [string]: any }, tags: { Types.Tag }?): Types.RunResult
	local level = Stages.LevelOfChart(chartId)

	return table.freeze({
		ChartId = chartId,
		Stage = if level ~= nil then level.Stage else nil,
		Song = if level ~= nil then level.Song else nil,
		Difficulty = if level ~= nil then level.Difficulty else nil,
		Level = if level ~= nil then level.Key else nil,
		Grade = fields.Grade,
		Score = fields.Score,
		Accuracy = fields.Accuracy,
		MaxCombo = fields.MaxCombo,
		Cleared = fields.Cleared,
		Flagged = fields.Flagged,
		AbilitiesUsed = fields.AbilitiesUsed,
		Tutorial = fields.Tutorial,
		Simulated = fields.Simulated,
		EndedAt = os.time(),
		Tags = table.freeze(table.clone(tags or {})),
	})
end

-- From the summary Verdicts builds as a run ends.
function RunResult.FromSummary(summary: any, tags: { Types.Tag }?): Types.RunResult
	return build(tostring(summary.songId or ""), {
		Grade = if type(summary.rank) == "string" then summary.rank else ScoreSummary.NoGrade,
		Score = tonumber(summary.score) or 0,
		Accuracy = math.clamp(tonumber(summary.accuracy) or 0, 0, 1),
		MaxCombo = tonumber(summary.maxCombo) or 0,
		Cleared = summary.cleared ~= false,
		Flagged = RunResult.IsFlagged(summary.suspicious),
		AbilitiesUsed = tonumber(summary.abilitiesUsed) or 0,
		Tutorial = summary.tutorial == true,
		Simulated = false,
	}, tags)
end

-- A finished run of a chart handed in by an operator's command: what a real run at that grade and
-- score would hand in.
function RunResult.Simulated(chartId: string, grade: string, score: number, tags: { Types.Tag }?): Types.RunResult
	return build(chartId, {
		Grade = grade,
		Score = score,
		Accuracy = 1,
		MaxCombo = 0,
		Cleared = true,
		Flagged = false,
		AbilitiesUsed = 0,
		Tutorial = false,
		Simulated = true,
	}, tags)
end

return RunResult
