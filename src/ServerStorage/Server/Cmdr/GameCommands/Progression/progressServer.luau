local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Stages = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Configurations"):WaitForChild("Stages"))
local ProgressionHarness = require(Server.Harnesses.ProgressionHarness)

local function keeperState(progress: any): string
	if progress.KeeperBeaten then
		return "beaten"
	end

	return if progress.KeeperOpen then "open" else "closed"
end

return function(_context: any, player: Player): string
	local progression = ProgressionHarness.Get(player)

	if progression == nil then
		return `{player.Name}: no profile`
	end

	local collection = progression.Profile.Methods.SongCollection
	local lines = { progression:Describe() }

	for _, stage in Stages.GetAll() do
		local progress = collection:GetStageProgress(stage.Id)

		table.insert(lines, ("%s %s: %d/%d cleared, Keeper %s at %d (%s %s), rating %s%s"):format(
			stage.Id,
			if progress.Owned then "owned" else "locked",
			progress.Cleared,
			progress.Total,
			keeperState(progress),
			progress.Threshold,
			stage.Keeper.Name,
			stage.Keeper.Grade,
			tostring(progress.Rating or "-"),
			if progress.Complete then ", star" else ""
		))
	end

	return table.concat(lines, "\n")
end
