--!strict
-- The player's songs and stages, the record Stage Progression is built on, under SongCollection:
--   Songs[songId]  = { Owned, BestScore, Cleared, DifficultyBeaten[difficulty] = { Beaten,
--                      FirstBeatTime, BestScore, BestGrade } }
--   Stages[stageId] = { Owned, OwnedTime, KeeperOpen, KeeperBeaten, KeeperBeatTime, Revealed }
-- A difficulty is Beaten once finished at Stages.ClearGrade or better; a song is Cleared once every
-- difficulty its stage plays is beaten. The reads are SongCollectionReads, shared with the client
-- twin. What a run records, when a Keeper opens and what beating one pays are the progression
-- harness's; this keeps the record, and every profile owns the first stage.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stages = require(Shared:WaitForChild("Configurations"):WaitForChild("Stages"))
local ScoreSummary = require(Shared:WaitForChild("Core"):WaitForChild("ScoreSummary"))
local SongMapCatalog = require(Shared:WaitForChild("Music"):WaitForChild("SongMapCatalog"))
local SongCollectionReads = require(Shared:WaitForChild("Gameplay"):WaitForChild("SongCollectionReads"))

export type SongRecord = Stages.SongRecord
export type DifficultyRecord = Stages.DifficultyRecord
export type StageRecord = SongCollectionReads.StageRecord

local ROOT = SongCollectionReads.Root

local SongCollection = table.clone(SongCollectionReads)

local function tableOf(value: any): { [any]: any }
	return if type(value) == "table" then value else {}
end

local function songRecord(record: any): SongRecord
	record = tableOf(record)
	record.Owned = record.Owned == true
	record.BestScore = tonumber(record.BestScore) or 0
	record.DifficultyBeaten = tableOf(record.DifficultyBeaten)
	record.Cleared = record.Cleared == true

	return record
end

local function stageRecord(record: any): StageRecord
	record = tableOf(record)
	record.Owned = record.Owned == true
	record.OwnedTime = tonumber(record.OwnedTime) or 0
	record.KeeperOpen = record.KeeperOpen == true
	record.KeeperBeaten = record.KeeperBeaten == true
	record.KeeperBeatTime = tonumber(record.KeeperBeatTime) or 0
	record.Revealed = record.Revealed == true

	return record
end

-- True when it was not owned before. A song is its bare id, as SongMapCatalog lists it.
function SongCollection.GiveSong(self: any, songId: string): boolean
	if SongMapCatalog.getMap(songId) == nil or SongCollection.OwnsSong(self, songId) then
		return false
	end

	self:Update({ ROOT, "Songs", songId }, function(record: any)
		record = songRecord(record)
		record.Owned = true

		return record
	end)

	return true
end

-- Its records are kept, so giving it back later restores them.
function SongCollection.RevokeSong(self: any, songId: string): boolean
	if not SongCollection.OwnsSong(self, songId) then
		return false
	end

	return self:Set({ ROOT, "Songs", songId, "Owned" }, false)
end

-- Gives the stage and every song in it, its stage-up reveal still to show. True when the stage
-- was not owned before.
function SongCollection.GiveStage(self: any, stageId: string): boolean
	local stage = Stages.Get(stageId)

	if stage == nil then
		return false
	end

	for _, songId in stage.SongList do
		SongCollection.GiveSong(self, songId)
	end

	if SongCollection.OwnsStage(self, stageId) then
		return false
	end

	self:Update({ ROOT, "Stages", stageId }, function(record: any)
		record = stageRecord(record)
		record.Owned = true
		record.OwnedTime = os.time()

		return record
	end)

	return true
end

-- Takes the stage and its songs; their records and the Keeper's are kept.
function SongCollection.RevokeStage(self: any, stageId: string): boolean
	local stage = Stages.Get(stageId)

	if stage == nil or not SongCollection.OwnsStage(self, stageId) then
		return false
	end

	for _, songId in stage.SongList do
		SongCollection.RevokeSong(self, songId)
	end

	return self:Set({ ROOT, "Stages", stageId, "Owned" }, false)
end

-- The stage-up reveal has been shown. True when it had not been.
function SongCollection.MarkRevealed(self: any, stageId: string): boolean
	local record = SongCollection.GetStageRecord(self, stageId)

	if record == nil or record.Revealed == true then
		return false
	end

	return self:Set({ ROOT, "Stages", stageId, "Revealed" }, true)
end

-- The Keeper stays open from here on. True when it was not open before.
function SongCollection.OpenKeeper(self: any, stageId: string): boolean
	local record = SongCollection.GetStageRecord(self, stageId)

	if Stages.Get(stageId) == nil or (record ~= nil and record.KeeperOpen == true) then
		return false
	end

	self:Update({ ROOT, "Stages", stageId }, function(current: any)
		current = stageRecord(current)
		current.KeeperOpen = true

		return current
	end)

	return true
end

-- True when it was not beaten before.
function SongCollection.BeatKeeper(self: any, stageId: string): boolean
	local record = SongCollection.GetStageRecord(self, stageId)

	if Stages.Get(stageId) == nil or (record ~= nil and record.KeeperBeaten == true) then
		return false
	end

	self:Update({ ROOT, "Stages", stageId }, function(current: any)
		current = stageRecord(current)
		current.KeeperOpen = true
		current.KeeperBeaten = true
		current.KeeperBeatTime = os.time()

		return current
	end)

	return true
end

-- One finished run of a level: keeps the best score and grade, and beats the level when the grade
-- clears it. Returns whether this run beat it for the first time.
function SongCollection.RecordLevel(
	self: any,
	songId: string,
	difficulty: string,
	grade: string?,
	score: number
): boolean
	if table.find(Stages.Difficulties, difficulty) == nil then
		return false
	end

	local firstBeat = false

	self:Update({ ROOT, "Songs", songId }, function(record: any)
		record = songRecord(record)

		local level = tableOf(record.DifficultyBeaten[difficulty])

		level.Beaten = level.Beaten == true
		level.FirstBeatTime = tonumber(level.FirstBeatTime) or 0
		level.BestScore = math.max(tonumber(level.BestScore) or 0, score)

		if ScoreSummary.isBetterRank(grade, level.BestGrade) then
			level.BestGrade = grade
		end

		if not level.Beaten and Stages.IsClear(grade) then
			level.Beaten = true
			level.FirstBeatTime = os.time()
			firstBeat = true
		end

		record.DifficultyBeaten[difficulty] = level
		record.BestScore = math.max(record.BestScore, score)
		record.Cleared = Stages.SongCleared(songId, record)

		return record
	end)

	return firstBeat
end

-- Every profile owns the first stage, a new one and one from before stages alike, and the first
-- stage has no reveal.
function SongCollection.OnStart(self: any)
	local first = Stages.First()

	if first ~= nil then
		SongCollection.GiveStage(self, first.Id)
		SongCollection.MarkRevealed(self, first.Id)
	end
end

-- Back to a new player's songs and stages. An operator's command.
function SongCollection.Reset(self: any)
	self:Set(ROOT, { Songs = {}, Stages = {} })
	SongCollection.OnStart(self)
end

return SongCollection
