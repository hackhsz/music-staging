local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Catalogs"):WaitForChild("Economy"))
local Progression = require(Shared:WaitForChild("Catalogs"):WaitForChild("Progression"))
local RankCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("RankCatalog"))
local DailyChallenges = require(Shared:WaitForChild("Catalogs"):WaitForChild("DailyChallenges"))
local AchievementCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("AchievementCatalog"))
local EasterEggs = require(Shared:WaitForChild("Catalogs"):WaitForChild("EasterEggs"))
local SocialRewards = require(Shared:WaitForChild("Catalogs"):WaitForChild("SocialRewards"))
local TimeRewards = require(Shared:WaitForChild("Catalogs"):WaitForChild("TimeRewards"))
local StagePassCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("StagePassCatalog"))
local CosmeticsCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("CosmeticsCatalog"))
local ShopCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("ShopCatalog"))
local ScoreSummary = require(Shared:WaitForChild("Core"):WaitForChild("ScoreSummary"))
local Signals = require(game:GetService("ServerStorage"):WaitForChild("Server").Network.Signals).Server

-- ClaimReward ids for the day's challenges: "daily:" then the challenge id.
local DAILY_REWARD_PATTERN = "^daily:(.+)$"

local RewardService = {}
RewardService.__index = RewardService

local GROUP_ACTION_ID = "community"
local NEXT_GOAL_MAX_PERFECTS = 5
-- Studio playtests start from a fresh profile; this Workspace number lifts the pass points so
-- tiers can be tried. Live servers ignore it.
local STUDIO_PASS_POINTS_ATTRIBUTE = "StagePassPoints"
local DOUBLE_COINS_PASS = "double-coins"
local DOUBLE_XP_PASS = "double-xp"
local PERK_MULTIPLIER = 2

-- Whether the player is in the community group; false while no group is set or
-- when Roblox cannot answer.
local function inGroup(player: Player): boolean
	local groupId = SocialRewards.GroupId

	if groupId == nil then
		return false
	end

	local ok, member = pcall(function()
		return player:IsInGroup(groupId)
	end)

	return ok and member == true
end

function RewardService.new(playerDataService)
	return setmetatable({
		playerDataService = playerDataService,
		-- When each player joined and the play-time gifts they took this visit; never saved.
		visits = {},
		knownFriends = {},
	}, RewardService)
end

function RewardService:startVisit(player: Player)
	self.visits[player] = { startedAt = Workspace:GetServerTimeNow(), claimed = {} }
end

function RewardService:clear(player: Player)
	self.visits[player] = nil
	self.knownFriends[player] = nil
end

-- What the client needs to draw the play-time gifts, in server time.
function RewardService:visitSnapshot(player: Player)
	local visit = self.visits[player]

	return if visit ~= nil then { startedAt = visit.startedAt, claimed = visit.claimed } else nil
end

function RewardService:_claimTimeReward(player: Player, profile: any, tier: TimeRewards.Tier)
	local visit = self.visits[player]

	if visit == nil then
		return false, "unknown_reward", nil
	elseif visit.claimed[tier.id] == true then
		return false, "already_claimed", nil
	end

	local secondsLeft = TimeRewards.secondsLeft(tier, Workspace:GetServerTimeNow() - visit.startedAt)

	if secondsLeft > 0 then
		return false, "cooldown_active", { secondsLeft = secondsLeft }
	end

	visit.claimed[tier.id] = true

	local cosmeticId = tier.cosmeticId

	if cosmeticId ~= nil and profile.Methods.Cosmetics:Grant(cosmeticId) then
		return true, "claimed", {
			type = "cosmetic",
			cosmeticId = cosmeticId,
			reason = TimeRewards.RewardPrefix .. tier.id,
			itemId = tier.id,
			softCurrency = profile.Methods.Wallet:Balance(),
		}
	end

	profile.Methods.Wallet:Add(tier.coins, "PlaytimeGift", tier.id)

	return true, "claimed", {
		type = "soft_currency",
		amount = tier.coins,
		reason = TimeRewards.RewardPrefix .. tier.id,
		itemId = tier.id,
		softCurrency = profile.Methods.Wallet:Balance(),
	}
end

local function findAchievement(id: string)
	for _, achievement in AchievementCatalog.Achievements do
		if achievement.id == id then
			return achievement
		end
	end

	return nil
end

