--!strict
-- One player's progression for this visit: tags their runs and ingests their results through the
-- ProgressionController, fires each outcome on its Progress signal (payload (player, outcome)),
-- and keeps this visit's History, newest last. Made by ProgressionHarness when the profile loads
-- and destroyed as the player leaves; on creation, and after any operator's change, Reconcile
-- opens each Keeper whose stage has reached its threshold, so a meter filled another way is never
-- left behind.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stages = require(Shared:WaitForChild("Configurations"):WaitForChild("Stages"))
local Progression = Shared:WaitForChild("Progression")
local Outcomes = require(Progression:WaitForChild("Outcomes"))
local RunResult = require(Progression:WaitForChild("RunResult"))
local Types = require(Progression:WaitForChild("Types"))
local Signals = require(ServerStorage:WaitForChild("Server").Network.Signals).Server

local HISTORY_LIMIT = 50

export type Entry = {
	At: number,
	ChartId: string,
	Tags: { Types.Tag },
	Outcomes: { Types.Outcome },
}

local PlayerProgressionController = {}
PlayerProgressionController.__index = PlayerProgressionController

function PlayerProgressionController.new(player: Player, profile: any, controller: any)
	local self = setmetatable({}, PlayerProgressionController) :: any

	self.Player = player
	self.Profile = profile
	self.Controller = controller
	self.History = {} :: { Entry }
	self.Destroyed = false

	self:Reconcile()

	return self
end

function PlayerProgressionController.Active(self: any): boolean
	return not self.Destroyed and self.Profile:IsActive()
end

function PlayerProgressionController._Announce(self: any, outcomes: { Types.Outcome })
	for _, outcome in outcomes do
		Signals:Fire(Outcomes.SignalOf(outcome.Kind), self.Player, outcome)
	end
end

function PlayerProgressionController._Remember(
	self: any,
	chartId: string,
	tags: { Types.Tag },
	outcomes: { Types.Outcome }
)
	table.insert(self.History, { At = os.time(), ChartId = chartId, Tags = tags, Outcomes = outcomes })

	if #self.History > HISTORY_LIMIT then
		table.remove(self.History, 1)
	end
end

function PlayerProgressionController.Context(self: any, chartId: string, tutorial: boolean): any
	return self.Controller.Context(self.Player, self.Profile, chartId, tutorial)
end

-- What a run of the chart starting now counts for.
function PlayerProgressionController.TagRun(self: any, chartId: string, tutorial: boolean): { Types.Tag }
	if not self:Active() then
		return {}
	end

	return self.Controller:Tag(self:Context(chartId, tutorial))
end

function PlayerProgressionController.Ingest(self: any, result: Types.RunResult): { Types.Outcome }
	if not self:Active() then
		return {}
	end

	local outcomes = self.Controller:Ingest(self:Context(result.ChartId, result.Tutorial), result)

	self:_Remember(result.ChartId, result.Tags, outcomes)
	self:_Announce(outcomes)

	return outcomes
end

-- A finished run of the level at the grade and score given, tagged and ingested as one started
-- now would be: the operator's way to drive progression without playing.
function PlayerProgressionController.Simulate(
	self: any,
	song: string,
	difficulty: string,
	grade: string,
	score: number
): { Types.Outcome }
	local chartId = Stages.ChartOf(song, difficulty)

	if chartId == nil or not self:Active() then
		return {}
	end

	return self:Ingest(RunResult.Simulated(chartId, grade, score, self:TagRun(chartId, false)))
end

-- Opens every owned stage's Keeper whose meter has reached its threshold.
function PlayerProgressionController.Reconcile(self: any): { Types.Outcome }
	if not self:Active() then
		return {}
	end

	local collection = self.Profile.Methods.SongCollection
	local outcomes = {}

	for _, stageId in collection:GetOwnedStages() do
		local progress = collection:GetStageProgress(stageId)

		if progress ~= nil and progress.Ready and collection:OpenKeeper(stageId) then
			table.insert(outcomes, Outcomes.New("KeeperOpened", { Stage = stageId }))
		end
	end

	self:_Announce(outcomes)

	return outcomes
end

-- The client has shown the stage's stage-up reveal. Only a stage the player owns is marked.
function PlayerProgressionController.MarkRevealed(self: any, stageId: string): boolean
	local collection = self.Profile.Methods.SongCollection

	return self:Active() and collection:OwnsStage(stageId) and collection:MarkRevealed(stageId)
end

function PlayerProgressionController.GetHistory(self: any): { Entry }
	return self.History
end

function PlayerProgressionController.Describe(self: any): string
	local collection = self.Profile.Methods.SongCollection

	return `{self.Player.Name}: on stage {tostring(collection:GetOwnedStage())}, {#self.History} runs this visit`
end

function PlayerProgressionController.Destroy(self: any)
	if self.Destroyed then
		return
	end

	self.Destroyed = true
	table.clear(self.History)
end

return PlayerProgressionController
