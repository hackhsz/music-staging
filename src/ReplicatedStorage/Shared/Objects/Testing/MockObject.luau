--  Shared.Objects.Testing.MockObject
--
--  Test class for ObjectScope. Exercises a flat field, a nested field, an
--  array field, and both write paths (single Set and grouped SetMany).
--
--  Requires Definition/Types directly rather than the ObjectScope root so the
--  declaration can be loaded without pulling in Replica.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ObjectScope = ReplicatedStorage.Shared.Packages.ObjectScope

local Definition = require(ObjectScope.Definition)
local Types = require(ObjectScope.Types)

--  Deliberately mixed: the sized and native types ride ByteNet, the three
--  composites fall back to the legacy Replica remote.
Definition.new("Testing.MockObject")
	:ReplicatedValue("Name", Types.String, "Mock")
	:ReplicatedValue("Health", Types.UInt8, 100)
	:ReplicatedValue("Alive", Types.Boolean, true)
	:ReplicatedValue("Counter", Types.Int32, 0)
	:ReplicatedValue("Position", Types.Vector3)
	:ReplicatedValue("Stats.Stamina", Types.UInt8, 50)
	:ReplicatedValue("Stats.Speed", Types.Float32, 16)
	:ReplicatedValue("Tags", Types.Array(Types.String))
	:ReplicatedValue("Owner", Types.Optional(Types.Instance))
	--  The same instance both ways: Owner is a hard reference that dies with
	--  streaming, Subject is a collector id that resolves whenever it arrives.
	:ReplicatedValue("Subject", Types.CollectedInstance)
	:ReplicatedValue("Tint", Types.Color3)

local MockObject = {}
MockObject.__index = MockObject

--  Off by default so a stress run does not drown the output.
MockObject.Verbose = false

function MockObject.new(Replicator)
	local self = setmetatable({}, MockObject)

	self.Replicator = Replicator
	self.Connections = {}
	self.Destroyed = false

	if not RunService:IsServer() then
		table.insert(
			self.Connections,
			self:OnSet("**", function(NewValue, OldValue, Key)
				if MockObject.Verbose then
					print(`[MockObject {Replicator.UniqueID}] {Key}: {tostring(OldValue)} -> {tostring(NewValue)}`)
				end
			end)
		)
	end

	return self
end

function MockObject:Damage(Amount: number)
	local Health = math.max(self:Get("Health") - Amount, 0)

	self:SetMany({
		Health = Health,
		Alive = Health > 0,
	})
end

function MockObject:Sprint(Cost: number)
	self:SetMany({
		["Stats.Stamina"] = math.max(self:Get("Stats.Stamina") - Cost, 0),
		["Stats.Speed"] = 24,
	})
end

--  Crosses both transports in one call: Counter and Position ride ByteNet while
--  Tags goes out on the legacy remote.
function MockObject:Mark(Tag: string, At: Vector3)
	local Tags = table.clone(self:Get("Tags"))
	table.insert(Tags, Tag)

	self:SetMany({
		Counter = self:Get("Counter") + 1,
		Position = At,
		Tags = Tags,
	})
end

function MockObject:AddTag(Tag: string)
	local Tags = table.clone(self:Get("Tags"))
	table.insert(Tags, Tag)

	self:Set("Tags", Tags)
end

function MockObject:Describe(): string
	return `{self:Get("Name")} | HP {self:Get("Health")} | Stamina {self:Get("Stats.Stamina")} | Tags {#self:Get("Tags")}`
end

function MockObject:Destroy()
	self.Destroyed = true

	for _, Connection in self.Connections do
		Connection:Disconnect()
	end

	table.clear(self.Connections)
end

return MockObject