local function rankToScore(rank: string?): number
	if rank == "S" then
		return 4
	elseif rank == "A" then
		return 3
	elseif rank == "B" then
		return 2
	end

	return 1
end

local function recordChallengeAttempt(profile: any, rank: number, summary: any, beaten: boolean)
	local rankUp = RankCatalog.Ranks[rank + 1].rankUp
	local finished = summary.cleared ~= false and (tonumber(summary.accuracy) or 0) >= RankCatalog.Xp.MinAccuracy
	local score = if finished then RankCatalog.songScore(summary.accuracy, rankUp.chartId) else 0

	return {
		name = rankUp.challenger,
		songTitle = rankUp.songTitle,
		difficulty = rankUp.difficulty,
		grade = summary.rank,
		beaten = beaten,
		score = score,
		target = RankCatalog.targetScore(rankUp),
		attempts = profile.Methods.Progression:RecordChallengeAttempt(rank, score),
	}
end

function RewardService:_hasFriendHere(player: Player): boolean
	local known = self.knownFriends[player] or {}

	self.knownFriends[player] = known

	for _, other in Players:GetPlayers() do
		if other ~= player and known[other.UserId] == nil then
			local ok, isFriend = pcall(function()
				return player:IsFriendsWith(other.UserId)
			end)

			if ok then
				known[other.UserId] = isFriend == true
			end
		end

		if other ~= player and known[other.UserId] == true then
			return true
		end
	end

	return false
end

