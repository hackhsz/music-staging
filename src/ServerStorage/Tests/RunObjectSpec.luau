--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RunObject = require(Shared:WaitForChild("Objects"):WaitForChild("Run"):WaitForChild("RunObject"))
local Definition = require(Shared:WaitForChild("Packages"):WaitForChild("ObjectScope"):WaitForChild("Definition"))

-- Every key the server's RunController writes, at creation and in Sync.
local WRITTEN = {
	"UserId", "SongId", "Title", "Difficulty", "Mode", "Layout", "Tutorial", "Slot", "StepCount", "Life", "MaxLife",
	"Judged", "Score", "Combo", "MaxCombo", "Multiplier", "Grades.Perfect", "Grades.Great", "Grades.Good",
	"Grades.Bad", "Grades.Miss", "Hype", "FeverUntil", "FeverActivations", "ShieldReady", "Paused", "Completed",
	"Failed", "Abilities", "Pattern", "SetsCleared", "SetResults",
}

local function fakeRun(values: { [string]: any }): any
	local run = setmetatable({}, RunObject) :: any
	run.Get = function(_self: any, key: string): any
		return values[key]
	end

	return run
end

local function expect(actual: any, wanted: any, what: string)
	assert(actual == wanted, string.format("%s: expected %s, got %s", what, tostring(wanted), tostring(actual)))
end

return {
	["a run is named after its player and is active until it completes"] = function()
		expect(RunObject.IdFor({ UserId = 42 } :: any), "Run_42", "id")
		expect(RunObject.IsActive(fakeRun({ Completed = false })), true, "running")
		expect(RunObject.IsActive(fakeRun({ Completed = true })), false, "completed")
	end,

	["Fever counts down on the shared clock and is over at its end"] = function()
		local left = RunObject.FeverSecondsLeft(fakeRun({ FeverUntil = Workspace:GetServerTimeNow() + 5 }))
		assert(left > 4.5 and left <= 5, "five seconds left, got " .. tostring(left))
		expect(RunObject.IsFeverActive(fakeRun({ FeverUntil = Workspace:GetServerTimeNow() + 5 })), true, "running")
		expect(RunObject.FeverSecondsLeft(fakeRun({ FeverUntil = 0 })), 0, "never started")
		expect(RunObject.IsFeverActive(fakeRun({ FeverUntil = Workspace:GetServerTimeNow() - 1 })), false, "ended")
	end,

	["every field the server writes is declared on the object"] = function()
		local definition = Definition.Get("Run.RunObject")
		assert(definition ~= nil, "Run.RunObject is not defined")

		for _, key in WRITTEN do
			assert(definition:GetField(key) ~= nil, key .. " is written but not declared")
		end
	end,
}
