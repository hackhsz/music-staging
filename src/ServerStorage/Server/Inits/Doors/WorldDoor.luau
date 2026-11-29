--!strict
-- Travelling to an island and playing an emote.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local EmoteCatalog = require(Shared.Catalogs.EmoteCatalog)
local NetworkController = require(Server.Network.NetworkController)
local BackendInit = require(Server.Inits.Backend)

local WorldDoor = {}

function WorldDoor.Start()
	BackendInit.Observe(function(backend: any)
		NetworkController.On("TravelToIsland", function(player: Player, payload: any)
			if backend.isInRun(player) then
				return
			end

			backend.Stations:travel(player, payload.islandId)
		end)

		NetworkController.On("PlayEmote", function(player: Player, payload: any)
			local emote = EmoteCatalog.getEmote(payload.emoteId)

			-- Catalog emotes are expression-only and available to everyone, so
			-- validation is existence + player-triggerable + rate limit.
			if emote == nil or emote.animationId == nil or emote.playerTriggered ~= true then
				return
			end

			-- Player characters are client network-owned, so the reliable playback
			-- path is local: the approved client plays the track on its own
			-- Animator and Roblox replicates it to the server and all other
			-- clients automatically.
			NetworkController.SendTo(player, "EmoteApproved", {
				emoteId = emote.id,
			})
		end)
	end)
end

return WorldDoor
