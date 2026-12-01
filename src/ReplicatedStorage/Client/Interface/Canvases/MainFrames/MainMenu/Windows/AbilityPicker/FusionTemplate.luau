--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local AbilityCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("AbilityCatalog"))
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local OnEvent = Fusion.OnEvent
local CARDS_PER_ROW = 4
local EQUIPPED_COLOR = Color3.fromRGB(106, 255, 128)
local CHARGE_COLOR = Color3.fromRGB(255, 255, 255)
-- The tabs in order: everything, then one per ability group.
local TAB_GROUPS = { "all", "defence", "score", "crowd", "assist" }

export type WindowProps = {
	OnSlot: (index: number) -> (),
	OnGroup: (group: string) -> (),
	OnReset: () -> (),
	OnClose: () -> (),
	OnListResized: () -> (),
}

export type Nodes = {
	list: ScrollingFrame?,
	rowTemplate: GuiObject?,
	slots: { [number]: GuiButton },
}

type Scope = Fusion.Scope<typeof(Fusion)>

local FusionTemplate = {}

local function attribute(instance: Instance?, name: string): string?
	local value = if instance ~= nil then instance:GetAttribute(name) else nil

	return if type(value) == "string" then value else nil
end

-- The card art's gradient carries the ability's group colour.
local function tinted(color: Color3): ColorSequence
	return ColorSequence.new(color, Color3.new(1, 1, 1))
end

local function bindIcon(scope: Scope, glyph: TextLabel?, ability: Fusion.Computed<any>, empty: string?)
	if glyph == nil then
		return
	end

	scope:Observer(ability):onBind(function()
		local current = Fusion.peek(ability)

		if current ~= nil then
			UiKit.setIcon(glyph, current.glyph, current.icon)
		elseif empty ~= nil then
			UiKit.setIcon(glyph, empty, nil)
		end
	end)
end

local function bindSlot(scope: Scope, button: GuiButton, index: number, values: Values.Values, art: { lit: string?, resting: string? })
	local ability = scope:Computed(function(use)
		local id = use(values.Loadout)[index]

		return if id ~= nil then AbilityCatalog.get(id) else nil
	end)
	local picked = scope:Computed(function(use)
		return use(values.Selected) == index
	end)
	local glyph = UiKit.child(button:FindFirstChild("Icon"), "Glyph", "TextLabel")
	local gradient = button:FindFirstChildOfClass("UIGradient")

	if button:IsA("ImageButton") then
		local image = scope:Computed(function(use)
			return if use(picked) then art.lit else art.resting
		end)

		scope:Observer(image):onBind(function()
			local current = Fusion.peek(image)

			if current ~= nil then
				UiKit.setImage(button, current)
			end
		end)
	end

	-- The slot art's tint, in the ability's group colour, is the resting look; the picked
	-- slot drops it.
	Bind.props(scope, gradient, {
		Enabled = scope:Computed(function(use)
			return not use(picked)
		end),
	})
	Bind.authored(scope, gradient, "Color", scope:Computed(function(use)
		local current = use(ability)

		return if current ~= nil then tinted(current.color) else nil
	end))
	bindIcon(scope, glyph, ability, "")
	Bind.props(scope, glyph, {
		TextColor3 = scope:Computed(function(use)
			local current = use(ability)

			return if current ~= nil then current.color else CHARGE_COLOR
		end),
	})
	Bind.props(scope, UiKit.child(button, "NameLabel", "TextLabel"), {
		Text = scope:Computed(function(use)
			local current = use(ability)

			return if current ~= nil then string.upper(current.name) else "EMPTY"
		end),
	})
	Bind.props(scope, UiKit.child(button, "BlurbLabel", "TextLabel"), {
		Text = scope:Computed(function(use)
			local current = use(ability)

			return if current ~= nil then ("%d CHARGE"):format(current.cost) else ""
		end),
	})
end

