--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local CosmeticsCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("CosmeticsCatalog"))
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local Format = require(Client.Interface.Utils.Format)
local UiKit = require(Client.Interface.Utils.UiKit)

local Colors = UiKit.Colors
local OnChange = Fusion.OnChange
-- Rarities worth a star on the card.
local STARRED: { [string]: boolean } = { epic = true, legendary = true }
local DIMMED = 0.45
local LOCKED_GLYPH = 0.55
local OWNED_TEXT = "OWNED"
local FREE_TEXT = "FREE"
local VIEW_TEXT = "VIEW"
local ONE_TIME_TEXT = "ONE-TIME OFFER"

type Scope = Fusion.Scope<typeof(Fusion)>
type Entry = Values.Entry

export type Tab = { button: GuiButton, section: string }

export type WindowProps = {
	OnTab: (section: string) -> (),
	OnBuy: () -> (),
	OnBack: () -> (),
	OnClose: () -> (),
	OnShown: (shown: boolean) -> (),
	OnScrolled: () -> (),
}

export type Nodes = {
	-- The sidebar's tabs in LayoutOrder, each naming its section in a Section attribute.
	tabs: { Tab },
	preview: ViewportFrame?,
	world: WorldModel?,
	buyButton: GuiButton?,
}

local FusionTemplate = {}

local function glyphFor(entry: Entry): string
	if entry.glyph ~= nil then
		return entry.glyph
	end

	return string.sub(tostring(entry.displayName or entry.id), 1, 1)
end

local function rarityOf(entry: Entry): any
	return if entry.rarity ~= nil then CosmeticsCatalog.Rarities[entry.rarity] else nil
end

-- An item card's price or state, and its colour.
local function tagFor(entry: Entry): (string, Color3)
	if entry.equipped == true then
		return "EQUIPPED", Colors.Green
	elseif entry.owned == true then
		return "OWNED", Colors.Cyan
	elseif entry.robux ~= nil then
		return ("R$ %d"):format(entry.robux), if entry.comingSoon == true then Colors.Dim else Colors.Green
	elseif entry.comingSoon == true then
		return "COMING SOON", Colors.Dim
	elseif entry.locked == true then
		return "LOCKED", Colors.Dim
	elseif entry.price ~= nil then
		return ("%d COINS"):format(entry.price), if entry.affordable == false then Colors.Red else Colors.Yellow
	end

	return "CLAIM", Colors.Pink
end

local function discount(entry: Entry): string?
	local was, now = entry.wasRobux, entry.robux

	if was == nil or now == nil or was <= now then
		return nil
	end

	return ("-%d%%"):format(math.floor((1 - now / was) * 100 + 0.5))
end

local function priceText(entry: Entry): string
	if entry.owned == true then
		return entry.ownedText or OWNED_TEXT
	elseif entry.opensPass == true and entry.robux == nil then
		return VIEW_TEXT
	elseif entry.robux == 0 then
		return FREE_TEXT
	end

	return ("R$ %d"):format(entry.robux or 0)
end

-- A label shown only while it has text.
local function line(scope: Scope, parent: Instance, name: string, text: string?)
	Bind.props(scope, UiKit.child(parent, name, "TextLabel"), {
		Visible = text ~= nil and text ~= "",
		Text = text or "",
	})
end

-- A corner badge frame holding a BadgeLabel; hidden without text.
local function badge(scope: Scope, parent: Instance, name: string, text: string?)
	local frame = UiKit.child(parent, name, "GuiObject")

	Bind.props(scope, frame, { Visible = text ~= nil and text ~= "" })
	Bind.props(scope, UiKit.child(frame, "BadgeLabel", "TextLabel"), { Text = text or "" })
end

