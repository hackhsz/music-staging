-- // VisibleCullState (ported from AB Testing Place; plain Signals instead of Fusion Values):
-- // whether a GUI element is truly on screen, and the part of it that is. Event-driven (its
-- // own and every ancestor's properties), with an optional poll for what no event reports.
-- //
-- //   local State = VisibleCullState.new(GuiObject, Options?)
-- //   State.VisibleChanged:Connect(function(Visible) ... end)   or   State:OnChange(callback)
-- //   State:IsVisible()   State:GetRect() -- {Position, Size} on screen, or nil
-- //   State:Destroy()     -- also called when the tracked instance is destroyed
-- //
-- // Truly visible = inside an Enabled LayerCollector (a ScreenGui must sit in a PlayerGui) + own
-- // Visible + every GUI ancestor Visible + no CanvasGroup above it faded out + a nonzero rect left
-- // after clipping to the ScreenGui and every clipping window above it.
-- //
-- // HitTest = true adds "it can take the click right now" (the first live button at the centre
-- // of its rect is this element, inside it or holds it); nothing reports a cover appearing, so
-- // HitTest polls. Property bursts coalesce into ONE deferred flush shared by every state, which
-- // reads everything first and writes after, and spends at most FLUSH_BUDGET a frame.
-- //
-- // HOLD: a GUI ancestor with the CullHold attribute holds every position- and size-driven
-- // recompute under it while it moves; one recompute follows when the hold lifts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Signal = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Utility"):WaitForChild("Signal"))

