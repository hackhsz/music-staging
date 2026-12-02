-- Players and their runs: starts a song solo or for both players of a match, ends a run
-- when the player leaves or walks off the stage, pauses it, and steps every run's judge
-- each frame.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local RhythmSession = require(Shared:WaitForChild("Core"):WaitForChild("RhythmSession"))
local Timing = require(Shared:WaitForChild("Core"):WaitForChild("Timing"))
local Board = require(Shared:WaitForChild("Floor"):WaitForChild("Board"))
local BoardLayouts = require(Shared:WaitForChild("Floor"):WaitForChild("BoardLayouts"))
local Scoring = require(Shared:WaitForChild("Core"):WaitForChild("Scoring"))
local TutorialChart = require(Shared:WaitForChild("Music"):WaitForChild("TutorialChart"))
local SongMapCatalog = require(Shared:WaitForChild("Music"):WaitForChild("SongMapCatalog"))
local SongCollection = require(Shared:WaitForChild("Music"):WaitForChild("SongCollection"))
local FeverSystem = require(Shared:WaitForChild("Gameplay"):WaitForChild("FeverSystem"))
local LifeGauge = require(Shared:WaitForChild("Gameplay"):WaitForChild("LifeGauge"))
local CoreRules = require(Shared:WaitForChild("Core"):WaitForChild("CoreRules"))
local ArrivalLedger = require(Shared:WaitForChild("Core"):WaitForChild("ArrivalLedger"))
local SongSchema = require(Shared:WaitForChild("Music"):WaitForChild("SongSchema"))
local Resolver = require(Shared.Rhythm.Difficulty.Resolver)
local Augmenter = require(Shared.Rhythm.Difficulty.Augmenter)
local Signals = require(Server.Network.Signals).Server
local NetworkController = require(Server.Network.NetworkController)
local CoreInit = require(Server.Inits.Priority.CoreInit)
local RunController = require(Server.Controllers.RunController)
local Onboarding = require(Server.Core.Onboarding)
local ProfileView = require(Server.Core.ProfileView)
local World = require(Server.Core.World)
local Analytics = require(Server.Core.Analytics)
local Audit = require(Server.Controllers.RunController.Audit)
local Context = require(Server.Controllers.RunController.Context)
local ProgressionHarness = require(Server.Harnesses.ProgressionHarness)
local Judge = require(Server.Controllers.RunController.Judge)
local TimingOffsets = require(Server.Controllers.RunController.TimingOffsets)

local ARRIVAL_CONFIG = Context.ARRIVAL_CONFIG
local HIGHWAY_LAYOUT = Context.HIGHWAY_LAYOUT
local abilityService = Context.abilityService
local matchmaker = Context.matchmaker
local getPlayerBoardCoord = Audit.getPlayerBoardCoord
local getProfile = Context.getProfile
local logRunStep = Context.logRunStep
local moveToFloor = Audit.moveToFloor
local processDueItems = Judge.processDueItems
local processDueSteps = Judge.processDueSteps
local recordSuspicious = Audit.recordSuspicious
local syncTimingOffset = TimingOffsets.syncTimingOffset
local updateHolding = Judge.updateHolding
local updatePositionAudit = Audit.updatePositionAudit
local updateSlideTracking = Judge.updateSlideTracking

local RunHarness = {}

local sessions = {}

local function endRun(player: Player)
	local run = sessions[player]
	sessions[player] = nil

	if run ~= nil then
		run:Destroy()
	end
end

local RUN_INPUT_EVENTS = { ReportArrival = true, SubmitPress = true, SubmitRelease = true, SubmitClap = true, SubmitHit = true }

-- Charts are authored for the default floor, so another layout plays a remapped
-- copy and the catalog's own map is never touched.
local function mapForLayout(map: any, layoutId: string): any
	if layoutId == BoardLayouts.Default then
		return map
	end

	-- A song charted for the highway follows its melody; only songs without
	-- one fall back to remapping the floor chart onto the lanes.
	if layoutId == HIGHWAY_LAYOUT and type(map.highwaySteps) == "table" and #map.highwaySteps > 0 then
		local copy = table.clone(map)
		copy.steps = (SongSchema.splitItems(map.highwaySteps))
		return copy
	end

	local source = BoardLayouts.get(BoardLayouts.Default)
	local copy = table.clone(map)
	copy.steps = BoardLayouts.remap(map.steps, layoutId, source.columns, source.rows)

	return copy
end

-- Per-player payload: each song carries locked state + unlock requirement.
local function sendSongCatalog(player: Player)
	ProfileView.SendSongCatalog(player)