function RewardService:applySongSummary(player: Player, summary: any)
	-- Yields, so it comes before the profile is read.
	local friendHere = self:_hasFriendHere(player)
	local profile = self.playerDataService:Get(player)

	if profile == nil then
		return {}
	end

	local methods = profile.Methods
	local data = profile.Data

	-- A failed run pays less, and sets no best and no completion.
	local cleared = summary.cleared ~= false
	local rewards = {}
	local songCoins = (if cleared then Economy.Rewards.SongComplete else Economy.Rewards.SongFailed)
		* (if methods.Purchases:OwnsPass(DOUBLE_COINS_PASS) then PERK_MULTIPLIER else 1)
	methods.Wallet:Add(songCoins, if cleared then "SongComplete" else "SongFailed")
	table.insert(rewards, {
		type = "soft_currency",
		amount = songCoins,
		reason = if cleared then "song_complete" else "song_failed",
	})

	local songId = type(summary.songId) == "string" and summary.songId or "unknown"
	local previousBest = data.stats.songBests[songId]
	local previousScore = if previousBest ~= nil then tonumber(previousBest.score) else nil
	local firstFinish = previousBest == nil or previousBest.finished ~= true

	methods.Stats:RecordRun(songId, summary)
	summary.newBest = summary.cleared ~= false and previousScore ~= nil and (tonumber(summary.score) or 0) > previousScore
	summary.previousBest = previousScore

	local stats = data.stats
	local uniqueSongsCompleted = 0
	for _, count in stats.completedSongs do
		if (tonumber(count) or 0) > 0 then
			uniqueSongsCompleted += 1
		end
	end

	local unlocked = Progression.evaluate({
		perfects = summary.perfects or 0,
		max_combo = summary.maxCombo or 0,
		songs_completed = stats.songsCompleted,
		song_completed = stats.completedSongs[songId] or 0,
		songProgress = stats.completedSongs,
		unique_songs_completed = uniqueSongsCompleted,
		rank_score = rankToScore(summary.rank),
	})

	local unlockedAchievements = {}

	for _, achievementId in unlocked do
		if methods.Achievements:Unlock(achievementId) then
			local achievement = findAchievement(achievementId)

			if achievement ~= nil then
				if achievement.reward == "soft_currency" then
					methods.Wallet:Add(achievement.rewardAmount or 0, "Achievement", achievementId)
				elseif type(achievement.reward) == "string" and string.sub(achievement.reward, 1, 9) == "cosmetic:" then
					methods.Cosmetics:Grant(string.sub(achievement.reward, 10))
				end

				table.insert(rewards, {
					type = achievement.reward,
					amount = achievement.rewardAmount,
					reason = achievementId,
				})
				table.insert(unlockedAchievements, {
					name = achievement.displayName,
					detail = if achievement.reward == "soft_currency" then ("+%d"):format(achievement.rewardAmount or 0) else "NEW ITEM",
				})
				Signals:Fire("Progress.OnAchievementUnlocked", player, achievementId)
			end
		end
	end

	local today = DailyChallenges.dayKey(os.time())
	local xpBefore = methods.Progression:Xp()
	local rankBefore = RankCatalog.clampRank(data.rank)
	local xpGained, xpParts = RankCatalog.xpForRun(summary, {
		firstFinish = firstFinish,
		friendHere = friendHere,
		firstToday = data.lastXpBonusDay ~= today,
		rank = rankBefore,
	})

	if methods.Purchases:OwnsPass(DOUBLE_XP_PASS) then
		xpGained *= PERK_MULTIPLIER
	end

	if xpGained > 0 then
		methods.Progression:MarkXpBonusDay(today)
		methods.Daily:ExtendStreak(today)
		methods.Stats:MarkFinished(songId)
	end

	methods.Progression:AddXp(xpGained)
	table.insert(rewards, {
		type = "xp",
		amount = xpGained,
		reason = "song_complete",
	})

	-- Pass points follow XP: a run that earned none (failed, under 30%) earns no points either.
	if xpGained > 0 then
		local tierBefore = StagePassCatalog.tierFor(methods.StagePass:Current().points)
		local points = methods.StagePass:AddPoints(StagePassCatalog.PointsPerSong)

		table.insert(rewards, { type = "pass_points", amount = StagePassCatalog.PointsPerSong, reason = "song_complete" })

		for tier = tierBefore + 1, StagePassCatalog.tierFor(points) do
			Signals:Fire("Progress.OnPassTierReached", player, tier)
		end
	end

	local rankedUp = summary.flagged ~= true and RankCatalog.passesRankUp(rankBefore, xpBefore, summary)

	if rankedUp then
		local rank = RankCatalog.Ranks[rankBefore + 1]

		methods.Progression:SetRank(rankBefore + 1)
		methods.Wallet:Add(Economy.Rewards.RankUp, "RankUp", rank.name)
		table.insert(rewards, {
			type = "soft_currency",
			amount = Economy.Rewards.RankUp,
			reason = "rank_up",
		})
		summary.rankOpens = rank.opens
		summary.rankCoins = Economy.Rewards.RankUp
	end

	if summary.flagged ~= true and RankCatalog.isChallengeAttempt(rankBefore, xpBefore, songId) then
		summary.challenge = recordChallengeAttempt(profile, rankBefore, summary, rankedUp)
		Signals:Fire("Progress.OnChallengeTried", player, rankBefore, rankedUp, summary.rank)
	end

	local rankAfter = RankCatalog.progress(data.xp, data.rank)
	local perfects, nextGrade = ScoreSummary.perfectsToNextGrade(summary)

	summary.stages = RankCatalog.stages(data, today)

	summary.xpGained = xpGained
	summary.xpParts = xpParts
	summary.rankBefore = RankCatalog.progress(xpBefore, rankBefore)
	summary.rankAfter = rankAfter
	summary.rankedUp = rankedUp

	if perfects ~= nil and perfects <= NEXT_GOAL_MAX_PERFECTS and summary.cleared ~= false then
		summary.nextGoal = { perfects = perfects, grade = nextGrade }
	end

	-- Daily challenges (retention). This run is folded in; a challenge it finishes waits to
	-- be claimed in the Quests window (see _claimDaily).
	local dayKey = DailyChallenges.dayKey(os.time())
	local todays = DailyChallenges.rollDaily(dayKey)
	local finishedBefore = {}

	self:_turnDaily(player, profile, dayKey)

	for _, challenge in todays do
		finishedBefore[challenge.id] = DailyChallenges.isComplete(challenge, data.daily.progress)
	end

	methods.Daily:Advance(summary)

	local completedDaily = {}
	for _, challenge in todays do
		if not finishedBefore[challenge.id] and DailyChallenges.isComplete(challenge, data.daily.progress) then
			table.insert(completedDaily, { name = challenge.name, reward = challenge.reward })
		end
	end

	summary.dailyCompleted = completedDaily
	summary.achievements = unlockedAchievements

	local coinsGained = 0

	for _, reward in rewards do
		if reward.type == "soft_currency" then
			coinsGained += reward.amount or 0
		end
	end

	summary.coinsGained = coinsGained

	return rewards
end

