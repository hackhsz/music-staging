--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Client = ReplicatedStorage:WaitForChild("Client")
local Values = require(script.Parent.Values)
local UiKit = require(Client.Interface.Utils.UiKit)

local PAGE_GAP = 10
-- The cards under a hero banner get their own small header, as the featured section's do.
local CARD_HEADER = "POPULAR"
local SCROLL_INFO = TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

type Entry = Values.Entry

-- One section of the page: its header, then its entries as Robux offers or as rows of item cards.
export type Block = { id: string, title: string, offers: boolean, entries: { Entry } }
-- Fills each copy as it is placed; the page itself only copies templates and lays them out.
export type Fill = {
	Header: (header: GuiObject, text: string) -> (),
	Hero: (banner: GuiObject, entry: Entry) -> (),
	Card: (card: GuiObject, entry: Entry) -> (),
	Pack: (card: GuiObject, entry: Entry) -> (),
	Item: (card: GuiObject, entry: Entry) -> (),
}

type Fields = {
	page: ScrollingFrame?,
	header: GuiObject?,
	subheader: GuiObject?,
	hero: GuiObject?,
	feature: GuiObject?,
	passRow: GuiObject?,
	packRow: GuiObject?,
	itemRow: GuiObject?,
	built: { GuiObject },
	scrollTween: Tween?,
}

-- The shop's one scrolling page, authored in the Shop window as Page and the Templates folder,
-- laid out a section at a time: a header, then wide hero banners, pass and bundle cards and coin
-- pack tiles, or rows of item cards. A row template holds Card1, Card2 and so on, which decides
-- how many sit in a row.
local ShopOffers = {}
ShopOffers.__index = ShopOffers

export type ShopOffers = typeof(setmetatable({} :: Fields, ShopOffers))

local function cardsPerRow(template: Instance): number
	local count = 0

	while template:FindFirstChild("Card" .. (count + 1)) ~= nil do
		count += 1
	end

	return math.max(count, 1)
end

function ShopOffers.new(window: Instance?): ShopOffers
	local page = UiKit.authored(window, "Page", "ScrollingFrame")
	local templates = UiKit.authored(window, "Templates", "Folder")
	local self = setmetatable({
		page = page,
		header = UiKit.authored(templates, "HeaderTemplate", "GuiObject"),
		subheader = UiKit.authored(templates, "SubheaderTemplate", "GuiObject"),
		hero = UiKit.authored(templates, "HeroTemplate", "GuiObject"),
		feature = UiKit.child(templates, "FeatureTemplate", "GuiObject"),
		passRow = UiKit.authored(templates, "PassRowTemplate", "GuiObject"),
		packRow = UiKit.authored(templates, "PackRowTemplate", "GuiObject"),
		itemRow = UiKit.authored(templates, "ItemRowTemplate", "GuiObject"),
		built = {},
		scrollTween = nil,
	} :: Fields, ShopOffers)

	if page ~= nil then
		-- The authored samples only show the layout in Studio.
		for _, child in page:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end

		page:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			self:fit()
		end)

		local layout = page:FindFirstChildOfClass("UIListLayout")

		if layout ~= nil then
			layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
				self:fit()
			end)
		end
	end

	return self
end

-- Lays the whole page out again, a block at a time; returns each block's header by its id.
function ShopOffers.build(self: ShopOffers, blocks: { Block }, fill: Fill): { [string]: GuiObject }
	local headers = {}

	for _, gui in self.built do
		gui:Destroy()
	end

	self.built = {}

	for _, block in blocks do
		local header = self:_add(self.header)

		if header ~= nil then
			fill.Header(header, block.title)
			headers[block.id] = header
		end

		if block.offers then
			self:_addOffers(block.entries, fill)
		else
			self:_addRows(block.entries, self.itemRow, fill.Item)
		end
	end

	return headers
end

-- Where a built element sits on the page, measured from the top of the canvas.
function ShopOffers.offsetOf(self: ShopOffers, gui: GuiObject): number
	local page = self.page

	if page == nil then
		return 0
	end

	return gui.AbsolutePosition.Y - page.AbsolutePosition.Y + page.CanvasPosition.Y
end

