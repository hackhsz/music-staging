-- The onBeat judge: finds the landing or press each beat is graded on and grades it with
-- CoreRules, for plain steps, zones, holds on one tile or any of several, shapes to clear,
-- freezes, poses, claps and rushes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Timing = require(Shared:WaitForChild("Core"):WaitForChild("Timing"))
local CoreRules = require(Shared:WaitForChild("Core"):WaitForChild("CoreRules"))
local SongSchema = require(Shared:WaitForChild("Music"):WaitForChild("SongSchema"))
local Audit = require(script.Parent.Audit)
local Sets = require(script.Parent.Sets)
local Verdicts = require(script.Parent.Verdicts)

local finalizeStep = Verdicts.finalizeStep
local recordSuspicious = Audit.recordSuspicious
local sameCoord = Audit.sameCoord
local toMs = Audit.toMs

-- Where the landing sat against the beat, in seconds, negative being early.
-- A claim counts only for the tile it named. With no claim, fall back to when
-- the server first saw the player, which runs late, so staying silent can never
-- earn a better grade than reporting honestly.
local function arrivalOffsetFor(state: any, step: any, targetTime: number, timingOffset: number, onTile: boolean): number?
	if not onTile then
		return nil
	end

	local targetClock = state.session.startTime + targetTime + timingOffset
	local arrival = state.ledger:arrivalOn(step.x, step.y, targetClock + Timing.LateArriveGrace)

	if arrival ~= nil then
		return arrival - targetClock
	end

	if state.coordEnteredAt ~= nil then
		return state.coordEnteredAt - targetClock
	end

	return nil
end

local function confirmedLandings(state: any): { CoreRules.Landing }
	local landings = {}

	for _, claim in state.ledger.claims do
		if claim.confirmed then
			table.insert(landings, claim)
		end
	end

	return landings
end

local function hasPendingLandingBy(state: any, latestLanding: number): boolean
	for _, claim in state.ledger.claims do
		if not claim.confirmed and claim.at <= latestLanding then
			return true
		end
	end

	return false
end

-- onBeat decides a note from where the player's steps put them when its beat
-- landed, so it waits until every step pressed by then (or within the late
-- grace) has been reported and confirmed. Returns nil while the note is open.
local function onBeatPlacement(state: any, step: any, beatClock: number, now: number): (any?, CoreRules.OnBeatPlacement?)
	if now < beatClock then
		return nil, nil
	end

	local difficulty = state.session.map.difficulty
	local stepSeconds = Timing.getStepSeconds(difficulty)
	local landing, placement = CoreRules.findOnBeatLanding(confirmedLandings(state), step.x, step.y, beatClock, difficulty)
	local latency = state.ledger.latency or Timing.OnBeatDefaultLatency
	local reportedBy = beatClock + stepSeconds + latency + Timing.OnBeatReportMargin
	local graceEnd = Timing.OnBeatLateGrace
	local pending = hasPendingLandingBy(state, beatClock + stepSeconds + graceEnd)

	if now >= beatClock + graceEnd + stepSeconds + Timing.Arrival.confirmSeconds then
		return landing, placement
	end

	if pending then
		return nil, nil
	end

	if placement == "late" or (placement == "onTile" and now >= reportedBy) or now >= reportedBy + graceEnd then
		return landing, placement
	end

	return nil, nil
end

-- With no step reported at or before the beat, only the server's own view can
-- place the player, and it never earns more than a stand's Great.
local function seenDelay(state: any): number
	local delay = state.ledger:getDelay() or Timing.SeenDelayDefault
	return math.clamp(delay, Timing.SeenDelayMin, Timing.SeenDelayMax)
end

local function seenOnTileBy(state: any, step: any, beatClock: number): boolean
	local seenAt = beatClock + seenDelay(state)
	local seen = nil

	for _, entry in state.coordHistory or {} do
		if entry.at > seenAt then
			break
		end

		seen = entry
	end

	return seen ~= nil and seen.x ~= nil and sameCoord(seen, step)
end