-- Starts a fresh day of challenges. Anything finished yesterday and never claimed is paid
-- here, so a player who forgot the Quests window loses nothing.
function RewardService:_turnDaily(_player: Player, profile: any, dayKey: number)
	local daily = profile.Methods.Daily:Get()

	if type(daily) == "table" and daily.key == dayKey then
		return
	end

	if type(daily) == "table" and type(daily.key) == "number" and type(daily.progress) == "table" then
		local rewarded = if type(daily.rewarded) == "table" then daily.rewarded else {}

		for _, challenge in DailyChallenges.rollDaily(daily.key) do
			if DailyChallenges.isComplete(challenge, daily.progress) and rewarded[challenge.id] ~= true then
				profile.Methods.Wallet:Add(challenge.reward, "DailyChallengeCatchUp", challenge.id)
			end
		end
	end

	profile.Methods.Daily:Reset(dayKey)
end

-- Pays one of today's challenges once its target is reached. The server checks the
-- challenge is today's, finished and not paid yet.
function RewardService:_claimDaily(player: Player, profile: any, challengeId: string)
	local dayKey = DailyChallenges.dayKey(os.time())

	self:_turnDaily(player, profile, dayKey)

	local daily = profile.Methods.Daily:Get()

	for _, challenge in DailyChallenges.rollDaily(dayKey) do
		if challenge.id ~= challengeId then
			continue
		end

		if not DailyChallenges.isComplete(challenge, daily.progress) then
			return false, "not_complete", nil
		elseif daily.rewarded[challenge.id] == true then
			return false, "already_claimed", nil
		end

		profile.Methods.Daily:MarkRewarded(challenge.id)
		profile.Methods.Wallet:Add(challenge.reward, "DailyChallenge", challenge.id)
		Signals:Fire("Progress.OnDailyClaimed", player, challenge.id)

		return true, "claimed", {
			type = "soft_currency",
			amount = challenge.reward,
			reason = "daily:" .. challenge.id,
			softCurrency = profile.Methods.Wallet:Balance(),
		}
	end

	return false, "unknown_reward", nil
end

function RewardService:claimReward(player: Player, rewardId: string, now: number?)
	local profile = self.playerDataService:Get(player)

	if profile == nil then
		return false, "profile_not_loaded", nil
	end

	if rewardId == ShopCatalog.SetRoad.freeRewardId then
		return self:_claimFreeSetRoadStep(player, profile)
	end

	local tier = TimeRewards.fromRewardId(rewardId)

	if tier ~= nil then
		return self:_claimTimeReward(player, profile, tier)
	end

	local dailyId = string.match(rewardId, DAILY_REWARD_PATTERN)

	if dailyId ~= nil then
		return self:_claimDaily(player, profile, dailyId)
	end

	local item = EasterEggs.getItem(rewardId)
	local socialAction = nil

	if item == nil then
		socialAction = SocialRewards.getAction(rewardId)
	end

	if item == nil and socialAction == nil then
		return false, "unknown_reward", nil
	end

	local isGroupReward = socialAction ~= nil and socialAction.id == GROUP_ACTION_ID

	if isGroupReward and SocialRewards.GroupId ~= nil and not inGroup(player) then
		return false, "not_in_group", nil
	end

	local actualRewardId = if item ~= nil then item.rewardId or item.id else "social:" .. socialAction.id
	local currentTime = now or os.time()
	local claims = profile.Methods.Claims

	if item ~= nil and item.repeatable == true then
		local nextAllowed = claims:CooldownUntil(actualRewardId)

		if currentTime < nextAllowed then
			return false, "cooldown_active", {
				nextAllowedAt = nextAllowed,
			}
		end

		claims:SetCooldown(actualRewardId, currentTime + (tonumber(item.cooldownSeconds) or 0))
	elseif claims:IsClaimed(actualRewardId) then
		return false, "already_claimed", nil
	else
		claims:MarkClaimed(actualRewardId)
	end

	local amount = if item ~= nil
		then tonumber(item.rewardSoftCurrency) or Economy.Rewards.EasterEggPickup
		else tonumber(socialAction.rewardSoftCurrency) or 0

	if item ~= nil and item.repeatable == true and inGroup(player) then
		amount *= SocialRewards.GroupDailyGiftMultiplier
	end

	if isGroupReward then
		profile.Methods.Cosmetics:Grant(SocialRewards.GroupCosmeticId)
	end

	local reason = if item == nil then "SocialReward" elseif item.repeatable == true then "DailyGift" else "EasterEgg"

	profile.Methods.Wallet:Add(amount, reason, if item ~= nil then item.id else socialAction.id)

	return true, "claimed", {
		type = "soft_currency",
		amount = amount,
		reason = actualRewardId,
		itemId = if item ~= nil then item.id else socialAction.id,
		softCurrency = profile.Methods.Wallet:Balance(),
	}
