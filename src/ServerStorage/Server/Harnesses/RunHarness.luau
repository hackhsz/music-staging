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
local BackendInit = require(Server.Inits.Backend)
local Signals = require(Server.Network.Signals).Server
local NetworkController = require(Server.Network.NetworkController)
local CoreInit = require(Server.Inits.Priority.CoreInit)
local RunController = require(Server.Controllers.RunController)
local Audit = require(Server.Controllers.RunController.Audit)
local Context = require(Server.Controllers.RunController.Context)
local Judge = require(Server.Controllers.RunController.Judge)
local TimingOffsets = require(Server.Controllers.RunController.TimingOffsets)

local ARRIVAL_CONFIG = Context.ARRIVAL_CONFIG
local HIGHWAY_LAYOUT = Context.HIGHWAY_LAYOUT
local abilityService = Context.abilityService
local getBackend = Context.getBackend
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
	local backend = getBackend()

	if backend ~= nil and backend.sendSongCatalog ~= nil then
		backend.sendSongCatalog(player)
		return
	end

	NetworkController.SendTo(player, "SongCatalog", SongCollection.buildCatalogPayload(nil))
end

-- A shared start time puts every player in a match on the same beat.
local function startSession(player: Player, songId: string?, sharedStartTime: number?)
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

	local backend = getBackend()
	local multiplayer = if backend ~= nil then backend.Multiplayer else nil
	local now = os.clock()
	local slot, slotCount = 1, 1

	if multiplayer ~= nil then
		slot, slotCount = multiplayer:getFloorFor(player)
	end

	local origin = Board.originFor(slot, slotCount)
	local rivalOrigin = if slotCount == 2 then Board.originFor(3 - slot, slotCount) else nil

	moveToFloor(player, origin)

	local previous = sessions[player]

	if previous ~= nil then
		previous:Destroy()
	end

	sessions[player] = RunController.new(player, {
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
	})

	local profile = getProfile(player)
	abilityService:begin(player, started, if profile ~= nil then profile.abilityLoadout else nil, not started.tutorial)
	logRunStep(player, started, "started", "tutorial_started")

	if not started.tutorial and backend ~= nil and backend.Funnels ~= nil then
		backend.Funnels:onboarding(player, "first_song_started")
	end

	if backend ~= nil and backend.Multiplayer ~= nil then
		backend.Multiplayer:updateScore(player, 0, 0, 0)
	end
end

-- Starts one song for everyone in a match, on the same start time.
local function startMatchSong(players: { Player }, songId: string?)
	local startTime = os.clock() + Timing.CountdownSeconds
	local backend = getBackend()

	if backend ~= nil and backend.Multiplayer ~= nil and players[1] ~= nil then
		backend.Multiplayer:resetMatch(players[1])
	end

	for _, matchPlayer in players do
		if matchPlayer.Parent == Players then
			startSession(matchPlayer, songId, startTime)
		end
	end
end

-- Only the host picks or restarts a song in a match; it starts for both players.
local function getMatchPlayers(player: Player): { Player }
	local backend = getBackend()

	if backend ~= nil and backend.Multiplayer ~= nil then
		return backend.Multiplayer:getMatchPlayers(player)
	end

	return { player }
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
	local backend = getBackend()

	if state ~= nil and not state.completed then
		if #getMatchPlayers(player) > 1 then
			return
		end

		endRun(player)

		-- Walking out of the lesson is skipping it.
		if state.tutorial and backend ~= nil and backend.Onboarding ~= nil then
			backend.Onboarding:completeTutorial(player, false)
		end
	end

	if backend ~= nil and backend.Stations ~= nil then
		backend.Stations:returnToHub(player)
	end
end

-- Pause / resume (issue 041): freezes the beat timeline by shifting the session
-- start time forward by the paused duration. Server-authoritative; disallowed in
-- an active 2-player match.
local function setPaused(player: Player, payload: any)
	local state = sessions[player]

	if state == nil or state.completed or state.session:isFinished() then
		return
	end

	local backend = getBackend()

	if backend ~= nil and backend.Multiplayer ~= nil then
		local status = backend.Multiplayer:buildStatusFor(player)

		if type(status) == "table" and status.playerCount == 2 then
			-- No pausing in competitive/co-op play.
			return
		end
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
	local backend = getBackend()

	if (state ~= nil and not state.completed) or #getMatchPlayers(player) > 1 then
		return
	end

	if backend == nil or backend.Onboarding == nil or not backend.Onboarding:canStartDrill(player, payload.drill) then
		return
	end

	startSession(player, TutorialChart.drillId(payload.drill))
end

local function skipTutorial(player: Player)
	local state = sessions[player]

	if state ~= nil and state.tutorial and not state.completed then
		endRun(player)
	end

	local backend = getBackend()

	if backend ~= nil and backend.Onboarding ~= nil then
		backend.Onboarding:completeTutorial(player, false)
	end
end

function RunHarness.get(player: Player): any?
	return sessions[player]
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
			if player.Parent == Players and state.session ~= nil and not state.session:isFinished() and not state.paused then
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

	-- Backend may start after the harness, so its run check is handed over once it exists.
	BackendInit.Observe(function(backend: any)
		backend.isInRun = function(player: Player): boolean
			local state = sessions[player]

			return state ~= nil and not state.completed
		end
	end)

	print("[DanceDanceStep] Run harness started")
end

return RunHarness
