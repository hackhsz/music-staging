--!strict
-- One player's run on the server: the state the judge reads and writes, and the Run
-- object every client follows. RunHarness makes one when a song starts and destroys
-- it when the next one starts or the player leaves; the judge modules beside this one
-- act on its state.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ObjectScope = require(Shared.Packages.ObjectScope)
local RunObject = require(Shared.Objects.Run.RunObject)
local Scoring = require(Shared.Core.Scoring)
local LifeGauge = require(Shared.Gameplay.LifeGauge)

local ADDRESS = "Run.RunObject"
-- True on the player while their run is unfinished; the matchmaker reads it
-- (MultiplayerService.InRunAttribute).
local IN_RUN_ATTRIBUTE = "InRun"

local RunController = {}
RunController.__index = RunController

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end

	local result = {}

	for key, inner in value do
		result[key] = copy(inner)
	end

	return result
end

local function sharedTime(clockTime: number): number
	return clockTime - os.clock() + Workspace:GetServerTimeNow()
end

-- Fields is the run's state as RunHarness builds it: the session, the meters, the
-- ledger and the bookkeeping the judge keeps.
function RunController.new(player: Player, fields: { [string]: any }): any
	local self = setmetatable(fields, RunController) :: any
	local map = self.session.map

	self.player = player
	player:SetAttribute(IN_RUN_ATTRIBUTE, true)

	self.object = ObjectScope.CreateReplicator(ADDRESS, RunObject.IdFor(player), {
		UserId = player.UserId,
		SongId = tostring(map.id or ""),
		Title = tostring(map.title or ""),
		Difficulty = tostring(map.difficulty or ""),
		Mode = tostring(self.coreMode),
		Layout = tostring(self.boardLayout),
		Tutorial = self.tutorial == true,
		Slot = self.slot or 1,
		StepCount = #map.steps,
		Life = self.life,
		MaxLife = LifeGauge.Max,
	})

	return self
end

-- Writes the meters to the Run object; only the fields that changed are sent.
function RunController.Sync(self: any, now: number)
	local object = self.object

	if object == nil or not object:IsAlive() then
		return
	end

	local score = self.scoreState
	local values: { [string]: any } = {
		Judged = math.clamp(self.session.nextStepIndex - 1, 0, #self.session.map.steps),
		Score = score.score,
		Combo = score.combo,
		MaxCombo = score.maxCombo,
		Multiplier = Scoring.multiplierFor(score.combo),
		["Grades.Perfect"] = score.perfects,
		["Grades.Great"] = score.greats,
		["Grades.Good"] = score.goods,
		["Grades.Bad"] = score.bads,
		["Grades.Miss"] = score.misses,
		Life = self.life,
		Hype = self.hype,
		FeverActivations = self.feverState.activations or 0,
		ShieldReady = score.shieldReady == true,
		Paused = self.paused == true,
		Completed = self.completed == true,
		Failed = self.failedRun == true,
	}

	-- Converted only when Fever's end moves, or every write would carry a new float.
	local feverUntil = self.feverState.activeUntil or 0

	if feverUntil ~= self.syncedFeverUntil then
		self.syncedFeverUntil = feverUntil
		values.FeverUntil = if feverUntil > now then sharedTime(feverUntil) else 0
	end

	object:SetMany(values)

	if self.completed and self.player:GetAttribute(IN_RUN_ATTRIBUTE) == true then
		self.player:SetAttribute(IN_RUN_ATTRIBUTE, false)
	end
end

-- The ability bar's state, stamped with the shared time its counts were taken.
function RunController.SetAbilities(self: any, abilities: { [string]: any })
	local object = self.object

	if object == nil or not object:IsAlive() then
		return
	end

	local value = copy(abilities)
	value.at = Workspace:GetServerTimeNow()
	object:Set("Abilities", value)
end

function RunController.Destroy(self: any)
	local object = self.object
	self.object = nil
	self.player:SetAttribute(IN_RUN_ATTRIBUTE, false)

	if object ~= nil and object:IsAlive() then
		object:Destroy()
	end
end

return RunController
