--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local OnEvent = Fusion.OnEvent
local MAX_TABS = 2
local MAX_PLACES = 8
local MAX_CHIPS = 3
local HERE_TEXT = "YOU ARE HERE"
-- The list sits beside the map, or takes the map's room in an area that has no map. The
-- authored List names both placements in these attributes.
local BESIDE_MAP = { position = "MapPosition", size = "MapSize" }
local NO_MAP = { position = "WidePosition", size = "WideSize" }
-- A lit row or pin can need different text; the authored instance says which in these.
local LIT_TEXT = "LitText"
local REST_TEXT = "RestText"

export type Props = {
	OnArea: (index: number) -> (),
	OnPick: (index: number) -> (),
	OnTravel: () -> (),
	OnClose: () -> (),
}

type Scope = Fusion.Scope<typeof(Fusion)>

-- Lights a tab, row or pin while lit is true, and recolours its words when the designer
-- gave it colours for each look.
local function bindLit(scope: Scope, part: GuiObject?, lit: Fusion.Computed<boolean?>)
	if part == nil then
		return
	end

	scope:Observer(lit):onBind(function()
		local isLit = Fusion.peek(lit)

		if isLit == nil then
			return
		end

		Button.setLit(part, isLit)

		local color = part:GetAttribute(if isLit then LIT_TEXT else REST_TEXT)

		if typeof(color) ~= "Color3" then
			return
		end

		for _, child in part:GetChildren() do
			if child:IsA("TextLabel") then
				child.TextColor3 = color
			end
		end
	end)
end

local function pressable(scope: Scope, part: GuiObject?, onActivated: () -> ())
	if part ~= nil and part:IsA("GuiButton") then
		Button.hydrate(scope, part, { OnActivated = onActivated })
	end
end

