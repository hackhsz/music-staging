--!strict
-- The player's songs and stages, read: the same reads the server's record module mounts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gameplay = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Gameplay")

return table.clone(require(Gameplay:WaitForChild("SongCollectionReads")))
