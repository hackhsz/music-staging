--  ReplicatedStorage.Game.Client.Interface.Utils.LazyFrame
--
--  A grid of cards built only while they can be seen. The canvas that owns one
--  keeps its payload stores (Utils.SortTable), its Filter and its card; this
--  owns the layout (GridView), the shown order (Sequence) and which cards exist
--  (Mounter). Nothing is built until the grid is on screen, only the window's
--  rows are built then, inside a per-frame budget, and cards nobody can see are
--  spent a little later -- so a closed inventory costs nothing at startup and a
--  big one costs no more than a small one.
--
--      self.Lazy = LazyFrame.new(scope, {
--          Scroller = Templates.Canvas(scope, {Bare = true}),
--          Grid = {Columns = 5, PadLeft = 0.02, Gap = 0.024, Aspect = 1},
--          Stores = {State.Stores.Equipped, State.Stores.Normal},
--          Filter = self.Filter,
--          Adapter = {
--              Build = function(Scope, Id) return ItemCell.new(Scope) end,
--              Bind = function(Card, Id, Payload, Previous) ... end,
--              Release = function(Card, Id) ... end,
--          },
--      })
--
--      Lazy:GetCard(Id)            -- the card if it exists; GetCard(Id, true) builds it
--      Lazy:ScrollTo(Id)           -- by arithmetic, no frame wait
--      Lazy:Pin(Id, true)          -- kept built (selected, dragged, hovered)
--      Lazy:Refresh(Id)            -- payload replaced in place: bind it again
--      Lazy:Drop(Id)               -- payload removed: spend its card now
--      Lazy.Mounted / Lazy.Unmounted   -- (Id, Card)
--
--  Config.Eager builds every card at once, as grids always did -- the switch to
--  compare against and to fall back on. See README for the whole contract.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Fusion = require(ReplicatedStorage.Shared.Packages.Fusion)
local VisibleCullState = require(ReplicatedStorage.Client.Interface.Utils.VisibleCullState)

local Types = require(script.Types)
local GridView = require(script.GridView)
local Sequence = require(script.Sequence)
local Mounter = require(script.Mounter)

local peek = Fusion.peek

local ScrollTween = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

export type Config = Types.Config
export type GridSpec = Types.GridSpec
export type Adapter = Types.Adapter

local LazyFrame = {}
LazyFrame.__index = LazyFrame

function LazyFrame.new(scope: Fusion.Scope<any>, Config: Types.Config)
	assert(Config.Scroller and Config.Scroller:IsA("ScrollingFrame"), "[LazyFrame] Config.Scroller must be a ScrollingFrame")
	assert(Config.Adapter and Config.Adapter.Build and Config.Adapter.Bind, "[LazyFrame] Config.Adapter needs Build and Bind")

	local self = setmetatable({}, LazyFrame)

	self.Instance = Config.Scroller
	self.Cleanups = {}
	self.Destroyed = false

	self.Grid = GridView.new(Config.Scroller, Config.Grid)
	self.Sequence = Sequence.new(scope, Config.Stores, Config.Filter)
	self.Mounter = Mounter.new(scope, self.Grid, self.Sequence, Config)

	self.Mounted = self.Mounter.Mounted
	self.Unmounted = self.Mounter.Unmounted

	local Grid, Shown, Mount = self.Grid, self.Sequence, self.Mounter

	Grid:SetCount(Shown.Count)

	table.insert(self.Cleanups, Shown.Rebuilt:Connect(function()
		if Grid:SetCount(Shown.Count) then
			Mount:Replace()
		end

		Mount:Update()
	end))

	table.insert(self.Cleanups, Config.Scroller:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		Mount:Scrolled()
	end))

	Grid.OnResize = function(Moved: boolean)
		if Moved then
			Mount:Replace()
		end

		Mount:Scrolled()
	end

	--  On screen for real: in a PlayerGui, every ancestor visible, not clipped away.
	local Active = Config.Active

	if Active == nil then
		Active = VisibleCullState.new(scope, Config.Scroller).Visible
	end

	if type(Active) == "table" then
		table.insert(self.Cleanups, scope:Observer(Active):onBind(function()
			Mount:SetActive(peek(Active) == true)
		end))
	else
		Mount:SetActive(Active == true)
	end

	Mount:Update()

	table.insert(scope, self)

	return self
