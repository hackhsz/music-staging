--!strict
-- The clock for work that waits or repeats, on either side: one Heartbeat serves
-- every pending Delay, Wait and Every, and is dropped whenever nothing is waiting.
-- Ported from AB Testing Place without its per-plot tick speed, so a second is a second.
-- Delay and Every return an entry that Cancel takes.
local RunService = game:GetService("RunService")

type Entry = {
	left: number,
	every: number?,
	thread: thread?,
	callback: ((...any) -> ())?,
	args: { n: number, [number]: any }?,
}

local TickClock = {}

-- Order is not kept: nothing relies on which of two entries due on one frame goes first.
local pending: { Entry } = {}
local connection: RBXScriptConnection? = nil

local function step(deltaTime: number)
	local due = {}
	local index = 1

	while index <= #pending do
		local entry = pending[index]
		entry.left -= deltaTime

		if entry.left > 0 then
			index += 1
		else
			table.insert(due, entry)

			if entry.every ~= nil then
				entry.left += entry.every
				index += 1
			else
				pending[index] = pending[#pending]
				pending[#pending] = nil
			end
		end
	end

	-- Fired after the walk, so a callback that schedules more lands on the next frame.
	for _, entry in due do
		if entry.thread ~= nil then
			if coroutine.status(entry.thread) == "suspended" then
				task.spawn(entry.thread)
			end
		elseif entry.callback ~= nil and entry.args ~= nil then
			task.spawn(entry.callback, table.unpack(entry.args, 1, entry.args.n))
		end
	end

	if #pending == 0 and connection ~= nil then
		connection:Disconnect()
		connection = nil
	end
end

local function schedule(entry: Entry): Entry
	table.insert(pending, entry)

	if connection == nil then
		connection = RunService.Heartbeat:Connect(step)
	end

	return entry
end

-- Callback(...) after seconds. Returns the entry Cancel takes.
function TickClock.Delay(seconds: number, callback: (...any) -> (), ...: any): Entry
	return schedule({ left = math.max(seconds, 0), callback = callback, args = table.pack(...) })
end

-- Callback(...) every seconds, the first time one interval from now, until cancelled.
function TickClock.Every(seconds: number, callback: (...any) -> (), ...: any): Entry
	assert(seconds > 0, "[DanceDanceStep] TickClock.Every needs a positive interval")

	return schedule({ left = seconds, every = seconds, callback = callback, args = table.pack(...) })
end

-- Yields the calling thread for seconds.
function TickClock.Wait(seconds: number)
	schedule({ left = math.max(seconds, 0), thread = coroutine.running() })

	return coroutine.yield()
end

-- False when the entry already fired and was not repeating.
function TickClock.Cancel(entry: Entry): boolean
	local index = table.find(pending, entry)

	if index == nil then
		return false
	end

	pending[index] = pending[#pending]
	pending[#pending] = nil

	return true
end

function TickClock.Count(): number
	return #pending
end

return TickClock
