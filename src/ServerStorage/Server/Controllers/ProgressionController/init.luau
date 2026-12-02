--!strict
-- Progression's rules: what a run counts for as it starts (its tags) and what a finished run
-- changes (its outcomes). Each rule is a module under Ingestion with a Kind (a RunTags kind), a
-- Priority, Tag(context) -> Tag? and Ingest(context, result, tag) -> { Outcome }; a finished run
-- reaches only the rules whose tag it carries, lowest Priority first, so a Keeper run is counted
-- as a level before it is judged as a Keeper. Rules write through the profile's record modules,
-- so what they change is saved and replicated by the write. Built once by ProgressionHarness;
-- subscribes to nothing.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stages = require(Shared:WaitForChild("Configurations"):WaitForChild("Stages"))
local Progression = Shared:WaitForChild("Progression")
local RunTags = require(Progression:WaitForChild("RunTags"))
local Types = require(Progression:WaitForChild("Types"))

export type Context = {
	Player: Player,
	-- The player's ProfileObject.
	Profile: any,
	ChartId: string,
	Level: Stages.Level?,
	Tutorial: boolean,
}

export type Ingestor = {
	Kind: string,
	Priority: number,
	Tag: (Context) -> Types.Tag?,
	Ingest: (Context, Types.RunResult, Types.Tag) -> { Types.Outcome },
}

local ProgressionController = {}
ProgressionController.__index = ProgressionController

export type ProgressionController = typeof(setmetatable({} :: { Ingestors: { Ingestor } }, ProgressionController))

function ProgressionController.new(): ProgressionController
	local ingestors: { Ingestor } = {}

	for _, module in script.Ingestion:GetChildren() do
		if module:IsA("ModuleScript") then
			local ingestor = require(module) :: any

			if RunTags.Kinds[ingestor.Kind] == nil then
				error(`[DanceDanceStep] Ingestion.{module.Name} takes {tostring(ingestor.Kind)}, not a RunTags kind`)
			end

			table.insert(ingestors, ingestor)
		end
	end

	table.sort(ingestors, function(a, b)
		return if a.Priority == b.Priority then a.Kind < b.Kind else a.Priority < b.Priority
	end)

	return setmetatable({ Ingestors = ingestors }, ProgressionController)
end

function ProgressionController.Context(player: Player, profile: any, chartId: string, tutorial: boolean): Context
	return {
		Player = player,
		Profile = profile,
		ChartId = chartId,
		Level = Stages.LevelOfChart(chartId),
		Tutorial = tutorial,
	}
end

-- A rule that errors is named and skipped: one broken rule must not stop a song starting or a
-- finished run being paid.
function ProgressionController.Tag(self: ProgressionController, context: Context): { Types.Tag }
	local tags = {}

	for _, ingestor in self.Ingestors do
		local ok, tag = xpcall(ingestor.Tag, debug.traceback, context)

		if not ok then
			warn(`[DanceDanceStep] Progression {ingestor.Kind}.Tag failed\n{tag}`)
		elseif tag ~= nil then
			table.insert(tags, tag)
		end
	end

	return tags
end

function ProgressionController.Ingest(
	self: ProgressionController,
	context: Context,
	result: Types.RunResult
): { Types.Outcome }
	local outcomes = {}

	for _, ingestor in self.Ingestors do
		local tag = RunTags.Find(result.Tags, ingestor.Kind)

		if tag == nil then
			continue
		end

		local ok, produced = xpcall(ingestor.Ingest, debug.traceback, context, result, tag)

		if not ok then
			warn(`[DanceDanceStep] Progression {ingestor.Kind}.Ingest failed\n{produced}`)
			continue
		end

		table.move(produced, 1, #produced, #outcomes + 1, outcomes)
	end

	return outcomes
end

function ProgressionController.Describe(self: ProgressionController): string
	local kinds = {}

	for _, ingestor in self.Ingestors do
		table.insert(kinds, ingestor.Kind)
	end

	return `Progression: {#kinds} rules ({table.concat(kinds, ", ")})`
end

function ProgressionController.Destroy(self: ProgressionController)
	table.clear(self.Ingestors)
end

return ProgressionController