local function judgeOnBeatDanger(player: Player, state: any, step: any, stepIndex: number, beatClock: number, now: number): boolean
	local _, placement = onBeatPlacement(state, step, beatClock, now)

	if placement == nil then
		return false
	end

	local onDangerTile = placement == "onTile" or (placement == "unknown" and seenOnTileBy(state, step, beatClock))

	state.attemptedSteps[stepIndex] = true
	state.session:advance()
	finalizeStep(player, state, step, stepIndex, {
		accepted = not onDangerTile,
		grade = if onDangerTile then "Miss" else CoreRules.DodgeGrade,
		reason = if onDangerTile then "danger_tile" else "danger_avoided",
	}, now)

	return true
end

-- A zone beat resolves once a tile of it has the player on it, or once every
-- tile has been decided.
local function onBeatZonePlacement(state: any, zone: { any }, beatClock: number, now: number): (any?, CoreRules.OnBeatPlacement?)
	local open = false
	local lateLanding = nil
	local fallback: CoreRules.OnBeatPlacement = "unknown"

	for _, tile in zone do
		local landing, placement = onBeatPlacement(state, tile, beatClock, now)

		if placement == "onTile" then
			return landing, placement
		end

		if placement == nil then
			open = true
		elseif placement == "late" then
			lateLanding = lateLanding or landing
		elseif placement == "off" then
			fallback = "off"
		end
	end

	if open then
		return nil, nil
	end

	if lateLanding ~= nil then
		return lateLanding, "late"
	end

	return nil, fallback
end

-- A hold is held on the tile it began on; for a hold on any of several tiles, the one landed on.
local function startHold(state: any, step: any, stepIndex: number, result: any, beatClock: number, tile: any)
	local start = beatClock - state.session.startTime

	state.holding = {
		step = step,
		stepIndex = stepIndex,
		tile = tile,
		grade = result.grade,
		deltaMs = result.deltaMs,
		startRawElapsed = start,
		endRawElapsed = start + (tonumber(step.holdSeconds) or 0.35),
	}
end

local function judgeOnBeatZone(
	player: Player,
	state: any,
	step: any,
	stepIndex: number,
	zone: { any },
	beatClock: number,
	now: number
): boolean
	local landing, placement = onBeatZonePlacement(state, zone, beatClock, now)

	if placement == nil then
		return false
	end

	local difficulty = state.session.map.difficulty
	local result

	if landing ~= nil then
		landing.used = true

		local pressOffset = CoreRules.pressOf(landing, difficulty) - beatClock
		local grade = CoreRules.gradeZone(placement, pressOffset, difficulty)
		local pressed = placement == "late" or CoreRules.isTimedPress(pressOffset, difficulty)

		result = {
			accepted = grade ~= "Miss",
			grade = grade,
			reason = if pressed then "zone_step" else "zone_stand",
			deltaMs = if pressed then toMs(pressOffset + Timing.OnBeatLandDelay) else nil,
		}
	else
		local seen = false

		for _, tile in zone do
			seen = seen or (placement ~= "onTile" and seenOnTileBy(state, tile, beatClock))
		end

		local grade = CoreRules.gradeZone(placement, nil, difficulty, seen)
		local missed = if SongSchema.isShape(step) then "not_on_tile" else "outside_zone"

		result = {
			accepted = grade ~= "Miss",
			grade = grade,
			reason = if seen then "unreported_stand" elseif state.currentCoord == nil then "no_position" else missed,
		}
	end

	state.attemptedSteps[stepIndex] = true

	if result.accepted and step.type == "hold" then
		startHold(state, step, stepIndex, result, beatClock, landing or state.currentCoord)

		return true
	end

	state.session:advance()
	finalizeStep(player, state, step, stepIndex, result, now)

	return true
end

-- A shape is cleared by standing on each of its tiles, in any order, before its time runs out;
-- Judge's updateHolding counts the visits from the beat on.
local function judgeOnBeatAll(state: any, step: any, stepIndex: number, beatClock: number, now: number): boolean
	if now < beatClock then
		return false
	end

	local start = beatClock - state.session.startTime
	state.attemptedSteps[stepIndex] = true
	state.holding = {
		kind = "all",
		step = step,
		stepIndex = stepIndex,
		visited = {},
		count = 0,
		startRawElapsed = start,
		endRawElapsed = start + (tonumber(step.holdSeconds) or 0),
	}

	return true
