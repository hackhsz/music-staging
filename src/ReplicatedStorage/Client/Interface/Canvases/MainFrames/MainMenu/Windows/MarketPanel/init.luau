--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local UGCCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("UGCCatalog"))
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local CardGrid = require(Client.Interface.Master.CardGrid)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local UiSound = require(Client.Interface.Utils.UiSound)

local WINDOW = "market"
local SOON_TEXT = "COMING SOON"
local SHOP_ONLY_TEXT = "SHOP ONLY"
local ON_STALL_TEXT = "ON STALL"

export type Item = Values.Item
export type Stall = Values.Stall
export type Actions = {
	buy: (assetId: number) -> (),
	claim: (stallId: string) -> (),
	remove: (assetId: number) -> (),
	add: (text: string) -> (),
	release: () -> (),
	browse: () -> (),
}

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	menu: MenuScreen.MenuScreen,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	grid: CardGrid.CardGrid,
	cardScope: Scope?,
	actions: Actions?,
}

-- The UGC Market window: a tab per stall, its rack as cards, and one action button for the
-- picked card. Your own stall adds the ManageBar; MY ITEMS swaps the rack for your
-- creations until BACK.
local MarketPanel = {}
MarketPanel.__index = MarketPanel

export type MarketPanel = typeof(setmetatable({} :: Fields, MarketPanel))

function MarketPanel.new(menu: MenuScreen.MenuScreen): MarketPanel
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields = {
		scope = scope,
		menu = menu,
		values = values,
		cardScope = nil,
		actions = nil,
	}
	local self = setmetatable(fields :: any, MarketPanel) :: MarketPanel

	self.nodes = FusionTemplate.Window(scope, menu:window(WINDOW), values, {
		OnTab = function(index: number)
			self:_showStall(index)
		end,
		OnAction = function()
			local action = Fusion.peek(values.Action)
			local actions = self.actions

			if action.kind == nil or actions == nil then
				UiSound.play("uiDenied")
			else
				(actions :: any)[action.kind](action.target)
			end
		end,
		OnAdd = function()
			local box = self.nodes.idBox

			if self.actions ~= nil and box ~= nil then
				self.actions.add(box.Text)
			end
		end,
		OnMyItems = function()
			local browsing = not Fusion.peek(values.Browsing)

			values.Picked:set(1)
			values.Notice:set(if browsing then "LOOKING UP YOUR ITEMS..." else nil)

			if browsing then
				values.Creations:set({})
			end

			values.Browsing:set(browsing)

			if browsing and self.actions ~= nil then
				self.actions.browse()
			end

			self:_draw()
		end,
		OnRelease = function()
			if self.actions ~= nil then
				self.actions.release()
			end
		end,
		OnClose = function()
			menu:close(WINDOW)
		end,
	})
	self.grid = CardGrid.new(self.nodes.list, self.nodes.rowTemplate)

	return self
end

function MarketPanel.isVisible(self: MarketPanel): boolean
	return self.menu:isOpen(WINDOW)
end

function MarketPanel.setVisible(self: MarketPanel, visible: boolean)
	if visible then
		self.menu:open(WINDOW)
	else
		self.menu:close(WINDOW)
	end
end

function MarketPanel.bindActions(self: MarketPanel, actions: Actions)
	self.actions = actions
	self.values.ActionsBound:set(true)
end

-- open is whether the market sells yet; closed, everything reads coming soon.
-- hasStall is whether the local player already holds a stall.
function MarketPanel.render(self: MarketPanel, stalls: { Stall }, open: boolean, hasStall: boolean)
	local values = self.values

	values.Stall:set(math.clamp(Fusion.peek(values.Stall), 1, math.max(#stalls, 1)))
	values.Open:set(open)
	values.HasStall:set(hasStall)
	values.Stalls:set(stalls)
	self:_draw()
end

function MarketPanel._showStall(self: MarketPanel, index: number)
	local values = self.values

	values.Stall:set(index)
	values.Picked:set(1)
	values.Notice:set(nil)
	values.Browsing:set(false)
	self:_draw()
end

function MarketPanel.showStall(self: MarketPanel, stallId: string)
	for index, stall in Fusion.peek(self.values.Stalls) or {} do
		if stall.id == stallId then
			self:_showStall(index)
			return
		end
	end
end

function MarketPanel.showCreations(self: MarketPanel, items: { Item })
	local values = self.values

	values.Creations:set(items)
	values.Picked:set(1)
	values.Notice:set(if #items == 0 then UGCCatalog.reasonText("no_creations") else nil)
	self:_draw()
end

function MarketPanel.showNotice(self: MarketPanel, text: string)
	self.values.Notice:set(text)
end

function MarketPanel.clearIdBox(self: MarketPanel)
	local box = self.nodes.idBox

	if box ~= nil then
		box.Text = ""
	end
end

function MarketPanel._tagText(self: MarketPanel, item: Item): string
	local values = self.values

	if not Fusion.peek(values.Open) then
		return SOON_TEXT
	end

	if Fusion.peek(values.IsBrowsing) then
		return if Values.onStall(Fusion.peek(values.Current), item.assetId)
			then ON_STALL_TEXT
			elseif item.sellable == false then SHOP_ONLY_TEXT
			else Values.priceText(item)
	end

	return Values.priceText(item)
end

-- Rebuilds the cards for the picked stall's rack, or for your creations while browsing.
function MarketPanel._draw(self: MarketPanel)
	local values = self.values
	local items = Fusion.peek(values.Rack)

	if self.cardScope ~= nil then
		Fusion.doCleanup(self.cardScope)
	end

	local cardScope = self.scope:innerScope()

	self.cardScope = cardScope
	self.grid:build(#items, function(card: GuiButton, index: number)
		FusionTemplate.Card(cardScope, card, items[index], self:_tagText(items[index]), function()
			values.Picked:set(index)
			values.Notice:set(nil)
			self.grid:paintPicked(index)
		end)
	end)
	self.grid:paintPicked(Fusion.peek(values.Picked))
end

function MarketPanel.Destroy(self: MarketPanel)
	Fusion.doCleanup(self.scope)
end

return MarketPanel
