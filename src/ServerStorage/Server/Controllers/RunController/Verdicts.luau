-- A judged step's verdict scored into the run: points, combo, hype, Fever, life and
-- abilities, then the HitResult, the rival's copy and, at the end, the summary and payout.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Scoring = require(Shared:WaitForChild("Core"):WaitForChild("Scoring"))
local ScoreSummary = require(Shared:WaitForChild("Core"):WaitForChild("ScoreSummary"))
local CrowdHype = require(Shared:WaitForChild("Gameplay"):WaitForChild("CrowdHype"))
local FeverSystem = require(Shared:WaitForChild("Gameplay"):WaitForChild("FeverSystem"))
local LifeGauge = require(Shared:WaitForChild("Gameplay"):WaitForChild("LifeGauge"))
local CoreRules = require(Shared:WaitForChild("Core"):WaitForChild("CoreRules"))
local NetworkController = require(Server.Network.NetworkController)
local Context = require(script.Parent.Context)

local abilityService = Context.abilityService
local getBackend = Context.getBackend
local logRunStep = Context.logRunStep

-- One line per run, so a playtest can be read back without instrumenting the
-- client. See docs/GAMEPLAY_PLAN.md section 8.
local function playtestLine(player: Player, state: any, summary: any): string
	local deltas = state.deltas or {}
	local count = #deltas
	local mean, spread = 0, 0

	if count > 0 then
		local total = 0

		for _, value in deltas do
			total += value
		end

		mean = total / count
		local variance = 0

		for _, value in deltas do
			variance += (value - mean) ^ 2
		end

		spread = math.sqrt(variance / count)
	end

	local misses = {}

	for reason, n in state.missReasons or {} do
		table.insert(misses, string.format("%s=%d", reason, n))
	end

	table.sort(misses)

	local flagged = {}

	for reason, n in state.suspicious or {} do
		table.insert(flagged, string.format("%s=%d", reason, n))
	end

	table.sort(flagged)

	return string.format(
		"[Playtest] %s mode=%s layout=%s song=%s diff=%s rank=%s score=%d acc=%.3f | P=%d G=%d g=%d B=%d M=%d | delta mean=%+.0fms sd=%.0fms n=%d | misses %s | delay=%s | items %d/%d | flagged %s",
		player.Name,
		tostring(state.coreMode),
		tostring(state.boardLayout),
		tostring(state.session.map.id),
		tostring(state.session.map.difficulty),
		tostring(summary.rank),
		summary.score or 0,
		summary.accuracy or 0,
		summary.perfects or 0,
		summary.greats or 0,
		summary.goods or 0,
		summary.bads or 0,
		summary.misses or 0,
		mean,
		spread,
		count,
		(if #misses > 0 then table.concat(misses, " ") else "none"),
		(if state.ledger:getDelay() ~= nil then string.format("%.0fms", state.ledger:getDelay() * 1000) else "unmeasured"),
		state.scoreState.itemsCollected or 0,
		#state.items,
		(if #flagged > 0 then table.concat(flagged, " ") else "none")
	)
end

local function finalizeStep(player: Player, state: any, step: any, stepIndex: number, result: any, now: number)
	abilityService:judge(state, result, step, now)
	local before = abilityService:before(state)

	if result.deltaMs ~= nil then
		table.insert(state.deltas, result.deltaMs)
	end

	if result.grade == "Miss" then
		local reason = tostring(result.reason or "unknown")
		state.missReasons[reason] = (state.missReasons[reason] or 0) + 1
	end

	-- Hold/slide type bonuses are only awarded on successful completion.
	local scoringStep = if result.withholdTypeBonus == true then nil else step

	local _, shielded = Scoring.applyGrade(state.scoreState, result.grade, scoringStep)
	state.hype = CrowdHype.applyGrade(state.hype, result.grade)

	local combo = state.scoreState.combo
	local milestone = if result.grade ~= "Miss" and Scoring.isComboMilestone(combo) then combo else nil

	if milestone ~= nil then
		state.hype = CrowdHype.boost(state.hype, CrowdHype.MilestoneGain)
	end

	local feverStarted = FeverSystem.tryActivate(state.feverState, state.scoreState.combo, state.hype, now)
	local feverBonus = FeverSystem.applyHitBonus(state.feverState, result.accepted, now)

	if feverBonus > 0 then
		state.scoreState.score += feverBonus
		state.scoreState.feverBonusScore = (state.scoreState.feverBonusScore or 0) + feverBonus
		state.hype = math.clamp(state.hype + FeverSystem.HypeBonusPerHit, 0, CrowdHype.Max)
	end

	state.scoreState.feverActivations = state.feverState.activations or 0

	-- Life gauge: drains on Miss/Bad, recovers on good hits (issue 040).
	state.life = LifeGauge.applyGrade(state.life, result.grade, state.session.map.difficulty)

	if abilityService:settle(player, state, result.grade, before, now) then
		shielded = true
		combo = state.scoreState.combo
	end

	local failed = not state.tutorial and LifeGauge.isFailed(state.life, state.session.map.difficulty)

	if result.grade ~= "Miss" and not state.funnelFirstHit then
		state.funnelFirstHit = true
		logRunStep(player, state, "first_hit")
	end

	if not state.funnelHalfway and stepIndex * 2 >= #state.session.map.steps then
		state.funnelHalfway = true
		logRunStep(player, state, "halfway")
	end

	local backend = getBackend()

	if backend ~= nil and backend.Multiplayer ~= nil then
		backend.Multiplayer:updateScore(player, state.scoreState.score, state.scoreState.combo, state.hype)
	end

	NetworkController.SendTo(player, "HitResult", {
		stepIndex = stepIndex,
		step = step,
		grade = result.grade,
		score = state.scoreState.score,
		combo = state.scoreState.combo,
		hype = state.hype,
		life = state.life,
		maxLife = LifeGauge.Max,
		fever = FeverSystem.snapshot(state.feverState, now, feverStarted, feverBonus),
		reason = if result.grade == "Miss" then CoreRules.missReason(result.reason) else nil,
		deltaMs = result.deltaMs,
		milestone = milestone,
		multiplier = Scoring.multiplierFor(combo),
		shielded = shielded,
		shieldReady = state.scoreState.shieldReady,
	})

	-- The rival watches this floor, so they get the verdict too.
	local rival = if backend ~= nil and backend.Multiplayer ~= nil then backend.Multiplayer:getRivalFor(player) else nil

	if rival ~= nil then
		NetworkController.SendTo(rival, "RivalResult", {
			x = step.x,
			y = step.y,
			grade = result.grade,
			fever = state.feverState.active == true,
		})
	end

	-- Complete on natural finish OR an early fail (life hit zero). Guard so the
	-- song only completes once.
	if not state.completed and (failed or state.session:isFinished()) then
		state.completed = true
		state.failedRun = failed

		if failed then
			-- Stop the heartbeat from judging any remaining steps.
			state.session.nextStepIndex = #state.session.map.steps + 1
		end

		local summary = ScoreSummary.fromState(state.scoreState, #state.session.map.steps, state.session.map.performanceGoal)
		summary.songId = state.session.map.id
		summary.songTitle = state.session.map.title
		summary.themeName = type(state.session.map.visualTheme) == "table" and state.session.map.visualTheme.name or nil
		summary.cleared = not failed
		summary.life = state.life
		summary.itemsTotal = #state.items
		summary.abilitiesUsed = if state.abilities ~= nil then state.abilities.activations else 0
		summary.tutorial = state.tutorial
		summary.drill = state.session.map.drill
		summary.suspicious = table.clone(state.suspicious)
		logRunStep(player, state, "finished")

		if not failed then
			logRunStep(player, state, "cleared")
		end

		if RunService:IsStudio() then
			print(playtestLine(player, state, summary))
		end
		local rewards = {}
		local multiplayerStatus = nil

		if backend ~= nil then
			rewards = backend.applySongComplete(player, summary)

			if backend.Multiplayer ~= nil then
				multiplayerStatus = backend.Multiplayer:buildStatusFor(player)
			end
		end

		NetworkController.SendTo(player, "SongComplete", {
			summary = summary,
			rewards = rewards,
			multiplayerStatus = multiplayerStatus,
			cleared = not failed,
		})
	end

	state:Sync(now)
end

return {
	finalizeStep = finalizeStep,
}