end

-- A freeze beat is held when no step was pressed during it. The server's own
-- view backs the reports up: a move it saw with no step reported for it still
-- breaks the freeze, and is recorded.
local function judgeOnBeatFreeze(player: Player, state: any, step: any, stepIndex: number, beatClock: number, now: number): boolean
	local difficulty = state.session.map.difficulty
	local stepSeconds = Timing.getStepSeconds(difficulty)
	local latency = state.ledger.latency or Timing.OnBeatDefaultLatency
	local fromAt, toAt = CoreRules.freezeWindow(beatClock, Timing.beatSeconds(state.session.map.bpm))
	local deadline = toAt + Timing.OnBeatLateGrace + stepSeconds + Timing.Arrival.confirmSeconds

	if now < toAt + stepSeconds + latency + Timing.OnBeatReportMargin then
		return false
	end

	if hasPendingLandingBy(state, toAt + stepSeconds) and now < deadline then
		return false
	end

	local reported = CoreRules.brokeFreeze(confirmedLandings(state), fromAt, toAt, difficulty)
	local delay = (state.ledger:getDelay() or Timing.FreezeDefaultDelay) + Timing.Arrival.band
	local enteredAt = state.coordEnteredAt
	local seenMoving = enteredAt ~= nil and enteredAt > fromAt + stepSeconds + delay and enteredAt <= toAt + stepSeconds + delay

	if seenMoving and not reported then
		recordSuspicious(state, "unreported_move_in_freeze")
	end

	local grade = CoreRules.gradeFreeze(reported or seenMoving)

	if state.currentCoord == nil then
		grade = "Miss"
	end

	state.attemptedSteps[stepIndex] = true
	state.session:advance()
	finalizeStep(player, state, step, stepIndex, {
		accepted = grade ~= "Miss",
		grade = grade,
		reason = if state.currentCoord == nil then "no_position" elseif grade == "Miss" then "freeze_broken" else "freeze_held",
	}, now)

	return true
end

-- A pose is judged once it is over: on its tile when the beat landed, with no
-- step pressed until it ends. A move the server saw with no step reported
-- for it breaks the pose too, as it does a freeze.
local function judgeOnBeatPose(player: Player, state: any, step: any, stepIndex: number, beatClock: number, now: number): boolean
	local difficulty = state.session.map.difficulty
	local stepSeconds = Timing.getStepSeconds(difficulty)
	local beatSeconds = Timing.beatSeconds(state.session.map.bpm)
	local poseBeats = SongSchema.poseBeatsOf(step)
	local latency = state.ledger.latency or Timing.OnBeatDefaultLatency
	local fromAt, toAt = CoreRules.poseWindow(beatClock, poseBeats, beatSeconds)
	local deadline = toAt + Timing.OnBeatLateGrace + stepSeconds + Timing.Arrival.confirmSeconds

	if now < toAt + stepSeconds + latency + Timing.OnBeatReportMargin then
		return false
	end

	if hasPendingLandingBy(state, toAt + stepSeconds) and now < deadline then
		return false
	end

	local landings = confirmedLandings(state)
	local landing, placement = CoreRules.findOnBeatLanding(landings, step.x, step.y, beatClock, difficulty)
	local onTile = placement == "onTile" or seenOnTileBy(state, step, beatClock)
	local reported = CoreRules.brokePose(landings, beatClock, poseBeats, beatSeconds, difficulty)
	local delay = (state.ledger:getDelay() or Timing.FreezeDefaultDelay) + Timing.Arrival.band
	local enteredAt = state.coordEnteredAt
	local seenMoving = enteredAt ~= nil and enteredAt > fromAt + stepSeconds + delay and enteredAt <= toAt + stepSeconds + delay

	if seenMoving and not reported then
		recordSuspicious(state, "unreported_move_in_pose")
	end

	if landing ~= nil and placement == "onTile" then
		landing.used = true
	end

	local moved = reported or seenMoving
	local grade = if state.currentCoord == nil then "Miss" else CoreRules.gradePose(onTile, moved)
	local reason = "pose_held"

	if state.currentCoord == nil then
		reason = "no_position"
	elseif moved then
		reason = "pose_broken"
	elseif not onTile then
		reason = "not_on_tile"
	end

	state.attemptedSteps[stepIndex] = true
	state.session:advance()
	finalizeStep(player, state, step, stepIndex, {
		accepted = grade ~= "Miss",
		grade = grade,
		reason = reason,
	}, now)

	return true
