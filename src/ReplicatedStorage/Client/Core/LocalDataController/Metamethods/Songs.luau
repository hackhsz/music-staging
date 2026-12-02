--!strict
-- The unlocked songs, read.
local Songs = {}

function Songs.Has(self: any, songId: string): boolean
	local list = self:Get("unlockedSongs")

	return type(list) == "table" and table.find(list, songId) ~= nil
end

return Songs
