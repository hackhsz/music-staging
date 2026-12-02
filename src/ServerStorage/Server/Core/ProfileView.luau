--!strict
-- The profile as its owner's client sees it: a view built from the saved profile and the
-- rewards around it, replicated through ProfileViewService. It follows every change
-- (Data.OnProfileChanged) at the end of the frame; Sync pushes at once, for a reply that
-- must not reach the client before the view does. Also sends the song catalog, whose locks
-- follow the profile.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AbilityCatalog = require(Shared.Catalogs.AbilityCatalog)
local DailyChallenges = require(Shared.Catalogs.DailyChallenges)
local RankCatalog = require(Shared.Catalogs.RankCatalog)
local PlayerSettings = require(Shared.Configurations.PlayerSettings)
local SongCollection = require(Shared.Music.SongCollection)
local DataInit = require(Server.Inits.Priority.DataInit)
local NetworkController = require(Server.Network.NetworkController)
local Signals = require(Server.Network.Signals).Server
local ProfileViewService = require(Server.Services.ProfileViewService)
local Rewards = require(script.Parent.Rewards)

-- The client's listeners may not be connected the moment a profile loads.
local JOIN_PUSH_SECONDS = 1

local ProfileView = {}

local view = ProfileViewService.new()
local pending: { [Player]: boolean } = {}
local started = false

local function buildDaily(profile: any)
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

local function build(player: Player): any?
	local profile = DataInit.Get():GetData(player)

	if profile == nil then
		return nil
	end

	local rewards = Rewards.Service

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
		daily = buildDaily(profile),
		timeRewards = rewards:visitSnapshot(player),
		stagePass = rewards:stagePassSnapshot(player),
		passes = profile.passes,
		boughtOffers = profile.boughtOffers,
		setRoad = rewards:setRoadSnapshot(player),
		xpBonusReady = profile.lastXpBonusDay ~= DailyChallenges.dayKey(os.time()),
		streakDays = rewards:streakDays(profile),
	}
end

function ProfileView.Sync(player: Player)
	pending[player] = nil

	local snapshot = build(player)

	if snapshot ~= nil then
		view:push(player, snapshot)
	end
end

function ProfileView.SendSongCatalog(player: Player)
	NetworkController.SendTo(player, "SongCatalog", SongCollection.buildCatalogPayload(DataInit.Get():GetData(player)))
end

-- One push at the end of the frame however many writes it had; nothing before the
-- profile is announced loaded, which the join push covers.
local function schedule(player: Player)
	if pending[player] or not DataInit.IsLoaded(player) then
		return
	end

	pending[player] = true
	task.defer(function()
		if pending[player] and player.Parent == Players then
			ProfileView.Sync(player)
		end
	end)
end

function ProfileView.Start()
	if started then
		return
	end

	started = true

	Signals:On("Data.OnProfileChanged", schedule)

	DataInit.ObserveLoaded(function(player: Player)
		task.delay(JOIN_PUSH_SECONDS, function()
			if player.Parent == Players then
				ProfileView.Sync(player)
			end
		end)
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		pending[player] = nil
		view:clear(player)
	end)
end

return ProfileView
