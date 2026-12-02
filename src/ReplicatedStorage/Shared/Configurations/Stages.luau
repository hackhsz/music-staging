--!strict
-- The stages songs come in (Stage Progression, 1 Dec 2026). A stage is a pack of songs played at a
-- set of difficulties; one song at one difficulty is a level. A level is cleared by finishing it
-- at ClearGrade or better. Once UnlockShare of a stage's levels are cleared its Keeper opens, and
-- reaching the Keeper's grade on the Keeper's level opens the next stage.
--
-- Facts, and the arithmetic over a player's song records, read the same on both sides. A player's
-- own record is DataController's SongCollection; the meter and the rating here take its Songs.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CosmeticsCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("CosmeticsCatalog"))
local ScoreSummary = require(Shared:WaitForChild("Core"):WaitForChild("ScoreSummary"))
local SongMapCatalog = require(Shared:WaitForChild("Music"):WaitForChild("SongMapCatalog"))

export type Keeper = {
	Name: string,
	Song: string,
	Difficulty: string,
	Grade: string,
}

export type Stage = {
	Id: string,
	Name: string,
	Bpm: number,
	SongList: { string },
	Difficulties: { string },
	Keeper: Keeper,
	-- A cosmetic id, given when the Keeper is beaten.
	Reward: string?,
	-- Cosmetic ids given as the stage's cleared levels reach each count.
	ClearRewards: { [number]: string }?,
	-- Set on registering: stages open in this order.
	Order: number,
}

export type Level = {
	Stage: string,
	Song: string,
	Difficulty: string,
	Key: string,
	ChartId: string,
}

export type DifficultyRecord = {
	Beaten: boolean,
	FirstBeatTime: number,
	BestScore: number,
	BestGrade: string?,
}

export type SongRecord = {
	Owned: boolean,
	BestScore: number,
	DifficultyBeaten: { [string]: DifficultyRecord },
	Cleared: boolean,
}

export type Meter = {
	Cleared: number,
	Total: number,
	Threshold: number,
	-- Enough levels cleared for the Keeper.
	Ready: boolean,
	-- Every level cleared: the stage gets a star.
	Complete: boolean,
}

local Stages = {}

Stages.UnlockShare = 0.7
Stages.ClearGrade = "C"
Stages.Difficulties = { "Easy", "Normal", "Hard", "Expert" }

-- 0.7 of 10 is 7.000000000000001 in floating point, which would round up to 8.
local SHARE_EPSILON = 1e-9

local registered: { Stage } = {}
local byId: { [string]: Stage } = {}
local levelsOf: { [string]: { Level } } = {}
local levelByKey: { [string]: Level } = {}
local levelByChart: { [string]: Level } = {}
local stageOfSong: { [string]: Stage } = {}

local function fail(stageId: any, message: string)
	error(`[DanceDanceStep] Stage {tostring(stageId)}: {message}`, 3)
end

local function isGrade(grade: any): boolean
	return type(grade) == "string" and ScoreSummary.isBetterRank(grade, nil)
end

function Stages.LevelKey(song: string, difficulty: string): string
	return `{song}:{difficulty}`
end

-- The chart a level plays: SongMapCatalog lists a song's main difficulty under the bare song id
-- and every other one as "<song>-<difficulty>".
function Stages.ChartOf(song: string, difficulty: string): string?
	local lower = string.lower(difficulty)
	local map = SongMapCatalog.getMap(`{song}-{lower}`)

	if map ~= nil then
		return map.id
	end

	map = SongMapCatalog.getMap(song)

	return if map ~= nil and map.difficulty == lower then map.id else nil
end

local function checkList(stageId: any, list: any, what: string)
	if type(list) ~= "table" or #list == 0 then
		fail(stageId, `{what} must list at least one`)
	end

	local seen = {}

	for _, entry in list do
		if type(entry) ~= "string" or seen[entry] then
			fail(stageId, `{what} has a repeat or a non-string: {tostring(entry)}`)
		end

		seen[entry] = true
	end
end

