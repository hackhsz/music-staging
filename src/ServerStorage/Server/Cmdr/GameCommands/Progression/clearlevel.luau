return {
	Name = "clearlevel",
	Description = "Hands in a finished run of a level at a grade, tagged and ingested as a played one.",
	Group = "Tester",
	Args = {
		{ Type = "players", Name = "players", Description = "Who played it." },
		{ Type = "songId", Name = "song", Description = "The song (its bare id)." },
		{ Type = "stageDifficulty", Name = "difficulty", Description = "Easy, Normal, Hard or Expert." },
		{ Type = "grade", Name = "grade", Description = "The grade the run reached." },
		{ Type = "integer", Name = "score", Description = "The run's score.", Optional = true },
	},
}
