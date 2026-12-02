--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Stages = require(Shared:WaitForChild("Configurations"):WaitForChild("Stages"))
local SongCollectionReads = require(Shared:WaitForChild("Gameplay"):WaitForChild("SongCollectionReads"))

local function beaten(grade: string?): any
	return { Beaten = grade ~= nil, FirstBeatTime = 1, BestScore = 100, BestGrade = grade }
end

-- A profile stand-in: the reads only need Get(path).
local function newSong(): any
	return { Owned = true, BestScore = 0, Cleared = false, DifficultyBeaten = {} }
end

local function profileWith(collection: any): any
	return {
		Get = function(_, path: { string })
			local node = { SongCollection = collection }

			for _, key in path do
				node = if type(node) == "table" then node[key] else nil
			end

			return node
		end,
	}
end

local function firstStage(): Stages.Stage
	return Stages.First() :: Stages.Stage
end

return {
	["the Keeper opens at 70% of the levels, rounded up"] = function()
		for _, stage in Stages.GetAll() do
			local total = #Stages.GetLevels(stage.Id)
			local threshold = Stages.KeeperThreshold(stage.Id)

			assert(threshold >= total * Stages.UnlockShare, `{stage.Id}: {threshold} of {total} is under the share`)
			assert(threshold - 1 < total * Stages.UnlockShare, `{stage.Id}: {threshold} of {total} rounds up too far`)
		end
	end,

	["every level is its song at its difficulty, and resolves to a chart"] = function()
		for _, stage in Stages.GetAll() do
			local levels = Stages.GetLevels(stage.Id)

			assert(#levels == #stage.SongList * #stage.Difficulties, `{stage.Id} has a level per song and difficulty`)

			for _, level in levels do
				assert(level.Key == `{level.Song}:{level.Difficulty}`, "a level's key is song:difficulty")
				assert(Stages.LevelOfChart(level.ChartId) == level, `{level.ChartId} maps back to its level`)
				assert(Stages.StageOfSong(level.Song) == stage, `{level.Song} belongs to {stage.Id}`)
			end
		end
	end,

	["stages open in order and the first one has no stage before it"] = function()
		local all = Stages.GetAll()

		for index, stage in all do
			assert(stage.Order == index, `{stage.Id} is stage {index}`)
			assert(Stages.Next(stage.Id) == all[index + 1], `{stage.Id} opens the one after it`)
		end
	end,

	["a level is cleared at grade C or better"] = function()
		assert(Stages.IsClear("C") and Stages.IsClear("S"), "C and above clear")
		assert(not Stages.IsClear("-") and not Stages.IsClear(nil), "no grade does not clear")
	end,

	["the meter counts only the stage's beaten levels"] = function()
		local stage = firstStage()
		local levels = Stages.GetLevels(stage.Id)
		local songs = {}

		for index = 1, Stages.KeeperThreshold(stage.Id) do
			local level = levels[index]

			songs[level.Song] = songs[level.Song] or newSong()
			songs[level.Song].DifficultyBeaten[level.Difficulty] = beaten("B")
		end

		songs["not-a-stage-song"] = newSong()
		songs["not-a-stage-song"].DifficultyBeaten.Easy = beaten("S")

		local meter = Stages.Meter(stage.Id, songs)

		assert(meter.Cleared == meter.Threshold and meter.Ready, "the threshold opens the Keeper")
		assert(not meter.Complete == (meter.Cleared < meter.Total), "complete only when every level is beaten")
		assert(not Stages.Meter(stage.Id, {}).Ready, "nothing beaten opens nothing")
	end,

	["the rating is the lower middle grade, unplayed levels counting lowest"] = function()
		local stage = firstStage()
		local levels = Stages.GetLevels(stage.Id)
		local songs = {}

		for index, level in levels do
			songs[level.Song] = songs[level.Song] or newSong()
			songs[level.Song].DifficultyBeaten[level.Difficulty] = beaten(if index <= #levels / 2 then "A" else "S")
		end

		assert(Stages.Rating(stage.Id, songs) == "A", "an even split rates the lower half")
		assert(Stages.Rating(stage.Id, {}) == nil, "an unplayed stage has no rating")
	end,

	["a song is cleared once every difficulty of its stage is beaten"] = function()
		local stage = firstStage()
		local record = newSong()
		local song = stage.SongList[1]

		for index, difficulty in stage.Difficulties do
			assert(not Stages.SongCleared(song, record :: any), `not cleared with {index - 1} beaten`)
			record.DifficultyBeaten[difficulty] = beaten("C")
		end

		assert(Stages.SongCleared(song, record :: any), "cleared with every difficulty beaten")
	end,

	["the reads find owned songs and stages and the stage's progress"] = function()
		local stage = firstStage()
		local song = stage.SongList[1]
		local profile = profileWith({
			Songs = { [song] = newSong() },
			Stages = {
				[stage.Id] = {
					Owned = true,
					OwnedTime = 1,
					KeeperOpen = false,
					KeeperBeaten = false,
					KeeperBeatTime = 0,
				},
			},
		})

		assert(SongCollectionReads.OwnsSong(profile, song), "the song is owned")
		assert(SongCollectionReads.GetOwnedSongs(profile)[1] == song, "and listed")
		assert(SongCollectionReads.GetOwnedStage(profile) == stage.Id, "the furthest stage owned is the first")

		local progress = SongCollectionReads.GetStageProgress(profile, stage.Id) :: any

		assert(progress.Owned and not progress.KeeperOpen and progress.Cleared == 0, "a fresh stage's progress")
		assert(#SongCollectionReads.GetStageCollection(profile, stage.Id) == #stage.SongList, "one entry per song")
	end,
}
