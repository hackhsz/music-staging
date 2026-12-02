--!strict
-- The songs the player has unlocked (unlockedSongs), the only writer of them. The caller resends
-- the song catalog, whose locks follow this list.
local ROOT = "unlockedSongs"

local Songs = {}

function Songs.Has(self: any, songId: string): boolean
	local list = self:Get(ROOT)

	return type(list) == "table" and table.find(list, songId) ~= nil
end

-- False when it was already unlocked.
function Songs.Unlock(self: any, songId: string): boolean
	if Songs.Has(self, songId) then
		return false
	end

	self:Update(ROOT, function(list: any)
		list = if type(list) == "table" then list else {}
		table.insert(list, songId)

		return list
	end)

	return true
end

return Songs
