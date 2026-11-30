return {
	Name = "setrank",
	Description = "Sets each player's stage rank.",
	Group = "Tester",
	Args = {
		{ Type = "players", Name = "players", Description = "Whose rank." },
		{ Type = "integer", Name = "rank", Description = "The stage rank, from 1." },
	},
}
