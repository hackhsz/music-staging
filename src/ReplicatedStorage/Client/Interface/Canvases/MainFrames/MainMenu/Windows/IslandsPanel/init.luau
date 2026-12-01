--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local UiSound = require(Client.Interface.Utils.UiSound)

local WINDOW = "islands"

export type Island = Values.Island
export type Area = Values.Area

type Fields = {
	scope: Fusion.Scope<typeof(Fusion)>,
	menu: MenuScreen.MenuScreen,
	values: Values.Values,
	Traveled: Signal.Signal<string>,
}

-- The Travel window: a tab per area, the area's map with a numbered pin per place, the
-- places as a numbered list, and the picked one with its TRAVEL button. IslandController
-- sends the trip.
local IslandsPanel = {}
IslandsPanel.__index = IslandsPanel

export type IslandsPanel = typeof(setmetatable({} :: Fields, IslandsPanel))

function IslandsPanel.new(menu: MenuScreen.MenuScreen): IslandsPanel
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields: Fields = {
		scope = scope,
		menu = menu,
		values = values,
		Traveled = Signal.new(),
	}
	local self = setmetatable(fields, IslandsPanel)

	FusionTemplate(scope, menu:window(WINDOW), values, {
		OnArea = function(index: number)
			values.Area:set(index)
			values.Picked:set(1)
		end,
		OnPick = function(index: number)
			values.Picked:set(index)
		end,
		OnTravel = function()
			local island = Fusion.peek(values.Island)

			if island == nil or island.here then
				UiSound.play("uiDenied")
			else
				self.Traveled:Fire(island.id)
			end
		end,
		OnClose = function()
			menu:close(WINDOW)
		end,
	})

	return self
end

function IslandsPanel.isVisible(self: IslandsPanel): boolean
	return self.menu:isOpen(WINDOW)
end

function IslandsPanel.setVisible(self: IslandsPanel, visible: boolean)
	if visible then
		self.menu:open(WINDOW)
	else
		self.menu:close(WINDOW)
	end
end

function IslandsPanel.bindTravel(self: IslandsPanel, callback: (islandId: string) -> ())
	self.Traveled:Connect(callback)
end

function IslandsPanel.render(self: IslandsPanel, areas: { Area }, islands: { Island })
	local values = self.values

	values.Area:set(math.clamp(Fusion.peek(values.Area), 1, math.max(#areas, 1)))
	values.Areas:set(areas)
	values.Islands:set(islands)

	local shown = Fusion.peek(values.Shown) or {}

	values.Picked:set(math.clamp(Fusion.peek(values.Picked), 1, math.max(#shown, 1)))
end

function IslandsPanel.Destroy(self: IslandsPanel)
	self.Traveled:Destroy()
	Fusion.doCleanup(self.scope)
end

return IslandsPanel
