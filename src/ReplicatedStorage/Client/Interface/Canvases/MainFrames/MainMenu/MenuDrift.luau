--!strict
-- The Menu's ribbon and star layers (ImageLabels named FxBg or FxWindow) drift slowly
-- through their picture and twinkle, at 30 Hz, skipping any layer that is hidden.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stepper = require(Shared.Utility.Stepper)

local LAYER_NAMES = { FxBg = true, FxWindow = true }
local DRIFT_HZ = 30

type Layer = { base: number, phase: number }

local MenuDrift = {}

function MenuDrift.bind(menu: ScreenGui)
	local layers: { [ImageLabel]: Layer } = {}

	local function add(inst: Instance)
		if inst:IsA("ImageLabel") and LAYER_NAMES[inst.Name] then
			local phase = inst:GetAttribute("Phase")
			layers[inst] = { base = inst.ImageTransparency, phase = if type(phase) == "number" then phase else math.random() * 6.28 }
		end
	end

	for _, descendant in menu:GetDescendants() do
		add(descendant)
	end

	menu.DescendantAdded:Connect(add)
	menu.DescendantRemoving:Connect(function(inst: Instance)
		layers[inst :: any] = nil
	end)

	Stepper.new(DRIFT_HZ):Add(function()
		local t = os.clock()

		for layer, info in layers do
			if layer.Parent ~= nil and layer.AbsoluteSize.X > 0 and layer.Visible then
				local p = info.phase
				layer.ImageRectOffset = Vector2.new(56 + 50 * math.sin(t * 0.21 + p), 56 + 50 * math.sin(t * 0.17 + p * 1.7))
				layer.ImageTransparency = math.clamp(info.base + 0.12 * math.sin(t * 1.4 + p), 0, 1)
			end
		end
	end)
end

return MenuDrift