export type Options = {
	MaxAncestorDepth: number?, --GUI ancestors to wire; default every one up to the LayerCollector
	HitTest: boolean?, --also require the click to land on it
	Ignore: { Instance }?, --subtrees the hit-test looks through (a caller's own overlay)
	Poll: number?, --seconds between safety recomputes; default 0.2 with HitTest, otherwise events only
}

export type Rect = { Position: Vector2, Size: Vector2 }

local DEFAULT_HIT_POLL = 0.2

--a CanvasGroup this faded draws nothing
local FADED = 0.99

--the attribute a moving container holds recomputes with
local HOLD = "CullHold"

--seconds of recomputes one frame may spend; what is left waits for the next frame
local FLUSH_BUDGET = 0.002

--every state waiting for the next flush, and whether one is queued
local Dirty = {}
local Queued = false

local Flush

local function Queue(NextFrame: boolean)
	if Queued then
		return
	end

	Queued = true

	if NextFrame then
		RunService.Heartbeat:Once(Flush)
	else
		task.defer(Flush)
	end
end

function Flush()
	Queued = false

	local Batch = Dirty
	Dirty = {}

	local Start = os.clock()
	local Spent = false
	local Measured = {}

	--every read first, then every write: a write wakes listeners that dirty the layout, and a
	--read after it would lay the whole screen out again for each state
	for State in Batch do
		if Spent then
			Dirty[State] = true
		elseif not State.Destroyed then
			local Visible, Position, Size = State:_Measure()
			table.insert(Measured, { State, Visible, Position, Size })
			Spent = os.clock() - Start > FLUSH_BUDGET
		end
	end

	for _, Entry in Measured do
		if not Entry[1].Destroyed then
			Entry[1]:_Apply(Entry[2], Entry[3], Entry[4])
		end
	end

	if next(Dirty) ~= nil then
		Queue(Spent)
	end
end

local VisibleCullState = {}
VisibleCullState.__index = VisibleCullState

VisibleCullState.HoldAttribute = HOLD

local function Clips(Ancestor: GuiObject): boolean
	return Ancestor.ClipsDescendants or Ancestor:IsA("ScrollingFrame") or Ancestor:IsA("CanvasGroup")
end

function VisibleCullState.new(GuiObject: GuiObject, Options: Options?)
	assert(typeof(GuiObject) == "Instance" and GuiObject:IsA("GuiObject"), "VisibleCullState.new expects a GuiObject")

	local self = setmetatable({}, VisibleCullState)
	local Settings: Options = Options or {}

	self.Instance = GuiObject
	self.MaxAncestorDepth = Settings.MaxAncestorDepth or math.huge
	self.HitTest = Settings.HitTest == true
	self.Ignore = Settings.Ignore or {}
	self.Poll = Settings.Poll or (if self.HitTest then DEFAULT_HIT_POLL else nil)

	self.Visible = false
	self.Rect = nil :: Rect? --written only when it moves

	self.VisibleChanged = Signal.new()
	self.RectChanged = Signal.new()

	self.Destroyed = false

	self._Connections = {} --instance-lifetime connections (severed only on Destroy)
	self._AncestorConnections = {} --rebuilt by RefreshConnections when the chain changes
	self._Ancestors = {} --the wired GUI chain, for clip/visible checks
	self._HoldChain = {} --every GUI ancestor, depth limit or not: any of them may hold
	self._Layer = nil --the LayerCollector the chain ends in
	self._Held = false
	self._Stale = false --a recompute arrived while held

	self:EstablishConnection()
	self:ComputeVisible()

	if self.Poll then
		task.spawn(function()
			while not self.Destroyed do
				task.wait(self.Poll)

				if not self.Destroyed then
					self:ComputeVisible()
				end
			end
		end)
	end

	return self
end

function VisibleCullState:_Schedule()
	if self.Destroyed then
		return
	end

	Dirty[self] = true
	Queue(false)
end

--Motion: a position or size property, which an ancestor's hold may hold
function VisibleCullState:_Watch(List: { RBXScriptConnection }, Instance: Instance, Property: string, Motion: boolean?)
	table.insert(List, Instance:GetPropertyChangedSignal(Property):Connect(function()
		if Motion and self._Held then
			self._Stale = true
			return
		end

		self:_Schedule()
	end))
end

function VisibleCullState:_RefreshHold()
	local Held = false

	for _, Ancestor in self._HoldChain do
		if Ancestor:GetAttribute(HOLD) == true then
			Held = true
			break
		end
	end

	self._Held = Held

	if not Held and self._Stale then
		self._Stale = false
		self:_Schedule()
	end
end

function VisibleCullState:EstablishConnection()
	if self.Destroyed then
		return
	end

	local Instance = self.Instance

	if #self._Connections == 0 then
		self:_Watch(self._Connections, Instance, "Visible")

		for _, Property in { "AbsolutePosition", "AbsoluteSize" } do
			self:_Watch(self._Connections, Instance, Property, true)
		end

		if Instance:IsA("CanvasGroup") then
			self:_Watch(self._Connections, Instance, "GroupTransparency")
		end

		table.insert(self._Connections, Instance.AncestryChanged:Connect(function()
			self:RefreshConnections()
		end))
		table.insert(self._Connections, Instance.Destroying:Connect(function()
			self:Destroy()
		end))
	end

	--GUI ancestors up to MaxAncestorDepth are wired; the climb goes on through anything else
	--(a Folder) until the LayerCollector
	table.clear(self._Ancestors)
	table.clear(self._HoldChain)
	self._Layer = nil

	local Current = Instance.Parent
	local Depth = 0

	while Current do
		if Current:IsA("GuiObject") then
			table.insert(self._HoldChain, Current)
			table.insert(self._AncestorConnections, Current:GetAttributeChangedSignal(HOLD):Connect(function()
				self:_RefreshHold()
			end))
		end

		if Current:IsA("LayerCollector") then
			self._Layer = Current
			self:_Watch(self._AncestorConnections, Current, "Enabled")

			for _, Property in { "AbsolutePosition", "AbsoluteSize" } do
				self:_Watch(self._AncestorConnections, Current, Property, true)
			end

			break
		elseif Current:IsA("GuiObject") and Depth < self.MaxAncestorDepth then
			Depth += 1
			table.insert(self._Ancestors, Current)
			self:_Watch(self._AncestorConnections, Current, "Visible")

			if Clips(Current) then
				self:_Watch(self._AncestorConnections, Current, "AbsolutePosition", true)
				self:_Watch(self._AncestorConnections, Current, "AbsoluteSize", true)
			end

			if Current:IsA("CanvasGroup") then
				self:_Watch(self._AncestorConnections, Current, "GroupTransparency")
			end
		end

		Current = Current.Parent
	end

	self:_RefreshHold()
end

function VisibleCullState:RefreshConnections()
	if self.Destroyed then
		return
	end

	for _, Connection in self._AncestorConnections do
		Connection:Disconnect()
	end

	table.clear(self._AncestorConnections)
	self:EstablishConnection()
	self:_Schedule()
end

--a ScreenGui draws only from a PlayerGui; an edit preview draws from StarterGui
local function Drawn(Layer: LayerCollector): boolean
	if not Layer:IsA("ScreenGui") then
		return true
	end

	return Layer:FindFirstAncestorOfClass("PlayerGui") ~= nil
		or (not RunService:IsRunning() and Layer:IsDescendantOf(StarterGui))
end

--the Visible/Enabled chain only (no screen-rect math)
function VisibleCullState:IsRecursiveVisible(): boolean
	local Instance = self.Instance
	local Layer = self._Layer

	if not Instance or not Instance:IsDescendantOf(game) then
		return false
	end

	if Layer == nil or not Layer.Enabled or not Drawn(Layer) then
		return false
	end

	if not Instance.Visible then
		return false
	end

	if Instance:IsA("CanvasGroup") and Instance.GroupTransparency >= FADED then
		return false
	end

	for _, Ancestor in self._Ancestors do
		if not Ancestor.Visible then
			return false
		end

		if Ancestor:IsA("CanvasGroup") and Ancestor.GroupTransparency >= FADED then
			return false
		end
	end

	return true
end

--The part of the element on screen, read now: its rect clipped to every clipping window above
--it and to its ScreenGui's rect. Nil when nothing is left. Says nothing about Visible.
function VisibleCullState:GetVisibleRect(): (Vector2?, Vector2?)
	local Instance = self.Instance

	if not Instance then
		return nil
	end

	local Min = Instance.AbsolutePosition
	local Max = Min + Instance.AbsoluteSize

	local function Clip(Position: Vector2, Size: Vector2)
		Min = Min:Max(Position)
		Max = Max:Min(Position + Size)
	end

	for _, Ancestor in self._Ancestors do
		if Clips(Ancestor) then
			Clip(Ancestor.AbsolutePosition, Ancestor.AbsoluteSize)
		end
	end

	local Layer = self._Layer

	if Layer and Layer:IsA("ScreenGui") then
		Clip(Layer.AbsolutePosition, Layer.AbsoluteSize)
	end

	local Size = Max - Min

	if Size.X <= 0 or Size.Y <= 0 then
		return nil
	end

	return Min, Size
end

local function Holds(Ignore: { Instance }, Object: Instance): boolean
	for _, Root in Ignore do
		if Object == Root or Object:IsDescendantOf(Root) then
			return true
		end
	end

	return false
end

--The first live button under the point has to be this element, inside it, or hold it.
function VisibleCullState:_Hit(Point: Vector2): boolean
	local Instance = self.Instance
	local PlayerGui = Instance:FindFirstAncestorOfClass("PlayerGui")

	if PlayerGui == nil then
		return true
	end

	for _, Object in PlayerGui:GetGuiObjectsAtPosition(Point.X, Point.Y) do
		if Object == Instance or Object:IsDescendantOf(Instance) or Instance:IsDescendantOf(Object) then
			local Button = if Object:IsA("GuiButton") then Object elseif Instance:IsA("GuiButton") then Instance else nil

			return Button == nil or Button.Interactable
		end

		if (Object:IsA("GuiButton") or Object:IsA("TextBox")) and Object.Active and Object.Interactable and not Holds(self.Ignore, Object) then
			return false
		end
	end

	return false
end

--the reading half: whether it is on screen and where, touching nothing
function VisibleCullState:_Measure(): (boolean, Vector2?, Vector2?)
	local NewVisible = self:IsRecursiveVisible()
	local Position, Size = nil, nil

	if NewVisible then
		Position, Size = self:GetVisibleRect()
		NewVisible = Position ~= nil
	end

	if NewVisible and self.HitTest then
		NewVisible = self:_Hit(Position + Size / 2)
	end

	return NewVisible, Position, Size
end

function VisibleCullState:ComputeVisible()
	if self.Destroyed then
		return
	end

	self:_Apply(self:_Measure())
end

--the writing half: each only on a real change, the rect first so a reader woken by Visible reads the new one
function VisibleCullState:_Apply(NewVisible: boolean, Position: Vector2?, Size: Vector2?)
	if self.Destroyed then
		return
	end

	local Rect = self.Rect

	if not NewVisible then
		if Rect ~= nil then
			self.Rect = nil
			self.RectChanged:Fire(nil)
		end
	elseif Rect == nil or Rect.Position ~= Position or Rect.Size ~= Size then
		self.Rect = { Position = Position, Size = Size }
		self.RectChanged:Fire(self.Rect)
	end

	if NewVisible ~= self.Visible then
		self.Visible = NewVisible
		self.VisibleChanged:Fire(NewVisible)
	end
end

function VisibleCullState:IsVisible(): boolean
	return self.Visible
end

function VisibleCullState:GetRect(): Rect?
	return self.Rect
end

--Calls back with the new visibility on every change; returns the connection.
function VisibleCullState:OnChange(Callback: (boolean) -> ())
	return self.VisibleChanged:Connect(Callback)
end

function VisibleCullState:Destroy()
	if self.Destroyed then
		return
	end

	self.Destroyed = true

	for _, Connection in self._Connections do
		Connection:Disconnect()
	end

	for _, Connection in self._AncestorConnections do
		Connection:Disconnect()
	end

	table.clear(self._Connections)
	table.clear(self._AncestorConnections)
	table.clear(self._Ancestors)
	table.clear(self._HoldChain)
	Dirty[self] = nil

	--anything still listening sees this go dark rather than hold its last value
	if self.Rect ~= nil then
		self.Rect = nil
		self.RectChanged:Fire(nil)
	end

	if self.Visible then
		self.Visible = false
		self.VisibleChanged:Fire(false)
	end

	self.VisibleChanged:Destroy()
	self.RectChanged:Destroy()

	self._Layer = nil
	self.Instance = nil
end

return VisibleCullState
