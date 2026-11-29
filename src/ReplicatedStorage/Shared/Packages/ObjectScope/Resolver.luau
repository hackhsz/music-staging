--  ReplicatedStorage.Game.Shared.Network.ObjectScope.Resolver
--
--  The object registry, and the machinery that turns a replicated id back into
--  the object it names.
--
--  A reference crosses the wire as a Nid and nothing else, so three things have
--  to be tracked here rather than by whoever holds the reference:
--
--    * which objects exist, by UniqueID and by Nid
--    * who is waiting on an id that has not arrived yet -- creation order is not
--      guaranteed, so a forward reference is normal rather than an error
--    * who points at whom, so membership can be read off the referred-to side
--      without scanning every object
--
--  Watchers are keyed by the id they wait on, so constructing an object wakes
--  only the references that name it. Nothing here walks a global listener list.

local Log = require(script.Parent.Log)

----------------------------------------------------------

export type Disconnect = () -> ()

local Resolver = {}

local Handles = {}    -- [UniqueID] = Handle
local ByNid = {}      -- [Nid] = Handle
local Watchers = {}   -- [Nid] = { [Token] = Callback }
local Referrers = {}  -- [Nid] = { [Referrer] = FieldKey }
local RefWatchers = {} -- [Nid] = { [Token] = Callback }

local NextToken = 0

----------------------------------------------------------

local function Token(): number
	NextToken += 1
	return NextToken
end

local function Notify(Bucket, ...)
	if Bucket == nil then
		return
	end

	--  Copied before iterating: a callback is free to disconnect itself, or to
	--  write a reference that adds another watcher for the same id.
	local Snapshot = table.clone(Bucket)

	for _, Callback in pairs(Snapshot) do
		Callback(...)
	end
end

----------------------------------------------------------
-- Registry
----------------------------------------------------------

function Resolver.Register(Handle)
	local UniqueID = Handle.UniqueID

	if Handles[UniqueID] ~= nil and Handles[UniqueID] ~= Handle then
		Log.Error(`UniqueID "%s" is already registered`, UniqueID)
	end

	Handles[UniqueID] = Handle

	if Handle.Nid ~= nil then
		ByNid[Handle.Nid] = Handle
		Notify(Watchers[Handle.Nid], Handle)
	end
end

function Resolver.Unregister(Handle)
	Handles[Handle.UniqueID] = nil

	if Handle.Nid == nil then
		return
	end

	if ByNid[Handle.Nid] == Handle then
		ByNid[Handle.Nid] = nil
	end

	--  Referrers are left pointing at a dead id on purpose. Nid is monotonic and
	--  never recycled, so the reference simply reads nil forever rather than ever
	--  resolving to a different object.
	Notify(Watchers[Handle.Nid], nil)
end

function Resolver.FromNid(Nid: number?)
	if Nid == nil or Nid == 0 then
		return nil
	end

	return ByNid[Nid]
end

function Resolver.FromUniqueID(UniqueID: string?)
	if UniqueID == nil then
		return nil
	end

	return Handles[UniqueID]
end

function Resolver.All(): {[string]: any}
	return table.clone(Handles)
end

function Resolver.ByAddress(Address: string): {any}
	local Result = {}

	for _, Handle in pairs(Handles) do
		if Handle.Address == Address then
			table.insert(Result, Handle)
		end
	end

	return Result
end

function Resolver.Count(): number
	local Total = 0

	for _ in pairs(Handles) do
		Total += 1
	end

	return Total
end

----------------------------------------------------------
-- Waiting on an id
----------------------------------------------------------

--  Fires immediately if the object is already here, then again on every later
--  arrival or loss of that id. Returns a disconnect.
function Resolver.Watch(Nid: number, Callback: (any) -> ()): Disconnect
	local Bucket = Watchers[Nid]

	if Bucket == nil then
		Bucket = {}
		Watchers[Nid] = Bucket
	end

	local Key = Token()
	Bucket[Key] = Callback

	return function()
		local Live = Watchers[Nid]

		if Live == nil then
			return
		end

		Live[Key] = nil

		if next(Live) == nil then
			Watchers[Nid] = nil
		end
	end
end

----------------------------------------------------------
-- Who points at whom
----------------------------------------------------------

function Resolver.Link(Referrer, FieldKey: string, Nid: number)
	local Bucket = Referrers[Nid]

	if Bucket == nil then
		Bucket = {}
		Referrers[Nid] = Bucket
	end

	local Existing = Bucket[Referrer]

	if Existing == nil then
		Bucket[Referrer] = {[FieldKey] = true}
	else
		Existing[FieldKey] = true
	end

	Notify(RefWatchers[Nid], Nid)
end

function Resolver.Unlink(Referrer, FieldKey: string, Nid: number)
	local Bucket = Referrers[Nid]

	if Bucket == nil then
		return
	end

	local Fields = Bucket[Referrer]

	if Fields == nil then
		return
	end

	Fields[FieldKey] = nil

	if next(Fields) == nil then
		Bucket[Referrer] = nil
	end

	if next(Bucket) == nil then
		Referrers[Nid] = nil
	end

	Notify(RefWatchers[Nid], Nid)
end

--  Everything pointing at this id, optionally narrowed to one field so a group
--  reading its members is not handed something that merely targets it.
function Resolver.Referrers(Nid: number, FieldKey: string?, Address: string?): {any}
	local Bucket = Referrers[Nid]
	local Result = {}

	if Bucket == nil then
		return Result
	end

	for Referrer, Fields in pairs(Bucket) do
		if FieldKey ~= nil and not Fields[FieldKey] then
			continue
		end

		if Address ~= nil and Referrer.Address ~= Address then
			continue
		end

		table.insert(Result, Referrer)
	end

	return Result
end

function Resolver.WatchReferrers(Nid: number, Callback: (number) -> ()): Disconnect
	local Bucket = RefWatchers[Nid]

	if Bucket == nil then
		Bucket = {}
		RefWatchers[Nid] = Bucket
	end

	local Key = Token()
	Bucket[Key] = Callback

	return function()
		local Live = RefWatchers[Nid]

		if Live == nil then
			return
		end

		Live[Key] = nil

		if next(Live) == nil then
			RefWatchers[Nid] = nil
		end
	end
end

----------------------------------------------------------

--  Test seam. Nothing in the running game should call this.
function Resolver._Reset()
	table.clear(Handles)
	table.clear(ByNid)
	table.clear(Watchers)
	table.clear(Referrers)
	table.clear(RefWatchers)
end

----------------------------------------------------------

return Resolver
