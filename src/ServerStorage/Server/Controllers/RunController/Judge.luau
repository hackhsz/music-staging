-- One run's judge, stepped every frame by RunHarness: due steps and items graded in
-- order, holds held to their end and slide paths followed.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Timing = require(Shared:WaitForChild("Core"):WaitForChild("Timing"))
local Scoring = require(Shared:WaitForChild("Core"):WaitForChild("Scoring"))
local CrowdHype = require(Shared:WaitForChild("Gameplay"):WaitForChild("CrowdHype"))
local FeverSystem = require(Shared:WaitForChild("Gameplay"):WaitForChild("FeverSystem"))
local CoreRules = require(Shared:WaitForChild("Core"):WaitForChild("CoreRules"))
local NetworkController = require(Server.Network.NetworkController)
local Audit = require(script.Parent.Audit)
local Context = require(script.Parent.Context)
local HighwayJudge = require(script.Parent.HighwayJudge)
local OnBeatJudge = require(script.Parent.OnBeatJudge)
local TimingOffsets = require(script.Parent.TimingOffsets)
local Verdicts = require(script.Parent.Verdicts)

local arrivalOffsetFor = OnBeatJudge.arrivalOffsetFor
local finalizeStep = Verdicts.finalizeStep
local matchmaker = Context.matchmaker
local getTimingOffsetState = TimingOffsets.getTimingOffsetState
local judgeHighway = HighwayJudge.judgeHighway
local judgeOnBeat = OnBeatJudge.judgeOnBeat
local onBeatPlacement = OnBeatJudge.onBeatPlacement
local sameCoord = Audit.sameCoord
local seenOnTileBy = OnBeatJudge.seenOnTileBy
local toMs = Audit.toMs

-- Report times are plain server-clock times, so the arrival checks stay honest;
-- how far the player's music runs from the planned start moves the beat instead,
-- clamped to the client's own follow limits, as the timing offset is.
local function noteMusicShift(state: any, payload: any)
	local shift = tonumber(payload.s)

	if shift ~= nil and shift == shift then
		state.musicShift = math.clamp(shift, -Timing.AudioFollowLimitSeconds, Timing.AudioLeadLimitSeconds)
	end
end

local function judgedOffset(player: Player, state: any): number
	return getTimingOffsetState(player).offset - (state.musicShift or 0)
end

