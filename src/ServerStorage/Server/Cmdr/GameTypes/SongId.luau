--!strict
-- songId: a song in the catalog, offered by id as the operator types.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SongMapCatalog = require(Shared.Music.SongMapCatalog)

return function(registry: any)
	local ids = {}

	for _, song in SongMapCatalog.listSongs() do
		if not table.find(ids, song.id) then
			table.insert(ids, song.id)
		end
	end

	table.sort(ids)
	registry:RegisterType("songId", registry.Cmdr.Util.MakeEnumType("songId", ids))
end