-- Binds the loadout window: the slots along the top, the group tabs, the count and the
-- detail side. The grid's rows are built by Rows.
function FusionTemplate.Window(scope: Scope, window: GuiObject?, values: Values.Values, props: WindowProps): Nodes
	local slotsFrame = UiKit.authored(window, "Slots", "GuiObject")
	local list = UiKit.authored(window, "Grid.List", "ScrollingFrame")
	local tabsFrame = UiKit.authored(list, "Tabs", "GuiObject")
	local rowTemplate = UiKit.authored(list, "RowTemplate", "GuiObject")
	local detailGlyph = UiKit.authored(UiKit.authored(window, "DetailIcon", "GuiObject"), "Glyph", "TextLabel")
	local slotArt = { lit = attribute(slotsFrame, "PickedImage"), resting = attribute(slotsFrame, "SlotImage") }
	local tabArt = { lit = attribute(tabsFrame, "PickedTabImage"), resting = attribute(tabsFrame, "TabImage") }
	local slots: { [number]: GuiButton } = {}

	Bind.props(scope, rowTemplate, { Visible = false })

	for index = 1, AbilityCatalog.Slots do
		local button = UiKit.authored(slotsFrame, "Slot" .. index, "GuiButton")

		if button ~= nil then
			slots[index] = button
			bindSlot(scope, button, index, values, slotArt)
			Button.hydrate(scope, button, {
				OnActivated = function()
					props.OnSlot(index)
				end,
			})
		end
	end

	for index, group in TAB_GROUPS do
		local button = UiKit.authored(tabsFrame, "Tab" .. index, "GuiButton")

		for _, info in AbilityCatalog.Groups do
			if info.id == group then
				Bind.props(scope, UiKit.child(button, "TabLabel", "TextLabel"), { TextColor3 = info.color })
			end
		end

		Button.hydrate(scope, button, {
			OnActivated = function()
				props.OnGroup(group)
			end,
			Lit = scope:Computed(function(use)
				return use(values.Group) == group
			end),
			Art = tabArt,
		})
	end

	local described = scope:Computed(function(use)
		local id = use(values.Described)

		return if id ~= nil then AbilityCatalog.get(id) else nil
	end)

	local function detail(read: (ability: any, use: Fusion.Use) -> any)
		return scope:Computed(function(use)
			local ability = use(described)

			return if ability ~= nil then read(ability, use) else nil
		end)
	end

	bindIcon(scope, detailGlyph, described)
	Bind.authored(scope, detailGlyph, "TextColor3", detail(function(ability)
		return ability.color
	end))
	Bind.text(scope, UiKit.authored(window, "DetailName", "TextLabel"), detail(function(ability)
		return string.upper(ability.name)
	end))
	Bind.text(scope, UiKit.authored(window, "DetailBlurb", "TextLabel"), detail(function(ability)
		return ability.blurb
	end))
	Bind.text(scope, UiKit.authored(window, "DetailCost", "TextLabel"), detail(function(ability)
		return ("%d CHARGE  /  %dS COOLDOWN"):format(ability.cost, ability.cooldownSeconds)
	end))

	local detailGroup = UiKit.authored(window, "DetailGroup", "TextLabel")

	Bind.text(scope, detailGroup, detail(function(ability, use)
		local slot = table.find(use(values.Loadout), ability.id)
		local groupId = AbilityCatalog.groupOf(ability)
		local groupName = ""

		for _, group in AbilityCatalog.Groups do
			if group.id == groupId then
				groupName = string.upper(group.name)
			end
		end

		return if slot ~= nil then ("%s  /  IN SLOT %d"):format(groupName, slot) else groupName
	end))
	Bind.authored(scope, detailGroup, "TextColor3", detail(function(ability)
		return ability.color
	end))
	Bind.props(scope, UiKit.authored(window, "Equipped.CountPanel.CountLabel", "TextLabel"), {
		Text = scope:Computed(function(use)
			return ("%d/%d"):format(#use(values.Loadout), AbilityCatalog.Slots)
		end),
	})
	Bind.props(scope, UiKit.authored(window, "Header.HeaderSub", "TextLabel"), {
		Text = scope:Computed(function(use)
			return ("PICK AN ABILITY FOR SLOT %d"):format(use(values.Selected))
		end),
	})

	for _, path in { "ReadyButton", "CloseButton" } do
		Button.hydrate(scope, UiKit.authored(window, path, "GuiButton"), { OnActivated = props.OnClose })
	end

	Button.hydrate(scope, UiKit.authored(window, "Equipped.ResetButton", "GuiButton"), { OnActivated = props.OnReset })
	Bind.props(scope, list, { [Fusion.OnChange("AbsoluteSize")] = props.OnListResized })

	return { list = list, rowTemplate = rowTemplate, slots = slots }
end

local function card(scope: Scope, button: GuiButton, ability: any, values: Values.Values, onHover: () -> (), onPick: () -> ())
	local glyph = UiKit.child(button:FindFirstChild("Icon"), "Glyph", "TextLabel")
	local state = UiKit.child(button, "StateLabel", "TextLabel")
	local slot = scope:Computed(function(use)
		return table.find(use(values.Loadout), ability.id)
	end)

	UiKit.setIcon(glyph, ability.glyph, ability.icon)
	Bind.props(scope, glyph, { TextColor3 = ability.color })
	Bind.props(scope, UiKit.child(button, "NameLabel", "TextLabel"), { Text = string.upper(ability.name) })
	Bind.props(scope, button:FindFirstChildOfClass("UIGradient"), { Color = tinted(ability.color) })
	Bind.props(scope, state, {
		Text = scope:Computed(function(use)
			local index = use(slot)

			return if index ~= nil then ("SLOT %d"):format(index) else ("%d CHARGE"):format(ability.cost)
		end),
		TextColor3 = scope:Computed(function(use)
			return if use(slot) ~= nil then EQUIPPED_COLOR else CHARGE_COLOR
		end),
	})
	Bind.props(scope, UiKit.child(button, "Check", "GuiObject"), {
		Visible = scope:Computed(function(use)
			return use(slot) ~= nil
		end),
	})
	Button.bindHover(button, function(active: boolean)
		if active then
			onHover()
		end
	end)
	scope:Hydrate(button)({ [OnEvent("Activated")] = onPick })
end

-- One row per four abilities, cloned from the authored RowTemplate into scope.
function FusionTemplate.Rows(scope: Scope, nodes: Nodes, abilities: { any }, values: Values.Values, onHover: (id: string) -> (), onPick: (id: string) -> ())
	local list, template = nodes.list, nodes.rowTemplate

	if list == nil or template == nil then
		return
	end

	for rowIndex = 1, math.ceil(#abilities / CARDS_PER_ROW) do
		local row = scope:Hydrate(template:Clone())({
			Name = "Row" .. rowIndex,
			LayoutOrder = rowIndex,
			Visible = true,
		}) :: GuiObject

		for column = 1, CARDS_PER_ROW do
			local button = row:FindFirstChild("Card" .. column)
			local ability = abilities[(rowIndex - 1) * CARDS_PER_ROW + column]

			if button == nil or not button:IsA("GuiButton") then
				continue
			end

			button.Visible = ability ~= nil

			if ability ~= nil then
				card(scope, button, ability, values, function()
					onHover(ability.id)
				end, function()
					onPick(ability.id)
				end)
			end
		end

		row.Parent = list
	end
end

return FusionTemplate
