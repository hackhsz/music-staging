--!strict
-- What the economy log reports to Roblox Analytics (after AB Testing Place's
-- Shared.Analytics.Economy): the resources, the categories a gain or spend is filed under (the
-- event's transaction type), and every reason the game gives, by category (the event's item
-- SKU). Server/Data/Wallet takes a reason with every change; Server/Services/EconomyService
-- sends them. A reason missing here is filed under Other, with a warning in Studio.
export type Reason = { category: string, bundle: boolean? }

local Economy = {}

-- The dashboard's name for each currency the game has. Roblox allows 10.
Economy.Resources = {
	Coins = "Beat Coins",
}

-- Roblox files anything past 20 under "Other", so there are at most 19 and Other.
Economy.Categories = {
	"Songs",
	"Ranks",
	"Quests & Achievements",
	"Timed Rewards",
	"Passes",
	"League",
	"Codes & Gifts",
	"Robux Purchases",
	"Shop",
	"Other",
}

-- bundle: frequent enough that it is summed per player and sent every few minutes.
Economy.Reasons = {
	SongComplete = { category = "Songs", bundle = true },
	SongFailed = { category = "Songs", bundle = true },

	RankUp = { category = "Ranks" },

	Achievement = { category = "Quests & Achievements" },
	DailyChallenge = { category = "Quests & Achievements" },
	-- A finished challenge nobody claimed, paid as the day turns.
	DailyChallengeCatchUp = { category = "Quests & Achievements" },

	PlaytimeGift = { category = "Timed Rewards" },
	DailyGift = { category = "Timed Rewards" },

	StagePass = { category = "Passes" },
	SetRoadRefund = { category = "Passes" },

	League = { category = "League" },

	Code = { category = "Codes & Gifts" },
	LessonGift = { category = "Codes & Gifts" },
	SocialReward = { category = "Codes & Gifts" },
	EasterEgg = { category = "Codes & Gifts" },

	Purchase = { category = "Robux Purchases" },

	Cosmetic = { category = "Shop" },
	SongUnlock = { category = "Shop" },

	Untagged = { category = "Other" },
} :: { [string]: Reason }

-- Never sent: tester commands and data imports.
Economy.Excluded = {
	Cmdr = true,
	LegacyImport = true,
} :: { [string]: boolean }

-- The join snapshot's brackets, lowest first; a balance goes in the first it is below.
Economy.Brackets = {
	{ below = 1, name = "0" },
	{ below = 100, name = "1 to 99" },
	{ below = 1000, name = "100 to 999" },
	{ below = 10000, name = "1,000 to 9,999" },
	{ below = 100000, name = "10,000 to 99,999" },
	{ below = math.huge, name = "100,000 or more" },
}

-- The join snapshot is a custom event per resource: "Holdings Beat Coins".
Economy.SnapshotPrefix = "Holdings "

do
	local resources = 0

	for _ in Economy.Resources do
		resources += 1
	end

	assert(resources <= 10, "[Economy] Roblox allows 10 resources")
	assert(#Economy.Categories <= 20, "[Economy] Roblox allows 20 categories")

	local reasons = 0

	for name, rule in Economy.Reasons do
		reasons += 1
		assert(table.find(Economy.Categories, rule.category) ~= nil, ("[Economy] %s's category is not in Categories"):format(name))
	end

	assert(reasons <= 100, "[Economy] Roblox shows 100 item SKUs")
end

function Economy.BracketOf(balance: number): string
	for _, bracket in Economy.Brackets do
		if balance < bracket.below then
			return bracket.name
		end
	end

	return Economy.Brackets[#Economy.Brackets].name
end

return Economy