-- An offer's buy button: its price, lit (or, as an image button, undimmed) when it can be bought.
local function buyButton(scope: Scope, holder: Instance, entry: Entry, onBuy: (entry: Entry) -> ())
	local button = UiKit.child(holder, "BuyButton", "GuiButton")

	if button == nil then
		return
	end

	local buyable = entry.owned ~= true and (entry.comingSoon ~= true or entry.opensPass == true)
	local isImage = button:IsA("ImageButton")

	Bind.props(scope, UiKit.child(button, "PriceLabel", "TextLabel"), { Text = priceText(entry) })
	Button.hydrate(scope, button, {
		OnActivated = function()
			onBuy(entry)
		end,
		Lit = if isImage then nil else buyable,
	})

	if isImage then
		Bind.props(scope, button, { ImageTransparency = if buyable then 0 else DIMMED })
	end
end

local function bindTab(scope: Scope, button: GuiButton, section: string, values: Values.Values, props: WindowProps)
	local lit = scope:Computed(function(use): boolean?
		local inView = use(values.InView)

		return if inView == nil then nil else inView == section
	end)

	Button.hydrate(scope, button, {
		OnActivated = function()
			props.OnTab(section)
		end,
		Lit = lit,
	})
	Bind.authored(scope, button, "Visible", scope:Computed(function(use): boolean?
		local sections = use(values.Sections)
		local group = if sections ~= nil then Values.group(sections, section) else nil

		return if sections == nil then nil else group ~= nil and group.entries ~= nil and #group.entries > 0
	end))
	Bind.authored(scope, UiKit.child(button, "TabSkin", "ImageLabel"), "Image", scope:Computed(function(use): string?
		local isLit = use(lit)
		local attribute = if isLit then "TabSelectedImage" else "TabImage"
		local image = if isLit == nil then nil else button:GetAttribute(attribute)

		return if type(image) == "string" then image else nil
	end))
end