end

-- A clap takes the nearest unused clap press; where the player stands does not matter.
local function judgeOnBeatClap(player: Player, state: any, step: any, stepIndex: number, beatClock: number, now: number): boolean
	local latency = state.ledger.latency or Timing.OnBeatDefaultLatency

	if now < beatClock + Timing.OnBeatLateGrace + latency + Timing.OnBeatReportMargin then
		return false
	end

	local press = CoreRules.findClapPress(state.ledger.claps, beatClock, Timing.beatSeconds(state.session.map.bpm))
	local offset = if press ~= nil then press.at - beatClock else nil
	local grade = CoreRules.gradeClap(offset, state.session.map.difficulty)

	if press ~= nil then
		press.used = true
	end

	state.attemptedSteps[stepIndex] = true
	state.session:advance()
	finalizeStep(player, state, step, stepIndex, {
		accepted = grade ~= "Miss",
		grade = grade,
		reason = if press ~= nil then "clap" else "no_clap",
		deltaMs = if offset ~= nil then toMs(offset) else nil,
	}, now)

	return true
end

local function onBeatResult(state: any, step: any, landing: any?, placement: CoreRules.OnBeatPlacement, beatClock: number): any
	local difficulty = state.session.map.difficulty
	local seen = placement ~= "onTile" and seenOnTileBy(state, step, beatClock)
	local verdict = CoreRules.judgeOnBeatNote(landing, placement, beatClock, difficulty, seen)

	if landing ~= nil then
		landing.used = true
	end

	if verdict.kind == "miss" then
		local late = CoreRules.arrivedLate(confirmedLandings(state), step.x, step.y, beatClock, Timing.beatSeconds(state.session.map.bpm), difficulty)

		return {
			accepted = false,
			grade = "Miss",
			reason = if state.currentCoord == nil then "no_position" elseif late then "too_late" else "not_on_tile",
		}
	end

	local standReason = if landing ~= nil then "on_tile_stand" else "unreported_stand"

	return {
		accepted = true,
		grade = verdict.grade,
		reason = if verdict.kind == "press" then "on_beat" elseif verdict.kind == "late" then "late_step" else standReason,
		deltaMs = if verdict.pressOffset ~= nil then toMs(verdict.pressOffset + Timing.OnBeatLandDelay) else nil,
	}
end

