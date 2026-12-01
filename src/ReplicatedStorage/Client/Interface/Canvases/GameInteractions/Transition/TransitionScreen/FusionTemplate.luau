--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local TILE_COUNT = 9
local TILE_IDLE = Color3.fromRGB(96, 48, 140)
local TILE_LIT = Color3.fromRGB(255, 132, 229)

export type Nodes = {
	cover: CanvasGroup?,
	captionScale: UIScale?,
	tileCount: number,
}

-- Binds the Transition layer's Cover: the caption, the cover's Visible and the lit floor tile.
-- The cover's fade and the caption's pop are animated by the screen, so they are not bound here.
return function(scope: Fusion.Scope<typeof(Fusion)>, gui: ScreenGui?, values: Values.Values): Nodes
	local cover = UiKit.authored(gui, "Cover", "CanvasGroup")
	local caption = UiKit.authored(cover, "Caption", "GuiObject")
	local captionLabel = UiKit.authored(caption, "CaptionLabel", "TextLabel")
	local floor = UiKit.authored(cover, "Floor", "GuiObject")
	local tileCount = 0

	if cover ~= nil then
		scope:Hydrate(cover)({ Visible = values.Shown })
	end

	Bind.text(scope, captionLabel, values.Caption)

	for index = 1, TILE_COUNT do
		local tile = if floor ~= nil then floor:FindFirstChild("Tile" .. index) else nil

		if tile == nil or not tile:IsA("Frame") then
			continue
		end

		tileCount += 1

		local slot = tileCount

		scope:Hydrate(tile)({
			BackgroundColor3 = scope:Computed(function(use)
				return if use(values.LitTile) == slot then TILE_LIT else TILE_IDLE
			end),
		})
	end

	return {
		cover = cover,
		captionScale = if caption ~= nil then UiKit.scaleOf(caption, "Pop") else nil,
		tileCount = tileCount,
	}
end
