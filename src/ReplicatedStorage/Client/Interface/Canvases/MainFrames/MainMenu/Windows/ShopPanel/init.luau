--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local FusionTemplate = require(script.FusionTemplate)
local ShopOffers = require(script.ShopOffers)
local Values = require(script.Values)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local TryOnPreview = require(Client.Interface.Master.TryOnPreview)
local UiKit = require(Client.Interface.Utils.UiKit)
local UiSound = require(Client.Interface.Utils.UiSound)

local WINDOW = "shop"
local BOUGHT_POP = 1.18
local BOUGHT_SECONDS = 0.45
-- A section's tab lights up once its header is this close to the top of the page.
local SPY_MARGIN = 24

export type Entry = Values.Entry
export type Section = Values.Section

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	menu: MenuScreen.MenuScreen,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	offers: ShopOffers.ShopOffers,
	tryOn: TryOnPreview.TryOnPreview,
	headers: { [string]: GuiObject },
	pageScope: Scope?,
	Activated: Signal.Signal<Entry>,
	Picked: Signal.Signal<Entry>,
}

-- The shop window: a tab per section beside one scrolling page holding every section in tab
-- order (ShopOffers lays it out). A tab scrolls to its section and lights up while that section
-- is in view. Tapping an item card opens ItemPopup, the item on the pedestal with its buy or
-- equip button. ShopController builds the entries and sends the purchase.
local ShopPanel = {}
ShopPanel.__index = ShopPanel

export type ShopPanel = typeof(setmetatable({} :: Fields, ShopPanel))

function ShopPanel.new(menu: MenuScreen.MenuScreen): ShopPanel
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local window = menu:window(WINDOW)
	local fields = {
		scope = scope,
		menu = menu,
		values = values,
		offers = ShopOffers.new(window),
		headers = {},
		pageScope = nil,
		Activated = Signal.new(),
		Picked = Signal.new(),
	}
	local self = setmetatable(fields :: any, ShopPanel) :: ShopPanel

	self.nodes = FusionTemplate.Window(scope, window, values, {
		OnTab = function(section: string)
			self:_jumpTo(section)
		end,
		OnBuy = function()
			local entry = Fusion.peek(values.Selected)

			if entry == nil or not Fusion.peek(values.Action).enabled then
				UiSound.play("uiDenied")
			else
				self.Activated:Fire(entry)
			end
		end,
		OnBack = function()
			self:_closeItem()
		end,
		OnClose = function()
			self:setVisible(false)
		end,
		OnShown = function(shown: boolean)
			self.tryOn:setSpinning(shown)

			if not shown then
				self:_closeItem()
			end
		end,
		OnScrolled = function()
			if not self.offers:isScrolling() then
				self:_followScroll()
			end
		end,
	})
	self.tryOn = TryOnPreview.new(self.nodes.preview, self.nodes.world)

	return self
end

-- The avatar the pedestal shows; ShopController hands over the player's character.
function ShopPanel.setPreviewSource(self: ShopPanel, source: Model?)
	self.tryOn:setSource(source)

	if Fusion.peek(self.values.SelectedId) ~= nil then
		self:_drawDetail()
	end
end

