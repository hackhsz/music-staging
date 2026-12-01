--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- A line longer than this many characters would wrap in its box, so it is
-- sized onto one line instead; shorter ones keep the authored scaling.
local LONG_LINE_CHARS = 12
local LINE_HEIGHT_FILL = 0.85
local LINE_WIDTH_FILL = 0.95
local MIN_TEXT_SIZE = 9
-- Box changes smaller than this many pixels are layout jitter, not a new box.
local FIT_STEP = 4
local FIT_ATTRIBUTE = "FitFor"

type Scope = Fusion.Scope<typeof(Fusion)>

-- A row's title or BPM in its box: a short line keeps the designer's scaling, a long one is sized
-- onto one line rather than wrapping.
local LineFit = {}

-- The UIScales between a label and the screen, multiplied: a hover or pop scales
-- the row, and the text with it, so the fit works in unscaled pixels.
local function scaleOf(instance: Instance): number
	local scale = 1
	local node: Instance? = instance

	while node ~= nil and not node:IsA("LayerCollector") do
		for _, child in node:GetChildren() do
			if child:IsA("UIScale") then
				scale *= child.Scale
			end
		end

		node = node.Parent
	end

	return math.max(scale, 0.01)
end

local function fit(label: TextLabel)
	local text = label.Text

	if (utf8.len(text) or #text) <= LONG_LINE_CHARS then
		label.TextScaled = true
		label.TextWrapped = true
		label.TextTruncate = Enum.TextTruncate.None
		label:SetAttribute(FIT_ATTRIBUTE, nil)
		return
	end

	local box = label.AbsoluteSize / scaleOf(label)

	if box.X <= 0 or box.Y <= 0 then
		return
	end

	-- Only a new line or a new box refits; a hover or pop only rescales it.
	local key = ("%s|%d|%d"):format(text, math.floor(box.X / FIT_STEP), math.floor(box.Y / FIT_STEP))

	if label:GetAttribute(FIT_ATTRIBUTE) == key then
		return
	end

	label:SetAttribute(FIT_ATTRIBUTE, key)

	-- TextBounds reports the truncated width, and only once the text has been
	-- laid out, so it is measured untruncated a frame after the size is set.
	local fullSize = math.floor(box.Y * LINE_HEIGHT_FILL)

	label.TextScaled = false
	label.TextWrapped = false
	label.TextTruncate = Enum.TextTruncate.None
	label.TextSize = fullSize

	task.spawn(function()
		RunService.Heartbeat:Wait()

		if label:GetAttribute(FIT_ATTRIBUTE) ~= key then
			return
		end

		local width = label.TextBounds.X / scaleOf(label)

		-- A hidden label measures nothing; forget the fit so showing it refits.
		if width <= 0 then
			label:SetAttribute(FIT_ATTRIBUTE, nil)
			return
		end

		if width > box.X * LINE_WIDTH_FILL then
			label.TextSize = math.max(math.floor(fullSize * box.X * LINE_WIDTH_FILL / width), MIN_TEXT_SIZE)
		end

		label.TextTruncate = Enum.TextTruncate.AtEnd
	end)
end

-- The label shows text, refitted whenever its box changes; while text is nil it keeps what was authored.
function LineFit.bind(scope: Scope, label: TextLabel?, text: Fusion.Computed<string?>)
	if label == nil then
		return
	end

	-- A row may be filled before it is laid out, so the size follows its box.
	table.insert(
		scope,
		label:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			fit(label)
		end)
	)
	scope:Observer(text):onBind(function()
		local current = Fusion.peek(text)

		if current ~= nil then
			label.Text = current
			fit(label)
		end
	end)
end

return LineFit