end

function RewardService:stagePassSnapshot(player: Player): { [string]: any }?
	local profile = self.playerDataService:Get(player)

	if profile == nil then
		return nil
	end

	local studioPoints = Workspace:GetAttribute(STUDIO_PASS_POINTS_ATTRIBUTE)

	if RunService:IsStudio() and type(studioPoints) == "number" then
		profile.Methods.StagePass:RaisePoints(studioPoints)
	end

	return StagePassCatalog.snapshot(profile.Methods.StagePass:Current(), os.time())
end

-- Hands over one tier's free or pass reward. The server checks the tier is reached, the
-- pass is owned for the pass row, and the reward was not taken before.
function RewardService:claimPassTier(player: Player, tier: number, row: string)
	local profile = self.playerDataService:Get(player)

	if profile == nil then
		return false, "profile_not_loaded", nil
	end

	local problem = StagePassCatalog.claimProblem(profile.Methods.StagePass:Current(), tier, row)

	if problem ~= nil then
		return false, problem, nil
	end

	local reward = StagePassCatalog.Tiers[tier][row]

	if reward.kind == "coins" then
		profile.Methods.Wallet:Add(reward.amount or 0, "StagePass", ("Tier %d"):format(tier))
	elseif reward.kind == "cosmetic" and reward.cosmeticId ~= nil and CosmeticsCatalog.getItem(reward.cosmeticId) ~= nil then
		profile.Methods.Cosmetics:Grant(reward.cosmeticId)
	else
		return false, "unknown_reward", nil
	end

	profile.Methods.StagePass:MarkClaimed(tier, row)
	Signals:Fire("Progress.OnPassClaimed", player, tier, row)

	return true, nil, reward
end

-- Days in a row with a finished song; still alive until the end of the day after the last one.
function RewardService:streakDays(profile: any): number
	local streak = profile.streak
	local today = DailyChallenges.dayKey(os.time())

	if type(streak) ~= "table" or streak.lastDay < today - 1 then
		return 0
	end

	return streak.days
end

function RewardService:unlockStagePass(player: Player)
	local profile = self.playerDataService:Get(player)

	if profile ~= nil then
		profile.Methods.StagePass:Unlock()
	end
end

-- Hands over one Set Road step. A paid step is always granted, even out of order, because
-- the player has already paid; a look they own pays coins instead.
function RewardService:grantSetRoadStep(player: Player, step: number)
	local profile = self.playerDataService:Get(player)
	local entry = ShopCatalog.SetRoad.steps[step]

	if profile == nil or entry == nil then
		return nil
	end

	local reward

	if profile.Methods.Cosmetics:Owns(entry.cosmeticId) then
		profile.Methods.Wallet:Add(ShopCatalog.SetRoad.ownedRefund, "SetRoadRefund", entry.cosmeticId)
		reward = { type = "soft_currency", amount = ShopCatalog.SetRoad.ownedRefund, reason = "set_road_owned" }
	else
		profile.Methods.Cosmetics:Grant(entry.cosmeticId)
		reward = { type = "cosmetic", cosmeticId = entry.cosmeticId, reason = "set_road" }
	end

	profile.Methods.SetRoad:Advance(step)

	return reward
end

function RewardService:_claimFreeSetRoadStep(player: Player, profile: any)
	if profile.Methods.SetRoad:Current().freeClaimed == true then
		return false, "already_claimed", nil
	end

	profile.Methods.SetRoad:MarkFreeClaimed()

	return true, "claimed", self:grantSetRoadStep(player, 1)
end

function RewardService:setRoadSnapshot(player: Player): { [string]: any }?
	local profile = self.playerDataService:Get(player)

	if profile == nil then
		return nil
	end

	local road = profile.Methods.SetRoad:Current()

	return { season = ShopCatalog.SetRoad.season, step = road.step, freeClaimed = road.freeClaimed == true }
end

return RewardService