end

------------------------------------------------
-- Reading
------------------------------------------------

-- // Id's card if it is built. Realize builds it now and keeps it Hold seconds
-- // past this ask -- what a tutorial mark or a focus panel wants.
function LazyFrame:GetCard(Id: any, Realize: boolean?): Types.Card?
	local Entry = self.Mounter.Entries[Id]

	if Entry ~= nil then
		if Realize and self.Mounter.Holds[Id] ~= nil then
			self.Mounter.Holds[Id] = os.clock() + self.Mounter.HoldTime
		end

		return Entry.Card
	end

	return if Realize then self.Mounter:Realize(Id) else nil
end

function LazyFrame:IsMounted(Id: any): boolean
	return self.Mounter.Entries[Id] ~= nil
end

-- // Id's place among what is shown (1-based), or nil when it is held but filtered
-- // out, or not held.
function LazyFrame:IndexOf(Id: any): number?
	self.Sequence:Flush()

	return self.Sequence.Index[Id]
end

function LazyFrame:IdAt(Index: number): any
	self.Sequence:Flush()

	return self.Sequence.Ids[Index]
end

function LazyFrame:Count(): number
	self.Sequence:Flush()

	return self.Sequence.Count
end

-- // Every built card: Callback(Id, Card).
function LazyFrame:ForEach(Callback: (any, Types.Card) -> ())
	for Id, Entry in self.Mounter.Entries do
		Callback(Id, Entry.Card)
	end
end

function LazyFrame:Stats(): {[string]: number}
	local Built, Lingering = 0, 0

	for _, Entry in self.Mounter.Entries do
		Built += 1

		if Entry.Since ~= nil then
			Lingering += 1
		end
	end

	return {Shown = self.Sequence.Count, Built = Built, Lingering = Lingering, Queued = #self.Mounter.Queue}
end

------------------------------------------------
-- Writing
------------------------------------------------

function LazyFrame:Pin(Id: any, On: boolean)
	self.Mounter:Pin(Id, On)

	return self
end

function LazyFrame:Refresh(Id: any)
	self.Mounter:Refresh(Id)

	return self
end

function LazyFrame:Drop(Id: any): Types.Card?
	return self.Mounter:Drop(Id)
end

function LazyFrame:SetColumns(Columns: number)
	if self.Grid:SetColumns(Columns) then
		self.Mounter:Replace()
		self.Mounter:Update()
	end

	return self
end

function LazyFrame:SetEager(Eager: boolean)
	self.Mounter:SetEager(Eager)

	return self
end

-- // The order settled and every queued card built, now. For a caller (or a test)
-- // that must see the finished grid this frame.
function LazyFrame:Flush()
	self.Sequence:Flush()
	self.Mounter:Update()
	self.Mounter:BuildAll()

	return self
end

-- // Centre Id's row in the window. False when Id is not shown.
function LazyFrame:ScrollTo(Id: any, Instant: boolean?): boolean
	local Index = self:IndexOf(Id)

	if Index == nil then
		return false
	end

	local Scroller = self.Instance
	local Target = Vector2.new(Scroller.CanvasPosition.X, self.Grid:CentreOf(Index))

	if self.Tween ~= nil then
		self.Tween:Cancel()
		self.Tween = nil
	end

	if Instant then
		Scroller.CanvasPosition = Target
	else
		self.Tween = TweenService:Create(Scroller, ScrollTween, {CanvasPosition = Target})
		self.Tween:Play()
	end

	return true
end

function LazyFrame:Destroy()
	if self.Destroyed then
		return
	end

	self.Destroyed = true

	for _, Cleanup in self.Cleanups do
		if type(Cleanup) == "function" then
			Cleanup()
		else
			Cleanup:Disconnect()
		end
	end

	table.clear(self.Cleanups)

	if self.Tween ~= nil then
		self.Tween:Cancel()
	end

	self.Grid:Destroy()
	self.Mounter:Destroy()
	self.Sequence:Destroy()
end

return LazyFrame
