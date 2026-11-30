--!strict
-- Starts the run harness: the song catalog and timing offset for each player who
-- joins, the clean-up when they leave, and the judge's clock.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local RunHarness = require(Server.Harnesses.RunHarness)

local RunInit = {}

function RunInit.Start()
	RunHarness.Start()
end

return RunInit
