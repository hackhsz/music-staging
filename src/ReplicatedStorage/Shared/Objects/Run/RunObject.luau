--!strict
-- One player's run, replicated to every client: what the HUD, the rival card and the
-- results read. The server's RunController creates it when a song starts, writes it
-- as the run is judged and ends it when the next song starts or the player leaves.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ObjectScope = Shared:WaitForChild("Packages"):WaitForChild("ObjectScope")
local Definition = require(ObjectScope.Definition)
local Types = require(ObjectScope.Types)

Definition.new("Run.RunObject")
	:ReplicatedValue("UserId", Types.Float64, 0)
	:ReplicatedValue("SongId", Types.String, "")
	:ReplicatedValue("Title", Types.String, "")
	:ReplicatedValue("Difficulty", Types.String, "")
	:ReplicatedValue("Mode", Types.String, "")
	:ReplicatedValue("Layout", Types.String, "")
	:ReplicatedValue("Tutorial", Types.Boolean, false)
	:ReplicatedValue("Slot", Types.UInt8, 1)
	:ReplicatedValue("StepCount", Types.UInt16, 0)
	:ReplicatedValue("Judged", Types.UInt16, 0)
	:ReplicatedValue("Score", Types.Float64, 0)
	:ReplicatedValue("Combo", Types.UInt32, 0)
	:ReplicatedValue("MaxCombo", Types.UInt32, 0)
	:ReplicatedValue("Multiplier", Types.Float32, 1)
	:ReplicatedValue("Grades.Perfect", Types.UInt16, 0)
	:ReplicatedValue("Grades.Great", Types.UInt16, 0)
	:ReplicatedValue("Grades.Good", Types.UInt16, 0)
	:ReplicatedValue("Grades.Bad", Types.UInt16, 0)
	:ReplicatedValue("Grades.Miss", Types.UInt16, 0)
	:ReplicatedValue("Life", Types.Float32, 0)
	:ReplicatedValue("MaxLife", Types.Float32, 0)
	:ReplicatedValue("Hype", Types.Float32, 0)
	-- On the clock every client shares (Workspace:GetServerTimeNow), so Fever ends on
	-- time with no write.
	:ReplicatedValue("FeverUntil", Types.Float64, 0)
	:ReplicatedValue("FeverActivations", Types.UInt16, 0)
	:ReplicatedValue("ShieldReady", Types.Boolean, false)
	:ReplicatedValue("Paused", Types.Boolean, false)
	:ReplicatedValue("Completed", Types.Boolean, false)
	:ReplicatedValue("Failed", Types.Boolean, false)
	-- The ability bar: enabled, loadout, charge, maxCharge, slots (id, readyIn,
	-- beatsLeft, usesLeft), pickup, and at, the shared time those counts were taken.
	:ReplicatedValue("Abilities", Types.Any)

local RunObject = {}
RunObject.__index = RunObject

function RunObject.IdFor(player: Player): string
	return `Run_{player.UserId}`
end

function RunObject.new(replicator: any)
	local self = setmetatable({}, RunObject)
	self.Replicator = replicator

	return self
end

function RunObject.IsActive(self: any): boolean
	return not self:Get("Completed")
end

function RunObject.FeverSecondsLeft(self: any): number
	return math.max(0, self:Get("FeverUntil") - Workspace:GetServerTimeNow())
end

function RunObject.IsFeverActive(self: any): boolean
	return RunObject.FeverSecondsLeft(self) > 0
end

return RunObject
