return {
	Name = "announce";
	Aliases = {"m"};
	Description = "Shows an announcement on every player's screen in this server.";
	Group = "DefaultAdmin";
	Args = {
		{
			Type = "string";
			Name = "text";
			Description = "The announcement text.";
		},
	};
}