-- Binds the Shop window: the sidebar's tabs, the balance, and ItemPopup, the open item on the
-- pedestal with its buy or equip button.
function FusionTemplate.Window(scope: Scope, window: GuiObject?, values: Values.Values, props: WindowProps): Nodes
	local sidebar = UiKit.authored(window, "Sidebar", "GuiObject")
	local popup = UiKit.authored(window, "ItemPopup", "GuiObject")
	local preview = UiKit.authored(popup, "Preview", "ViewportFrame")
	local detailIcon = UiKit.authored(popup, "DetailIcon", "GuiObject")
	local detailTag = UiKit.authored(popup, "DetailTag", "TextLabel")
	local glyph = UiKit.authored(popup, "DetailIcon.Glyph", "TextLabel")
	local buy = UiKit.authored(popup, "BuyButton", "GuiButton")
	local isImage = buy ~= nil and buy:IsA("ImageButton")
	local buttons = if sidebar ~= nil then sidebar:GetChildren() else {}
	local tabs: { Tab } = {}

	table.sort(buttons, function(a: Instance, b: Instance)
		return (if a:IsA("GuiObject") then a.LayoutOrder else 0) < (if b:IsA("GuiObject") then b.LayoutOrder else 0)
	end)

	for _, button in buttons do
		local section = button:GetAttribute("Section")

		if button:IsA("GuiButton") and type(section) == "string" then
			table.insert(tabs, { button = button, section = section })
			bindTab(scope, button, section, values, props)
		end
	end

	-- What the open popup shows: nil while it is closed, so the designer's sample stays until an item opens.
	local function detail(read: (entry: Entry?, action: Values.Action) -> any)
		return scope:Computed(function(use)
			return if use(values.SelectedId) == nil then nil else read(use(values.Selected), use(values.Action))
		end)
	end

	local look = detail(function(entry)
		return { glyph = if entry ~= nil then glyphFor(entry) else "", icon = if entry ~= nil then entry.icon else nil }
	end)
	local enabled = detail(function(_entry, action)
		return action.enabled
	end)

	Bind.text(scope, UiKit.authored(window, "Balance.CoinLabel", "TextLabel"), scope:Computed(function(use): string?
		local balance = use(values.Balance)

		return if balance ~= nil then tostring(balance) else nil
	end))
	Bind.props(scope, popup, {
		Visible = scope:Computed(function(use)
			return use(values.SelectedId) ~= nil
		end),
	})
	Bind.authored(scope, preview, "Visible", values.Previewing)
	Bind.authored(scope, detailIcon, "Visible", scope:Computed(function(use): boolean?
		local previewing = use(values.Previewing)

		return if previewing == nil then nil else not previewing
	end))
	scope:Observer(look):onBind(function()
		local current = Fusion.peek(look)

		if current ~= nil then
			UiKit.setIcon(glyph, current.glyph, current.icon)
		end
	end)
	Bind.text(scope, UiKit.authored(popup, "DetailName", "TextLabel"), detail(function(entry)
		return if entry ~= nil then tostring(entry.displayName or entry.id) else ""
	end))
	Bind.text(scope, detailTag, detail(function(entry)
		local category = if entry ~= nil then entry.category or (if entry.kind == "song" then "track" else nil) else nil
		local rarity = if entry ~= nil then rarityOf(entry) else nil
		local words = if category ~= nil then string.upper(CosmeticsCatalog.categoryName(category)) else ""

		return if rarity ~= nil then string.upper(rarity.displayName) .. " " .. words else words
	end))
	-- Without a rarity the tag keeps the designer's colour.
	Bind.authored(scope, detailTag, "TextColor3", detail(function(entry)
		local rarity = if entry ~= nil then rarityOf(entry) else nil

		return if rarity ~= nil then rarity.color else nil
	end))
	Bind.text(scope, UiKit.authored(popup, "DetailState", "TextLabel"), detail(function(entry)
		return if entry ~= nil then entry.stateText or "" else ""
	end))
	Bind.text(scope, UiKit.authored(popup, "BuyButton.BuyLabel", "TextLabel"), detail(function(_entry, action)
		return action.label
	end))
	Button.hydrate(scope, buy, { OnActivated = props.OnBuy, Lit = if isImage then nil else enabled })

	if isImage then
		Bind.authored(scope, buy, "ImageTransparency", scope:Computed(function(use): number?
			local current = use(enabled)

			return if current == nil then nil elseif current then 0 else DIMMED
		end))
	end

	Button.hydrate(scope, UiKit.authored(popup, "BackButton", "GuiButton"), { OnActivated = props.OnBack })
	Button.hydrate(scope, UiKit.authored(window, "CloseButton", "GuiButton"), { OnActivated = props.OnClose })
	Bind.props(scope, window, { [OnChange("Visible")] = props.OnShown })
	Bind.props(scope, UiKit.child(window, "Page", "ScrollingFrame"), {
		[OnChange("CanvasPosition")] = function()
			props.OnScrolled()
		end,
	})

	return {
		tabs = tabs,
		preview = preview,
		world = UiKit.authored(popup, "Preview.WorldModel", "WorldModel"),
		buyButton = buy,
	}
end

-- A section header: a TextLabel, or a frame holding a HeaderLabel.
function FusionTemplate.Header(scope: Scope, header: GuiObject, text: string)
	if header:IsA("TextLabel") then
		Bind.props(scope, header, { Text = text })
	else
		line(scope, header, "HeaderLabel", text)
	end
end

