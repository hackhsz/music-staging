-- The run input a player sends: the stand-and-wait hold and slide starts, and the
-- landing, press, release and clap reports the judge grades from.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Timing = require(Shared:WaitForChild("Core"):WaitForChild("Timing"))
local Board = require(Shared:WaitForChild("Floor"):WaitForChild("Board"))
local BoardLayouts = require(Shared:WaitForChild("Floor"):WaitForChild("BoardLayouts"))
local HitValidator = require(Shared:WaitForChild("Core"):WaitForChild("HitValidator"))
local CoreRules = require(Shared:WaitForChild("Core"):WaitForChild("CoreRules"))
local Audit = require(script.Parent.Audit)
local Context = require(script.Parent.Context)
local Judge = require(script.Parent.Judge)
local Verdicts = require(script.Parent.Verdicts)

local HIGHWAY_LANES = Context.HIGHWAY_LANES
local finalizeStep = Verdicts.finalizeStep
local judgedOffset = Judge.judgedOffset
local noteMusicShift = Judge.noteMusicShift
local recordSuspicious = Audit.recordSuspicious
local toMs = Audit.toMs
local updatePositionAudit = Audit.updatePositionAudit
local updateSlideTracking = Judge.updateSlideTracking

local function submitHit(player: Player, state: any, payload: any)
	if state == nil then
		return
	end

	-- onBeat starts holds and slides from the landing, like every other note.
	if state.coreMode == CoreRules.Modes.OnBeat then
		return
	end

	local now = os.clock()
	updatePositionAudit(player, state, now)
	updateSlideTracking(state, now)

	if tonumber(payload.stepIndex) ~= state.session.nextStepIndex then
		recordSuspicious(state, "stale_or_future_step_index")
		return
	end

	local step = state.session:getCurrentStep()

	if step == nil then
		return
	end

	-- Plain steps use stand-and-wait: they are judged by where the player is
	-- standing when the beat lands (see processDueSteps), so taps for them are
	-- ignored here. Only holds and slides are started via an input.
	if step.type ~= "hold" and step.type ~= "slide" then
		return
	end

	if state.attemptedSteps[state.session.nextStepIndex] then
		recordSuspicious(state, "repeated_step_attempt")
		return
	end

	state.attemptedSteps[state.session.nextStepIndex] = true

	local stepIndex = state.session.nextStepIndex
	local timingOffset = judgedOffset(player, state)
	local hitTime = state.session:getElapsed(now) - timingOffset
	local targetTime = state.session:getStepTargetTime(step)
	local hitCoord = state.currentCoord
	local result

	if hitCoord == nil then
		-- Never fabricate a coordinate for a player who is off the board or
		-- has no character; the submission is judged as a miss.
		result = {
			accepted = false,
			grade = "Miss",
			reason = "no_position",
		}
		recordSuspicious(state, "no_position")
	else
		result = HitValidator.validate(step, hitCoord, hitTime, targetTime)
	end

	local dwellTime = state.coordEnteredAt ~= nil and now - state.coordEnteredAt or 0

	if result.accepted and dwellTime < Timing.MinTileDwellSeconds then
		result = {
			accepted = false,
			grade = "Miss",
			reason = "tile_dwell_too_short",
		}
		recordSuspicious(state, "tile_dwell_too_short")
	end

	-- Signed early/late feedback for the HUD, after latency calibration.
	result.deltaMs = toMs(hitTime - targetTime)

	if result.accepted and step.type == "hold" then
		-- A hold is not finalized at tap time: the session heartbeat verifies
		-- the player stays on the tile until targetTime + holdSeconds and only
		-- then fires HitResult, so the session does not advance yet.
		local holdSeconds = tonumber(step.holdSeconds) or 0.35

		state.holding = {
			step = step,
			stepIndex = stepIndex,
			grade = result.grade,
			deltaMs = result.deltaMs,
			startRawElapsed = state.session:getElapsed(now),
			endRawElapsed = targetTime + holdSeconds + timingOffset,
		}

		return
	end

	if result.accepted and step.type == "slide" and type(step.path) == "table" then
		local tracking = state.slideTracking
		local pathComplete = tracking ~= nil
			and tracking.stepIndex == stepIndex
			and tracking.pathPos >= #step.path

		if not pathComplete then
			-- Reached the end tile in time but skipped path tiles: downgrade
			-- to Good and withhold the slide completion bonus.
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
end

