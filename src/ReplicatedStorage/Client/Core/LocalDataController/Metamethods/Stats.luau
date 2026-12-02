--!strict
-- Lifetime stats and each chart's best, read.
local Stats = {}

function Stats.Get(self: any, key: string): number
	return tonumber(self:Get({ "stats", key })) or 0
end

-- The chart's best { rank, score, combo, accuracy, finished }, or nil before a clear.
function Stats.Best(self: any, songId: string): any
	return self:Get({ "stats", "songBests", songId })
end

return Stats
