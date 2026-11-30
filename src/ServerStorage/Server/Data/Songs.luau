--!strict
-- A profile's unlocked songs. Every unlock goes through here; the caller marks the profile
-- dirty and resends the song catalog.
local Songs = {}

function Songs.Has(profile: any, songId: string): boolean
	return type(profile.unlockedSongs) == "table" and table.find(profile.unlockedSongs, songId) ~= nil
end

-- False when it was already unlocked.
function Songs.Unlock(profile: any, songId: string): boolean
	if Songs.Has(profile, songId) then
		return false
	end

	if type(profile.unlockedSongs) ~= "table" then
		profile.unlockedSongs = {}
	end

	table.insert(profile.unlockedSongs, songId)

	return true
end

return Songs
