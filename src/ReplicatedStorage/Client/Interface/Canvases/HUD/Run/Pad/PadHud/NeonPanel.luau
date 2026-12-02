--!strict
local SPIN_DEGREES_PER_BEAT = 30
local IDLE_OUTLINE_TRANSPARENCY = 0.35
local BEAT_INSIDE_LIFT = 0.18

local NeonPanel = {}
NeonPanel.__index = NeonPanel

type Fields = {
	outline: ImageLabel,
	inside: ImageLabel,
	gradient: UIGradient,
}

export type NeonPanel = typeof(setmetatable({} :: Fields, NeonPanel))

-- Animates an authored neon outline over the panel inside it; nil when the outline has no
-- UIGradient for its colours to spin in.
function NeonPanel.bind(outline: ImageLabel, inside: ImageLabel): NeonPanel?
	local gradient = outline:FindFirstChildOfClass("UIGradient")

	if gradient == nil then
		return nil
	end

	outline.ImageTransparency = IDLE_OUTLINE_TRANSPARENCY

	local fields: Fields = {
		outline = outline,
		inside = inside,
		gradient = gradient,
	}

	return setmetatable(fields, NeonPanel)
end

function NeonPanel.onBeat(self: NeonPanel, phase: number, beatIndex: number)
	local glow = (1 - phase) ^ 3

	self.gradient.Rotation = ((beatIndex + phase) * SPIN_DEGREES_PER_BEAT) % 360
	self.outline.ImageTransparency = IDLE_OUTLINE_TRANSPARENCY * (1 - glow)
	self.inside.ImageTransparency = BEAT_INSIDE_LIFT * glow
end

return NeonPanel
