return {
	Name = "unlocksong",
	Description = "Unlocks a song for each player, as if they had earned it.",
	Group = "Tester",
	Args = {
		{ Type = "players", Name = "players", Description = "Who gets it." },
		{ Type = "songId", Name = "song", Description = "The song's id." },
	},
}