-- A wide banner: what the offer includes, the old price struck through, its ribbon and discount.
function FusionTemplate.Hero(scope: Scope, banner: GuiObject, entry: Entry, onBuy: (entry: Entry) -> ())
	-- Set Road lines carry their own step marks.
	local bullet = if entry.kind == "set_road" then "" else "+ "
	local lines = {}

	for _, included in entry.includes or {} do
		table.insert(lines, bullet .. string.upper(tostring(included)))
	end

	UiKit.setIcon(UiKit.child(banner, "Glyph", "TextLabel"), entry.glyph, entry.icon)
	line(scope, banner, "NameLabel", entry.displayName)
	line(scope, banner, "Includes", table.concat(lines, "\n"))
	line(scope, banner, "WasLabel", if entry.wasRobux ~= nil then ("<s>R$ %d</s>"):format(entry.wasRobux) else nil)
	badge(scope, banner, "Ribbon", if entry.oneTime == true then ONE_TIME_TEXT else entry.badge)
	badge(scope, banner, "Badge", discount(entry))
	buyButton(scope, banner, entry, onBuy)
end

-- A pass or bundle card.
function FusionTemplate.OfferCard(scope: Scope, card: GuiObject, entry: Entry, onBuy: (entry: Entry) -> ())
	local description = entry.description

	if description == nil and entry.includes ~= nil then
		description = table.concat(entry.includes, ", ")
	end

	local oneTime = if entry.oneTime == true then ONE_TIME_TEXT else nil

	UiKit.setIcon(UiKit.child(card, "Glyph", "TextLabel"), entry.glyph, entry.icon)
	line(scope, card, "NameLabel", entry.displayName)
	line(scope, card, "DescLabel", if description ~= nil then string.upper(description) else nil)
	badge(scope, card, "Badge", discount(entry) or entry.badge or oneTime)
	buyButton(scope, card, entry, onBuy)
end

-- A coin pack tile.
function FusionTemplate.Pack(scope: Scope, card: GuiObject, entry: Entry, onBuy: (entry: Entry) -> ())
	UiKit.setIcon(UiKit.child(card, "Glyph", "TextLabel"), entry.glyph, entry.icon)
	line(scope, card, "NameLabel", entry.displayName)
	line(scope, card, "AmountLabel", Format.commas(entry.coins or 0))
	line(scope, card, "BonusLabel", entry.bonus)
	badge(scope, card, "Badge", entry.badge)
	buyButton(scope, card, entry, onBuy)
end

-- An item card; tapping it opens the item in the popup.
function FusionTemplate.ItemCard(scope: Scope, card: GuiObject, entry: Entry, onPick: () -> ())
	local glyph = UiKit.child(card:FindFirstChild("Icon"), "Glyph", "TextLabel")
	local pill = UiKit.child(card, "PricePill", "GuiObject")
	local tag = UiKit.child(pill or card, "TagLabel", "TextLabel")
	local rarity = rarityOf(entry)
	local starred = if entry.rarity ~= nil then STARRED[entry.rarity] == true else false
	local tagText, tagColor = tagFor(entry)
	local buyable = Values.action(entry).enabled

	UiKit.setIcon(glyph, glyphFor(entry), entry.icon)
	Bind.props(scope, glyph, { TextTransparency = if entry.locked == true then LOCKED_GLYPH else 0 })
	Bind.props(scope, UiKit.child(card, "Star", "ImageLabel"), {
		Visible = rarity ~= nil and starred,
		ImageColor3 = if rarity ~= nil then rarity.color else Colors.White,
	})
	Bind.props(scope, UiKit.child(card, "NameLabel", "TextLabel"), { Text = tostring(entry.displayName or entry.id) })
	Button.bindLit(scope, pill, buyable)
	Bind.props(scope, tag, {
		Text = tagText,
		-- On a lit price button the text stays white; a greyed one keeps the state's colour.
		TextColor3 = if pill ~= nil and buyable then Colors.White else tagColor,
	})
	-- The authored gradient would tint every state the same.
	Bind.props(scope, if tag ~= nil then tag:FindFirstChildOfClass("UIGradient") else nil, { Enabled = false })
	Bind.props(scope, UiKit.child(card, "Check", "GuiObject"), { Visible = entry.owned == true })

	if card:IsA("GuiButton") then
		Button.hydrate(scope, card, { OnActivated = onPick })
	end
end

return FusionTemplate
