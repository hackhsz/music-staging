--!strict
-- Every RemoteEvent, its direction and payload. A client_to_server payload maps each
-- key to its type, and the server's NetworkController drops a payload that does not
-- match before any handler sees it: "number" is a finite number, a trailing "?" makes
-- a key optional, and "any" takes whatever is sent. Keys not listed are ignored.
local RemoteContract = {}

RemoteContract.FolderName = "Remotes"

RemoteContract.Events = {
	SongCatalog = {
		name = "SongCatalog",
		direction = "server_to_client",
		payload = {
			"songs",
		},
	},
	StartSong = {
		name = "StartSong",
		direction = "server_to_client",
		payload = {
			"songId",
			"artist",
			"difficulty",
			"serverStartTime",
			"startSharedTime",
			"performanceGoal",
			"slot",
			"slotCount",
			"boardOrigin",
			"rivalOrigin",
			"coreMode",
			"boardLayout",
			"items",
			"sections",
			"events",
			"lesson",
			"tutorial",
			"awaitStart",
			"startTile",
			"countIn",
		},
	},
	-- A song that waited for its dancers on their start tiles goes: its start time, and the
	-- beats it counts in before it.
	SongGo = {
		name = "SongGo",
		direction = "server_to_client",
		payload = {
			"serverStartTime",
			"startSharedTime",
			"countIn",
		},
	},
	-- The server sees a replicated position 140-300 ms late, which is far too
	-- coarse to grade a landing against a beat. The client reports when its own
	-- step landed on a server-synced clock and the server checks the claim is
	-- plausible before trusting it.
	ReportArrival = {
		name = "ReportArrival",
		direction = "client_to_server",
		payload = {
			x = "number",
			y = "number",
			t = "number",
			p = "number?",
			s = "number?",
		},
		rateLimitPerSecond = 20,
	},
	-- The highway mode's input: which lane was pressed, on the clock the server
	-- shares. There is no position behind it, so the press time is the claim.
	SubmitPress = {
		name = "SubmitPress",
		direction = "client_to_server",
		payload = {
			lane = "number",
			t = "number",
			s = "number?",
		},
		rateLimitPerSecond = 30,
	},
	-- When a highway lane is let go, so a hold can be judged by how long it was held.
	SubmitRelease = {
		name = "SubmitRelease",
		direction = "client_to_server",
		payload = {
			lane = "number",
			t = "number",
			s = "number?",
		},
		rateLimitPerSecond = 30,
	},
	-- A clap on the pad, timed on the shared clock like a landing report.
	SubmitClap = {
		name = "SubmitClap",
		direction = "client_to_server",
		payload = {
			t = "number",
			s = "number?",
		},
		rateLimitPerSecond = 12,
	},
	SubmitHit = {
		name = "SubmitHit",
		direction = "client_to_server",
		payload = {
			stepIndex = "number",
			clientHitTime = "number?",
		},
		rateLimitPerSecond = 12,
	},
	HitResult = {
		name = "HitResult",
		direction = "server_to_client",
		payload = {
			"stepIndex",
			"grade",
			"score",
			"combo",
			"hype",
			"fever",
			"deltaMs",
			"milestone",
			"multiplier",
			"shielded",
			"shieldReady",
			"reason",
		},
	},
	-- A pattern set settled: cleared or not, the bonus score its payoff added, the effect and
	-- crowd reaction to play, and whether its emerged pattern now plays.
	SetResult = {
		name = "SetResult",
		direction = "server_to_client",
		payload = {
			"index",
			"id",
			"cleared",
			"score",
			"effect",
			"crowd",
			"emerges",
		},
	},
	ItemResult = {
		name = "ItemResult",
		direction = "server_to_client",
		payload = {
			"itemIndex",
			"x",
			"y",
			"collected",
			"bonus",
			"score",
			"hype",
			"fever",
		},
	},
	RivalResult = {
		name = "RivalResult",
		direction = "server_to_client",
		payload = {
			"x",
			"y",
			"grade",
			"fever",
		},
	},
	SetAbilityLoadout = {
		name = "SetAbilityLoadout",
		direction = "client_to_server",
		payload = {
			abilityIds = "table",
		},
		rateLimitPerSecond = 2,
	},
	-- The charge bar, each slot's cooldown and what is running; pickup is the
	-- charged ability waiting on the floor, used names the ability just fired,
	-- or refused why it would not.
	AbilityState = {
		name = "AbilityState",
		direction = "server_to_client",
		payload = {
			"loadout",
			"charge",
			"maxCharge",
			"slots",
			"pickup",
			"used",
			"refused",
			"enabled",
		},
	},
	SetTimingOffset = {
		name = "SetTimingOffset",
		direction = "client_to_server",
		payload = {
			offsetSeconds = "number",
			deviceDefault = "boolean?",
		},
		rateLimitPerSecond = 8,
	},
	-- One Settings window change (PlayerSettings), saved to the profile.
	SetPlayerSetting = {
		name = "SetPlayerSetting",
		direction = "client_to_server",
		payload = {
			settingId = "string",
			value = "any",
		},
		rateLimitPerSecond = 10,
	},
	TimingOffsetSync = {
		name = "TimingOffsetSync",
		direction = "server_to_client",
		payload = {
			"offsetSeconds",
			"calibrated",
		},
	},
	SongComplete = {
		name = "SongComplete",
		direction = "server_to_client",
		payload = {
			"summary",
		},
	},
	MultiplayerStatus = {
		name = "MultiplayerStatus",
		direction = "server_to_client",
		payload = {
			"modeId",
			"modeLabel",
			"matchState",
			"playerCount",
			"ownScore",
			"rivalName",
			"rivalUserId",
			"rivalScore",
			"leaderName",
			"leaderScore",
			"notice",
		},
	},
	RequestMode = {
		name = "RequestMode",
		direction = "client_to_server",
		payload = {
			modeId = "string",
		},
		rateLimitPerSecond = 2,
	},
	SetPlayMode = {
		name = "SetPlayMode",
		direction = "client_to_server",
		payload = {
			modeId = "string",
		},
		rateLimitPerSecond = 2,
	},
	MarkStageRevealed = {
		name = "MarkStageRevealed",
		direction = "client_to_server",
		payload = {
			stageId = "string",
		},
		rateLimitPerSecond = 2,
	},
	StageSeen = {
		name = "StageSeen",
		direction = "client_to_server",
		payload = {
			what = "string",
			rank = "number",
		},
		rateLimitPerSecond = 2,
	},
	RequestParty = {
		name = "RequestParty",
		direction = "client_to_server",
		payload = {
			code = "string?",
		},
		rateLimitPerSecond = 2,
	},
	RequestRematch = {
		name = "RequestRematch",
		direction = "client_to_server",
		payload = {},
		rateLimitPerSecond = 2,
	},
	-- A hub place (Workspace.DanceHub): a station's prompt opens the song picker, and
	-- leaving the stage takes the player back to that station.
	OpenSongPicker = {
		name = "OpenSongPicker",
		direction = "server_to_client",
		payload = {},
	},
	ReturnToHub = {
		name = "ReturnToHub",
		direction = "client_to_server",
		payload = {},
		rateLimitPerSecond = 1,
	},
	RequestRestart = {
		name = "RequestRestart",
		direction = "client_to_server",
		payload = {},
		rateLimitPerSecond = 1,
	},
	RequestPause = {
		name = "RequestPause",
		direction = "client_to_server",
		payload = {
			paused = "boolean?",
		},
		rateLimitPerSecond = 4,
	},
	RequestSong = {
		name = "RequestSong",
		direction = "client_to_server",
		payload = {
			songId = "string",
		},
		rateLimitPerSecond = 2,
	},
	EquipCosmetic = {
		name = "EquipCosmetic",
		direction = "client_to_server",
		payload = {
			cosmeticId = "string",
		},
		rateLimitPerSecond = 2,
	},
	UnequipCosmetic = {
		name = "UnequipCosmetic",
		direction = "client_to_server",
		payload = {
			category = "string",
		},
		rateLimitPerSecond = 2,
	},
	PurchaseCosmetic = {
		name = "PurchaseCosmetic",
		direction = "client_to_server",
		payload = {
			cosmeticId = "string",
		},
		rateLimitPerSecond = 2,
	},
	PurchaseSong = {
		name = "PurchaseSong",
		direction = "client_to_server",
		payload = {
			songId = "string",
		},
		rateLimitPerSecond = 2,
	},
	PurchaseResult = {
		name = "PurchaseResult",
		direction = "server_to_client",
		payload = {
			"ok",
			"kind",
			"itemId",
			"reason",
			"softCurrency",
		},
	},
	ClaimPassTier = {
		name = "ClaimPassTier",
		direction = "client_to_server",
		payload = {
			tier = "number",
			row = "string",
		},
		rateLimitPerSecond = 3,
	},
	ClaimReward = {
		name = "ClaimReward",
		direction = "client_to_server",
		payload = {
			rewardId = "string",
		},
		rateLimitPerSecond = 2,
	},
	RedeemCode = {
		name = "RedeemCode",
		direction = "client_to_server",
		payload = {
			code = "string",
		},
		rateLimitPerSecond = 1,
	},
	ClaimStall = {
		name = "ClaimStall",
		direction = "client_to_server",
		payload = {
			stallId = "string",
		},
		rateLimitPerSecond = 1,
	},
	ReleaseStall = {
		name = "ReleaseStall",
		direction = "client_to_server",
		payload = {},
		rateLimitPerSecond = 1,
	},
	AddListing = {
		name = "AddListing",
		direction = "client_to_server",
		payload = {
			assetId = "number",
		},
		rateLimitPerSecond = 1,
	},
	RemoveListing = {
		name = "RemoveListing",
		direction = "client_to_server",
		payload = {
			assetId = "number",
		},
		rateLimitPerSecond = 2,
	},
	BuyListing = {
		name = "BuyListing",
		direction = "client_to_server",
		payload = {
			assetId = "number",
		},
		rateLimitPerSecond = 1,
	},
	-- The player's own on-sale avatar items, for picking what to list.
	ListCreations = {
		name = "ListCreations",
		direction = "client_to_server",
		payload = {},
		rateLimitPerSecond = 1,
	},
	CreationsList = {
		name = "CreationsList",
		direction = "server_to_client",
		payload = {
			"items",
		},
	},
	StallState = {
		name = "StallState",
		direction = "server_to_client",
		payload = {
			"open",
			"stalls",
		},
	},
	StallResult = {
		name = "StallResult",
		direction = "server_to_client",
		payload = {
			"ok",
			"reason",
			"assetId",
		},
	},
	TravelToIsland = {
		name = "TravelToIsland",
		direction = "client_to_server",
		payload = {
			islandId = "string",
		},
		rateLimitPerSecond = 1,
	},
	PlayEmote = {
		name = "PlayEmote",
		direction = "client_to_server",
		payload = {
			emoteId = "string",
		},
		rateLimitPerSecond = 2,
	},
	EmoteApproved = {
		name = "EmoteApproved",
		direction = "server_to_client",
		payload = {
			"emoteId",
		},
	},
	LeaderboardData = {
		name = "LeaderboardData",
		direction = "server_to_client",
		payload = {
			"boards",
		},
	},
	-- The player's weekly league group: tier, place, the rows around them and last week's result.
	LeagueState = {
		name = "LeagueState",
		direction = "server_to_client",
		payload = {
			"tier",
			"tierName",
			"rank",
			"of",
			"points",
			"rows",
			"promoteLine",
			"toPromote",
			"resetsAt",
			"result",
		},
	},
	-- Where the player is in the first-join lesson and the steps after it, and where
	-- each tip's station stands (the client may not have streamed it in yet).
	OnboardingState = {
		name = "OnboardingState",
		direction = "server_to_client",
		payload = {
			"tutorialDone",
			"drillsPassed",
			"done",
			"stops",
		},
	},
	-- One lesson drill, which may only be the next one not yet passed or a retry.
	StartTutorial = {
		name = "StartTutorial",
		direction = "client_to_server",
		payload = {
			drill = "number",
		},
		rateLimitPerSecond = 1,
	},
	SkipTutorial = {
		name = "SkipTutorial",
		direction = "client_to_server",
		payload = {},
		rateLimitPerSecond = 1,
	},
	-- The timing check or a tip seen (OnboardingCatalog.isStep).
	CompleteOnboardingStep = {
		name = "CompleteOnboardingStep",
		direction = "client_to_server",
		payload = {
			step = "string",
		},
		rateLimitPerSecond = 2,
	},
	-- A funnel step only the client sees (Shared/Analytics/Funnels marks which).
	ReportFunnelStep = {
		name = "ReportFunnelStep",
		direction = "client_to_server",
		payload = {
			funnel = "string",
			step = "string",
		},
		rateLimitPerSecond = 4,
	},
}

local function matches(value: any, kind: string): boolean
	if kind == "any" then
		return true
	elseif kind == "number" then
		return type(value) == "number" and value == value and math.abs(value) ~= math.huge
	end

	return type(value) == kind
end

-- A missing payload counts as an empty one, so an ask with no keys may be sent bare.
function RemoteContract.validate(eventName: string, payload: any): (boolean, string?)
	local event = (RemoteContract.Events :: any)[eventName]

	if event == nil or event.direction ~= "client_to_server" then
		return false, "unknown_event"
	end

	local fields: { [string]: string } = event.payload

	if payload == nil then
		payload = {}
	elseif type(payload) ~= "table" then
		return false, "not_a_table"
	end

	for key, spec in fields do
		local optional = string.sub(spec, -1) == "?"
		local kind = if optional then string.sub(spec, 1, -2) else spec
		local value = payload[key]

		if value == nil then
			if not optional and kind ~= "any" then
				return false, `missing_{key}`
			end
		elseif not matches(value, kind) then
			return false, `bad_{key}`
		end
	end

	return true, nil
end

return RemoteContract
