--!strict
-- The world around the player: worn cosmetics on the character (CosmeticVisualsService),
-- the island stations (StationService), and the arena everyone in a match shares, which is
-- the host's.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CosmeticsCatalog = require(Shared.Catalogs.CosmeticsCatalog)
local DataInit = require(Server.Inits.Priority.DataInit)
local Signals = require(Server.Network.Signals).Server
local CosmeticVisualsService = require(Server.Services.CosmeticVisualsService)
local StationService = require(Server.Services.StationService)
local MatchHarness = require(Server.Harnesses.MatchHarness)

local ROOT_WAIT_SECONDS = 5

local World = {}

World.CosmeticVisuals = CosmeticVisualsService.new(DataInit.Get())
World.Stations = StationService.new()

local started = false

-- Everyone in a match sees the host's arena; a player outside one sees their own.
function World.RefreshArena(player: Player)
	local matchPlayers = MatchHarness.Service:getMatchPlayers(player)
	local hostProfile = DataInit.Get():GetData(matchPlayers[1])
	local arenaId = if hostProfile ~= nil then hostProfile.equipped.arena else nil

	for _, matchPlayer in matchPlayers do
		matchPlayer:SetAttribute(CosmeticsCatalog.ArenaAttribute, arenaId or CosmeticsCatalog.DefaultArenaId)
	end
end

-- Waits for the rig before welding; a character gone by then is left alone.
local function dress(player: Player, character: Model)
	task.spawn(function()
		if character:FindFirstChild("HumanoidRootPart") == nil then
			character:WaitForChild("HumanoidRootPart", ROOT_WAIT_SECONDS)
		end

		if character.Parent ~= nil and player.Character == character then
			World.CosmeticVisuals:applyEquipped(player)
		end
	end)
end

function World.Start()
	if started then
		return
	end

	started = true

	-- Before the profile loads a spawn finds nothing to wear; the load dresses the
	-- character that is there by then.
	Signals:On("Player.Character.OnCharacterAdded", dress)

	DataInit.ObserveLoaded(function(player: Player)
		World.RefreshArena(player)

		if player.Character ~= nil then
			dress(player, player.Character)
		end
	end)

	Signals:On("Match.OnChanged", World.RefreshArena)
	Signals:On("Data.OnProfileChanged", function(player: Player)
		if DataInit.IsLoaded(player) then
			World.RefreshArena(player)
		end
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		World.CosmeticVisuals:clear(player)
		World.Stations:clear(player)
	end)

	World.Stations:start()
end

return World
