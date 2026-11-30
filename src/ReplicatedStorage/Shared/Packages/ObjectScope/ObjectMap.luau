--  Shared.Packages.ObjectScope.ObjectMap (Dance Dance Step)
--
--  Address book of every class ObjectScope can construct. Nest freely; the
--  address is the dotted path to the entry. Entries must be ModuleScripts the
--  client can require, kept under ReplicatedStorage.Shared.Objects with a folder
--  per namespace, so an address and the path it lives at read identically.
--
--  Only the class id crosses the wire, and ids come from sorting these
--  addresses -- so this table must resolve identically on server and client.
--  Never register a class on one side only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Objects = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Objects")

return {
	Testing = {
		MockObject = Objects.Testing.MockObject,
	},
}
