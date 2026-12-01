--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local CosmeticsCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("CosmeticsCatalog"))
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local Colors = UiKit.Colors
local OnChange = Fusion.OnChange
local OnEvent = Fusion.OnEvent
local DIMMED = 0.45
local EMPTY_NAME = "NOTHING HERE YET"
local EMPTY_STATE = "GET ITEMS IN THE SHOP OR FROM QUESTS"

export type WindowProps = {
	OnTab: (index: number) -> (),
	OnEquip: () -> (),
	OnClose: () -> (),
	OnShown: (shown: boolean) -> (),
}

export type Nodes = {
	list: ScrollingFrame?,
	rowTemplate: GuiObject?,
	preview: ViewportFrame?,
	world: WorldModel?,
}

type Scope = Fusion.Scope<typeof(Fusion)>

local FusionTemplate = {}

local function attribute(instance: Instance?, name: string): string?
	local value = if instance ~= nil then instance:GetAttribute(name) else nil

	return if type(value) == "string" then value else nil
end

local function fromItem(scope: Scope, values: Values.Values, read: (Values.Item?) -> any)
	return scope:Computed(function(use)
		return read(use(values.Item))
	end)
end

-- Binds the Wardrobe window: a tab per kind of item, and the picked item's detail with
-- EQUIP or UNEQUIP (SHOP when the tab is empty).
function FusionTemplate.Window(scope: Scope, window: GuiObject?, values: Values.Values, props: WindowProps): Nodes
	local tabsFrame = UiKit.authored(window, "Tabs", "GuiObject")
	local page = UiKit.authored(window, "Page", "GuiObject")
	local list = UiKit.authored(page, "Grid.List", "ScrollingFrame")
	local preview = UiKit.authored(page, "Preview", "ViewportFrame")
	local detailIcon = UiKit.authored(page, "DetailIcon", "GuiObject")
	local detailGlyph = UiKit.authored(page, "DetailIcon.Glyph", "TextLabel")
	local detailTag = UiKit.authored(page, "DetailTag", "TextLabel")
	local equip = UiKit.authored(page, "EquipButton", "GuiButton")
	local art = { lit = attribute(tabsFrame, "PickedTabImage"), resting = attribute(tabsFrame, "TabImage") }

	for index, info in CosmeticsCatalog.WardrobeTabs do
		local button = UiKit.authored(tabsFrame, "Tab" .. index, "GuiButton")

		Bind.props(scope, UiKit.child(button, "TabLabel", "TextLabel"), { Text = string.upper(info.name) })
		Button.hydrate(scope, button, {
			OnActivated = function()
				props.OnTab(index)
			end,
			Lit = scope:Computed(function(use)
				return use(values.Tab) == index
			end),
			Art = art,
		})
	end

	Bind.authored(scope, preview, "Visible", values.Previewing)
	Bind.authored(scope, detailIcon, "Visible", scope:Computed(function(use)
		local previewing = use(values.Previewing)

		return if previewing == nil then nil else not previewing
	end))

	local item = fromItem(scope, values, function(current)
		return current
	end)

	if detailGlyph ~= nil then
		scope:Observer(item):onBind(function()
			local current = Fusion.peek(item)

			UiKit.setIcon(detailGlyph, if current ~= nil then current.glyph else "🛍️", if current ~= nil then current.icon else nil)
		end)
	end

	Bind.props(scope, UiKit.authored(page, "DetailName", "TextLabel"), {
		Text = fromItem(scope, values, function(current)
			return if current ~= nil then current.displayName else EMPTY_NAME
		end),
	})
	Bind.props(scope, detailTag, {
		Text = fromItem(scope, values, function(current)
			local rarity = if current ~= nil and current.rarity ~= nil then CosmeticsCatalog.Rarities[current.rarity] else nil
			local kind = if current ~= nil then string.upper(CosmeticsCatalog.categoryName(current.category)) else ""

			return if rarity ~= nil then string.upper(rarity.displayName) .. " " .. kind else kind
		end),
		TextColor3 = fromItem(scope, values, function(current)
			local rarity = if current ~= nil and current.rarity ~= nil then CosmeticsCatalog.Rarities[current.rarity] else nil

			return if rarity ~= nil then rarity.color else Colors.Pink
		end),
	})
	Bind.props(scope, UiKit.authored(page, "DetailState", "TextLabel"), {
		Text = fromItem(scope, values, function(current)
			return if current == nil then EMPTY_STATE elseif current.equipped then "WEARING IT" else "TRY IT ON, THEN EQUIP"
		end),
	})
	Bind.props(scope, UiKit.authored(page, "EquipButton.EquipLabel", "TextLabel"), {
		Text = fromItem(scope, values, function(current)
			return if current == nil then "SHOP" elseif current.equipped then "UNEQUIP" else "EQUIP"
		end),
	})

	if equip ~= nil and equip:IsA("ImageButton") then
		Button.hydrate(scope, equip, { OnActivated = props.OnEquip })
		scope:Hydrate(equip)({
			ImageTransparency = scope:Computed(function(use)
				return if use(values.Item) == nil and not use(values.ShopBound) then DIMMED else 0
			end),
		})
	else
		Button.hydrate(scope, equip, {
			OnActivated = props.OnEquip,
			Lit = fromItem(scope, values, function(current)
				return current == nil or not current.equipped
			end),
		})
	end

	Button.hydrate(scope, UiKit.authored(window, "CloseButton", "GuiButton"), { OnActivated = props.OnClose })
	Bind.props(scope, window, {
		[OnChange("Visible")] = props.OnShown,
	})

	return {
		list = list,
		rowTemplate = UiKit.authored(list, "RowTemplate", "GuiObject"),
		preview = preview,
		world = UiKit.authored(page, "Preview.WorldModel", "WorldModel"),
	}
end

-- One owned item's card in the grid.
function FusionTemplate.Card(scope: Scope, card: GuiButton, item: Values.Item, onPick: () -> ())
	local tag = UiKit.child(card, "TagLabel", "TextLabel")
	local star = UiKit.child(card, "Star", "ImageLabel")
	local rarity = if item.rarity ~= nil then CosmeticsCatalog.Rarities[item.rarity] else nil

	UiKit.setIcon(UiKit.child(card:FindFirstChild("Icon"), "Glyph", "TextLabel"), item.glyph, item.icon)
	Bind.props(scope, UiKit.child(card, "NameLabel", "TextLabel"), { Text = item.displayName })
	Bind.props(scope, tag, {
		Text = if item.equipped then "EQUIPPED" elseif rarity ~= nil then string.upper(rarity.displayName) else "",
		TextColor3 = if item.equipped then Colors.Green elseif rarity ~= nil then rarity.color else Colors.White,
	})
	Bind.props(scope, if tag ~= nil then tag:FindFirstChildOfClass("UIGradient") else nil, { Enabled = false })
	Bind.props(scope, UiKit.child(card, "Check", "GuiObject"), { Visible = item.equipped })
	Bind.props(scope, star, {
		Visible = item.rarity == "epic" or item.rarity == "legendary",
		ImageColor3 = if rarity ~= nil then rarity.color else Colors.White,
	})
	scope:Hydrate(card)({ [OnEvent("Activated")] = onPick })
end

return FusionTemplate
