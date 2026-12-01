--  ReplicatedStorage.Game.Client.Interface.Utils.LazyFrame.Mounter
--
--  Which ids have a real card. WANTED is the window's cells, Buffer rows either
--  side, while the grid is on screen -- plus pins, and holds (GetCard(Id, true)).
--  A wanted id with no card is queued nearest the window's middle first and built
--  inside Budget a frame, at least one, with a skeleton in its cell meanwhile. A
--  card nobody wants lingers -- Linger while the grid is up, CloseLinger once it
--  is not -- and is then spent through LazyCleanup. A card whose payload is gone
--  goes at once.
--
--  At rest (everything wanted built, nothing lingering) no frame runs at all.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LemonSignal = require(ReplicatedStorage.Shared.Packages.LemonSignal)
local LazyCleanup = require(ReplicatedStorage.Client.Interface.Utils.LazyCleanup)

--  Seconds between linger checks while something lingers.
local SWEEP = 0.25

local Mounter = {}
Mounter.__index = Mounter

function Mounter.new(scope, Grid, Sequence, Config)
	local self = setmetatable({}, Mounter)

	--  Cards live in a scope of their own, so spending one searches only cards.
	self.CardScope = scope:innerScope()
	self.Grid = Grid
	self.Sequence = Sequence
	self.Adapter = Config.Adapter

	self.Eager = Config.Eager == true
	self.Buffer = Config.Buffer or 1
	self.Budget = Config.Budget or 0.004
	self.Linger = Config.Linger or 2
	self.CloseLinger = Config.CloseLinger or 20
	self.HoldTime = Config.Hold or 10

	self.Active = false
	self.Entries = {} --[Id] = {Card, Scope, Payload, Index, Since}
	self.Pins = {} --[Id] = count
	self.Holds = {} --[Id] = deadline
	self.Queue = {} --ids, nearest the window's middle first
	self.Skeletons = {} --[Id] = frame standing in its cell
	self.Spare = {}
	self.First, self.Last = 1, 0
	self.NextSweep = 0
	self.Connection = nil
	self.Destroyed = false

	self.Mounted = LemonSignal.new() --(Id, Card)
	self.Unmounted = LemonSignal.new() --(Id, Card)

	return self
end

------------------------------------------------

function Mounter:_Put(Entry, Index: number)
	Entry.Index = Index

	if Index > 0 then
		self.Grid:Place(Entry.Card.Instance, Index)
	end

	Entry.Card.Instance.Visible = Index > 0
end

function Mounter:_Skeleton(Id, Index: number)
	local Frame = self.Skeletons[Id]

	if Frame == nil then
		Frame = table.remove(self.Spare) or self.Adapter.Skeleton(self.CardScope)
		Frame.Parent = self.Grid.Scroller
		self.Skeletons[Id] = Frame
	end

	self.Grid:Place(Frame, Index)
	Frame.Visible = true
end

function Mounter:_Unskeleton(Id)
	local Frame = self.Skeletons[Id]

	if Frame ~= nil then
		self.Skeletons[Id] = nil
		Frame.Visible = false
		table.insert(self.Spare, Frame)
	end
end

function Mounter:_Mount(Id)
	local Existing = self.Entries[Id]
	local Payload = self.Sequence:Get(Id)

	if Existing ~= nil or Payload == nil then
		return Existing
	end

	local Scope = self.CardScope:innerScope()
	local Card = self.Adapter.Build(Scope, Id)
	local Entry = {Card = Card, Scope = Scope, Payload = Payload, Index = -1, Since = nil}

	self.Entries[Id] = Entry
	self.Adapter.Bind(Card, Id, Payload, nil)
	self:_Put(Entry, self.Sequence.Index[Id] or 0)
	self:_Unskeleton(Id)

	Card.Instance.Parent = self.Grid.Scroller

	self.Mounted:Fire(Id, Card)

	return Entry
end

function Mounter:_Unmount(Id)
	local Entry = self.Entries[Id]

	if Entry == nil then
		return nil
	end

	self.Entries[Id] = nil

	if self.Adapter.Release ~= nil then
		self.Adapter.Release(Entry.Card, Id)
	end

	local At = table.find(self.CardScope, Entry.Scope)

	if At ~= nil then
		table.remove(self.CardScope, At)
	end

	LazyCleanup.Queue(Entry.Scope, Entry.Card.Instance)

	self.Unmounted:Fire(Id, Entry.Card)

	return Entry.Card
end

------------------------------------------------

