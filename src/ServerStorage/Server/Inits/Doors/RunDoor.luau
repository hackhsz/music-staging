--!strict
-- The run's asks: picking, restarting and leaving a song, pause, the lesson, the timing
-- offset, and the run input the judge grades. Each goes to its owner with the player's
-- run; the owner decides.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local RunHarness = require(Server.Harnesses.RunHarness)
local Inputs = require(Server.Controllers.RunController.Inputs)
local TimingOffsets = require(Server.Controllers.RunController.TimingOffsets)

local RunDoor = {}

local function withRun(input: (Player, any, any) -> ()): (Player, any) -> ()
	return function(player: Player, payload: any)
		input(player, RunHarness.get(player), payload)
	end
end

function RunDoor.Start()
	NetworkController.On("RequestSong", RunHarness.requestSong)
	NetworkController.On("RequestRestart", RunHarness.restart)
	NetworkController.On("ReturnToHub", RunHarness.returnToHub)
	NetworkController.On("RequestPause", RunHarness.setPaused)
	NetworkController.On("StartTutorial", RunHarness.startTutorial)
	NetworkController.On("SkipTutorial", RunHarness.skipTutorial)
	NetworkController.On("SetTimingOffset", TimingOffsets.set)

	NetworkController.On("SubmitHit", withRun(Inputs.submitHit))
	NetworkController.On("ReportArrival", withRun(Inputs.reportArrival))
	NetworkController.On("SubmitPress", withRun(Inputs.submitPress))
	NetworkController.On("SubmitRelease", withRun(Inputs.submitRelease))
	NetworkController.On("SubmitClap", withRun(Inputs.submitClap))
end

return RunDoor