-- Binds the Travel window: a tab per area, the area's map with a numbered pin per place,
-- the places as a numbered list, and the picked one in the detail panel with TRAVEL.
return function(scope: Scope, window: GuiObject?, values: Values.Values, props: Props)
	local tabsFrame = UiKit.authored(window, "Tabs", "GuiObject")
	local map = UiKit.authored(window, "Map", "GuiObject")
	local list = UiKit.authored(window, "List", "GuiObject")

	local function shownAt(index: number)
		return scope:Computed(function(use): Values.Island?
			local shown = use(values.Shown)

			return if shown ~= nil then shown[index] else nil
		end)
	end

	local function rendered(read: (shown: { Values.Island }) -> any)
		return scope:Computed(function(use)
			local shown = use(values.Shown)

			return if shown ~= nil then read(shown) else nil
		end)
	end

	for index = 1, MAX_TABS do
		local button = UiKit.authored(tabsFrame, "Tab" .. index, "GuiButton")
		local area = scope:Computed(function(use): Values.Area?
			local areas = use(values.Areas)

			return if areas ~= nil then areas[index] else nil
		end)

		pressable(scope, button, function()
			props.OnArea(index)
		end)
		Bind.authored(scope, button, "Visible", scope:Computed(function(use)
			return if use(values.Areas) == nil then nil else use(area) ~= nil
		end))
		Bind.text(scope, UiKit.child(button, "TabLabel", "TextLabel"), scope:Computed(function(use)
			local current = use(area)

			return if current ~= nil then string.upper(current.name) else nil
		end))
		bindLit(scope, button, scope:Computed(function(use)
			return if use(values.Areas) == nil then nil else use(values.Area) == index
		end))
	end

	Bind.authored(scope, map, "Visible", values.HasMap)
	Bind.authored(scope, UiKit.authored(map, "Art", "ImageLabel"), "Image", scope:Computed(function(use)
		if use(values.Areas) == nil then
			return nil
		end

		local area = use(values.Current)

		return if area ~= nil then area.map or "" else ""
	end))

	if list ~= nil then
		local position, size = list.Position, list.Size

		local function placement(read: (names: { position: string, size: string }) -> any)
			return scope:Computed(function(use)
				local hasMap = use(values.HasMap)

				return if hasMap == nil then nil else read(if hasMap then BESIDE_MAP else NO_MAP)
			end)
		end

		Bind.authored(scope, list, "Position", placement(function(names)
			local value = list:GetAttribute(names.position)

			return if typeof(value) == "UDim2" then value else position
		end))
		Bind.authored(scope, list, "Size", placement(function(names)
			local value = list:GetAttribute(names.size)

			return if typeof(value) == "UDim2" then value else size
		end))
	end

	for index = 1, MAX_PLACES do
		local island = shownAt(index)
		local row = UiKit.authored(window, "List.Place" .. index, "GuiObject")
		local pin = UiKit.authored(map, "Pin" .. index, "GuiObject")
		local picked = scope:Computed(function(use)
			return if use(values.Shown) == nil then nil else use(values.Picked) == index
		end)

		local function fromIsland(read: (Values.Island) -> any)
			return scope:Computed(function(use)
				local current = use(island)

				return if current ~= nil then read(current) else nil
			end)
		end

		Bind.authored(scope, row, "Visible", rendered(function(shown)
			return shown[index] ~= nil
		end))
		Bind.authored(scope, UiKit.authored(row, "Thumb", "ImageLabel"), "Image", fromIsland(function(current)
			return current.scene or ""
		end))
		Bind.text(scope, UiKit.authored(row, "NameLabel", "TextLabel"), fromIsland(function(current)
			return ("%d. %s"):format(index, string.upper(current.name))
		end))
		Bind.text(scope, UiKit.authored(row, "TagLabel", "TextLabel"), fromIsland(function(current)
			return current.tag
		end))
		Bind.authored(scope, UiKit.authored(row, "HereChip", "GuiObject"), "Visible", fromIsland(function(current)
			return current.here
		end))
		Bind.authored(scope, pin, "Visible", rendered(function(shown)
			return shown[index] ~= nil and shown[index].pin ~= nil
		end))
		Bind.authored(scope, pin, "Position", fromIsland(function(current)
			return if current.pin ~= nil then UDim2.fromScale(current.pin.X, current.pin.Y) else nil
		end))
		Bind.text(scope, UiKit.authored(pin, "NumberLabel", "TextLabel"), fromIsland(function()
			return tostring(index)
		end))

		for _, part in { row, pin } do
			bindLit(scope, part, picked)
			pressable(scope, part, function()
				props.OnPick(index)
			end)
		end
	end

	local hereTag = UiKit.authored(map, "HereTag", "GuiObject")
	local herePin = rendered(function(shown)
		for _, island in shown do
			if island.here and island.pin ~= nil then
				return island.pin
			end
		end

		return false
	end)

	Bind.authored(scope, hereTag, "Visible", scope:Computed(function(use)
		local pin = use(herePin)

		return if pin == nil then nil else pin ~= false
	end))
	Bind.authored(scope, hereTag, "Position", scope:Computed(function(use)
		local pin = use(herePin)

		return if typeof(pin) == "Vector2" then UDim2.fromScale(pin.X, pin.Y) else nil
	end))

	local function fromPicked(read: (Values.Island?) -> any)
		return scope:Computed(function(use)
			return if use(values.Shown) == nil then nil else read(use(values.Island))
		end)
	end

	Bind.authored(scope, UiKit.authored(window, "DetailScene", "ImageLabel"), "Image", fromPicked(function(island)
		return if island ~= nil then island.scene or "" else ""
	end))
	Bind.text(scope, UiKit.authored(window, "DetailName", "TextLabel"), fromPicked(function(island)
		return if island ~= nil then string.upper(island.name) else ""
	end))
	Bind.text(scope, UiKit.authored(window, "DetailState", "TextLabel"), fromPicked(function(island)
		return if island ~= nil then island.blurb else ""
	end))

	for index = 1, MAX_CHIPS do
		local chip = UiKit.authored(window, "What.Chip" .. index, "GuiObject")
		local text = fromPicked(function(island)
			return if island ~= nil then island.what[index] or false else false
		end)

		Bind.authored(scope, chip, "Visible", scope:Computed(function(use)
			local current = use(text)

			return if current == nil then nil else current ~= false
		end))
		Bind.text(scope, UiKit.authored(chip, "Label", "TextLabel"), scope:Computed(function(use)
			local current = use(text)

			return if current == nil then nil elseif current == false then "" else string.upper(current)
		end))
	end

	local travel = UiKit.authored(window, "TravelButton", "GuiButton")
	local canTravel = fromPicked(function(island)
		return island ~= nil and not island.here
	end)

	pressable(scope, travel, props.OnTravel)
	bindLit(scope, travel, canTravel)
	Bind.text(scope, UiKit.authored(window, "TravelButton.TravelLabel", "TextLabel"), scope:Computed(function(use)
		local can = use(canTravel)

		return if can == nil then nil elseif can then "TRAVEL" else HERE_TEXT
	end))
	pressable(scope, UiKit.authored(window, "CloseButton", "GuiButton"), props.OnClose)
end
