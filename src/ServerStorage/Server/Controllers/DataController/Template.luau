--!strict
-- The saved profile: what a new one starts with, its schema version, and the root keys that
-- are saved but never replicated to the player (read and written with GetPrivate/SetPrivate).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AbilityCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("AbilityCatalog"))

local Template = {}

Template.SchemaVersion = 3

Template.Default = {
	schemaVersion = Template.SchemaVersion,
	softCurrency = 0,
	hardCurrency = 0,
	xp = 0,
	rank = 1,
	lastXpBonusDay = -1,
	-- Tries at each stage's challenger and the best score, keyed by the rank being left.
	challenge = { attempts = {}, best = {} },
	playMode = "StageChallenge",
	-- The highest stage whose reveal and whose half-XP notice the player has dismissed.
	stageRevealSeen = 1,
	stageNoticeSeen = 1,
	unlockedSongs = {},
	-- The player's songs and stages: Metamethods/SongCollection.
	SongCollection = { Songs = {}, Stages = {} },
	cosmetics = {
		["lemon-lightstick-001"] = true,
		["arena-neon-main"] = true,
	},
	equipped = {
		["glow_stick"] = "lemon-lightstick-001",
		["arena"] = "arena-neon-main",
	},
	achievements = {},
	-- Marketplace asset ids this player lists on the stall they claim, and how many
	-- sold through it.
	ugcListings = {},
	ugcSales = 0,
	onboarding = {
		tutorialDone = false,
		drillsPassed = 0,
		giftPaid = false,
		-- OnboardingCatalog step ids already done: the timing check and each tip.
		done = {},
	},
	-- What Core/Analytics has reported, never shown to the player: when this player first came
	-- (0 for players from before the funnels shipped, who are left out of one-time funnels), the
	-- one-time funnel steps Roblox has taken, the funnels opened for the first time, and the
	-- seconds played across every visit.
	analytics = { since = 0, onboarding = {}, once = {}, firsts = {}, playedSeconds = 0 },
	abilityLoadout = table.clone(AbilityCatalog.DefaultLoadout),
	claimedRewards = {},
	stagePass = { season = "", points = 0, claimedFree = {}, claimedPass = {}, passOwned = false },
	-- ShopCatalog game pass offers the player owns, by offer id.
	passes = {},
	-- One-time Robux offers already bought, by offer id.
	boughtOffers = {},
	-- Developer product receipts already granted: PurchaseId to the time granted.
	receipts = {},
	setRoad = { season = "", step = 0, freeClaimed = false },
	-- Days in a row with a finished song: the last such day (DailyChallenges.dayKey) and the count.
	streak = { lastDay = -1, days = 0 },
	league = { week = -1, tier = 1, best = {}, points = 0 },
	rewardCooldowns = {},
	redeemedCodes = {},
	daily = {
		key = -1,
		progress = {},
		rewarded = {},
	},
	-- Set once the old game's XP and coins have been added; legacy keeps what has no
	-- home here yet (its grade, crowns and shop items).
	legacyImported = false,
	legacy = {},
	settings = {
		timingOffsetSeconds = 0,
		timingOffsetCalibrated = false,
		musicVolume = 1,
		effectsVolume = 1,
		stepsVolume = 1,
		menuVolume = 1,
		quality = "auto",
		backgroundBlur = true,
		cameraShake = true,
		keyUp = "W",
		keyLeft = "A",
		keyDown = "S",
		keyRight = "D",
		keyClap = "Space",
	},
	stats = {
		bestScore = 0,
		bestCombo = 0,
		songsCompleted = 0,
		totalPerfects = 0,
		totalGoods = 0,
		totalMisses = 0,
		completedSongs = {},
		-- Per chart id: the best { rank, score, combo }, shown on the song picker.
		songBests = {},
	},
}

Template.Private = {
	schemaVersion = true,
	v1Imported = true,
	legacyImported = true,
	legacy = true,
	analytics = true,
	receipts = true,
}

return Template
