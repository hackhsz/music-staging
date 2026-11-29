-- // An instance given a permanent identity, so it can be named across the wire
-- // without sending a reference to it.
--
-- The id is the tag. That makes GetInstanceAddedSignal fire for exactly one
-- instance instead of for every collected instance in the game, and turns Search
-- into a lookup rather than a scan -- a shared tag would wake every live handle
-- on every stream event.
--
-- Nothing is ever unregistered. The tag lives on the instance, so it dies when the
-- instance does, and there is no ownership to get wrong when two fields name the
-- same thing. Handles are a different matter: each one holds connections and has
-- to be destroyed by whoever made it.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--------------------------------------------------

local collector = require(script.Parent.collector)

--------------------------------------------------

--  Prefixed so a minted id can never collide with a hand-written tag like
--  "UnitRig", and monotonic rather than a UUID because an instance does not
--  outlive the server that made it.
local Prefix = "pc"
local NextId = 0

--------------------------------------------------

local persistentcollector = {}

persistentcollector.Key = collector.Key

--------------------------------------------------

-- // The id an instance already carries, or nil if it has never been wrapped.
function persistentcollector.idOf(Subject: Instance): string?
	local Id = Subject:GetAttribute(collector.Key)

	return if type(Id) == "string" then Id else nil
end

-- // A handle for an id, whether or not the instance is here yet.
function persistentcollector.resolve(Id: string)
	return collector.new(Id, Id)
end

-- // Identity for an instance, minted once and reused forever after. Safe to call
-- // on the same instance any number of times from any number of places.
function persistentcollector.wrap(Subject: Instance)
	assert(typeof(Subject) == "Instance", "[persistentcollector] wrap expects an Instance")

	local Id = persistentcollector.idOf(Subject)

	if Id == nil then
		NextId += 1
		Id = Prefix .. NextId

		--  Attribute before tag, as collector does: the tag is what wakes every
		--  listening handle, so the id has to be readable by the time it lands.
		collector.register(Subject, Id, Id)
	elseif not CollectionService:HasTag(Subject, Id) then
		--  Registered by something else under its own tag -- an entity's rig
		--  carries its UniqueID under "EntityRig". The handle below finds an
		--  instance by its id AS a tag, so the id is added as one; the other tag
		--  stays, and a tag replicates, so a client resolves it the same way.
		CollectionService:AddTag(Subject, Id)
	end

	return persistentcollector.resolve(Id :: string)
end

-- // How many ids this server has minted. For tests and debug readouts.
function persistentcollector.minted(): number
	return NextId
end

--------------------------------------------------

return persistentcollector