-- A purchase went through: the pedestal and the button pop.
function ShopPanel.playBought(self: ShopPanel)
	for _, gui in { self.nodes.preview :: GuiObject?, self.nodes.buyButton } do
		if gui ~= nil then
			local scale = UiKit.scaleOf(gui, "Pop")
			scale.Scale = BOUGHT_POP
			TweenService:Create(scale, TweenInfo.new(BOUGHT_SECONDS, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
	end
end

function ShopPanel.isVisible(self: ShopPanel): boolean
	return self.menu:isOpen(WINDOW)
end

function ShopPanel.setVisible(self: ShopPanel, visible: boolean)
	if visible then
		self.menu:open(WINDOW)
		task.defer(function()
			self.offers:fit()
		end)
	else
		self.menu:close(WINDOW)
	end
end

function ShopPanel.updateBalance(self: ShopPanel, amount: number?)
	self.values.Balance:set(math.max(tonumber(amount) or 0, 0))
end

function ShopPanel.bindItemActivated(self: ShopPanel, callback: (entry: Entry) -> ())
	self.Activated:Connect(callback)
end

function ShopPanel.bindItemPicked(self: ShopPanel, callback: (entry: Entry) -> ())
	self.Picked:Connect(callback)
end

-- Rebuilds the page in tab order, keeping where the player had scrolled to.
function ShopPanel.render(self: ShopPanel, sections: { Section }?)
	local page = self.offers.page
	local scrolled = if page ~= nil then page.CanvasPosition else Vector2.zero

	self.values.Sections:set(sections or {})
	self:_buildPage()

	-- New rows have no size until the next layout pass.
	task.defer(function()
		self.offers:fit()

		if page ~= nil then
			page.CanvasPosition = scrolled
		end

		self:_followScroll()
	end)

	if Fusion.peek(self.values.SelectedId) ~= nil then
		self:_drawDetail()
	end
end

-- Every card is bound in a scope of its own render, cleaned up when the page is laid out again.
function ShopPanel._buildPage(self: ShopPanel)
	local sections = Fusion.peek(self.values.Sections) or {}
	local blocks: { ShopOffers.Block } = {}

	for _, tab in self.nodes.tabs do
		local group = Values.group(sections, tab.section)
		local entries = if group ~= nil then group.entries or {} else {}

		if group ~= nil and #entries > 0 then
			table.insert(blocks, {
				id = tab.section,
				title = group.displayName or tab.section,
				offers = Values.isOffers(tab.section),
				entries = entries,
			})
		end
	end

	if self.pageScope ~= nil then
		Fusion.doCleanup(self.pageScope)
	end

	local scope = self.scope:innerScope()

	local function buy(entry: Entry)
		if entry.owned == true and entry.opensPass ~= true then
			UiSound.play("uiDenied")
		else
			self.Activated:Fire(entry)
		end
	end

	self.pageScope = scope
	self.headers = self.offers:build(blocks, {
		Header = function(header: GuiObject, text: string)
			FusionTemplate.Header(scope, header, text)
		end,
		Hero = function(banner: GuiObject, entry: Entry)
			FusionTemplate.Hero(scope, banner, entry, buy)
		end,
		Card = function(card: GuiObject, entry: Entry)
			FusionTemplate.OfferCard(scope, card, entry, buy)
		end,
		Pack = function(card: GuiObject, entry: Entry)
			FusionTemplate.Pack(scope, card, entry, buy)
		end,
		Item = function(card: GuiObject, entry: Entry)
			FusionTemplate.ItemCard(scope, card, entry, function()
				self:_openItem(entry)
			end)
		end,
	})
end

function ShopPanel._jumpTo(self: ShopPanel, section: string)
	local header = self.headers[section]

	self:_closeItem()
	self.values.InView:set(section)

	if header ~= nil then
		self.offers:scrollTo(header, function()
			self:_followScroll()
		end)
	end
end

-- Lights the tab of the last section whose header has reached the top of the page.
function ShopPanel._followScroll(self: ShopPanel)
	local page = self.offers.page

	if page == nil then
		return
	end

	local tabs = self.nodes.tabs
	local current = Fusion.peek(self.values.InView) or (if tabs[1] ~= nil then tabs[1].section else nil)
	local best = -math.huge

	for _, tab in tabs do
		local header = self.headers[tab.section]

		if header ~= nil then
			local top = self.offers:offsetOf(header)

			if top <= page.CanvasPosition.Y + SPY_MARGIN and top > best then
				best = top
				current = tab.section
			end
		end
	end

	-- At the very bottom the last section counts, even if its header never reaches the top.
	local maxY = page.AbsoluteCanvasSize.Y - page.AbsoluteWindowSize.Y

	if maxY > 0 and page.CanvasPosition.Y >= maxY - 1 then
		for index = #tabs, 1, -1 do
			if self.headers[tabs[index].section] ~= nil then
				current = tabs[index].section
				break
			end
		end
	end

	self.values.InView:set(current)
end

function ShopPanel._openItem(self: ShopPanel, entry: Entry)
	self.values.SelectedId:set(entry.id)
	self:_drawDetail()
	self.Picked:Fire(entry)
end

function ShopPanel._closeItem(self: ShopPanel)
	self.values.SelectedId:set(nil)
	self.tryOn:show(nil, false)
end

function ShopPanel._drawDetail(self: ShopPanel)
	local entry = Fusion.peek(self.values.Selected)

	self.values.Previewing:set(self.tryOn:show(entry, entry ~= nil and entry.equipped ~= true))
end

function ShopPanel.Destroy(self: ShopPanel)
	self.Activated:Destroy()
	self.Picked:Destroy()
	Fusion.doCleanup(self.scope)
end

return ShopPanel
