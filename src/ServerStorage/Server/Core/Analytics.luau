--!strict
-- What the game reports to Roblox Analytics: funnels (FunnelService), coins earned and spent
-- (EconomyService), and how players climb (ProgressionService), all through one AnalyticsSender
-- and its budget. Each follows the signals of the systems it watches, so none of them knows
-- analytics exists. In Studio nothing is sent unless Workspace's AnalyticsInStudio is set, and
-- then it is printed instead.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local RankCatalog = require(Shared.Catalogs.RankCatalog)
local StagePassCatalog = require(Shared.Catalogs.StagePassCatalog)
local TickClock = require(Shared.Utility.TickClock)
local DataInit = require(Server.Inits.Priority.DataInit)
local Signals = require(Server.Network.Signals).Server
local AnalyticsSender = require(Server.Services.AnalyticsSender)
local EconomyService = require(Server.Services.EconomyService)
local FunnelService = require(Server.Services.FunnelService)
local ProgressionService = require(Server.Services.ProgressionService)

local PASS_OFFER_ID = "stage-pass"
local TICK_SECONDS = 1
local PLAYTIME_SAVE_SECONDS = 60

local Analytics = {}

Analytics.Sender = AnalyticsSender.new()
Analytics.Funnels = FunnelService.new(DataInit.Get(), Analytics.Sender)
Analytics.Economy = EconomyService.new(DataInit.Get(), Analytics.Sender)
Analytics.Progression = ProgressionService.new(Analytics.Sender)

local started = false

local function savePlaytimes()
	for _, player in Analytics.Funnels:Each() do
		Analytics.Funnels:SavePlaytime(player)
	end
end

function Analytics.Start()
	if started then
		return
	end

	started = true

	local funnels = Analytics.Funnels
	local economy = Analytics.Economy
	local progression = Analytics.Progression

	DataInit.ObserveLoaded(function(player: Player, profile: any)
		economy:Arrived(player, profile.Data)
		funnels:Arrived(player, profile)
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		economy:Left(player)
		funnels:Clear(player)
	end)

	Signals:On("Economy.OnCoinsChanged", function(player: Player, delta: number, balance: number, reason: string, detail: string?)
		economy:Moved(player, delta, balance, reason, detail)
	end)

	Signals:On("Run.OnStarted", function(player: Player, chartId: string, tutorial: boolean)
		local profile = DataInit.Get():GetData(player)

		if tutorial or profile == nil then
			return
		end

		local rank = RankCatalog.clampRank(profile.rank)

		if RankCatalog.isChallengeAttempt(rank, profile.xp, chartId) then
			progression:ChallengeStarted(player, rank, chartId)
		end
	end)

	Signals:On("Run.OnFinished", function(player: Player, summary: any)
		local used = tonumber(summary.abilitiesUsed) or 0

		if used > 0 then
			progression:Event(player, "AbilitiesUsed", used, { if summary.cleared == true then "Cleared" else "Failed" })
		end
	end)

	Signals:On("Progress.OnChallengeTried", function(player: Player, rank: number, beaten: boolean, grade: string?)
		progression:ChallengeEnded(player, rank, beaten, grade)
	end)

	Signals:On("Progress.OnPassTierReached", function(player: Player, tier: number)
		progression:PassTierReached(player, tier, StagePassCatalog.seasonAt(os.time()).name)
	end)

	Signals:On("Progress.OnAchievementUnlocked", function(player: Player, achievementId: string)
		progression:Event(player, "AchievementUnlocked", nil, { achievementId })
	end)

	Signals:On("Progress.OnDailyClaimed", function(player: Player, challengeId: string)
		progression:Event(player, "DailyChallengeClaimed", nil, { challengeId })
	end)

	Signals:On("Progress.OnPassClaimed", function(player: Player, tier: number, row: string)
		progression:Event(player, "PassRewardClaimed", nil, { row, "Tier " .. tier })
		funnels:Step(player, "StagePass", "claimed", { row })
	end)

	Signals:On("Shop.OnRobuxGranted", function(player: Player, itemId: string)
		funnels:Step(player, "Shop", "purchased", { itemId })

		if itemId == PASS_OFFER_ID then
			funnels:Step(player, "StagePass", "purchased")
		end
	end)

	TickClock.Every(TICK_SECONDS, function()
		economy:Tick()
	end)

	TickClock.Every(PLAYTIME_SAVE_SECONDS, savePlaytimes)

	game:BindToClose(function()
		economy:LeaveAll()
		savePlaytimes()
	end)
end

return Analytics
