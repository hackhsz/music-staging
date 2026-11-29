--!strict
--!nolint LocalUnused
--!nolint LocalShadow

--[[
	Roblox implementation for Fusion's abstract provider layer.
]]

local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Package = script.Parent
local External = require(Package.External)

local RobloxExternal = {}

RobloxExternal.policies = {
	allowWebLinks = RunService:IsStudio()
}

--[[
   Sends an immediate task to the external provider. Throws if none is set.
]]
-- PATCHED (2026-11-26): an immediate task runs on a recycled runner thread instead of a new one each
-- time -- the free-runner pattern LemonSignal uses, with a small pool so a task that schedules another (an
-- Observer setting a Value with Observers of its own) reuses runners too. Every Observer change (each reactive
-- UI property) comes through here, so the old task.spawn(resume) made one new coroutine per property update.
-- A task that finishes puts its runner back; one that yields keeps it until it finishes. An error ends only
-- its own runner and is reported as task.spawn would report it.
local freeRunners: {thread} = {}
local MAX_FREE_RUNNERS = 16

local function runAndRelease(resume: () -> ())
	local runner = coroutine.running()
	resume()
	if #freeRunners < MAX_FREE_RUNNERS then
		table.insert(freeRunners, runner)
	end
end

local function runnerLoop()
	while true do
		runAndRelease(coroutine.yield())
	end
end

function RobloxExternal.doTaskImmediate(
	resume: () -> ()
)
	local runner = table.remove(freeRunners)
	if runner == nil then
		runner = coroutine.create(runnerLoop)
		coroutine.resume(runner)
	end
	task.spawn(runner :: thread, resume)
end

--[[
	Sends a deferred task to the external provider. Throws if none is set.
]]
function RobloxExternal.doTaskDeferred(
	resume: () -> ()
)
	task.defer(resume)
end

--[[
	Errors in a different thread to preserve the flow of execution.
]]
function RobloxExternal.logErrorNonFatal(
	errorString: string
)
	task.spawn(error, errorString, 0)
end

--[[
	Shows a warning message in the output.
]]
RobloxExternal.logWarn = warn

--[[
	Sends an update step to Fusion using the Roblox clock time.
]]
local function performUpdateStep()
	External.performUpdateStep(os.clock())
end

--[[
	Binds Fusion's update step to RunService step events.
]]
local stopSchedulerFunc = nil :: (() -> ())?
function RobloxExternal.startScheduler()
	if stopSchedulerFunc ~= nil then
		return
	end
	if RunService:IsClient() then
		-- In cases where multiple Fusion modules are running simultaneously,
		-- this prevents collisions.
		local id = "FusionUpdateStep_" .. HttpService:GenerateGUID()
		RunService:BindToRenderStep(
			id,
			Enum.RenderPriority.First.Value,
			performUpdateStep
		)
		stopSchedulerFunc = function()
			RunService:UnbindFromRenderStep(id)
		end
	else
		local connection = RunService.Heartbeat:Connect(performUpdateStep)
		stopSchedulerFunc = function()
			connection:Disconnect()
		end
	end
end

--[[
	Unbinds Fusion's update step from RunService step events.
]]
function RobloxExternal.stopScheduler()
	if stopSchedulerFunc ~= nil then
		stopSchedulerFunc()
		stopSchedulerFunc = nil
	end
end

return RobloxExternal