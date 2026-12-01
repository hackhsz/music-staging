--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local MenuAmbience = require(Client.Interface.Utils.MenuAmbience)
local UiKit = require(Client.Interface.Utils.UiKit)

local Attribute = Fusion.Attribute
local Children = Fusion.Children

local BACKGROUND_NAME = "Background"
local PHONE_SUFFIX = "Phone"
local PHONE_SIZE = "PhoneSize"
local PHONE_ASPECT = "PhoneAspect"
-- A window with this attribute set gets drifting notes behind its content.
local AMBIENCE = "Ambience"
-- A window with this attribute set stands alone: the rail hides while it is open.
local STANDALONE = "Standalone"
local WINDOW_NAMES: { [string]: string } = {
	loadout = "Loadout",
	shop = "Shop",
	settings = "Settings",
	quests = "Quests",
	islands = "Islands",
	market = "Market",
	rewards = "Rewards",
	community = "Community",
	wardrobe = "Wardrobe",
	stagePass = "Pass",
	home = "Week",
}
local NAV_NAMES: { [string]: string } = {
	home = "HomeButton",
	song = "SongButton",
	loadout = "LoadoutButton",
	shop = "ShopButton",
	wardrobe = "WardrobeButton",
	quests = "QuestsButton",
	islands = "IslandsButton",
	settings = "SettingsButton",
}

type Scope = Fusion.Scope<typeof(Fusion)>

export type Props = {
	-- A group tab was pressed.
	OnOpen: (key: string) -> (),
}

export type Nodes = {
	root: GuiObject?,
	backdrop: GuiObject?,
	-- The holder's Pop scale, which the open and close motion tweens.
	scale: UIScale?,
	-- Each window by key: on a phone its "<Name>Phone" variant, when it has one.
	windows: { [string]: GuiObject },
	nav: { [string]: GuiButton },
	-- The windows that come alive when opened (their Ambience attribute).
	ambient: { [GuiObject]: boolean },
}

local function windowOf(windows: { [string]: GuiObject }, key: string?): GuiObject?
	return if key ~= nil then windows[key] else nil
end

-- A rail button glows while its window is open; under the pointer it only grows. A sprite name glows
-- only atlas art: on a whole-image button it would stretch an atlas cut of a different shape over it.
local function bindNav(scope: Scope, button: GuiButton, lit: Fusion.Computed<boolean>)
	Bind.props(scope, button, { [Attribute("Lit")] = lit })

	if not button:IsA("ImageButton") then
		return
	end

	local rest = UiKit.imageState(button)
	local glow = button:GetAttribute("HoverImage")

	Button.bindHover(button)

	if type(glow) ~= "string" or (rest.size == Vector2.zero and not glow:match("^rbxassetid://")) then
		return
	end

	button:SetAttribute("RestImage", rest.image)
	scope:Observer(lit):onBind(function()
		UiKit.setImage(button, if Fusion.peek(lit) then glow else rest)
	end)
end

-- The open window's group tabs, in a strip moved into that window so they ride its open motion.
local function bindGroupTabs(
	scope: Scope,
	strip: GuiObject?,
	windows: { [string]: GuiObject },
	values: Values.Values,
	props: Props
)
	local template = UiKit.child(strip, "TabTemplate", "GuiObject")

	if strip == nil or template == nil then
		return
	end

	local host = scope:Computed(function(use): GuiObject?
		return if use(values.Group) ~= nil then windowOf(windows, use(values.Open)) else nil
	end)
	local entries = scope:Computed(function(use): Values.Group
		return use(values.Group) or {}
	end)

	Bind.props(scope, template, { Visible = false })
	scope:Observer(host):onBind(function()
		local window = Fusion.peek(host)

		if window ~= nil then
			strip.Parent = window
		end
	end)
	Bind.props(scope, strip, {
		Visible = scope:Computed(function(use)
			return use(host) ~= nil
		end),
		[Children] = scope:ForPairs(entries, function(_use, tabScope: Scope, order: number, entry)
			local tab = template:Clone()

			Bind.props(tabScope, tab, { Name = "Tab" .. order, LayoutOrder = order, Visible = true })
			Bind.props(tabScope, UiKit.child(tab, "Label", "TextLabel"), { Text = entry.label })
			Button.bindLit(tabScope, tab, tabScope:Computed(function(use)
				return use(values.Open) == entry.key
			end))

			if tab:IsA("GuiButton") then
				Button.hydrate(tabScope, tab, {
					OnActivated = function()
						props.OnOpen(entry.key)
					end,
				})
			end

			return order, tab
		end),
	})