-- // Work out what is wanted, and queue, move, keep or start lingering to match.
function Mounter:Update()
	if self.Destroyed then
		return
	end

	local Sequence = self.Sequence
	local Index = Sequence.Index
	local Wanted = {}
	local Now = os.clock()
	local Centre = 0

	if self.Eager then
		for K, Id in Sequence.Ids do
			Wanted[Id] = K
		end
	elseif self.Active then
		local First, Last = self.Grid:Range(self.Buffer)

		self.First, self.Last = First, Last
		Centre = (First + Last) / 2

		for K = First, Last do
			Wanted[Sequence.Ids[K]] = K
		end
	end

	for Id in self.Pins do
		Wanted[Id] = Wanted[Id] or Index[Id] or 0
	end

	for Id, Deadline in self.Holds do
		if Deadline < Now then
			self.Holds[Id] = nil
		else
			Wanted[Id] = Wanted[Id] or Index[Id] or 0
		end
	end

	for Id, Entry in self.Entries do
		if Sequence:Get(Id) == nil then
			self:_Unmount(Id)
		else
			if Wanted[Id] ~= nil then
				Entry.Since = nil
			elseif Entry.Since == nil then
				Entry.Since = Now
			end

			if (Index[Id] or 0) ~= Entry.Index then
				self:_Put(Entry, Index[Id] or 0)
			end
		end
	end

	local Queue = {}

	for Id in Wanted do
		if self.Entries[Id] == nil and Sequence:Get(Id) ~= nil then
			table.insert(Queue, Id)
		end
	end

	table.sort(Queue, function(A, B)
		return math.abs((Index[A] or math.huge) - Centre) < math.abs((Index[B] or math.huge) - Centre)
	end)

	self.Queue = Queue

	if self.Eager then
		self:BuildAll()
	elseif self.Adapter.Skeleton ~= nil then
		local Queued = {}

		for _, Id in Queue do
			Queued[Id] = true

			if (Index[Id] or 0) > 0 then
				self:_Skeleton(Id, Index[Id])
			end
		end

		for Id in self.Skeletons do
			if not Queued[Id] then
				self:_Unskeleton(Id)
			end
		end
	end

	self:_Wake()
end

-- // The window may have moved; only a new range does any work.
function Mounter:Scrolled()
	if self.Eager or not self.Active then
		return
	end

	local First, Last = self.Grid:Range(self.Buffer)

	if First ~= self.First or Last ~= self.Last then
		self:Update()
	end
end

-- // Every card and skeleton placed again: Extent or the columns moved.
function Mounter:Replace()
	for _, Entry in self.Entries do
		self:_Put(Entry, Entry.Index)
	end

	for Id, Frame in self.Skeletons do
		local Index = self.Sequence.Index[Id]

		if Index ~= nil then
			self.Grid:Place(Frame, Index)
		end
	end
end

function Mounter:SetActive(Active: boolean)
	if self.Active ~= Active then
		self.Active = Active
		self:Update()
	end
end

function Mounter:BuildAll()
	local Queue = self.Queue

	self.Queue = {}

	for _, Id in Queue do
		self:_Mount(Id)
	end
end

------------------------------------------------

function Mounter:_Wake()
	if self.Connection == nil and (#self.Queue > 0 or next(self.Holds) ~= nil or self:_Lingering()) then
		self.Connection = RunService.Heartbeat:Connect(function()
			self:_Step()
		end)
	end
end

function Mounter:_Lingering(): boolean
	for _, Entry in self.Entries do
		if Entry.Since ~= nil then
			return true
		end
	end

	return false
end

function Mounter:_Step()
	local Deadline = os.clock() + self.Budget
	local Queue = self.Queue

	while #Queue > 0 do
		self:_Mount(table.remove(Queue, 1))

		if os.clock() >= Deadline then
			break
		end
	end

	local Now = os.clock()

	if Now >= self.NextSweep then
		self.NextSweep = Now + SWEEP

		local Wait = if self.Active then self.Linger else self.CloseLinger

		for Id, Entry in self.Entries do
			if Entry.Since ~= nil and Now - Entry.Since >= Wait then
				self:_Unmount(Id)
			end
		end

		for _, Expiry in self.Holds do
			if Expiry < Now then
				self:Update()

				break
			end
		end
	end

	if #self.Queue == 0 and next(self.Holds) == nil and not self:_Lingering() and self.Connection ~= nil then
		self.Connection:Disconnect()
		self.Connection = nil
	end
end

------------------------------------------------

function Mounter:Pin(Id, On: boolean)
	self.Pins[Id] = if On then (self.Pins[Id] or 0) + 1 elseif (self.Pins[Id] or 0) > 1 then self.Pins[Id] - 1 else nil
	self:Update()
end

-- // A card now, kept Hold seconds past the last ask. Nil when nothing is held under Id.
function Mounter:Realize(Id)
	if self.Sequence:Get(Id) == nil then
		return nil
	end

	self.Holds[Id] = os.clock() + self.HoldTime

	local Entry = self:_Mount(Id)

	if Entry ~= nil then
		Entry.Since = nil
	end

	self:_Wake()

	return Entry and Entry.Card
end

-- // The card bound again with the payload held now.
function Mounter:Refresh(Id)
	local Entry = self.Entries[Id]
	local Payload = self.Sequence:Get(Id)

	if Entry ~= nil and Payload ~= nil then
		self.Adapter.Bind(Entry.Card, Id, Payload, Entry.Payload)
		Entry.Payload = Payload
	end
end

-- // Gone for good: unmounted now, pins and holds forgotten. The card, if there was one.
function Mounter:Drop(Id)
	self.Pins[Id] = nil
	self.Holds[Id] = nil
	self:_Unskeleton(Id)

	return self:_Unmount(Id)
end

function Mounter:SetEager(Eager: boolean)
	self.Eager = Eager
	self:Update()
end

function Mounter:Destroy()
	if self.Destroyed then
		return
	end

	self.Destroyed = true

	if self.Connection ~= nil then
		self.Connection:Disconnect()
		self.Connection = nil
	end

	table.clear(self.Entries)
	table.clear(self.Queue)
	self.Mounted:Destroy()
	self.Unmounted:Destroy()
end

return Mounter
