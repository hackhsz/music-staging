--!strict
--!nolint LocalUnused
--!nolint LocalShadow
local task = nil -- Disable usage of Roblox's task scheduler

--[[
	Outputs the current external time as a state object.
]]

local Package = script.Parent.Parent
local Types = require(Package.Types)
local External = require(Package.External)
-- Graph
local change = require(Package.Graph.change)
-- Utility
local nicknames = require(Package.Utility.nicknames)

type ExternalTime = Types.StateObject<number>

type Self = ExternalTime

local class = {}
class.type = "State"
class.kind = "ExternalTime"
class.timeliness = "lazy"
class.dependencySet = table.freeze {}
class._EXTREMELY_DANGEROUS_usedAsValue = External.lastUpdateStep()

local METATABLE = table.freeze {__index = class}

-- PATCH (perf): stock 0.3.0 keeps every timer ever made in one array, changes
-- each of them every frame and finds one to destroy with table.find, so the
-- frame cost grows with every Spring and Tween alive and cleaning up a big scope
-- is quadratic. Here it is a set, and a Stopwatch takes its timer out of it
-- while paused (see _setTicking), so a frame only touches timers in use.
local tickingTimers: {[Self]: true} = {}
local tickOrder: {Self} = {}

local function ExternalTime(
	scope: Types.Scope<unknown>
): ExternalTime
	local createdAt = os.clock()
	local self: Self = setmetatable(
		{
			createdAt = createdAt,
			dependentSet = {},
			lastChange = nil,
			scope = scope,
			validity = "invalid"
		}, 
		METATABLE
	) :: any
	local destroy = function()
		self.scope = nil
		tickingTimers[self] = nil
	end
	self.oldestTask = destroy
	nicknames[self.oldestTask] = "ExternalTime"
	table.insert(scope, destroy)
	tickingTimers[self] = true
	return self
end

function class._evaluate(
	self: Self
): boolean
	-- While someone else could call `change()` on this object, it wouldn't be
	-- idiomatic. So, since the only idiomatic time this function runs is when
	-- the external update step runs, it's safe enough to assume that the result
	-- has always meaningfully changed. The worst that can happen is unexpected
	-- refreshing for people doing unorthodox shenanigans, which is an OK trade.
	return true
end

-- PATCH (perf): Stopwatch's switch. A paused stopwatch no longer depends on its
-- timer, so the timer has nothing to tell anyone until it is unpaused.
function class._setTicking(
	self: Self,
	ticking: boolean
): ()
	if ticking and self.scope ~= nil then
		tickingTimers[self] = true
	else
		tickingTimers[self] = nil
	end
end

External.bindToUpdateStep(function(
	externalNow: number
): ()
	class._EXTREMELY_DANGEROUS_usedAsValue = External.lastUpdateStep()
	-- PATCH (perf): change() only reaches dependents that are still valid. With
	-- none -- a stopwatch nobody has read since -- it would only restamp the
	-- timer, so restamp it here and skip the tables and the sort. The set is
	-- copied first: a change can pause or unpause stopwatches mid-loop.
	local count = 0
	for timer in tickingTimers do
		count += 1
		tickOrder[count] = timer
	end
	local now = os.clock()
	for index = 1, count do
		local timer = tickOrder[index]
		tickOrder[index] = nil
		local live = false
		for dependent in timer.dependentSet do
			if dependent.validity ~= "invalid" then
				live = true
				break
			end
		end
		if live then
			change(timer)
		else
			timer.lastChange = now
		end
	end
end)

-- Do *not* freeze the class table, because it stores the shared value of all
-- external time objects, and is updated every frame because of that.
-- table.freeze(class)
return ExternalTime