local function validate(record: any)
	local id = record.Id

	if type(id) ~= "string" or id == "" or byId[id] ~= nil then
		fail(id, "needs an Id no other stage has")
	elseif type(record.Name) ~= "string" or type(record.Bpm) ~= "number" then
		fail(id, "needs a Name and a Bpm")
	end

	checkList(id, record.SongList, "SongList")
	checkList(id, record.Difficulties, "Difficulties")

	for _, difficulty in record.Difficulties do
		if table.find(Stages.Difficulties, difficulty) == nil then
			fail(id, `{difficulty} is not one of {table.concat(Stages.Difficulties, ", ")}`)
		end
	end

	for _, song in record.SongList do
		if stageOfSong[song] ~= nil then
			fail(id, `{song} is already in stage {stageOfSong[song].Id}`)
		end

		for _, difficulty in record.Difficulties do
			if Stages.ChartOf(song, difficulty) == nil then
				fail(id, `{song} has no {difficulty} chart`)
			end
		end
	end

	local keeper = record.Keeper

	if type(keeper) ~= "table" or type(keeper.Name) ~= "string" then
		fail(id, "needs a Keeper with a Name")
	elseif not (table.find(record.SongList, keeper.Song) and table.find(record.Difficulties, keeper.Difficulty)) then
		fail(id, "the Keeper's song and difficulty must be one of the stage's levels")
	elseif not isGrade(keeper.Grade) then
		fail(id, `the Keeper's grade {tostring(keeper.Grade)} is not a grade`)
	end

	if record.Reward ~= nil and CosmeticsCatalog.getItem(record.Reward) == nil then
		fail(id, `the reward {tostring(record.Reward)} is not a cosmetic`)
	end

	local levelCount = #record.SongList * #record.Difficulties

	for count, reward in record.ClearRewards or {} do
		if type(count) ~= "number" or count < 1 or count > levelCount or count % 1 ~= 0 then
			fail(id, `a clear reward at {tostring(count)} is outside its {levelCount} levels`)
		elseif CosmeticsCatalog.getItem(reward) == nil then
			fail(id, `the clear reward {tostring(reward)} is not a cosmetic`)
		end
	end
end

-- Adds a stage after the ones before it. A stage that names a missing chart, a song another stage
-- has, or a Keeper outside its levels stops the module loading, so a typo cannot ship quietly.
function Stages.RegisterStageRecord(record: any): Stage
	validate(record)

	record.Order = #registered + 1
	table.freeze(record.SongList)
	table.freeze(record.Difficulties)
	table.freeze(record.Keeper)

	if record.ClearRewards ~= nil then
		table.freeze(record.ClearRewards)
	end

	local stage = table.freeze(record) :: Stage
	local levels = {}

	for _, song in stage.SongList do
		stageOfSong[song] = stage

		for _, difficulty in stage.Difficulties do
			local level = table.freeze({
				Stage = stage.Id,
				Song = song,
				Difficulty = difficulty,
				Key = Stages.LevelKey(song, difficulty),
				ChartId = Stages.ChartOf(song, difficulty) :: string,
			})

			table.insert(levels, level)
			levelByKey[level.Key] = level
			levelByChart[level.ChartId] = level
		end
	end

	table.insert(registered, stage)
	byId[stage.Id] = stage
	levelsOf[stage.Id] = table.freeze(levels)

	return stage
end

function Stages.Get(stageId: string): Stage?
	return byId[stageId]
end

-- Every stage, in the order they open.
function Stages.GetAll(): { Stage }
	return table.clone(registered)
end

function Stages.First(): Stage?
	return registered[1]
end

function Stages.Next(stageId: string): Stage?
	local stage = byId[stageId]

	return if stage ~= nil then registered[stage.Order + 1] else nil
end

function Stages.StageOfSong(songId: string): Stage?
	return stageOfSong[songId]
end

-- The stage's levels, song by song in SongList order, each at every difficulty.
function Stages.GetLevels(stageId: string): { Level }
	return levelsOf[stageId] or {}
end

function Stages.GetLevel(key: string): Level?
	return levelByKey[key]
end