local function runFor(state: any, step: any, stepIndex: number): any?
	if not SongSchema.isRush(step) then
		return nil
	end

	local run = state.runs[step.rush]

	if run == nil then
		local group = SongSchema.rushGroup(state.session.map.steps, stepIndex)
		run = { first = group[1], last = group[#group], afterAt = nil }
		state.runs[step.rush] = run
	end

	return run
end

-- The server's own view of the run, for a step it never had reported.
local function seenRunLanding(state: any, step: any, afterAt: number, deadline: number): CoreRules.Landing?
	local delay = seenDelay(state)
	local seen = {}

	for _, entry in state.coordHistory or {} do
		if entry.x ~= nil then
			table.insert(seen, { x = entry.x, y = entry.y, at = entry.at - delay, used = false })
		end
	end

	return CoreRules.findRunLanding(seen, step.x, step.y, afterAt, deadline, state.session.map.difficulty)
end

-- A rush tile after the first is a hit the moment a confirmed landing reaches
-- it in order; a Miss waits for the run's deadline and every report due by then.
local function judgeRunTile(
	player: Player,
	state: any,
	step: any,
	stepIndex: number,
	run: any,
	timingOffset: number,
	now: number
): boolean
	local session = state.session
	local difficulty = session.map.difficulty

	local function clockOf(runStep: any): number
		return session.startTime + session:getStepTargetTime(runStep) + timingOffset
	end

	local deadline = CoreRules.runDeadline(clockOf(run.last))
	local afterAt = run.afterAt or clockOf(run.first)
	local landing = CoreRules.findRunLanding(confirmedLandings(state), step.x, step.y, afterAt, deadline, difficulty)

	if landing == nil then
		local stepSeconds = Timing.getStepSeconds(difficulty)
		local latency = state.ledger.latency or Timing.OnBeatDefaultLatency
		local reportedBy = deadline + stepSeconds + latency + Timing.OnBeatReportMargin
		local cutoff = deadline + stepSeconds + Timing.Arrival.confirmSeconds

		if now < cutoff and (now < reportedBy or hasPendingLandingBy(state, deadline + stepSeconds)) then
			return false
		end

		landing = seenRunLanding(state, step, afterAt, deadline)
	end

	if landing ~= nil then
		landing.used = true
		run.afterAt = landing.at
	end

	local reached = landing ~= nil

	state.attemptedSteps[stepIndex] = true
	session:advance()
	finalizeStep(player, state, step, stepIndex, {
		accepted = reached,
		grade = CoreRules.gradeRunTile(reached),
		reason = if reached then "run_reached" elseif state.currentCoord == nil then "no_position" else "missed_run",
	}, now)

	return true
end

-- Holds and slides start like any onBeat note, from the landing; a hold then
-- has to be stood on to its end and a slide must have crossed its whole path.
local function judgeOnBeat(
	player: Player,
	state: any,
	step: any,
	stepIndex: number,
	targetTime: number,
	timingOffset: number,
	now: number
): boolean
	local beatClock = state.session.startTime + targetTime + timingOffset

	if not Sets.plays(state, step) then
		state.attemptedSteps[stepIndex] = true
		state.skippedSteps = (state.skippedSteps or 0) + 1
		state.session:advance()
		Verdicts.finishSkipped(player, state, now)

		return true
	end

	if SongSchema.isAll(step) then
		return judgeOnBeatAll(state, step, stepIndex, beatClock, now)
	end

	if step.type == "danger" then
		return judgeOnBeatDanger(player, state, step, stepIndex, beatClock, now)
	end

	if SongSchema.isFreeze(step) then
		return judgeOnBeatFreeze(player, state, step, stepIndex, beatClock, now)
	end

	if SongSchema.isPose(step) then
		return judgeOnBeatPose(player, state, step, stepIndex, beatClock, now)
	end

	if SongSchema.isClap(step) then
		return judgeOnBeatClap(player, state, step, stepIndex, beatClock, now)
	end

	local zone = SongSchema.zoneOf(step)

	if zone ~= nil then
		return judgeOnBeatZone(player, state, step, stepIndex, zone, beatClock, now)
	end

	local run = runFor(state, step, stepIndex)

	if run ~= nil and run.first ~= step then
		return judgeRunTile(player, state, step, stepIndex, run, timingOffset, now)
	end

	local landing, placement = onBeatPlacement(state, step, beatClock, now)

	if placement == nil then
		return false
	end

	state.attemptedSteps[stepIndex] = true

	local result = onBeatResult(state, step, landing, placement, beatClock)

	if run ~= nil then
		run.afterAt = CoreRules.runStartAt(landing, beatClock)
	end

	if result.accepted and step.type == "hold" then
		startHold(state, step, stepIndex, result, beatClock, step)

		return true
	end

	if result.accepted and step.type == "slide" and type(step.path) == "table" then
		local tracking = state.slideTracking

		if tracking == nil or tracking.stepIndex ~= stepIndex or tracking.pathPos < #step.path then
			result = {
				accepted = true,
				grade = "Good",
				reason = "slide_path_incomplete",
				deltaMs = result.deltaMs,
				withholdTypeBonus = true,
			}
		end
	end

	state.session:advance()
	finalizeStep(player, state, step, stepIndex, result, now)

	return true
end

return {
	arrivalOffsetFor = arrivalOffsetFor,
	onBeatPlacement = onBeatPlacement,
	seenOnTileBy = seenOnTileBy,
	judgeOnBeat = judgeOnBeat,
}
