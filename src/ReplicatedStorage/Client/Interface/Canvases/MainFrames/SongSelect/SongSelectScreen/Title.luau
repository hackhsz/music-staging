--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Motion = require(script.Parent.Motion)
local UiKit = require(Client.Interface.Utils.UiKit)

local MAX_TILES = 22
local DEFAULT_TILE_SIZE = 0.65
local GAP_SIZE = 0.25
local LAUNCH_WAVE = 1.3
local REVEAL_STAGGER = 0.03
local REVEAL_TILE_SCALE = 1.8
local REVEAL_TILE_SPIN = 14
-- A bounce runs along the letters each beat, and every few beats one tile spins.
local LETTER_BOUNCE = 0.18
local LETTER_WAVE_STEP = 0.06
local SPIN_EVERY_BEATS = 4
local SPIN_SECONDS = 0.45

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	frame: GuiObject?,
	templates: { GuiObject },
	-- The tiles on show, in a scope of their own build.
	tileScope: Scope?,
	tiles: { GuiObject },
	letters: { UIScale },
}

-- The highlighted song's title spelt out in tiles, one per letter, cycling through the designer's
-- tile art. It springs in, swells on the launch and bursts away when the run starts.
local Title = {}
Title.__index = Title

export type Title = typeof(setmetatable({} :: Fields, Title))

function Title.new(scope: Scope, frame: GuiObject?, templates: { GuiObject }): Title
	local fields: Fields = {
		scope = scope,
		frame = frame,
		templates = templates,
		tileScope = nil,
		tiles = {},
		letters = {},
	}

	return setmetatable(fields, Title)
end

local function gap(): GuiObject
	local tile = Instance.new("Frame")
	tile.BackgroundTransparency = 1
	tile.Size = UDim2.fromScale(GAP_SIZE, GAP_SIZE)
	tile.SizeConstraint = Enum.SizeConstraint.RelativeYY

	return tile
end

local function baseSize(tile: GuiObject): number
	local size = tile:GetAttribute("BaseSize")

	return if type(size) == "number" then size else DEFAULT_TILE_SIZE
end

function Title.set(self: Title, text: string, animate: boolean)
	local frame = self.frame
	local templates = self.templates

	if frame == nil or #templates == 0 then
		return
	end

	if self.tileScope ~= nil then
		Fusion.doCleanup(self.tileScope)
	end

	local tileScope = self.scope:innerScope()

	self.tileScope = tileScope
	self.tiles = {}
	self.letters = {}

	local count = 0

	for character in string.gmatch(string.sub(text, 1, MAX_TILES), utf8.charpattern) do
		count += 1

		local tile: GuiObject = if character == " "
			then gap()
			else templates[(count - 1) % #templates + 1]:Clone() :: GuiObject
		local letter = tile:FindFirstChildOfClass("TextLabel")

		if letter ~= nil then
			letter.Text = character
			table.insert(self.letters, UiKit.scaleOf(letter, "Beat"))
		end

		tile.Name = "Tile" .. count
		tile.LayoutOrder = count
		tile:SetAttribute("BaseSize", tile.Size.Y.Scale)
		table.insert(tileScope, tile)
		tile.Parent = frame
		table.insert(self.tiles, tile)

		if animate and character ~= " " then
			local pop = UiKit.scaleOf(tile, "Pop")
			local delay = (count - 1) * Motion.TileStagger

			pop.Scale = 0
			Motion.tween(pop, Motion.PopSeconds, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out, delay)
		end
	end

	self:fit()
end

-- Long titles shrink every tile until the row fits the frame.
function Title.fit(self: Title)
	local frame = self.frame

	if frame == nil or #self.tiles == 0 then
		return
	end

	local width, height = frame.AbsoluteSize.X, frame.AbsoluteSize.Y

	if width <= 0 or height <= 0 then
		return
	end

	local needed = 0

	for _, tile in self.tiles do
		local aspect = tile:FindFirstChildOfClass("UIAspectRatioConstraint")
		needed += baseSize(tile) * height * (if aspect ~= nil then aspect.AspectRatio else 1)
	end

	local fit = math.min(1, width / math.max(needed, 1))

	for _, tile in self.tiles do
		local size = baseSize(tile) * fit
		tile.Size = UDim2.fromScale(size, size)
	end
end

-- The launch: a swell runs along the tiles once the title has grown.
function Title.wave(self: Title, after: number)
	for index, tile in self.tiles do
		local pop = UiKit.scaleOf(tile, "Pop")
		local delay = after + index * Motion.TileStagger

		pop.Scale = LAUNCH_WAVE
		Motion.tween(pop, Motion.PopSeconds, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out, delay)
	end
end

-- The reveal: the tiles burst away one after another. Answers when the last one is gone.
function Title.burst(self: Title, seconds: number): number
	local style, direction = Enum.EasingStyle.Quad, Enum.EasingDirection.In

	for index, tile in self.tiles do
		local delay = (index - 1) * REVEAL_STAGGER
		local spin = (if index % 2 == 0 then 1 else -1) * REVEAL_TILE_SPIN
		local letter = tile:FindFirstChildOfClass("TextLabel")

		Motion.tween(UiKit.scaleOf(tile, "Pop"), seconds, { Scale = REVEAL_TILE_SCALE }, style, direction, delay)
		Motion.tween(tile, seconds, { Rotation = spin }, style, direction, delay)

		if tile:IsA("ImageLabel") then
			Motion.tween(tile, seconds, { ImageTransparency = 1 }, style, direction, delay)
		end

		if letter ~= nil then
			Motion.tween(letter, seconds, { TextTransparency = 1 }, style, direction, delay)
		end
	end

	return seconds + #self.tiles * REVEAL_STAGGER
end

function Title.bounce(self: Title, beats: number)
	for index, scale in self.letters do
		local phase = (beats - (index - 1) * LETTER_WAVE_STEP) % 1
		scale.Scale = 1 + LETTER_BOUNCE * math.max(1 - phase * 4, 0) ^ 2
	end
end

function Title.spin(self: Title, beat: number)
	if beat % SPIN_EVERY_BEATS ~= 0 or #self.tiles == 0 then
		return
	end

	local tile = self.tiles[(beat // SPIN_EVERY_BEATS) % #self.tiles + 1]

	if tile:IsA("ImageLabel") then
		tile.Rotation = 0

		local spin = Motion.tween(tile, SPIN_SECONDS, { Rotation = 360 }, Enum.EasingStyle.Back)

		spin.Completed:Connect(function()
			tile.Rotation = 0
		end)
	end
end

return Title