end

-- Anything with a PhoneSize or PhoneAspect takes that size or aspect while the phone layout applies.
local function bindPhoneLayout(scope: Scope, root: Instance, phone: Fusion.Value<boolean>)
	for _, gui in root:GetDescendants() do
		if not gui:IsA("GuiObject") then
			continue
		end

		local size = gui:GetAttribute(PHONE_SIZE)
		local aspect = gui:GetAttribute(PHONE_ASPECT)
		local constraint = gui:FindFirstChildOfClass("UIAspectRatioConstraint")

		if typeof(size) == "UDim2" then
			local desktop = gui.Size

			Bind.props(scope, gui, {
				Size = scope:Computed(function(use)
					return if use(phone) then size else desktop
				end),
			})
		end

		if type(aspect) == "number" and constraint ~= nil then
			local desktop = constraint.AspectRatio

			Bind.props(scope, constraint, {
				AspectRatio = scope:Computed(function(use)
					return if use(phone) then aspect else desktop
				end),
			})
		end
	end
end

-- Binds the Menu layer: one window at a time beside the designer's rail, over a dimmed backdrop, the
-- rail button of the open window lit, and the tab strip of a window that shares its dock button.
local function FusionTemplate(scope: Scope, gui: ScreenGui?, values: Values.Values, props: Props): Nodes
	local root = UiKit.authored(gui, "Root", "GuiObject")
	local holder = UiKit.authored(root, "Holder", "GuiObject")
	local buttons = UiKit.authored(holder, "Rail.Buttons", "GuiObject")
	local phone = Fusion.peek(values.Phone)
	local nodes: Nodes = {
		root = root,
		backdrop = UiKit.authored(root, "Backdrop", "GuiObject"),
		scale = if holder ~= nil then UiKit.scaleOf(holder, "Pop") else nil,
		windows = {},
		nav = {},
		ambient = {},
	}

	for key, name in WINDOW_NAMES do
		local desktop = UiKit.authored(holder, name, "GuiObject")
		local phoneWindow = UiKit.child(holder, name .. PHONE_SUFFIX, "GuiObject")
		local window = if phone and phoneWindow ~= nil then phoneWindow else desktop

		-- The variant not in use stays hidden.
		for _, variant in { desktop, phoneWindow } do
			Bind.props(scope, variant, {
				Visible = scope:Computed(function(use)
					return variant == window and use(values.Shown) == key
				end),
			})
		end

		if window == nil then
			continue
		end

		nodes.windows[key] = window

		if window:GetAttribute(AMBIENCE) == true then
			local background = UiKit.child(window, BACKGROUND_NAME, "GuiObject")

			nodes.ambient[window] = true

			if background ~= nil then
				MenuAmbience.attach(background)
			end
		end
	end

	for key, name in NAV_NAMES do
		local button = UiKit.authored(buttons, name, "GuiButton")

		if button ~= nil then
			nodes.nav[key] = button
			bindNav(scope, button, scope:Computed(function(use)
				return Values.lights(use(values.Open), key)
			end))
		end
	end

	Bind.props(scope, root, {
		Visible = scope:Computed(function(use)
			return use(values.Shown) ~= nil
		end),
	})
	Bind.authored(scope, UiKit.authored(holder, "Rail", "GuiObject"), "Visible", scope:Computed(function(use): boolean?
		local window = windowOf(nodes.windows, use(values.Shown))

		return if window ~= nil then window:GetAttribute(STANDALONE) ~= true else nil
	end))
	bindGroupTabs(scope, UiKit.authored(holder, "GroupTabs", "GuiObject"), nodes.windows, values, props)

	if root ~= nil then
		bindPhoneLayout(scope, root, values.Phone)
	end

	return nodes
end

return FusionTemplate
