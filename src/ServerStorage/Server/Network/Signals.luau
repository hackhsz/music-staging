--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Utility.Signal)
local SignalRegistry = require(Shared.Utility.SignalRegistry)

return {
	Server = SignalRegistry.new({
		Player = {
			-- (player) once per visit, fired by Inits/Priority/CoreInit.
			OnPlayerAdded = Signal.new(),
			OnPlayerRemoving = Signal.new(),

			Character = {
				-- (player, character)
				OnCharacterAdded = Signal.new(),
				OnCharacterRemoving = Signal.new(),
			},
		},

		Network = {
			-- (player, eventName, reason) an ask whose payload did not match RemoteContract.
			OnRejected = Signal.new(),
		},

		Data = {
			-- (player, object) the player's profile loaded and every record module has set it up.
			-- Fired by Controllers/DataController; listen through DataInit.ObserveLoaded.
			OnProfileLoaded = Signal.new(),
			-- (player) the profile was written to, at most once a frame, so the profile view, the
			-- arena and the leaderstats follow it.
			OnProfileChanged = Signal.new(),
			-- (player) the profile was let go as the player left, its final save under way.
			OnProfileReleased = Signal.new(),
		},

		Match = {
			-- (player) the player's match formed, changed or ended. Fired by MultiplayerService.
			OnChanged = Signal.new(),
			-- (players: { Player }) both players asked to play the same song again.
			OnRematch = Signal.new(),
		},

		Shop = {
			-- (player, itemId) a Robux purchase or pass was granted. Fired by PurchaseService.
			OnRobuxGranted = Signal.new(),
		},

		Economy = {
			-- (player, delta, balance, reason, detail?) the player's coins moved. Fired by Data/Wallet;
			-- reason is a key of Shared/Analytics/Economy.Reasons, or one it excludes.
			OnCoinsChanged = Signal.new(),
		},

		Run = {
			-- (player, chartId, tutorial) a run started. Fired by Harnesses/RunHarness.
			OnStarted = Signal.new(),
			-- (player, reason, result?) a run ended, once: "Completed" or "Failed" with its RunResult
			-- (Shared/Progression/RunResult), "Left" or "Replaced" with none. Fired by RunController.
			OnEnded = Signal.new(),
			-- (player, summary) a run's results were applied. Fired by Core/RunResults.
			OnFinished = Signal.new(),
		},

		Progress = {
			-- (player, rank, beaten, grade?) a run at the stage's challenger finished; rank is the
			-- stage being left. Fired by RewardService, like the rest of this group.
			OnChallengeTried = Signal.new(),
			-- (player, tier) the Stage Pass reached a new tier this season.
			OnPassTierReached = Signal.new(),
			-- (player, achievementId)
			OnAchievementUnlocked = Signal.new(),
			-- (player, challengeId) a daily challenge was claimed.
			OnDailyClaimed = Signal.new(),
			-- (player, tier, row) a Stage Pass reward was claimed; row is "free" or "pass".
			OnPassClaimed = Signal.new(),

			-- Stage progression's outcomes, each (player, outcome) as Shared/Progression/Outcomes
			-- declares them. Fired by Harnesses/ProgressionHarness.
			OnLevelCleared = Signal.new(),
			OnStageCompleted = Signal.new(),
			OnKeeperOpened = Signal.new(),
			OnKeeperBeaten = Signal.new(),
			OnKeeperFailed = Signal.new(),
			OnStageOpened = Signal.new(),
			OnRewardGiven = Signal.new(),
		},
	}),
}
