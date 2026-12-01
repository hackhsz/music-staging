--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local UGCCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("UGCCatalog"))
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local OnEvent = Fusion.OnEvent
local BUY_NOTE = "BOUGHT THROUGH ROBLOX - THE CREATOR GETS PAID"
local DIMMED = 0.45
local MY_ITEMS_TEXT = "MY ITEMS"
local BACK_TEXT = "BACK"

export type WindowProps = {
	OnTab: (index: number) -> (),
	OnAction: () -> (),
	OnAdd: () -> (),
	OnMyItems: () -> (),
	OnRelease: () -> (),
	OnClose: () -> (),
}

export type Nodes = {
	list: ScrollingFrame?,
	rowTemplate: GuiObject?,
	idBox: TextBox?,
}

type Scope = Fusion.Scope<typeof(Fusion)>

local FusionTemplate = {}

local function attribute(instance: Instance?, name: string): string?
	local value = if instance ~= nil then instance:GetAttribute(name) else nil

	return if type(value) == "string" then value else nil
end

-- Binds the UGC Market window: a tab per stall, the picked card's detail and its one action
-- button, and on your own stall the ManageBar (id box, ADD, MY ITEMS, LEAVE).
function FusionTemplate.Window(scope: Scope, window: GuiObject?, values: Values.Values, props: WindowProps): Nodes
	local tabsFrame = UiKit.authored(window, "Tabs", "GuiObject")
	local list = UiKit.authored(window, "Grid.List", "ScrollingFrame")
	local tabImage, pickedTabImage = attribute(tabsFrame, "TabImage"), attribute(tabsFrame, "PickedTabImage")
	local rendered = scope:Computed(function(use)
		return use(values.Stalls) ~= nil
	end)

	for index = 1, #UGCCatalog.Stalls do
		local button = UiKit.authored(tabsFrame, "Tab" .. index, "GuiButton")
		local stall = scope:Computed(function(use): Values.Stall?
			local stalls = use(values.Stalls)

			return if stalls ~= nil then stalls[index] else nil
		end)

		Button.hydrate(scope, button, {
			OnActivated = function()
				props.OnTab(index)
			end,
		})
		Bind.authored(scope, button, "Visible", scope:Computed(function(use)
			return if use(rendered) then use(stall) ~= nil else nil
		end))
		Bind.text(scope, UiKit.child(button, "TabLabel", "TextLabel"), scope:Computed(function(use)
			local current = use(stall)

			return if current ~= nil then string.upper(current.owner or current.name) else nil
		end))

		-- The market's tabs only swap art; they are never lit.
		if button ~= nil and button:IsA("ImageButton") then
			local image = scope:Computed(function(use)
				return if not use(rendered) then nil elseif use(values.Stall) == index then pickedTabImage else tabImage
			end)

			scope:Observer(image):onBind(function()
				local current = Fusion.peek(image)

				if current ~= nil then
					UiKit.setImage(button, current)
				end
			end)
		end
	end

	Bind.authored(scope, UiKit.authored(window, "StatusLabel", "TextLabel"), "Visible", scope:Computed(function(use)
		return if use(rendered) then not use(values.Open) else nil
	end))
	Bind.authored(scope, UiKit.authored(window, "ManageBar", "GuiObject"), "Visible", scope:Computed(function(use)
		local stall = use(values.Current)

		return if use(rendered) then use(values.Open) and stall ~= nil and stall.mine else nil
	end))

	local myItems = UiKit.authored(window, "ManageBar.MyItemsButton", "TextButton")

	Button.hydrate(scope, myItems, { OnActivated = props.OnMyItems })
	Bind.authored(scope, myItems, "Text", scope:Computed(function(use)
		return if use(rendered) then (if use(values.IsBrowsing) then BACK_TEXT else MY_ITEMS_TEXT) else nil
	end))

	local glyph = UiKit.authored(window, "DetailIcon.Glyph", "TextLabel")

	if glyph ~= nil then
		local look = scope:Computed(function(use)
			if not use(rendered) then
				return nil
			end

			local item, stall = use(values.Item), use(values.Current)

			return { glyph = if item ~= nil then item.glyph elseif stall ~= nil then "🏪" else "", icon = if item ~= nil then item.icon else nil }
		end)

		scope:Observer(look):onBind(function()
			local current = Fusion.peek(look)

			if current ~= nil then
				UiKit.setIcon(glyph, current.glyph, current.icon)
			end
		end)
	end

	local function detail(read: (item: Values.Item?, stall: Values.Stall?, browsing: boolean, use: Fusion.Use) -> any)
		return scope:Computed(function(use)
			return if use(rendered) then read(use(values.Item), use(values.Current), use(values.IsBrowsing), use) else nil
		end)
	end

	Bind.text(scope, UiKit.authored(window, "DetailName", "TextLabel"), detail(function(item, stall)
		return if item ~= nil
			then string.upper(item.name)
			elseif stall ~= nil and stall.owner == nil then "FREE STALL"
			else "EMPTY RACK"
	end))
	Bind.text(scope, UiKit.authored(window, "DetailTag", "TextLabel"), detail(function(_item, stall, browsing)
		return if stall == nil
			then ""
			elseif browsing then "YOUR ITEMS"
			elseif stall.mine then "YOUR STALL"
			elseif stall.owner ~= nil then "BY " .. string.upper(stall.owner)
			else ("LIST UP TO %d ITEMS YOU MADE"):format(UGCCatalog.MaxListings)
	end))
	Bind.text(scope, UiKit.authored(window, "DetailState", "TextLabel"), detail(function(item, stall, browsing, use)
		local notice = use(values.Notice)

		return if notice ~= nil
			then notice
			elseif browsing and item ~= nil and item.sellable == false then UGCCatalog.reasonText("wrong_sale_location")
			elseif browsing then "PICK AN ITEM TO PUT ON YOUR STALL"
			elseif item ~= nil and not item.forSale then UGCCatalog.reasonText("off_sale")
			elseif not use(values.Open) then "CREATOR STALLS OPEN SOON"
			elseif stall ~= nil and stall.owner == nil then "CLAIM IT TO SELL YOUR UGC HERE"
			else BUY_NOTE
	end))

	local buy = UiKit.authored(window, "BuyButton", "GuiButton")

	Button.hydrate(scope, buy, { OnActivated = props.OnAction })
	Bind.text(scope, UiKit.authored(window, "BuyButton.BuyLabel", "TextLabel"), detail(function(_item, _stall, _browsing, use)
		return use(values.Action).label
	end))

	if buy ~= nil and buy:IsA("ImageButton") then
		Bind.authored(scope, buy, "ImageTransparency", detail(function(_item, _stall, _browsing, use)
			return if use(values.Action).kind ~= nil then 0 else DIMMED
		end))
	end

	Button.hydrate(scope, UiKit.authored(window, "ManageBar.AddButton", "GuiButton"), { OnActivated = props.OnAdd })
	Button.hydrate(scope, UiKit.authored(window, "ManageBar.ReleaseButton", "GuiButton"), { OnActivated = props.OnRelease })
	Button.hydrate(scope, UiKit.authored(window, "CloseButton", "GuiButton"), { OnActivated = props.OnClose })

	return {
		list = list,
		rowTemplate = UiKit.authored(list, "RowTemplate", "GuiObject"),
		idBox = UiKit.authored(window, "ManageBar.IdBox", "TextBox"),
	}
end

-- One item's card on the rack.
function FusionTemplate.Card(scope: Scope, card: GuiButton, item: Values.Item, tag: string, onPick: () -> ())
	UiKit.setIcon(UiKit.child(card:FindFirstChild("Icon"), "Glyph", "TextLabel"), item.glyph, item.icon)
	Bind.props(scope, UiKit.child(card, "NameLabel", "TextLabel"), { Text = string.upper(item.name) })
	Bind.props(scope, UiKit.child(card, "TagLabel", "TextLabel"), { Text = tag })
	Bind.props(scope, UiKit.child(card, "Check", "GuiObject"), { Visible = false })
	scope:Hydrate(card)({ [OnEvent("Activated")] = onPick })
end

return FusionTemplate
