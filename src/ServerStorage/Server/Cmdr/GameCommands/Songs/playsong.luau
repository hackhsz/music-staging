return {
	Name = "playsong",
	Aliases = { "song" },
	Description = "Starts a song for you, locked or not; in a match, for both players.",
	Group = "Tester",
	Args = {
		{ Type = "songId", Name = "song", Description = "The song's id." },
	},
}
