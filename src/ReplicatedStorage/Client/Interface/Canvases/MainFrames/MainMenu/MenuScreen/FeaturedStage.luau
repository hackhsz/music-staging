--!strict
-- The featured stage card in the Menu (any descendant with the FeaturedStage attribute):
-- 120 BPM notes fall down its three lanes onto the diamonds, the beat pulses the stage,
-- rim, buy button and disco ball, a light sweeps every two bars and notes float up
-- behind the text. A lane tapped in time is a PERFECT (burst, popup, a chime pitched
-- per lane, a bounce); an untapped note lands with a small silent hit. It runs only
-- while the card is on screen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stepper = require(Shared.Utility.Stepper)

local NOTES = {
	"rbxassetid://108918428558299",
	"rbxassetid://113279626294065",
	"rbxassetid://81324196387428",
	"rbxassetid://136866730128280",
	"rbxassetid://73858630748845",
	"rbxassetid://93046301905709",
	"rbxassetid://111698679526362",
	"rbxassetid://95077911058457",
}
local CHIME_ID = "rbxassetid://9126073001"
local BEAT = 60 / 120
local TRAVEL = BEAT * 3
local WINDOW = 0.14
local PITCH = { 1.0, 1.26, 1.5 }
local PATTERN: { any } = { 1, 2, 3, 2, 1, 0, 3, { 1, 3 } }
local DEFAULT_HIT_Y = 0.885
local FRAME_HZ = 60
local BURST_COLORS = { Color3.new(1, 1, 1), Color3.fromRGB(120, 240, 255), Color3.fromRGB(255, 120, 235) }

type Note = { obj: ImageLabel, lane: number, t0: number, done: boolean }
type Card = { card: Instance, notes: { Note }, nextBeat: number, beat: number }

local FeaturedStage = {}

local rng = Random.new()

local function tween(inst: Instance, seconds: number, props: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?)
	local info = TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local playing = TweenService:Create(inst, info, props)
	playing:Play()

	return playing
end

local function toScale(frame: GuiObject, absolute: Vector2): UDim2
	local position, size = frame.AbsolutePosition, frame.AbsoluteSize

	return UDim2.fromScale((absolute.X - position.X) / size.X, (absolute.Y - position.Y) / size.Y)
end

local function hitYOf(lane: Instance): number
	local value = lane:GetAttribute("HitY")

	return if type(value) == "number" then value else DEFAULT_HIT_Y
end

local function burst(card: any, lane: any, perfect: boolean)
	local fx = card.FeatStage.FX
	local lanePosition, laneSize = lane.AbsolutePosition, lane.AbsoluteSize
	local hit = Vector2.new(lanePosition.X + laneSize.X / 2, lanePosition.Y + laneSize.Y * hitYOf(lane))

	for _ = 1, if perfect then 10 else 4 do
		local diamond = Instance.new("Frame")
		diamond.BorderSizePixel = 0
		diamond.BackgroundColor3 = BURST_COLORS[rng:NextInteger(1, 3)]
		diamond.AnchorPoint = Vector2.new(0.5, 0.5)
		diamond.Rotation = 45

		local size = rng:NextNumber(5, if perfect then 12 else 7)
		diamond.Size = UDim2.fromOffset(size, size)
		diamond.Position = toScale(fx, hit)
		diamond.ZIndex = 9
		diamond.Parent = fx

		local angle = rng:NextNumber(-math.pi, 0)
		local distance = rng:NextNumber(20, if perfect then 70 else 35)
		local to = hit + Vector2.new(math.cos(angle) * distance, math.sin(angle) * distance)
		tween(diamond, 0.45, { Position = toScale(fx, to), BackgroundTransparency = 1, Rotation = 45 + rng:NextNumber(-120, 120) })
		task.delay(0.5, function()
			diamond:Destroy()
		end)
	end

	local ring = Instance.new("Frame")
	ring.BackgroundTransparency = 1
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Rotation = 45
	ring.Size = UDim2.fromOffset(laneSize.X * 0.35, laneSize.X * 0.35)
	ring.Position = toScale(fx, hit)
	ring.ZIndex = 9

	local stroke = Instance.new("UIStroke")
	stroke.Color = if perfect then Color3.fromRGB(190, 255, 60) else Color3.fromRGB(150, 240, 255)
	stroke.Thickness = if perfect then 4 else 2
	stroke.Parent = ring
	ring.Parent = fx

	tween(ring, 0.35, { Size = UDim2.fromOffset(laneSize.X * 1.1, laneSize.X * 1.1) })
	tween(stroke, 0.35, { Transparency = 1 })
	task.delay(0.4, function()
		ring:Destroy()
	end)

	local flash = lane.Flash
	flash.BackgroundTransparency = if perfect then 0.25 else 0.6
	tween(flash, 0.3, { BackgroundTransparency = 1 })
end

