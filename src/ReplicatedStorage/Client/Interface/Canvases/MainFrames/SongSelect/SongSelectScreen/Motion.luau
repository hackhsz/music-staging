--!strict
local TweenService = game:GetService("TweenService")

local POP_SECONDS = 0.3
local POP_FROM = 0.6
local TILE_STAGGER = 0.035

-- The picker's motion: one way to tween, and the pop its pieces spring in with.
local Motion = {}

Motion.PopSeconds = POP_SECONDS
-- The gap between one tile springing in and the next.
Motion.TileStagger = TILE_STAGGER

function Motion.tween(
	object: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?,
	delay: number?
): Tween
	local info = TweenInfo.new(
		seconds,
		style or Enum.EasingStyle.Quint,
		direction or Enum.EasingDirection.Out,
		0,
		false,
		delay or 0
	)
	local playing = TweenService:Create(object, info, goal)
	playing:Play()

	return playing
end

function Motion.popIn(scale: UIScale, delay: number)
	scale.Scale = POP_FROM
	Motion.tween(scale, POP_SECONDS, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out, delay)
end

return Motion
