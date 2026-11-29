--  ReplicatedStorage.Game.Client.Interface.Utils.LazyFrame.Sequence
--
--  What the grid shows, in order: every store's IndexTable in lane order, less
--  whatever the Filter hides. Two plain tables -- Ids[k] and Index[Id] -- so
--  every question a grid asks (what is at k, where is Id, how many) is a lookup.
--
--  Rebuilt, never patched: a pass is one walk over arrays the SortTables already
--  keep sorted. Coalesced to one pass a frame, so a bulk import, a sort swap and
--  a filter keystroke landing together cost one walk. It listens to each store's
--  Layout, which moves only when the order does -- a payload replaced in place
--  rebuilds nothing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LemonSignal = require(ReplicatedStorage.Shared.Packages.LemonSignal)

local Sequence = {}
Sequence.__index = Sequence

function Sequence.new(scope, Stores: {any}, Filter: any?)
	local self = setmetatable({}, Sequence)

	self.Stores = Stores
	self.Filter = Filter

	self.Ids = {}
	self.Index = {}
	self.Count = 0

	self.Dirty = false
	self.Queued = false
	self.Destroyed = false

	--  () after every pass.
	self.Rebuilt = LemonSignal.new()

	self.Cleanups = {}

	local function Invalidate()
		self:Invalidate()
	end

	for _, Store in Stores do
		table.insert(self.Cleanups, scope:Observer(Store.Layout):onChange(Invalidate))
	end

	if Filter ~= nil then
		table.insert(self.Cleanups, Filter.VisibilityChanged:Connect(Invalidate))
	end

	self:Rebuild()

	return self
end

function Sequence:Invalidate()
	self.Dirty = true

	if self.Queued or self.Destroyed then
		return
	end

	self.Queued = true

	task.defer(function()
		self.Queued = false

		if self.Dirty and not self.Destroyed then
			self:Rebuild()
		end
	end)
end

-- // A pass now if one is owed -- for a caller that must read the order this frame.
function Sequence:Flush()
	if self.Dirty then
		self:Rebuild()
	end
end

function Sequence:Rebuild()
	local Ids, Index, Count = {}, {}, 0
	local Filter = self.Filter

	for _, Store in self.Stores do
		for _, Id in Store.IndexTable do
			if Filter == nil or Filter:IsVisible(Id) then
				Count += 1
				Ids[Count] = Id
				Index[Id] = Count
			end
		end
	end

	self.Ids, self.Index, self.Count = Ids, Index, Count
	self.Dirty = false

	self.Rebuilt:Fire()
end

-- // The payload held under Id, whichever lane has it; nil when none does.
function Sequence:Get(Id: any): any
	for _, Store in self.Stores do
		local Item = Store.PrimaryTable[Id]

		if Item ~= nil then
			return Item
		end
	end

	return nil
end

function Sequence:Destroy()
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
	self.Rebuilt:Destroy()
end

return Sequence
