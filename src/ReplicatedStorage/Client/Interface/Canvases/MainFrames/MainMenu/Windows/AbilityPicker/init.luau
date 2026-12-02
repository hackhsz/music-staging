--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local AbilityCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("AbilityCatalog"))
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local UiKit = require(Client.Interface.Utils.UiKit)

local WINDOW = "loadout"
local ROW_GAP = 6
local FILL_POP = 1.15
local FILL_POP_SECONDS = 0.35

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	menu: MenuScreen.MenuScreen,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	rowScope: Scope?,
	Changed: Signal.Signal<{ string }>,
}

-- The loadout window: pick a slot along the top, then an ability from the grid below; the
-- tabs filter the grid by group and the right side describes the one under the pointer.
-- Drawing and taps only; AbilityController sends the choice.
local AbilityPicker = {}
AbilityPicker.__index = AbilityPicker

export type AbilityPicker = typeof(setmetatable({} :: Fields, AbilityPicker))

function AbilityPicker.new(menu: MenuScreen.MenuScreen): AbilityPicker
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields = {
		scope = scope,
		menu = menu,
		values = values,
		rowScope = nil,
		Changed = Signal.new(),
	}
	local self = setmetatable(fields :: any, AbilityPicker) :: AbilityPicker

	self.nodes = FusionTemplate.Window(scope, menu:window(WINDOW), values, {
		OnSlot = function(index: number)
			values.Selected:set(index)
			self:_describe(Fusion.peek(values.Loadout)[index])
		end,
		OnGroup = function(group: string)
			values.Group:set(group)
			self:_buildGrid()
		end,
		OnReset = function()
			values.Loadout:set(table.clone(AbilityCatalog.DefaultLoadout))
			values.Selected:set(1)
			self:_changed()
		end,
		OnClose = function()
			self:setVisible(false)
		end,
		OnListResized = function()
			self:_fitCanvas()
		end,
	})
	self:_buildGrid()
	self:_describe(Fusion.peek(values.Loadout)[1])

	return self
end

-- An empty slot keeps the last description up.
function AbilityPicker._describe(self: AbilityPicker, id: string?)
	if id ~= nil then
		self.values.Described:set(id)
	end
end

-- One row per four abilities of the picked group.
function AbilityPicker._buildGrid(self: AbilityPicker)
	local values = self.values
	local group = Fusion.peek(values.Group)
	local shown = {}

	for _, ability in AbilityCatalog.Abilities do
		if ability.retired ~= true and (group == "all" or AbilityCatalog.groupOf(ability) == group) then
			table.insert(shown, ability)
		end
	end

	if self.rowScope ~= nil then
		Fusion.doCleanup(self.rowScope)
	end

	local rowScope = self.scope:innerScope()

	self.rowScope = rowScope
	FusionTemplate.Rows(rowScope, self.nodes, shown, values, function(id: string)
		values.Described:set(id)
	end, function(id: string)
		self:_choose(id)
	end)

	local list = self.nodes.list

	if list ~= nil then
		list.CanvasPosition = Vector2.zero
	end

	-- New rows have no size until the next layout pass.
	task.defer(function()
		self:_fitCanvas()
	end)
end

-- The rows keep their authored aspect, so the canvas is sized to hold them.
function AbilityPicker._fitCanvas(self: AbilityPicker)
	local list = self.nodes.list

	if list == nil then
		return
	end

	local layout = list:FindFirstChildOfClass("UIListLayout")
	local height = 0

	if layout ~= nil then
		height = layout.AbsoluteContentSize.Y
	else
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") and child.Visible then
				height += child.AbsoluteSize.Y + ROW_GAP
			end
		end
	end

	list.CanvasSize = UDim2.fromOffset(0, height)
end

-- Puts id in the selected slot and moves on to the next. An ability already in a
-- slot picks that slot instead, so it can be swapped out from there.
function AbilityPicker._choose(self: AbilityPicker, id: string)
	local values = self.values
	local loadout = table.clone(Fusion.peek(values.Loadout))
	local from = table.find(loadout, id)

	values.Described:set(id)

	if from ~= nil then
		values.Selected:set(from)
		return
	end

	local filled = Fusion.peek(values.Selected)

	loadout[filled] = id
	values.Loadout:set(loadout)
	values.Selected:set(filled % AbilityCatalog.Slots + 1)
	self:_popSlot(filled)
	self:_changed()
end

function AbilityPicker._popSlot(self: AbilityPicker, index: number)
	local slot = self.nodes.slots[index]

	if slot == nil then
		return
	end

	local scale = UiKit.scaleOf(slot, "Pop")

	scale.Scale = FILL_POP
	TweenService:Create(scale, TweenInfo.new(FILL_POP_SECONDS, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

function AbilityPicker._changed(self: AbilityPicker)
	self.Changed:Fire(table.clone(Fusion.peek(self.values.Loadout)))
end

function AbilityPicker.setLoadout(self: AbilityPicker, loadout: { string })
	self.values.Loadout:set(AbilityCatalog.sanitizeLoadout(loadout))
end

function AbilityPicker.bindChanged(self: AbilityPicker, callback: (loadout: { string }) -> ())
	self.Changed:Connect(callback)
end

function AbilityPicker.isVisible(self: AbilityPicker): boolean
	return self.menu:isOpen(WINDOW)
end

function AbilityPicker.setVisible(self: AbilityPicker, visible: boolean)
	if visible then
		self.menu:open(WINDOW)
		self:_describe(Fusion.peek(self.values.Loadout)[Fusion.peek(self.values.Selected)])
		task.defer(function()
			self:_fitCanvas()
		end)
	else
		self.menu:close(WINDOW)
	end
end

function AbilityPicker.toggle(self: AbilityPicker)
	self:setVisible(not self:isVisible())
end

function AbilityPicker.Destroy(self: AbilityPicker)
	self.Changed:Destroy()
	Fusion.doCleanup(self.scope)
end

return AbilityPicker
