return {
	Name = "revokestage",
	Description = "Takes a stage and its songs from each player; their records are kept.",
	Group = "Tester",
	Args = {
		{ Type = "players", Name = "players", Description = "Whose stage." },
		{ Type = "stageId", Name = "stage", Description = "The stage." },
	},
}
