local ServerStorage = game:GetService("ServerStorage")

return function(context: any, songId: string): string
	local RunHarness = require(ServerStorage.Server.Harnesses.RunHarness)
	RunHarness.startSong(context.Executor, songId)

	return "Starting " .. songId .. "."
end
