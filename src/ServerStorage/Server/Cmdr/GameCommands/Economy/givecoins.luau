return {
	Name = "givecoins",
	Aliases = { "coins" },
	Description = "Adds coins to each player's profile (a negative amount takes them away, never below zero).",
	Group = "Tester",
	Args = {
		{ Type = "players", Name = "players", Description = "Who gets them." },
		{ Type = "integer", Name = "amount", Description = "How many coins." },
	},
}
