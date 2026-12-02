--!strict
-- The reading half of the player's SongCollection record, mounted by the server's record module
-- (DataController.Metamethods.SongCollection) and by its client twin, so both sides answer the
-- same. Each function takes the profile object, anything with Get(path), and returns the record's
-- own tables, to read only.
--
-- The record sits under SongCollection = { Songs = { [songId] = SongRecord }, Stages = { [stageId]
-- = StageRecord } }; what a stage is comes from Configurations.Stages.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Configurations = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Configurations")
local Stages = require(Configurations:WaitForChild("Stages"))

export type StageRecord = {
	Owned: boolean,
	OwnedTime: number,
	-- Stays open once opened, even if the stage gains levels later.
	KeeperOpen: boolean,
	KeeperBeaten: boolean,
	KeeperBeatTime: number,
	-- Its stage-up reveal has been shown (the first stage never has one).
	Revealed: boolean,
}

export type StageProgress = Stages.Meter & {
	Stage: string,
	Owned: boolean,
	KeeperOpen: boolean,
	KeeperBeaten: boolean,
	Rating: string?,
}

export type StageSong = {
	Song: string,
	Record: Stages.SongRecord?,
}

local Reads = {}

Reads.Root = "SongCollection"

local function tableAt(self: any, key: string): { [string]: any }
	local value = self:Get({ Reads.Root, key })

	return if type(value) == "table" then value else {}
end

function Reads.GetSongs(self: any): { [string]: Stages.SongRecord }
	return tableAt(self, "Songs") :: any
end

function Reads.GetSongRecord(self: any, songId: string): Stages.SongRecord?
	return Reads.GetSongs(self)[songId]
end

function Reads.GetLevelRecord(self: any, songId: string, difficulty: string): Stages.DifficultyRecord?
	local record = Reads.GetSongRecord(self, songId)
	local difficulties = if record ~= nil then record.DifficultyBeaten else nil

	return if type(difficulties) == "table" then difficulties[difficulty] else nil
end

function Reads.IsLevelBeaten(self: any, songId: string, difficulty: string): boolean
	local level = Reads.GetLevelRecord(self, songId, difficulty)

	return level ~= nil and level.Beaten == true
end

function Reads.OwnsSong(self: any, songId: string): boolean
	local record = Reads.GetSongRecord(self, songId)

	return record ~= nil and record.Owned == true
end

-- Stage by stage in SongList order, then any song outside the stages by id.
function Reads.GetOwnedSongs(self: any): { string }
	local owned = {}
	local listed = {}

	for _, stage in Stages.GetAll() do
		for _, songId in stage.SongList do
			listed[songId] = true

			if Reads.OwnsSong(self, songId) then
				table.insert(owned, songId)
			end
		end
	end

	local others = {}

	for songId, record in Reads.GetSongs(self) do
		if not listed[songId] and record.Owned == true then
			table.insert(others, songId)
		end
	end

	table.sort(others)
	table.move(others, 1, #others, #owned + 1, owned)

	return owned
end

function Reads.GetStageRecord(self: any, stageId: string): StageRecord?
	return tableAt(self, "Stages")[stageId]
end

function Reads.OwnsStage(self: any, stageId: string): boolean
	local record = Reads.GetStageRecord(self, stageId)

	return record ~= nil and record.Owned == true
end

-- In the order the stages open.
function Reads.GetOwnedStages(self: any): { string }
	local owned = {}

	for _, stage in Stages.GetAll() do
		if Reads.OwnsStage(self, stage.Id) then
			table.insert(owned, stage.Id)
		end
	end

	return owned
end

-- The furthest stage owned: the stage the player is on.
function Reads.GetOwnedStage(self: any): string?
	local owned = Reads.GetOwnedStages(self)

	return owned[#owned]
end

-- Stages owned whose stage-up reveal has not been shown, in the order they open.
function Reads.GetPendingReveals(self: any): { string }
	local pending = {}

	for _, stageId in Reads.GetOwnedStages(self) do
		local record = Reads.GetStageRecord(self, stageId)

		if record ~= nil and record.Revealed ~= true then
			table.insert(pending, stageId)
		end
	end

	return pending
end

function Reads.GetStageProgress(self: any, stageId: string): StageProgress?
	if Stages.Get(stageId) == nil then
		return nil
	end

	local record = Reads.GetStageRecord(self, stageId)
	local meter = Stages.Meter(stageId, Reads.GetSongs(self))
	local progress = meter :: any

	progress.Stage = stageId
	progress.Owned = record ~= nil and record.Owned == true
	progress.KeeperBeaten = record ~= nil and record.KeeperBeaten == true
	progress.KeeperOpen = progress.KeeperBeaten or (record ~= nil and record.KeeperOpen == true) or meter.Ready
	progress.Rating = Stages.Rating(stageId, Reads.GetSongs(self))

	return progress
end

-- The stage's songs in SongList order, each with its record or nil when never played.
function Reads.GetStageCollection(self: any, stageId: string): { StageSong }
	local stage = Stages.Get(stageId)
	local collection = {}

	if stage == nil then
		return collection
	end

	for _, songId in stage.SongList do
		table.insert(collection, { Song = songId, Record = Reads.GetSongRecord(self, songId) })
	end

	return collection
end

-- The median best grade across the stage's levels (Stages.Rating).
function Reads.GetStageRating(self: any, stageId: string): string?
	return Stages.Rating(stageId, Reads.GetSongs(self))
end

return Reads
