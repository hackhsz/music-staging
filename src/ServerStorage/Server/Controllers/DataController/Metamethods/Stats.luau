--!strict
-- Lifetime play stats, per-song completions and each chart's best (rank, score, combo, accuracy
-- and whether it was ever finished), shown on the song picker.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ScoreSummary = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Core"):WaitForChild("ScoreSummary"))

local ROOT = "stats"

local Stats = {}

local function tableOf(value: any): { [any]: any }
	return if type(value) == "table" then value else {}
end

local function recordBest(stats: any, songId: string, summary: any)
	local best = stats.songBests[songId] or {}
	local rank = if type(summary.rank) == "string" then summary.rank else nil

	if ScoreSummary.isBetterRank(rank, best.rank) then
		best.rank = rank
	end

	best.score = math.max(tonumber(best.score) or 0, tonumber(summary.score) or 0)
	best.combo = math.max(tonumber(best.combo) or 0, tonumber(summary.maxCombo) or 0)
	best.accuracy = math.max(tonumber(best.accuracy) or 0, math.clamp(tonumber(summary.accuracy) or 0, 0, 1))
	stats.songBests[songId] = best
end

-- Folds one run in. A failed run counts its grades but sets no best and no completion.
function Stats.RecordRun(self: any, songId: string, summary: any)
	local cleared = summary.cleared ~= false

	self:Update(ROOT, function(stats: any)
		stats = tableOf(stats)
		stats.songBests = tableOf(stats.songBests)
		stats.completedSongs = tableOf(stats.completedSongs)
		stats.bestCombo = math.max(tonumber(stats.bestCombo) or 0, summary.maxCombo or 0)
		stats.totalPerfects = (tonumber(stats.totalPerfects) or 0) + (summary.perfects or 0)
		stats.totalGoods = (tonumber(stats.totalGoods) or 0) + (summary.goods or 0)
		stats.totalMisses = (tonumber(stats.totalMisses) or 0) + (summary.misses or 0)

		if cleared then
			stats.bestScore = math.max(tonumber(stats.bestScore) or 0, summary.score or 0)
			stats.songsCompleted = (tonumber(stats.songsCompleted) or 0) + 1
			stats.completedSongs[songId] = (tonumber(stats.completedSongs[songId]) or 0) + 1
			recordBest(stats, songId, summary)
		end

		return stats
	end)
end

-- The chart counts as finished for its first-finish XP from now on.
function Stats.MarkFinished(self: any, songId: string)
	self:Update({ ROOT, "songBests", songId }, function(best: any)
		best = tableOf(best)
		best.finished = true

		return best
	end)
end

return Stats
