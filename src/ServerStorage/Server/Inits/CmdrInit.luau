--!strict
-- Starts Cmdr: this game's types and the permission hook, Cmdr's own commands and ours
-- from Server/Cmdr, then says the commands are ready. Also stamps testers on join.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
-- Requiring Cmdr runs its Initialize, which moves CmdrClient into ReplicatedStorage and
-- makes its remotes; nothing else may require it first.
local Cmdr = require(Server.Packages.Cmdr) :: any
local CoreInit = require(Server.Inits.Priority.CoreInit)
local Testers = require(Shared.Configurations.Testers)

-- The client waits for this before it requires CmdrClient: until the commands are
-- registered its Commands folder is empty, and a client that reads it then never looks again.
local READY_ATTRIBUTE = "CommandsReady"

local CmdrInit = {}

function CmdrInit.Start()
	local registry = Server.Cmdr

	-- Types first: a command's Args find their type by name as it registers.
	Cmdr:RegisterTypesIn(registry.GameTypes)
	Cmdr:RegisterHooksIn(registry.GameHooks)
	Cmdr:RegisterDefaultCommands()
	Cmdr:RegisterCommandsIn(registry.GameCommands)
	Cmdr.ReplicatedRoot:SetAttribute(READY_ATTRIBUTE, true)

	CoreInit.ObservePlayers(function(player: Player)
		player:SetAttribute(Testers.Attribute, Testers.IsTester(player))
	end)
end

return CmdrInit