function ShopOffers.scrollTo(self: ShopOffers, gui: GuiObject, onDone: (() -> ())?)
	local page = self.page

	if page == nil then
		return
	end

	local padding = page:FindFirstChildOfClass("UIPadding")
	local top = if padding ~= nil then padding.PaddingTop.Offset else 0
	local maxY = math.max(page.AbsoluteCanvasSize.Y - page.AbsoluteWindowSize.Y, 0)
	local target = math.clamp(self:offsetOf(gui) - top, 0, maxY)

	if self.scrollTween ~= nil then
		self.scrollTween:Cancel()
	end

	local tween = TweenService:Create(page, SCROLL_INFO, { CanvasPosition = Vector2.new(0, target) })
	self.scrollTween = tween

	tween.Completed:Connect(function()
		if self.scrollTween == tween then
			self.scrollTween = nil

			if onDone ~= nil then
				onDone()
			end
		end
	end)
	tween:Play()
end

function ShopOffers.isScrolling(self: ShopOffers): boolean
	return self.scrollTween ~= nil
end

function ShopOffers.fit(self: ShopOffers)
	local page = self.page

	if page == nil then
		return
	end

	local layout = page:FindFirstChildOfClass("UIListLayout")
	local height = 0

	-- The layout knows the real height, gaps and wrapped rows included.
	if layout ~= nil then
		height = layout.AbsoluteContentSize.Y
	else
		for _, gui in self.built do
			height += gui.AbsoluteSize.Y + PAGE_GAP
		end
	end

	local padding = page:FindFirstChildOfClass("UIPadding")

	if padding ~= nil then
		height += padding.PaddingTop.Offset + padding.PaddingBottom.Offset
	end

	page.CanvasSize = UDim2.fromOffset(0, height)
end

function ShopOffers._add(self: ShopOffers, template: GuiObject?): GuiObject?
	if template == nil or self.page == nil then
		return nil
	end

	local gui = template:Clone()
	gui.Name = template.Name:gsub("Template$", "") .. (#self.built + 1)
	gui.LayoutOrder = #self.built + 1
	gui.Visible = true
	gui.Parent = self.page
	table.insert(self.built, gui)

	return gui
end

-- Robux offers: hero banners first, then pass and bundle cards, then coin packs.
function ShopOffers._addOffers(self: ShopOffers, entries: { Entry }, fill: Fill)
	local heroes, cards, packs = {}, {}, {}

	for _, entry in entries do
		if entry.hero == true then
			table.insert(heroes, entry)
		elseif entry.kind == "coin_pack" then
			table.insert(packs, entry)
		else
			table.insert(cards, entry)
		end
	end

	-- With a FeatureTemplate the first hero stands on the left and the first cards beside it.
	local feature = if #heroes > 0 then self:_add(self.feature) else nil

	if feature ~= nil then
		local banner = UiKit.child(feature, "Hero", "GuiObject")
		local hero = table.remove(heroes, 1)

		if banner ~= nil and hero ~= nil then
			fill.Hero(banner, hero)
		end

		for column = 1, cardsPerRow(feature) do
			local card = feature:FindFirstChild("Card" .. column)
			local entry = table.remove(cards, 1)

			if card ~= nil and card:IsA("GuiObject") then
				card.Visible = entry ~= nil

				if entry ~= nil then
					fill.Card(card, entry)
				end
			end
		end
	end

	for _, entry in heroes do
		local banner = self:_add(self.hero)

		if banner ~= nil then
			fill.Hero(banner, entry)
		end
	end

	if #heroes > 0 and #cards > 0 then
		local subheader = self:_add(self.subheader)

		if subheader ~= nil then
			fill.Header(subheader, CARD_HEADER)
		end
	end

	self:_addRows(cards, self.passRow, fill.Card)
	self:_addRows(packs, self.packRow, fill.Pack)
end

function ShopOffers._addRows(
	self: ShopOffers,
	entries: { Entry },
	template: GuiObject?,
	fill: (card: GuiObject, entry: Entry) -> ()
)
	if #entries == 0 or template == nil then
		return
	end

	local perRow = cardsPerRow(template)

	for first = 1, #entries, perRow do
		local row = self:_add(template)

		if row == nil then
			return
		end

		for column = 1, perRow do
			local card = row:FindFirstChild("Card" .. column)
			local entry = entries[first + column - 1]

			if card ~= nil and card:IsA("GuiObject") then
				-- An empty slot keeps its place so the row's cards stay the same width.
				card.Visible = entry ~= nil

				if entry ~= nil then
					fill(card, entry)
				end
			end
		end
	end
end

return ShopOffers