-- The client reports when its own step landed, because the replicated position
-- the server watches arrives 140-300 ms late, far too coarse to grade against a
-- beat. The claim is only trusted when it sits close to this player's running
-- delay estimate, which caps what shifting a claim can buy.
local function reportArrival(player: Player, state: any, payload: any)
	local x = tonumber(payload.x)
	local y = tonumber(payload.y)
	local claimedSync = tonumber(payload.t)

	if x == nil or y == nil or claimedSync == nil or claimedSync ~= claimedSync then
		return
	end

	if not Board.isValidCoord(x, y) then
		return
	end

	if state == nil or state.completed or state.paused then
		return
	end

	noteMusicShift(state, payload)

	local now = os.clock()
	updatePositionAudit(player, state, now)

	-- GetServerTimeNow shares one base across server and clients; os.clock does
	-- not, so convert the claim into the clock the session is judged on.
	local clockShift = now - Workspace:GetServerTimeNow()
	local claimed = claimedSync + clockShift
	local onBeat = state.coreMode == CoreRules.Modes.OnBeat
	local stepSeconds = Timing.getStepSeconds(state.session.map.difficulty)
	local previousLanding = state.lastLandingAt

	-- onBeat judges the press, so a step quicker than a step-time would let a
	-- late press pass as an earlier one.
	if onBeat and previousLanding ~= nil and claimed - previousLanding < stepSeconds - Timing.OnBeatStepTolerance then
		recordSuspicious(state, "step_faster_than_step_time")
		return
	end

	local pressAt = nil
	local claimedPress = tonumber(payload.p)

	if onBeat and claimedPress ~= nil then
		local press = claimedPress + clockShift
		local lead = claimed - press

		if press ~= press or lead < stepSeconds - Timing.OnBeatStepTolerance or lead > Timing.OnBeatMaxPressLead then
			recordSuspicious(state, "implausible_press_time")
		else
			-- A buffered press counts from when its step could start, as in the
			-- Music Game, so pressing early into the buffer is never judged early.
			pressAt = if previousLanding ~= nil then math.max(press, previousLanding) else press
		end
	end

	local refused = state.ledger:submit(x, y, claimed, now, state.currentCoord, state.coordEnteredAt)

	if refused == nil then
		local claim = state.ledger.claims[#state.ledger.claims]
		state.lastLandingAt = claim.at
		claim.pressAt = if pressAt ~= nil then pressAt + (claim.at - claimed) else nil
	end

	if refused ~= nil then
		recordSuspicious(state, refused)
	end
end

local function submitPress(player: Player, state: any, payload: any)
	local lane = tonumber(payload.lane)
	local claimedSync = tonumber(payload.t)

	if lane == nil or claimedSync == nil or claimedSync ~= claimedSync then
		return
	end

	if lane ~= math.floor(lane) or lane < 1 or lane > HIGHWAY_LANES then
		return
	end

	if state == nil or state.completed or state.paused or state.coreMode ~= CoreRules.Modes.Highway then
		return
	end

	noteMusicShift(state, payload)

	local now = os.clock()
	local claimed = claimedSync + (now - Workspace:GetServerTimeNow())
	local refused = state.ledger:submitPress(lane, claimed, now)

	if refused ~= nil then
		recordSuspicious(state, refused)
	end
end

local function submitRelease(player: Player, state: any, payload: any)
	local lane = tonumber(payload.lane)
	local claimedSync = tonumber(payload.t)

	if lane == nil or claimedSync == nil or claimedSync ~= claimedSync then
		return
	end

	if lane ~= math.floor(lane) or lane < 1 or lane > HIGHWAY_LANES then
		return
	end

	if state == nil or state.completed or state.paused or state.coreMode ~= CoreRules.Modes.Highway then
		return
	end

	noteMusicShift(state, payload)

	local now = os.clock()
	local claimed = claimedSync + (now - Workspace:GetServerTimeNow())
	local refused = state.ledger:submitRelease(lane, claimed, now)

	if refused ~= nil then
		recordSuspicious(state, refused)
	end
end

local function submitClap(player: Player, state: any, payload: any)
	local claimedSync = tonumber(payload.t)

	if claimedSync == nil or claimedSync ~= claimedSync then
		return
	end

	if state == nil or state.completed or state.paused then
		return
	end

	if state.coreMode ~= CoreRules.Modes.OnBeat or state.boardLayout ~= BoardLayouts.Default then
		recordSuspicious(state, "clap_off_pad")
		return
	end

	noteMusicShift(state, payload)

	local now = os.clock()
	local claimed = claimedSync + (now - Workspace:GetServerTimeNow())
	local refused = state.ledger:submitClap(claimed, now)

	if refused ~= nil then
		recordSuspicious(state, refused)
	end
end

return {
	submitHit = submitHit,
	reportArrival = reportArrival,
	submitPress = submitPress,
	submitRelease = submitRelease,
	submitClap = submitClap,
}
