--!strict
-- Tears UI down a little each frame, ported from AB Testing Place. A grid losing
-- a hundred cards at once would otherwise destroy a hundred frames and their rig
-- viewports inside one frame.
--
-- Queue hides the instance now, so a layout closes the gap this frame; the scope is
-- cleaned on the frames after, inside BUDGET, and at least one per frame, so a slow
-- device still drains.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- Seconds of cleanup per frame.
local BUDGET = 0.001

local LazyCleanup = {}

local pending: { any } = {}
local head, tail = 1, 0
local connection: RBXScriptConnection? = nil

local function drain()
	local deadline = os.clock() + BUDGET

	repeat
		local scope = pending[head]

		pending[head] = nil
		head += 1

		Fusion.doCleanup(scope)
	until head > tail or os.clock() >= deadline

	if head > tail then
		head, tail = 1, 0

		if connection ~= nil then
			connection:Disconnect()
			connection = nil
		end
	end
end

-- Scope is anything doCleanup takes: a Fusion scope, an instance, a function.
function LazyCleanup.Queue(scope: any, instance: GuiObject?)
	if instance ~= nil then
		instance.Visible = false
	end

	tail += 1
	pending[tail] = scope

	if connection == nil then
		connection = RunService.Heartbeat:Connect(drain)
	end
end

return LazyCleanup