local function popup(card: any, lane: any, text: string)
	local fx = card.FeatStage.FX
	local lanePosition, laneSize = lane.AbsolutePosition, lane.AbsoluteSize

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = text
	label.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Size = UDim2.fromOffset(laneSize.X * 2.2, laneSize.X * 0.6)
	label.Position = toScale(fx, Vector2.new(lanePosition.X + laneSize.X / 2, lanePosition.Y + laneSize.Y * 0.62))
	label.ZIndex = 10

	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.fromRGB(90, 245, 255), Color3.fromRGB(190, 255, 40))
	gradient.Rotation = 90
	gradient.Parent = label

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(30, 10, 70)
	stroke.Thickness = 2
	stroke.Parent = label

	local scale = Instance.new("UIScale")
	scale.Scale = 0.4
	scale.Parent = label
	label.Parent = fx

	tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(label, 0.7, {
		Position = toScale(fx, Vector2.new(lanePosition.X + laneSize.X / 2, lanePosition.Y + laneSize.Y * 0.38)),
		TextTransparency = 1,
	})
	tween(stroke, 0.7, { Transparency = 1 })
	task.delay(0.75, function()
		label:Destroy()
	end)
end

local function bounce(card: Instance, amount: number?)
	for _, name in { "Glyph", "StageDisco" } do
		local part = card:FindFirstChild(name)
		local scale = if part ~= nil then part:FindFirstChild("Bounce") :: UIScale? else nil

		if scale ~= nil then
			scale.Scale = amount or 1.18
			tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end
end