-- The level a chart is, or nil for a chart no stage plays.
function Stages.LevelOfChart(chartId: string): Level?
	return levelByChart[chartId]
end

-- Cleared levels needed to open the Keeper: UnlockShare of the stage's levels, rounded up.
function Stages.KeeperThreshold(stageId: string): number
	local total = #Stages.GetLevels(stageId)

	return math.ceil(total * Stages.UnlockShare - SHARE_EPSILON)
end

function Stages.IsClear(grade: string?): boolean
	return ScoreSummary.meetsGrade(grade, Stages.ClearGrade)
end

function Stages.IsKeeperLevel(level: Level): boolean
	local stage = byId[level.Stage]

	return stage ~= nil and stage.Keeper.Song == level.Song and stage.Keeper.Difficulty == level.Difficulty
end

function Stages.BeatsKeeper(stageId: string, grade: string?): boolean
	local stage = byId[stageId]

	return stage ~= nil and ScoreSummary.meetsGrade(grade, stage.Keeper.Grade)
end

function Stages.LevelRecord(songs: { [string]: SongRecord }?, level: Level): DifficultyRecord?
	local song = if songs ~= nil then songs[level.Song] else nil
	local difficulties = if song ~= nil then song.DifficultyBeaten else nil

	return if difficulties ~= nil then difficulties[level.Difficulty] else nil
end

-- Whether every difficulty the song's stage plays is beaten.
function Stages.SongCleared(songId: string, record: SongRecord?): boolean
	local stage = stageOfSong[songId]

	if stage == nil or record == nil then
		return false
	end

	for _, difficulty in stage.Difficulties do
		local level = record.DifficultyBeaten[difficulty]

		if level == nil or not level.Beaten then
			return false
		end
	end

	return true
end

function Stages.Meter(stageId: string, songs: { [string]: SongRecord }?): Meter
	local levels = Stages.GetLevels(stageId)
	local cleared = 0

	for _, level in levels do
		local record = Stages.LevelRecord(songs, level)

		if record ~= nil and record.Beaten then
			cleared += 1
		end
	end

	local threshold = Stages.KeeperThreshold(stageId)

	return {
		Cleared = cleared,
		Total = #levels,
		Threshold = threshold,
		Ready = #levels > 0 and cleared >= threshold,
		Complete = #levels > 0 and cleared == #levels,
	}
end

-- The stage's median best grade across its levels, an unplayed level counting below every grade;
-- the lower of the two middle grades when the count is even. Nil when that middle is unplayed.
function Stages.Rating(stageId: string, songs: { [string]: SongRecord }?): string?
	local grades: { string | false } = {}

	for _, level in Stages.GetLevels(stageId) do
		local record = Stages.LevelRecord(songs, level)
		local grade = if record ~= nil then record.BestGrade else nil

		table.insert(grades, if isGrade(grade) then grade :: string else false)
	end

	if #grades == 0 then
		return nil
	end

	table.sort(grades, function(a, b)
		return ScoreSummary.isBetterRank(if b then b else nil, if a then a else nil)
	end)

	local middle = grades[math.ceil(#grades / 2)]

	return if middle then middle else nil
end

Stages.RegisterStageRecord {
	Id = "A",
	Name = "Stage A",
	Bpm = 130,
	SongList = { "just-a-little-static", "do-you-read-me", "our-hearts" },
	Difficulties = { "Easy", "Normal" },
	Keeper = { Name = "HANA", Song = "our-hearts", Difficulty = "Normal", Grade = "B" },
	Reward = "star-mic-001",
	-- Stage A is short and generous: its second clear gives a small item.
	ClearRewards = { [2] = "candy-hairpin-001" },
}

Stages.RegisterStageRecord {
	Id = "B",
	Name = "Stage B",
	Bpm = 130,
	SongList = { "under-the-starlight", "i-dont-wait" },
	Difficulties = { "Easy", "Normal" },
	Keeper = { Name = "MIRA", Song = "i-dont-wait", Difficulty = "Normal", Grade = "A" },
	Reward = "petal-trail-001",
}

return Stages