end

-- A shared start time puts every player in a match on the same beat.
-- A song's start group is the dancers it waits for on their start tiles: the player alone, or
-- both players of a match.
type StartGroup = { members: { Player }, firstOnAt: number?, started: boolean }

local function startSession(player: Player, songId: string?, sharedStartTime: number?, group: StartGroup?)
	local map = if songId ~= nil then SongMapCatalog.getTutorialDrill(songId) or SongMapCatalog.getMap(songId) else nil

	if map == nil then
		map = SongMapCatalog.getDefaultMap()
	end

	local countdownSeconds = if map.tutorial == true then Timing.LessonCountdownSeconds else Timing.CountdownSeconds
	local startTime = sharedStartTime or (os.clock() + countdownSeconds)

	-- Set before any floor maths: the layout decides tile size and floor spacing.
	local layoutAttribute = Workspace:GetAttribute("BoardLayout")
	local layoutId = BoardLayouts.get(if type(layoutAttribute) == "string" then layoutAttribute else nil).id
	local coreMode = CoreRules.resolveMode(Workspace:GetAttribute("CoreMode"))
	Board.setLayout(layoutId)

	-- Items are pickups on the pad; every other floor and the highway play without them.
	local notes, items = SongSchema.splitItems(map.steps)

	if #items > 0 then
		map = table.clone(map)
		map.steps = notes
	end

	local padFloor = coreMode == CoreRules.Modes.OnBeat and layoutId == BoardLayouts.Default
	local events = if padFloor and type(map.events) == "table" then map.events else nil

	if not padFloor then
		items = {}

		map = table.clone(map)
		map.steps = SongSchema.withoutEvents(map.steps)
	end

	-- In the highway the floor is only the stage, so the chart goes onto lanes
	-- whatever shape the floor is.
	map = mapForLayout(map, if coreMode == CoreRules.Modes.Highway then HIGHWAY_LAYOUT else layoutId)

	local runProfile = Resolver.resolve(map)

	if padFloor then
		map = Augmenter.apply(map, runProfile)
	end

	local awaitStart = padFloor and map.tutorial ~= true and map.countIn ~= nil and map.startTile ~= nil

	if awaitStart then
		startTime = os.clock() + Timing.StartPendingSeconds
	end

	local now = os.clock()
	local slot, slotCount = matchmaker:getFloorFor(player)

	local origin = Board.originFor(slot, slotCount)
	local rivalOrigin = if slotCount == 2 then Board.originFor(3 - slot, slotCount) else nil

	moveToFloor(player, origin)

	local previous = sessions[player]

	if previous ~= nil then
		previous:Destroy("Replaced")
	end

	sessions[player] = RunController.new(player, {
		tags = ProgressionHarness.TagRun(player, map.id, map.tutorial == true),
		slot = slot,
		origin = origin,
		session = RhythmSession.new(map, startTime),
		selectedSongId = map.id,
		scoreState = Scoring.createState(),
		feverState = FeverSystem.createState(),
		hype = 0,
		life = LifeGauge.Start,
		completed = false,
		paused = false,
		matchRun = slotCount > 1,
		attemptedSteps = {},
		currentCoord = getPlayerBoardCoord(player, origin),
		coordEnteredAt = now,
		coordHistory = {},
		suspicious = {},
		coreMode = coreMode,
		boardLayout = layoutId,
		ledger = ArrivalLedger.new(ARRIVAL_CONFIG),
		highwayHold = nil,
		lastLandingAt = nil,
		deltas = {},
		missReasons = {},
		runs = {},
		items = items,
		nextItemIndex = 1,
		tutorial = map.tutorial == true,
		funnelSessionId = HttpService:GenerateGUID(false),
		funnelFirstHit = false,
		funnelHalfway = false,
		awaitingStart = awaitStart,
		startGroup = group or { members = { player }, started = false },
		runProfile = runProfile,
	})

	local started = sessions[player]

	if started.currentCoord ~= nil then
		table.insert(started.coordHistory, { x = started.currentCoord.x, y = started.currentCoord.y, at = now })
	end

	NetworkController.SendTo(player, "StartSong", {
		songId = map.id,
		title = map.title,
		artist = map.artist,
		bpm = map.bpm,
		difficulty = map.difficulty,
		steps = map.steps,
		durationSeconds = map.durationSeconds,
		countdownSeconds = countdownSeconds,
		serverStartTime = startTime,
		startSharedTime = startTime - os.clock() + Workspace:GetServerTimeNow(),
		performanceGoal = map.performanceGoal,
		slot = slot,
		slotCount = slotCount,
		boardOrigin = origin,
		rivalOrigin = rivalOrigin,
		boardLayout = layoutId,
		coreMode = sessions[player].coreMode,
		items = items,
		sections = map.sections,
		events = events,
		lesson = map.lesson,
		tutorial = started.tutorial,
		awaitStart = awaitStart,
		startTile = map.startTile,
		countIn = map.countIn,
	})

	local profile = getProfile(player)
	abilityService:begin(player, started, if profile ~= nil then profile.abilityLoadout else nil, not started.tutorial)
	logRunStep(player, started, "started", "tutorial_started")

	if not started.tutorial then
		Analytics.Funnels:Onboard(player, "first_song_started")
	end

	Signals:Fire("Run.OnStarted", player, map.id, started.tutorial == true)

	matchmaker:updateScore(player, 0, 0, 0)
