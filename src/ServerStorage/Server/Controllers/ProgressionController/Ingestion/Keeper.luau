--!strict
-- A stage's Keeper challenge: the Keeper's level, played while the Keeper is open and not yet
-- beaten. A finished run at the Keeper's grade or better beats the Keeper, gives the stage's
-- reward and opens the next stage; anything short of it is a try, and tries are unlimited. A run
-- anti-cheat flags cannot beat a Keeper.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stages = require(Shared:WaitForChild("Configurations"):WaitForChild("Stages"))
local Progression = Shared:WaitForChild("Progression")
local Outcomes = require(Progression:WaitForChild("Outcomes"))
local RunTags = require(Progression:WaitForChild("RunTags"))

local Keeper = {}

Keeper.Kind = "Keeper"
Keeper.Priority = 20

function Keeper.Tag(context: any): any?
	local level = context.Level

	if level == nil or context.Tutorial or not Stages.IsKeeperLevel(level) then
		return nil
	end

	local progress = context.Profile.Methods.SongCollection:GetStageProgress(level.Stage)

	if progress == nil or not progress.Owned or not progress.KeeperOpen or progress.KeeperBeaten then
		return nil
	end

	local stage = Stages.Get(level.Stage) :: Stages.Stage

	return RunTags.New("Keeper", { Stage = stage.Id, Keeper = stage.Keeper.Name, Grade = stage.Keeper.Grade })
end

function Keeper.Ingest(context: any, result: any, tag: any): { any }
	local stage = Stages.Get(tag.Stage)
	local methods = context.Profile.Methods
	local collection = methods.SongCollection
	local record = if stage ~= nil then collection:GetStageRecord(stage.Id) else nil

	-- Beaten since the run started, by another run or a command.
	if stage == nil or (record ~= nil and record.KeeperBeaten) then
		return {}
	end

	local reason = if not result.Cleared
		then "Failed"
		elseif result.Flagged then "Flagged"
		elseif not Stages.BeatsKeeper(stage.Id, result.Grade) then "Grade"
		else nil

	if reason ~= nil then
		local need = stage.Keeper.Grade

		return {
			Outcomes.New("KeeperFailed", { Stage = stage.Id, Grade = result.Grade, Need = need, Reason = reason }),
		}
	end

	collection:BeatKeeper(stage.Id)

	local outcomes = { Outcomes.New("KeeperBeaten", { Stage = stage.Id, Grade = result.Grade }) }

	if stage.Reward ~= nil and methods.Cosmetics:Grant(stage.Reward) then
		local fields = { Stage = stage.Id, Reward = stage.Reward, Reason = "Keeper" }

		table.insert(outcomes, Outcomes.New("RewardGiven", fields))
	end

	local nextStage = Stages.Next(stage.Id)

	if nextStage ~= nil and collection:GiveStage(nextStage.Id) then
		table.insert(outcomes, Outcomes.New("StageOpened", { Stage = nextStage.Id }))
	end

	return outcomes
end

return Keeper
