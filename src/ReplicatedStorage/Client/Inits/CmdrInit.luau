--!strict
-- The command panel (F2) for testers, and for everyone in Studio. The server refuses any
-- command from anyone else; this only keeps the panel shut for them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Testers = require(Shared.Configurations.Testers)

local ACTIVATION_KEYS = { Enum.KeyCode.F2 }
local PLACE_NAME = "Core Stage"
-- Set by the server's CmdrInit once every command is registered.
local READY_ATTRIBUTE = "CommandsReady"

local CmdrInit = {}

function CmdrInit.Start()
	-- CmdrClient appears once the server has required Cmdr, and is filled only later.
	local root = ReplicatedStorage:WaitForChild("CmdrClient")

	while root:GetAttribute(READY_ATTRIBUTE) ~= true do
		root:GetAttributeChangedSignal(READY_ATTRIBUTE):Wait()
	end

	local CmdrClient = require(root :: ModuleScript) :: any
	CmdrClient:SetActivationKeys(ACTIVATION_KEYS)
	CmdrClient:SetPlaceName(PLACE_NAME)

	local player = Players.LocalPlayer

	local function apply()
		local allowed = RunService:IsStudio() or player:GetAttribute(Testers.Attribute) == true
		CmdrClient:SetEnabled(allowed)

		if not allowed then
			CmdrClient:Hide()
		end
	end

	apply()
	player:GetAttributeChangedSignal(Testers.Attribute):Connect(apply)
end

return CmdrInit
