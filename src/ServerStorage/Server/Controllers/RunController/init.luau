--!strict
-- One player's run on the server: the state the judge reads and writes, and the Run
-- object every client follows. RunHarness makes one when a song starts, with the tags
-- progression gave it, and destroys it when the next one starts or the player leaves; the
-- judge modules beside this one act on its state. End(reason, result) is the run's one end,
-- announced on Run.OnEnded (player, reason, result?).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signals = require(ServerStorage:WaitForChild("Server").Network.Signals).Server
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
	self.tags = self.tags or {}
	self.endReason = nil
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
		Tags = copy(self.tags),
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
		Pattern = self.lastPattern or "",
		SetsCleared = self.setsCleared or 0,
	}

	local setResults = self.setResults

	if setResults ~= nil and self.syncedSets ~= self.setsJudged then
		self.syncedSets = self.setsJudged
		values.SetResults = table.clone(setResults)
	end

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

-- The run's end, once: Completed or Failed with its RunResult, or Left or Replaced with none.
function RunController.End(self: any, reason: string, result: any?)
	if self.endReason ~= nil then
		return
	end

	self.endReason = reason

	local object = self.object

	if object ~= nil and object:IsAlive() then
		local values: { [string]: any } = { EndReason = reason }

		if result ~= nil then
			values.Result = copy(result)
		end

		object:SetMany(values)
	end

	Signals:Fire("Run.OnEnded", self.player, reason, result)
end

-- What progression made of the finished run.
function RunController.SetOutcomes(self: any, outcomes: { any })
	local object = self.object

	if object ~= nil and object:IsAlive() then
		object:Set("Outcomes", copy(outcomes))
	end
end

-- A run still going when it is destroyed ends as Left, or as the reason given.
function RunController.Destroy(self: any, reason: string?)
	self:End(reason or "Left")

	local object = self.object
	self.object = nil
	self.player:SetAttribute(IN_RUN_ATTRIBUTE, false)

	if object ~= nil and object:IsAlive() then
		object:Destroy()
	end
end

return RunController
