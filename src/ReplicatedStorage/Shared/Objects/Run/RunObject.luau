--!strict
-- One player's run, replicated to every client: what the HUD, the rival card and the
-- results read. The server's RunController creates it when a song starts, writes it
-- as the run is judged and ends it when the next song starts or the player leaves.
--
-- What the run counts for (Tags, Shared/Progression/RunTags) rides its creation. Its end is
-- final: EndReason is "Completed", "Failed", "Left" or "Replaced", a finished run carries its
-- Result (Shared/Progression/RunResult), and once progression has ingested it, its Outcomes.
-- OnEnded(reason) fires on both sides when EndReason is written.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ObjectScope = Shared:WaitForChild("Packages"):WaitForChild("ObjectScope")
local Definition = require(ObjectScope.Definition)
local Types = require(ObjectScope.Types)
local Signal = require(Shared:WaitForChild("Utility"):WaitForChild("Signal"))
local RunTags = require(Shared:WaitForChild("Progression"):WaitForChild("RunTags"))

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
	-- The pattern of the step judged last, how many pattern sets were cleared, and each set's
	-- result by its index ("1" = true when cleared).
	:ReplicatedValue("Pattern", Types.String, "")
	:ReplicatedValue("SetsCleared", Types.UInt16, 0)
	:ReplicatedValue("SetResults", Types.Any)
	-- The ability bar: enabled, loadout, charge, maxCharge, slots (id, readyIn,
	-- beatsLeft, usesLeft), pickup, and at, the shared time those counts were taken.
	:ReplicatedValue("Abilities", Types.Any)
	:ReplicatedValue("Tags", Types.Any)
	:ReplicatedValue("EndReason", Types.String, "")
	:ReplicatedValue("Result", Types.Any)
	:ReplicatedValue("Outcomes", Types.Any)

local RunObject = {}
RunObject.__index = RunObject

function RunObject.IdFor(player: Player): string
	return `Run_{player.UserId}`
end

function RunObject.new(replicator: any)
	local self = setmetatable({}, RunObject)
	self.Replicator = replicator
	self.OnEnded = Signal.new()
	self.Connections = {
		self:OnSet("EndReason", function(reason: string)
			if reason ~= "" then
				self.OnEnded:Fire(reason)
			end
		end),
	}

	return self
end

function RunObject.GetTags(self: any): { any }
	return self:Get("Tags") or {}
end

function RunObject.GetTag(self: any, kind: string): any?
	return RunTags.Find(self:Get("Tags"), kind)
end

function RunObject.HasTag(self: any, kind: string): boolean
	return RunTags.Has(self:Get("Tags"), kind)
end

function RunObject.IsEnded(self: any): boolean
	return self:Get("EndReason") ~= ""
end

function RunObject.GetEndReason(self: any): string
	return self:Get("EndReason")
end

-- The finished run (a RunResult), or nil while it runs and for a run left or replaced.
function RunObject.GetResult(self: any): any?
	return self:Get("Result")
end

-- What progression made of it, or nil until it was ingested.
function RunObject.GetOutcomes(self: any): { any }?
	return self:Get("Outcomes")
end

function RunObject.Destroy(self: any)
	for _, connection in self.Connections do
		connection:Disconnect()
	end

	table.clear(self.Connections)
	self.OnEnded:DisconnectAll()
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
