local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")

local modules = {
	"Catalogs/AudioCatalog",
	"Network/RemoteContract",
	"Music/SongMapCatalog",
	"Configurations/InputStrategy",
	"Floor/StageBlockout",
	"Gameplay/CrowdHype",
	"Gameplay/MultiplayerModes",
	"Catalogs/Economy",
	"Catalogs/EasterEggs",
	"Catalogs/LeaderboardConfig",
	"Catalogs/SocialRewards",
	"Catalogs/LiveOpsPlan",
	"Music/SongCollection",
	"Catalogs/AnimationPacks",
	"Catalogs/CosmeticsCatalog",
	"Catalogs/EmoteCatalog",
	"Catalogs/StageCatalog",
	"Catalogs/CharacterCatalog",
	"Catalogs/AbilityCatalog",
	"Catalogs/AchievementCatalog",
	"Core/ScoreSummary",
	"Catalogs/VFXCatalog",
	"Catalogs/ShopCatalog",
	"Catalogs/IslandCatalog",
	"Catalogs/UGCCatalog",
	"Analytics/Funnels",
	"Analytics/Economy",
	"Analytics/Progression",
	"Catalogs/OnboardingCatalog",
	"Policies/RightsPolicy",
	"Policies/UGCPolicy",
	"Policies/MonetizationPolicy",
	"Catalogs/EarlySupporterProgram",
	"Configurations/PerformanceBudget",
}

local FeatureRegistry = {}

function FeatureRegistry.Start()
	for _, path in modules do
		local module = Shared

		for name in string.gmatch(path, "[^/]+") do
			module = module:WaitForChild(name)
		end

		require(module)
	end

	local chartsOk, chartsReason = require(Shared:WaitForChild("Music"):WaitForChild("SongMapCatalog")).validateAll()

	if not chartsOk then
		warn("[DanceDanceStep] A chart failed validation: " .. chartsReason)
	end

	print(("[DanceDanceStep] Day 0 feature registry loaded %d modules"):format(#modules))
end

return FeatureRegistry