local function processDueSteps(player: Player, state: any, now: number)
	local timingOffset = judgedOffset(player, state)

	while not state.session:isFinished() do
		local step = state.session:getCurrentStep()

		if step == nil then
			return
		end

		-- Per-player latency calibration shifts every judgement, including
		-- the expired-miss deadline.
		local elapsed = state.session:getElapsed(now) - timingOffset
		local targetTime = state.session:getStepTargetTime(step)
		local stepIndex = state.session.nextStepIndex

		if state.coreMode == CoreRules.Modes.Highway then
			if not judgeHighway(player, state, step, stepIndex, targetTime, timingOffset, elapsed, now) then
				return
			end

			continue
		end

		if state.coreMode == CoreRules.Modes.OnBeat then
			if not judgeOnBeat(player, state, step, stepIndex, targetTime, timingOffset, now) or state.holding ~= nil then
				return
			end

			continue
		end

		if step.type == "danger" then
			-- Danger steps are judged by avoidance: once the beat lands, players
			-- standing clear of the danger tile succeed without needing an input.
			if elapsed < targetTime + Timing.PerfectWindow then
				return
			end

			state.attemptedSteps[stepIndex] = true
			state.session:advance()

			local onDangerTile = sameCoord(state.currentCoord, step)

			finalizeStep(player, state, step, stepIndex, {
				accepted = not onDangerTile,
				grade = onDangerTile and "Miss" or "Perfect",
				reason = onDangerTile and "danger_tile" or "danger_avoided",
			}, now)
		elseif step.type == "hold" or step.type == "slide" then
			-- Holds/slides still need the player to start them with an input; if
			-- none arrives by the Bad window, they expire as a miss.
			if elapsed <= targetTime + Timing.BadWindow + Timing.HoldStartExpiryGrace then
				return
			end

			state.attemptedSteps[stepIndex] = true
			state.session:advance()
			finalizeStep(player, state, step, stepIndex, {
				accepted = false,
				grade = "Miss",
				reason = "expired",
			}, now)
		else
			-- Plain "stand and wait" step: judged the moment the beat lands by
			-- where the player is standing and how long they settled there. No
			-- tap needed -- walk to the telegraphed tile during the travel window
			-- and let the beat land on you (Zhong's core-loop redesign).
			if elapsed < targetTime then
				return
			end

			local onTile = sameCoord(state.currentCoord, step)

			-- Late-arrival grace: if the player isn't on the tile the instant the
			-- beat lands, give them a short window (Timing.LateArriveGrace) to still
			-- arrive (counts as Good) before it misses -- grounded in the ~135-150 ms
			-- outer hit window common to osu!/mania, adapted for a movement game.
			-- A report for this tile not yet matched to a position means the
			-- player most likely got there; wait for the position to catch up.
			local reportPending = state.coreMode == CoreRules.Modes.ArriveOnTime
				and state.ledger:hasPending(step.x, step.y)

			if not onTile and (elapsed < targetTime + Timing.LateArriveGrace or reportPending) then
				return
			end

			state.attemptedSteps[stepIndex] = true
			state.session:advance()

			local settleSeconds = (onTile and state.coordEnteredAt ~= nil)
					and math.max(now - state.coordEnteredAt, 0)
				or 0
			local beatSeconds = Timing.beatSeconds(state.session.map.bpm)
			local mode = state.coreMode or CoreRules.Default
			local grade, landingOffset

			if mode == CoreRules.Modes.StandWait then
				grade = Timing.gradeStandAndWait(onTile, settleSeconds, beatSeconds)
			else
				landingOffset = arrivalOffsetFor(state, step, targetTime, timingOffset, onTile)
				grade = CoreRules.grade(mode, landingOffset, settleSeconds, beatSeconds, state.session.map.difficulty)
			end

			finalizeStep(player, state, step, stepIndex, {
				accepted = grade ~= "Miss",
				grade = grade,
				reason = onTile and "stand_hit" or "not_on_tile",
				deltaMs = if landingOffset ~= nil then toMs(landingOffset) else nil,
			}, now)
		end
	end
end

-- Items sit beside the notes and are judged like an onBeat note on their tile,
-- but a skipped one costs nothing and neither touches the combo.
local function processDueItems(player: Player, state: any, now: number)
	if state.items[state.nextItemIndex] == nil then
		return
	end

	local timingOffset = judgedOffset(player, state)

	while true do
		local index = state.nextItemIndex
		local item = state.items[index]

		if item == nil then
			return
		end

		local beatClock = state.session.startTime + state.session:getStepTargetTime(item) + timingOffset
		local _, placement = onBeatPlacement(state, item, beatClock, now)

		if placement == nil then
			return
		end

		state.nextItemIndex = index + 1

		if not CoreRules.collectsItem(placement, seenOnTileBy(state, item, beatClock)) then
			NetworkController.SendTo(player, "ItemResult", { itemIndex = index, x = item.x, y = item.y, collected = false })
			continue
		end

		local bonus = Scoring.applyItem(state.scoreState)
		state.hype = CrowdHype.boost(state.hype, CrowdHype.ItemGain)
		FeverSystem.extend(state.feverState, FeverSystem.ItemExtendSeconds, now)
		local feverStarted = FeverSystem.tryActivate(state.feverState, state.scoreState.combo, state.hype, now)
		state.scoreState.feverActivations = state.feverState.activations or 0

		matchmaker:updateScore(player, state.scoreState.score, state.scoreState.combo, state.hype)

		NetworkController.SendTo(player, "ItemResult", {
			itemIndex = index,
			x = item.x,
			y = item.y,
			collected = true,
			bonus = bonus,
			score = state.scoreState.score,
			hype = state.hype,
			fever = FeverSystem.snapshot(state.feverState, now, feverStarted, 0),
		})
		state:Sync(now)
	end
end

-- A shape clears the moment its last tile is stood on; at its end, half its tiles or more is
-- a Good and fewer a Miss.
local function updateClearing(player: Player, state: any, holding: any, rawElapsed: number, now: number)
	local coord = state.currentCoord
	local zone = holding.step.zone or {}

	if coord ~= nil and rawElapsed >= holding.startRawElapsed then
		for index, tile in zone do
			if not holding.visited[index] and sameCoord(coord, tile) then
				holding.visited[index] = true
				holding.count += 1
			end
		end
	end

	local cleared = holding.count >= #zone

	if not cleared and rawElapsed < holding.endRawElapsed then
		return
	end

	local grade = if cleared then "Perfect" elseif holding.count * 2 >= #zone then "Good" else "Miss"

	state.holding = nil
	state.session:advance()
	finalizeStep(player, state, holding.step, holding.stepIndex, {
		accepted = grade ~= "Miss",
		grade = grade,
		reason = if cleared then "shape_cleared" elseif grade == "Miss" then "shape_unfinished" else "shape_partly",
		withholdTypeBonus = not cleared,
	}, now)
end

local function updateHolding(player: Player, state: any, now: number)
	local holding = state.holding

	if holding == nil then
		return
	end

	local rawElapsed = state.session:getElapsed(now)

	if holding.kind == "all" then
		updateClearing(player, state, holding, rawElapsed, now)

		return
	end

	if rawElapsed >= holding.endRawElapsed then
		-- Hold completed: finalize with the timing grade from the initial hit.
		state.holding = nil
		state.session:advance()
		finalizeStep(player, state, holding.step, holding.stepIndex, {
			accepted = true,
			grade = holding.grade,
			reason = "hold_completed",
			deltaMs = holding.deltaMs,
		}, now)

		return
	end

	if sameCoord(state.currentCoord, holding.tile or holding.step) then
		return
	end

	local requiredDuration = math.max(holding.endRawElapsed - holding.startRawElapsed, 0.001)
	local heldFraction = (rawElapsed - holding.startRawElapsed) / requiredDuration

	local grade = CoreRules.gradeHold(holding.grade, heldFraction)

	state.holding = nil
	state.session:advance()
	finalizeStep(player, state, holding.step, holding.stepIndex, {
		accepted = grade ~= "Miss",
		grade = grade,
		reason = if grade == "Miss" then "hold_released_too_early" else "hold_released_early",
		deltaMs = holding.deltaMs,
		withholdTypeBonus = grade ~= "Miss",
	}, now)
end

-- Whether a chart has any slide, worked out once per chart: most have none, and the
-- per-frame scan below is then skipped for every player playing it.
local slideCharts: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function hasSlides(map: any): boolean
	local known = slideCharts[map]

	if known == nil then
		known = false

		for _, step in map.steps do
			if step.type == "slide" then
				known = true
				break
			end
		end

		slideCharts[map] = known
	end

	return known
end

local function updateSlideTracking(state: any, now: number)
	local session = state.session

	if not hasSlides(session.map) then
		state.slideTracking = nil
		return
	end

	local elapsed = session:getElapsed(now)
	local bpm = tonumber(session.map.bpm)
	local beatSeconds = Timing.beatSeconds(bpm)
	local leadSeconds = math.max(2 * beatSeconds, 0.9)

	-- Slide paths can start on tiles the player must cross while earlier
	-- steps are still current, so scan pending steps for the nearest slide
	-- whose telegraph window has opened instead of waiting for it to become
	-- the current step.
	local slideStep = nil
	local slideIndex = nil
	local index = session.nextStepIndex

	while true do
		local step = session:getStep(index)

		if step == nil or elapsed < session:getStepTargetTime(step) - leadSeconds then
			break
		end

		if step.type == "slide" and type(step.path) == "table" then
			slideStep = step
			slideIndex = index

			break
		end

		index += 1
	end

	if slideStep == nil then
		state.slideTracking = nil

		return
	end

	if state.slideTracking == nil or state.slideTracking.stepIndex ~= slideIndex then
		state.slideTracking = {
			stepIndex = slideIndex,
			pathPos = 0,
		}
	end

	local coord = state.currentCoord

	if coord == nil then
		return
	end

	local tracking = state.slideTracking
	local nextTile = slideStep.path[tracking.pathPos + 1]

	if sameCoord(coord, nextTile) then
		tracking.pathPos += 1
	end
end

return {
	noteMusicShift = noteMusicShift,
	judgedOffset = judgedOffset,
	processDueSteps = processDueSteps,
	processDueItems = processDueItems,
	updateHolding = updateHolding,
	updateSlideTracking = updateSlideTracking,
}
