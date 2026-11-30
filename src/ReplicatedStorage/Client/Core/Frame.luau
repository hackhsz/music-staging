--!strict
-- The client's per-frame work for the rhythm, on two connections. Each phase list runs its
-- steps in the order written here, not in whatever order their connections happened to be
-- made. Work that can run slower than the frame goes on a Stepper instead; the camera keeps
-- its BindToRenderStep priority and the dance rig its PreSimulation hook.
local RunService = game:GetService("RunService")

export type Step = () -> ()

local Frame = {}

-- Just before the frame draws: the character takes its step, then the run draws the floor
-- around the tile it now stands on.
Frame.RenderPhases = { "Mover", "Run" }
-- After physics: the audio clock takes its sample, then held keys repeat.
Frame.HeartbeatPhases = { "Audio", "Input" }

local steps: { [string]: Step } = {}
local frames = 0
local started = false

local function runPhases(phases: { string })
	for _, phase in phases do
		local step = steps[phase]

		if step == nil then
			continue
		end

		local ok, problem = xpcall(step, debug.traceback)

		-- Reported, not raised, so one failing phase never holds up the phases after it.
		if not ok then
			task.spawn(error, problem, 0)
		end
	end
end

local function start()
	if started then
		return
	end

	started = true

	RunService.RenderStepped:Connect(function()
		runPhases(Frame.RenderPhases)
	end)

	RunService.Heartbeat:Connect(function()
		frames += 1
		runPhases(Frame.HeartbeatPhases)
	end)
end

-- Puts step in its phase, replacing the one there; nil empties the phase.
function Frame.Bind(phase: string, step: Step?)
	local known = table.find(Frame.RenderPhases, phase) ~= nil or table.find(Frame.HeartbeatPhases, phase) ~= nil
	assert(known, `[DanceDanceStep] Frame has no phase called {phase}`)

	if step ~= nil then
		steps[phase] = step
	else
		steps[phase] = nil
	end

	start()
end

-- Frames run since the loop started, for whoever measures the frame rate.
function Frame.Count(): number
	start()

	return frames
end

return Frame
