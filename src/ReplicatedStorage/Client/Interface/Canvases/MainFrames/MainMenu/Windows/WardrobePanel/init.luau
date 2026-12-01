--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local CardGrid = require(Client.Interface.Master.CardGrid)
local TryOnPreview = require(Client.Interface.Master.TryOnPreview)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)

local WINDOW = "wardrobe"
local MIN_SLOTS = 8
local EMPTY_SLOT_TEXT = "GET MORE IN THE SHOP"

export type Item = Values.Item

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	menu: MenuScreen.MenuScreen,
	values: Values.Values,
	grid: CardGrid.CardGrid,
	tryOn: TryOnPreview.TryOnPreview,
	cardScope: Scope?,
	Equipped: Signal.Signal<Item>,
	ShopAsked: Signal.Signal<>,
}

-- The Wardrobe window: tabs per kind of item, the owned items as cards, and the picked one
-- tried on the avatar with EQUIP or UNEQUIP. With nothing owned the button sends the player
-- to the shop. WardrobeController sends the change.
local WardrobePanel = {}
WardrobePanel.__index = WardrobePanel

export type WardrobePanel = typeof(setmetatable({} :: Fields, WardrobePanel))

function WardrobePanel.new(menu: MenuScreen.MenuScreen): WardrobePanel
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields = {
		scope = scope,
		menu = menu,
		values = values,
		cardScope = nil,
		Equipped = Signal.new(),
		ShopAsked = Signal.new(),
	}
	local self = setmetatable(fields :: any, WardrobePanel) :: WardrobePanel
	local nodes = FusionTemplate.Window(scope, menu:window(WINDOW), values, {
		OnTab = function(index: number)
			values.Tab:set(index)
			values.Picked:set(1)
			self:_draw()
		end,
		OnEquip = function()
			local item = Fusion.peek(values.Item)

			if item ~= nil then
				self.Equipped:Fire(item)
			elseif Fusion.peek(values.ShopBound) then
				self.ShopAsked:Fire()
			end
		end,
		OnClose = function()
			menu:close(WINDOW)
		end,
		OnShown = function(shown: boolean)
			self.tryOn:setSpinning(shown)
		end,
	})

	self.grid = CardGrid.new(nodes.list, nodes.rowTemplate)
	self.tryOn = TryOnPreview.new(nodes.preview, nodes.world)

	return self
end

function WardrobePanel.isVisible(self: WardrobePanel): boolean
	return self.menu:isOpen(WINDOW)
end

function WardrobePanel.setVisible(self: WardrobePanel, visible: boolean)
	if visible then
		self.menu:open(WINDOW)
	else
		self.menu:close(WINDOW)
	end
end

-- Tapping the button with an empty tab; the controller opens the shop.
function WardrobePanel.bindShop(self: WardrobePanel, callback: () -> ())
	self.values.ShopBound:set(true)
	self.ShopAsked:Connect(callback)
end

function WardrobePanel.bindEquip(self: WardrobePanel, callback: (item: Item) -> ())
	self.Equipped:Connect(callback)
end

function WardrobePanel.setPreviewSource(self: WardrobePanel, source: Model?)
	self.tryOn:setSource(source)
end

function WardrobePanel.render(self: WardrobePanel, items: { Item })
	local current = Fusion.peek(self.values.Item)

	self.values.Items:set(items)
	self:_draw(if current ~= nil then current.id else nil)
end

-- Rebuilds the cards for the picked tab, keeping keepId picked if it is still there.
function WardrobePanel._draw(self: WardrobePanel, keepId: string?)
	local values = self.values
	local shown = Fusion.peek(values.Shown)
	local picked = Fusion.peek(values.Picked)

	for index, item in shown do
		if item.id == keepId then
			picked = index
		end
	end

	values.Picked:set(math.clamp(picked, 1, math.max(#shown, 1)))

	if self.cardScope ~= nil then
		Fusion.doCleanup(self.cardScope)
	end

	local cardScope = self.scope:innerScope()

	self.cardScope = cardScope
	self.grid:build(#shown, function(card: GuiButton, index: number)
		FusionTemplate.Card(cardScope, card, shown[index], function()
			values.Picked:set(index)
			self:_drawDetail()
		end)
	end, MIN_SLOTS, EMPTY_SLOT_TEXT)
	self:_drawDetail()
end

function WardrobePanel._drawDetail(self: WardrobePanel)
	local item = Fusion.peek(self.values.Item)

	self.values.Previewing:set(self.tryOn:show(item, item ~= nil and not item.equipped))
	self.grid:paintPicked(Fusion.peek(self.values.Picked))
end

function WardrobePanel.Destroy(self: WardrobePanel)
	self.Equipped:Destroy()
	self.ShopAsked:Destroy()
	Fusion.doCleanup(self.scope)
end

return WardrobePanel
