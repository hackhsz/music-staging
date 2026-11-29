local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AbilityCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("AbilityCatalog"))
local CosmeticsCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("CosmeticsCatalog"))
local SongCollection = require(Shared:WaitForChild("Music"):WaitForChild("SongCollection"))
local RankCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("RankCatalog"))
local DailyChallenges = require(Shared:WaitForChild("Catalogs"):WaitForChild("DailyChallenges"))
local PlayerSettings = require(Shared:WaitForChild("Configurations"):WaitForChild("PlayerSettings"))

local Signals = require(Server.Network.Signals).Server
local NetworkController = require(Server.Network.NetworkController)
local CoreInit = require(Server.Inits.Priority.CoreInit)

local Services = Server:WaitForChild("Services")
local PlayerDataService = require(Services:WaitForChild("PlayerDataService"))
local RewardService = require(Services:WaitForChild("RewardService"))
local PurchaseService = require(Services:WaitForChild("PurchaseService"))
local InventoryService = require(Services:WaitForChild("InventoryService"))
local LeaderboardService = require(Services:WaitForChild("LeaderboardService"))
local LeagueService = require(Services:WaitForChild("LeagueService"))
local LeaderstatsService = require(Services:WaitForChild("LeaderstatsService"))
local MultiplayerService = require(Services:WaitForChild("MultiplayerService"))
local CosmeticVisualsService = require(Services:WaitForChild("CosmeticVisualsService"))
local StationService = require(Services:WaitForChild("StationService"))
local CodeService = require(Services:WaitForChild("CodeService"))
local PodiumService = require(Services:WaitForChild("PodiumService"))
local FunnelService = require(Services:WaitForChild("FunnelService"))
local OnboardingService = require(Services:WaitForChild("OnboardingService"))
local StallService = require(Services:WaitForChild("StallService"))
local ProfileViewService = require(Services:WaitForChild("ProfileViewService"))


local playerDataService = PlayerDataService.new()
local rewardService = RewardService.new(playerDataService)
local purchaseService = PurchaseService.new(playerDataService, rewardService)
local inventoryService = InventoryService.new(playerDataService)
local leaderboardService = LeaderboardService.new()
local leagueService = LeagueService.new(playerDataService, leaderboardService)
local leaderstatsService = LeaderstatsService.new(playerDataService)
local multiplayerService = MultiplayerService.new()
local cosmeticVisualsService = CosmeticVisualsService.new(playerDataService)
local stationService = StationService.new()
local podiumService = PodiumService.new()
local codeService = CodeService.new(playerDataService)
local funnelService = FunnelService.new(playerDataService)
local stallService = StallService.new(playerDataService)
local profileViewService = ProfileViewService.new()
local AUTOSAVE_INTERVAL_SECONDS = 60
local LEADERBOARD_REFRESH_SECONDS = 60
local leaderboardSnapshot = nil

local Backend = {}

local function syncProfileLater(player: Player)
	Backend.syncProfile(player)
end

local onboardingService = OnboardingService.new(playerDataService, funnelService, syncProfileLater)

Backend.PlayerData = playerDataService
Backend.Rewards = rewardService
Backend.Inventory = inventoryService
Backend.Leaderboards = leaderboardService
Backend.Multiplayer = multiplayerService
Backend.CosmeticVisuals = cosmeticVisualsService
Backend.Stations = stationService
Backend.Codes = codeService
Backend.Funnels = funnelService
Backend.Onboarding = onboardingService
Backend.Stalls = stallService
Backend.Purchases = purchaseService
Backend.ProfileView = profileViewService

-- RhythmService replaces this once it starts; it alone knows who is mid-run.
function Backend.isInRun(_player: Player): boolean
	return false
end

-- Balance/inventory snapshot pushed to the owning client on join and after
-- every server-side change (rewards, purchases, equips).
local function buildDailySnapshot(profile: any)
	local dayKey = DailyChallenges.dayKey(os.time())
	local fresh = type(profile.daily) == "table" and profile.daily.key == dayKey
	local progress = fresh and profile.daily.progress or DailyChallenges.emptyProgress()
	local rewarded = fresh and profile.daily.rewarded or {}

	local list = {}
	for _, challenge in DailyChallenges.rollDaily(dayKey) do
		table.insert(list, {
			id = challenge.id,
			name = challenge.name,
			glyph = challenge.glyph,
			icon = challenge.icon,
			art = challenge.art,
			value = math.min(progress[challenge.metric] or 0, challenge.target),
			target = challenge.target,
			reward = challenge.reward,
			done = DailyChallenges.isComplete(challenge, progress),
			rewarded = rewarded[challenge.id] == true,
		})
	end

	return list