local function spawnNote(state: Card, laneIndex: number)
	local lane = (state.card :: any).FeatStage:FindFirstChild("Lane" .. laneIndex)

	if lane == nil then
		return
	end

	local note = Instance.new("ImageLabel")
	note.Name = "Note"
	note.BackgroundTransparency = 1
	note.Image = NOTES[rng:NextInteger(1, #NOTES)]
	note.ScaleType = Enum.ScaleType.Fit
	note.AnchorPoint = Vector2.new(0.5, 0.5)
	note.Size = UDim2.fromScale(0.78, 0.78 * lane.AbsoluteSize.X / math.max(lane.AbsoluteSize.Y, 1))
	note.Position = UDim2.fromScale(0.5, -0.1)
	note.Rotation = rng:NextNumber(-12, 12)
	note.ZIndex = 6
	note.Parent = lane

	table.insert(state.notes, { obj = note, lane = laneIndex, t0 = os.clock(), done = false })
end

local function floater(state: Card)
	local floaters = (state.card :: any).FeatStage.Floaters
	local note = Instance.new("ImageLabel")
	note.BackgroundTransparency = 1
	note.Image = NOTES[rng:NextInteger(1, #NOTES)]
	note.ScaleType = Enum.ScaleType.Fit
	note.AnchorPoint = Vector2.new(0.5, 0.5)

	local size = rng:NextNumber(0.07, 0.12)
	note.Size = UDim2.fromScale(size / 3.2, size)
	note.Position = UDim2.fromScale(rng:NextNumber(0.3, 0.98), 1.1)
	note.ImageTransparency = 0.55
	note.Rotation = rng:NextNumber(-20, 20)
	note.ZIndex = 3
	note.Parent = floaters

	local seconds = rng:NextNumber(4, 6.5)
	tween(note, seconds, {
		Position = UDim2.fromScale(note.Position.X.Scale + rng:NextNumber(-0.05, 0.05), -0.15),
		Rotation = note.Rotation + rng:NextNumber(-40, 40),
		ImageTransparency = 0.9,
	}, Enum.EasingStyle.Linear)
	task.delay(seconds, function()
		note:Destroy()
	end)
end

function FeaturedStage.bind(menu: ScreenGui)
	local chimes: { Sound } = {}
	local cards: { [Instance]: Card } = {}

	for index, pitch in PITCH do
		local chime = Instance.new("Sound")
		chime.Name = "LaneChime" .. index
		chime.SoundId = CHIME_ID
		chime.Volume = 0.35
		chime.PlaybackSpeed = pitch
		chime.Parent = menu
		chimes[index] = chime
	end

	local function shown(inst: Instance): boolean
		if not inst:IsA("GuiObject") or inst.AbsoluteSize.X < 2 then
			return false
		end

		local node: Instance? = inst

		while node ~= nil and node ~= menu do
			if node:IsA("GuiObject") and not node.Visible then
				return false
			end

			if node:IsA("LayerCollector") and not node.Enabled then
				return false
			end

			node = node.Parent
		end

		return menu.Enabled ~= false
	end

	local function hit(state: Card, laneIndex: number, perfect: boolean)
		local lane = (state.card :: any).FeatStage:FindFirstChild("Lane" .. laneIndex)

		if lane == nil then
			return
		end

		burst(state.card, lane, perfect)

		if perfect then
			popup(state.card, lane, "PERFECT!")
			SoundService:PlayLocalSound(chimes[laneIndex])
			bounce(state.card)
		end
	end

	local function onTap(state: Card, laneIndex: number, lane: Instance)
		local best: Note? = nil
		local bestError = math.huge

		for _, note in state.notes do
			if not note.done and note.lane == laneIndex then
				local err = math.abs((os.clock() - note.t0) - TRAVEL)

				if err < WINDOW and err < bestError then
					best, bestError = note, err
				end
			end
		end

		if best ~= nil then
			best.done = true
			best.obj:Destroy()
			hit(state, laneIndex, true)
			return
		end

		burst(state.card, lane, false)

		local chime = chimes[laneIndex]
		chime.Volume = 0.15
		SoundService:PlayLocalSound(chime)
		task.delay(0.05, function()
			chime.Volume = 0.35
		end)
	end

	local function register(card: Instance)
		if cards[card] ~= nil or not card:GetAttribute("FeaturedStage") then
			return
		end

		local stage = card:WaitForChild("FeatStage", 5)

		if stage == nil then
			return
		end

		local state: Card = { card = card, notes = {}, nextBeat = os.clock(), beat = 0 }
		cards[card] = state

		for index = 1, 3 do
			local lane = stage:FindFirstChild("Lane" .. index)
			local tap = if lane ~= nil then lane:FindFirstChild("Tap") else nil

			if lane ~= nil and tap ~= nil and tap:IsA("GuiButton") then
				tap.Activated:Connect(function()
					onTap(state, index, lane)
				end)
			end
		end

		card.AncestryChanged:Connect(function()
			if not card:IsDescendantOf(menu) then
				cards[card] = nil
			end
		end)
	end

	local function onBeat(state: Card, stage: any, now: number)
		state.nextBeat = math.max(state.nextBeat + BEAT, now)
		state.beat += 1

		local pick = PATTERN[(state.beat - 1) % #PATTERN + 1]

		if rng:NextNumber() < 0.25 then
			pick = rng:NextInteger(0, 3)
		end

		if type(pick) == "table" then
			for _, laneIndex in pick do
				spawnNote(state, laneIndex)
			end
		elseif pick > 0 then
			spawnNote(state, pick)
		end

		stage.Bg.ImageColor3 = Color3.new(1, 1, 1)
		tween(stage.Bg, BEAT * 0.8, { ImageColor3 = Color3.fromRGB(210, 205, 230) })

		local card = state.card
		local rim = card:FindFirstChild("NeonStroke") :: UIStroke?

		if rim ~= nil then
			rim.Thickness = 5
			tween(rim, BEAT * 0.8, { Thickness = 3 })
		end

		local buy = card:FindFirstChild("BuyButton")
		local pulse = if buy ~= nil then buy:FindFirstChild("Pulse") :: UIScale? else nil

		if pulse ~= nil and state.beat % 2 == 1 then
			pulse.Scale = 1.07
			tween(pulse, BEAT * 0.9, { Scale = 1 }, Enum.EasingStyle.Back)
		end

		if state.beat % 8 == 1 then
			local sweep = stage.Sweep.G
			sweep.Offset = Vector2.new(-1, 0)
			tween(sweep, 1.2, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		end

		if state.beat % 2 == 0 then
			floater(state)
		end

		bounce(card, 1.05)
	end

	local function step()
		local now = os.clock()

		for card, state in cards do
			local stage = card:FindFirstChild("FeatStage")

			if stage == nil or not shown(card) then
				state.nextBeat = now

				for _, note in state.notes do
					note.obj:Destroy()
				end

				table.clear(state.notes)
				continue
			end

			if now >= state.nextBeat then
				onBeat(state, stage, now)
			end

			for i = #state.notes, 1, -1 do
				local note = state.notes[i]

				if note.done then
					table.remove(state.notes, i)
					continue
				end

				local lane = stage:FindFirstChild("Lane" .. note.lane)
				local progress = (now - note.t0) / TRAVEL
				local hitY = if lane ~= nil then hitYOf(lane) else DEFAULT_HIT_Y

				if progress >= 1 + WINDOW / TRAVEL then
					note.done = true
					note.obj:Destroy()
					table.remove(state.notes, i)
					hit(state, note.lane, false)
				else
					note.obj.Position = UDim2.fromScale(0.5, -0.1 + (hitY + 0.1) * progress)
				end
			end
		end
	end

	for _, descendant in menu:GetDescendants() do
		if descendant:GetAttribute("FeaturedStage") then
			task.spawn(register, descendant)
		end
	end

	menu.DescendantAdded:Connect(function(descendant: Instance)
		if descendant:GetAttribute("FeaturedStage") then
			task.spawn(register, descendant)
		end
	end)

	Stepper.new(FRAME_HZ):Add(step)
end

return FeaturedStage
