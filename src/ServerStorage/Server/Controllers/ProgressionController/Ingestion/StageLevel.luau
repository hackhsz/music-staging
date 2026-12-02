--!strict
-- A level of a stage the player owns. A finished run of it is recorded (best grade and score), and
-- a first clear fills the stage meter: the stage's clear reward at its count, the Keeper at the
-- threshold, and the star once every level is cleared. A failed run records nothing.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stages = require(Shared:WaitForChild("Configurations"):WaitForChild("Stages"))
local Progression = Shared:WaitForChild("Progression")
local Outcomes = require(Progression:WaitForChild("Outcomes"))
local RunTags = require(Progression:WaitForChild("RunTags"))

local StageLevel = {}

StageLevel.Kind = "StageLevel"
StageLevel.Priority = 10

function StageLevel.Tag(context: any): any?
	local level = context.Level

	if level == nil or context.Tutorial or not context.Profile.Methods.SongCollection:OwnsStage(level.Stage) then
		return nil
	end

	return RunTags.New("StageLevel", { Stage = level.Stage, Level = level.Key })
end

function StageLevel.Ingest(context: any, result: any, tag: any): { any }
	local level = Stages.GetLevel(tag.Level)

	if level == nil or not result.Cleared then
		return {}
	end

	local methods = context.Profile.Methods
	local collection = methods.SongCollection

	if not collection:RecordLevel(level.Song, level.Difficulty, result.Grade, result.Score) then
		return {}
	end

	local stage = Stages.Get(level.Stage) :: Stages.Stage
	local progress = collection:GetStageProgress(stage.Id)
	local outcomes = {
		Outcomes.New("LevelCleared", {
			Stage = stage.Id,
			Level = level.Key,
			Grade = result.Grade,
			Cleared = progress.Cleared,
			Total = progress.Total,
		}),
	}

	-- A first clear raises the count by exactly one, so each count's reward is reached once.
	local reward = if stage.ClearRewards ~= nil then stage.ClearRewards[progress.Cleared] else nil

	if reward ~= nil and methods.Cosmetics:Grant(reward) then
		table.insert(outcomes, Outcomes.New("RewardGiven", { Stage = stage.Id, Reward = reward, Reason = "Clears" }))
	end

	if progress.Ready and collection:OpenKeeper(stage.Id) then
		table.insert(outcomes, Outcomes.New("KeeperOpened", { Stage = stage.Id }))
	end

	if progress.Complete then
		table.insert(outcomes, Outcomes.New("StageCompleted", { Stage = stage.Id }))
	end

	return outcomes
end

return StageLevel