end

local function buildProfileSnapshot(player: Player)
	local profile = playerDataService:get(player)

	if profile == nil then
		return nil
	end

	return {
		softCurrency = profile.softCurrency or 0,
		cosmetics = profile.cosmetics,
		equipped = profile.equipped,
		unlockedSongs = profile.unlockedSongs,
		achievements = profile.achievements,
		claimedRewards = profile.claimedRewards,
		rewardCooldowns = profile.rewardCooldowns,
		stats = profile.stats,
		abilityLoadout = AbilityCatalog.sanitizeLoadout(profile.abilityLoadout),
		settings = PlayerSettings.resolve(profile.settings),
		xp = profile.xp or 0,
		progression = RankCatalog.progress(profile.xp, profile.rank),
		stages = RankCatalog.stages(profile, DailyChallenges.dayKey(os.time())),
		daily = buildDailySnapshot(profile),
		timeRewards = rewardService:visitSnapshot(player),
		stagePass = rewardService:stagePassSnapshot(player),
		passes = profile.passes,
		boughtOffers = profile.boughtOffers,
		setRoad = rewardService:setRoadSnapshot(player),
		xpBonusReady = profile.lastXpBonusDay ~= DailyChallenges.dayKey(os.time()),
		streakDays = rewardService:streakDays(profile),
	}
end

-- Everyone in a match sees the host's arena; a player outside one sees their own.
local function refreshArena(player: Player)
	local matchPlayers = multiplayerService:getMatchPlayers(player)
	local hostProfile = playerDataService:get(matchPlayers[1])
	local arenaId = if hostProfile ~= nil then hostProfile.equipped.arena else nil

	for _, matchPlayer in matchPlayers do
		matchPlayer:SetAttribute(CosmeticsCatalog.ArenaAttribute, arenaId or CosmeticsCatalog.DefaultArenaId)
	end
end

multiplayerService.onMatchChanged = refreshArena

function Backend.syncProfile(player: Player)
	local snapshot = buildProfileSnapshot(player)

	refreshArena(player)

	if snapshot ~= nil then
		profileViewService:push(player, snapshot)
	end

	leaderstatsService:refresh(player)
end

function Backend.sendSongCatalog(player: Player)
	NetworkController.SendTo(player, "SongCatalog", SongCollection.buildCatalogPayload(playerDataService:get(player)))
end

-- Reads league boards, so it yields; callers spawn it.
local function sendLeague(player: Player)
	local snapshot = leagueService:snapshot(player)

	if snapshot ~= nil and player.Parent == Players then
		NetworkController.SendTo(player, "LeagueState", snapshot)
	end
end

local function sendLeaderboards(player: Player)
	if leaderboardSnapshot ~= nil then
		NetworkController.SendTo(
			player,
			"LeaderboardData",
			leaderboardService:buildPlayerPayload(leaderboardSnapshot, player, playerDataService:get(player))
		)
	end
end

