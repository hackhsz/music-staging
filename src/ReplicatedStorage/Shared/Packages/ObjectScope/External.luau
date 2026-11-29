--!strict
--  ReplicatedStorage.Game.Shared.Network.ObjectScope.External
--
--  The only file in ObjectScope that names anything outside this folder. Every
--  other module reaches its dependencies through script.Parent, so relocating
--  ObjectScope in the tree touches this file and nothing else.
--
--  Addressed from the service down rather than by walking ancestors: a relative
--  walk breaks silently the moment a folder is added or removed above us.
--
--  Replica is deliberately absent. Connector owns that boundary, and routing it
--  through here would drag the transport into modules that only describe shape
--  and could no longer be loaded without it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

----------------------------------------------------------

local Shared = ReplicatedStorage.Shared

local PathModule = require(Shared.Utility.Path)
local LemonSignalModule = require(Shared.Packages.LemonSignal)

----------------------------------------------------------

--  Re-exported so callers can annotate against External instead of reaching
--  for the Path module themselves.
export type PathValue = PathModule.PathValue
export type PathObject = PathModule.PathObject

----------------------------------------------------------

return {
	Path = PathModule,
	LemonSignal = LemonSignalModule,
}