end

-- Starts one song for everyone in a match, on the same start time.
local function startMatchSong(players: { Player }, songId: string?)
	local startTime = os.clock() + Timing.CountdownSeconds
	local group: StartGroup = { members = players, started = false }

	if players[1] ~= nil then
		matchmaker:resetMatch(players[1])
	end

	for _, matchPlayer in players do
		if matchPlayer.Parent == Players then
			startSession(matchPlayer, songId, startTime, group)
		end
	end
end

local function onStartTile(state: any): boolean
	local start = state.session.map.startTile
	local coord = state.currentCoord

	return coord ~= nil and coord.x == start.x and coord.y == start.y
end

-- A waiting song goes once every dancer in its group stands on their start tile, or
-- Timing.StartWaitSeconds after the first one does; all of them count in from the same time.
local function tryStart(group: StartGroup, now: number)
	if group.started then
		return
	end

	local waiting = {}
	local ready = true

	for _, member in group.members do
		local state = sessions[member]

		if state ~= nil and state.awaitingStart then
			table.insert(waiting, state)

			if onStartTile(state) then
				group.firstOnAt = group.firstOnAt or now
			else
				ready = false
			end
		end
	end

	local waited = group.firstOnAt ~= nil and now - group.firstOnAt >= Timing.StartWaitSeconds

	if #waiting == 0 or not (ready or waited) then
		return
	end

	group.started = true

	local map = waiting[1].session.map
	local startTime = now + Timing.StartLeadSeconds + (map.countIn or 0) * Timing.beatSeconds(map.bpm)
	local sharedStart = startTime - os.clock() + Workspace:GetServerTimeNow()

	for _, state in waiting do
		state.awaitingStart = false
		state.session:begin(startTime)
		NetworkController.SendTo(state.player, "SongGo", {
			serverStartTime = startTime,
			startSharedTime = sharedStart,
			countIn = map.countIn,
		})
	end
end

-- Only the host picks or restarts a song in a match; it starts for both players.
local function getMatchPlayers(player: Player): { Player }
	return matchmaker:getMatchPlayers(player)
end

local function restart(player: Player)
	if player.Parent ~= Players then
		return
	end

	local players = getMatchPlayers(player)
	local hostState = sessions[players[1]]
	local songId = if hostState ~= nil then hostState.selectedSongId else nil

	if #players == 1 then
		startSession(player, songId)
	elseif players[1] == player then
		startMatchSong(players, songId)
	end
end

-- Leaving the stage in a hub place. A solo run left mid-song is dropped and pays
-- nothing; a match run cannot be left, or the rival would be stranded.
local function returnToHub(player: Player)
	local state = sessions[player]

	if state ~= nil and not state.completed then
		if #getMatchPlayers(player) > 1 then
			return
		end

		endRun(player)

		-- Walking out of the lesson is skipping it.
		if state.tutorial then
			Onboarding.Service:completeTutorial(player, false)
		end
	end

	World.Stations:returnToHub(player)
end

-- Pause / resume (issue 041): freezes the beat timeline by shifting the session
-- start time forward by the paused duration. Server-authoritative; a run played
-- alongside a rival who is still in the match cannot pause.
local function setPaused(player: Player, payload: any)
	local state = sessions[player]

	if state == nil or state.completed or state.session:isFinished() then
		return
	end

	if state.matchRun and matchmaker:getRivalFor(player) ~= nil then
		return
	end

	if state.awaitingStart then
		return
	end

	local wantPaused = payload.paused == true
	local now = os.clock()

	if wantPaused and not state.paused then
		state.paused = true
		state.pauseStartedAt = now
	elseif not wantPaused and state.paused then
		state.session.startTime += now - (state.pauseStartedAt or now)
		state.paused = false
		state.pauseStartedAt = nil
	end

	state:Sync(now)
