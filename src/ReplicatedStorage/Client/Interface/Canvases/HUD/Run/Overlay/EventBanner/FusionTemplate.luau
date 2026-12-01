--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local POP_NAME = "Pop"

export type Nodes = {
	frame: GuiObject?,
	labels: { TextLabel },
	stroke: UIStroke?,
	scale: UIScale?,
	countScale: UIScale?,
	frameRest: number,
	strokeRest: number,
}

-- Binds the GameHud layer's EventBanner. Its fades and pops are animated by the screen,
-- so the transparencies are not bound here.
return function(scope: Fusion.Scope<typeof(Fusion)>, gui: ScreenGui?, values: Values.Values): Nodes
	local frame = UiKit.authored(gui, "EventBanner", "GuiObject")
	local title = UiKit.authored(frame, "Title", "TextLabel")
	local detail = UiKit.authored(frame, "Detail", "TextLabel")
	local count = UiKit.authored(frame, "Count", "TextLabel")
	local stroke = if frame ~= nil then frame:FindFirstChildOfClass("UIStroke") else nil
	local labels = {}

	for _, label in { title, detail, count } do
		if label ~= nil then
			table.insert(labels, label)
		end
	end

	if frame ~= nil then
		local position, size = frame.Position, frame.Size

		scope:Hydrate(frame)({
			Visible = values.Shown,
			Position = scope:Computed(function(use)
				local top = use(values.Top)

				return if top == nil then position else UDim2.new(position.X.Scale, position.X.Offset, 0, top)
			end),
			Size = scope:Computed(function(use)
				local height = use(values.Height)

				return if height == nil then size else UDim2.new(size.X.Scale, size.X.Offset, 0, height)
			end),
		})
	end

	Bind.text(scope, title, values.Title)
	Bind.authored(scope, title, "TextColor3", values.Color)
	Bind.text(scope, detail, values.Detail)
	Bind.text(scope, count, values.Count)
	Bind.authored(scope, stroke, "Color", values.Color)

	return {
		frame = frame,
		labels = labels,
		stroke = stroke,
		scale = if frame ~= nil then UiKit.scaleOf(frame, POP_NAME) else nil,
		countScale = if count ~= nil then UiKit.scaleOf(count, POP_NAME) else nil,
		frameRest = if frame ~= nil then frame.BackgroundTransparency else 1,
		strokeRest = if stroke ~= nil then stroke.Transparency else 1,
	}
end