-- Lobby Leaderboard Wall feed: refresh the boards every ~60s and push a
-- per-player payload (top-10 plus that player's own best/rank).
local function refreshLeaderboards()
	leaderboardSnapshot = leaderboardService:buildSnapshot()
	podiumService:update(leaderboardSnapshot)

	for _, player in Players:GetPlayers() do
		sendLeaderboards(player)
		task.spawn(sendLeague, player)
	end
end

local function isFlagged(summary: any): boolean
	if type(summary.suspicious) ~= "table" then
		return false
	end

	for _, count in summary.suspicious do
		if (tonumber(count) or 0) > 0 then
			return true
		end
	end

	return false
end

function Backend.applySongComplete(player: Player, summary: any)
	-- The lesson pays nothing, ranks nowhere and counts toward no stat.
	if summary.tutorial == true then
		return { tutorial = onboardingService:drillFinished(player, summary.drill, summary) }
	end

	if summary.cleared == true then
		funnelService:onboarding(player, "first_song_cleared")
	end

	summary.flagged = isFlagged(summary)

	local rewards = rewardService:applySongSummary(player, summary)

	-- A failed run, one that used abilities or one anti-cheat flagged still pays,
	-- but does not rank.
	if summary.cleared == true and (summary.abilitiesUsed or 0) == 0 and not summary.flagged then
		leaderboardService:recordSongSummary(player, summary)
		task.spawn(function()
			leagueService:recordRun(player, tostring(summary.songId), tonumber(summary.score) or 0)
			sendLeague(player)
		end)
	end

	local profile = playerDataService:get(player)

	if profile ~= nil then
		leaderboardService:recordXp(player, profile.xp or 0)
	end

	multiplayerService:complete(player, summary)
	playerDataService:save(player)
	Backend.syncProfile(player)
	-- Rewards can unlock achievement-gated songs; refresh the lock states.
	Backend.sendSongCatalog(player)

	return rewards
end

local function applyCosmeticsToCharacter(player: Player, character: Model)
	-- Wait for the rig before welding cosmetics; bail quietly on despawn.
	task.spawn(function()
		if character:FindFirstChild("HumanoidRootPart") == nil then
			character:WaitForChild("HumanoidRootPart", 5)
		end

		if character.Parent ~= nil and player.Character == character then
			cosmeticVisualsService:applyEquipped(player)
		end
	end)
end

local function onPlayerAdded(player: Player)
	playerDataService:load(player)
	rewardService:startVisit(player)
	task.spawn(purchaseService.refreshPasses, purchaseService, player)
	-- A new week settles the last one (place, tier move, coins) before the first push.
	task.spawn(function()
		leagueService:refresh(player)
		task.wait(1)

		if player.Parent == Players then
			Backend.syncProfile(player)
			sendLeague(player)
		end
	end)

	if player.Parent == Players then
		leaderstatsService:add(player)
	end

	multiplayerService:addPlayer(player)
	funnelService:onboarding(player, "joined")

	-- Client scripts may not have connected their remote handlers yet;
	-- mirror RhythmService's one-second join delay for the first push.
	task.delay(1, function()
		if player.Parent == Players then
			Backend.syncProfile(player)
			sendLeaderboards(player)
			onboardingService:push(player)
			stallService:push(player)

			local profile = playerDataService:get(player)

			if profile ~= nil then
				leaderboardService:recordXp(player, profile.xp or 0)
			end
		end
	end)

	if player.Character ~= nil then
		applyCosmeticsToCharacter(player, player.Character)
	end
end

local BackendInit = {}
local published = false
local waiting: { (any) -> () } = {}

-- Nil until Start has wired every service, so a caller never sees a half-built Backend.
function BackendInit.Get(): any?
	return if published then Backend else nil
end

-- Calls back with the Backend once every service is wired, at once if it already is.
function BackendInit.Observe(callback: (any) -> ())
	if published then
		task.spawn(callback, Backend)
	else
		table.insert(waiting, callback)
	end
end

function BackendInit.Start()
	CoreInit.ObservePlayers(onPlayerAdded)
	-- Before the profile loads this finds nothing to put on; onPlayerAdded dresses
	-- the character that is there once it has.
	Signals:On("Player.Character.OnCharacterAdded", applyCosmeticsToCharacter)

	Signals:On("Player.OnPlayerRemoving", function(player)
		multiplayerService:clear(player)
		cosmeticVisualsService:clear(player)
		stationService:clear(player)
		stallService:clear(player)
		funnelService:clear(player)
		leaderboardService:clear(player)
		leaderstatsService:clear(player)
		rewardService:clear(player)
		leagueService:clear(player)
		profileViewService:clear(player)
		playerDataService:release(player)
	end)

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL_SECONDS)
			playerDataService:saveAll()
		end
	end)

	task.spawn(function()
		while true do
			refreshLeaderboards()
			task.wait(LEADERBOARD_REFRESH_SECONDS)
		end
	end)

	game:BindToClose(function()
		playerDataService:saveAll()
	end)

	purchaseService.onGranted = function(player: Player, itemId: string)
		local profile = playerDataService:get(player)

		NetworkController.SendTo(player, "PurchaseResult", {
			ok = true,
			kind = "robux",
			itemId = itemId,
			reason = "purchased",
			softCurrency = if profile ~= nil then profile.softCurrency else 0,
		})
		Backend.syncProfile(player)
	end
	purchaseService:start()

	MarketplaceService.PromptPurchaseFinished:Connect(function(player, assetId, purchased)
		stallService:onPurchaseFinished(player, assetId, purchased)
	end)

	stationService:start()

	published = true

	for _, callback in waiting do
		task.spawn(callback, Backend)
	end

	table.clear(waiting)
	print("[DanceDanceStep] Backend services started")
end

return BackendInit