end

local function requestSong(player: Player, payload: any)
	if player.Parent ~= Players or SongMapCatalog.getMap(payload.songId) == nil then
		return
	end

	-- Locked songs are server-rejected; the client gates selection too.
	if not SongCollection.isUnlocked(payload.songId, getProfile(player)) then
		return
	end

	local players = getMatchPlayers(player)

	if #players == 1 then
		startSession(player, payload.songId)
		return
	end

	-- In a match the host picks, and the song has to be open to both players.
	if players[1] ~= player then
		return
	end

	for _, matchPlayer in players do
		if not SongCollection.isUnlocked(payload.songId, getProfile(matchPlayer)) then
			local title = string.upper(SongMapCatalog.getMap(payload.songId).title or payload.songId)

			matchmaker:notify(player, `{string.upper(matchPlayer.DisplayName)} HASN'T UNLOCKED {title}`)
			matchmaker:notify(matchPlayer, `YOU HAVEN'T UNLOCKED {title}`)
			return
		end
	end

	startMatchSong(players, payload.songId)
end

-- A first-join lesson drill: solo only, never over a run in progress, and only
-- the next drill not yet passed (or one already passed).
local function startTutorial(player: Player, payload: any)
	if player.Parent ~= Players then
		return
	end

	local state = sessions[player]

	if (state ~= nil and not state.completed) or #getMatchPlayers(player) > 1 then
		return
	end

	if not Onboarding.Service:canStartDrill(player, payload.drill) then
		return
	end

	startSession(player, TutorialChart.drillId(payload.drill))
end

local function skipTutorial(player: Player)
	local state = sessions[player]

	if state ~= nil and state.tutorial and not state.completed then
		endRun(player)
	end

	Onboarding.Service:completeTutorial(player, false)
end

function RunHarness.get(player: Player): any?
	return sessions[player]
end

function RunHarness.isInRun(player: Player): boolean
	local state = sessions[player]

	return state ~= nil and not state.completed
end

-- An operator's song (Cmdr's playsong): started whether or not it is unlocked, for the
-- whole match when the player is in one.
function RunHarness.startSong(player: Player, songId: string)
	local players = getMatchPlayers(player)

	if #players > 1 then
		startMatchSong(players, songId)
	else
		startSession(player, songId)
	end
end

RunHarness.restart = restart
RunHarness.returnToHub = returnToHub
RunHarness.setPaused = setPaused
RunHarness.requestSong = requestSong
RunHarness.startTutorial = startTutorial
RunHarness.skipTutorial = skipTutorial

function RunHarness.Start()
	CoreInit.ObservePlayers(function(player)
		task.delay(1, function()
			if player.Parent == Players then
				sendSongCatalog(player)
				syncTimingOffset(player)
			end
		end)
	end)

	Signals:On("Player.OnPlayerRemoving", function(player)
		endRun(player)
		TimingOffsets.clear(player)
	end)

	-- A rematch plays the host's last song again for both players.
	Signals:On("Match.OnRematch", function(players: { Player })
		local hostState = sessions[players[1]]

		startMatchSong(players, if hostState ~= nil then hostState.selectedSongId else nil)
	end)

	Signals:On("Network.OnRejected", function(player: Player, eventName: string)
		local state = sessions[player]

		if state ~= nil and RUN_INPUT_EVENTS[eventName] then
			recordSuspicious(state, "malformed_payload")
		end
	end)

	RunService.Heartbeat:Connect(function()
		local now = os.clock()

		for player, state in sessions do
			if player.Parent == Players and state.awaitingStart then
				updatePositionAudit(player, state, now)
				tryStart(state.startGroup, now)
			elseif player.Parent == Players and state.session ~= nil and not state.session:isFinished() and not state.paused then
				updatePositionAudit(player, state, now)

				for _, reason in state.ledger:expire(now) do
					recordSuspicious(state, reason)
				end

				processDueItems(player, state, now)
				abilityService:tick(player, state, now)

				if state.holding ~= nil then
					-- While a hold is in progress its step has not advanced yet,
					-- so expiry checks must wait for the hold to finalize.
					updateHolding(player, state, now)
				else
					updateSlideTracking(state, now)
					processDueSteps(player, state, now)
				end
			end
		end
	end)

	print("[DanceDanceStep] Run harness started")
end

return RunHarness
