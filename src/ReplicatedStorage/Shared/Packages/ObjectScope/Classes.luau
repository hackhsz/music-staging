--  ReplicatedStorage.Game.Shared.Network.ObjectScope.Classes
--
--  Flattens the ObjectMap into address <-> id pairs and pulls each class's
--  Definition. Runs once per side, before the client requests data.

local Definition = require(script.Parent.Definition)
local Log = require(script.Parent.Log)
local ObjectMap = require(script.Parent.ObjectMap)

----------------------------------------------------------

export type Entry = {
	Address: string,
	Id: number,
	Class: any,
	Definition: any,
}

local Classes = {}

local Loaded = false
local ById: {Entry} = {}
local ByAddress: {[string]: Entry} = {}
local Addresses: {string} = {}

----------------------------------------------------------

local function Flatten(Node: any, Prefix: string, Out: {[string]: ModuleScript})
	for Key, Value in pairs(Node) do
		local Address = if Prefix == "" then tostring(Key) else `{Prefix}.{tostring(Key)}`

		if typeof(Value) == "Instance" then
			if not Value:IsA("ModuleScript") then
				Log.Error(`ObjectMap entry "%s" is a %s -- entries must be ModuleScripts`, Address, Value.ClassName)
			end

			Out[Address] = Value
		elseif type(Value) == "table" then
			Flatten(Value, Address, Out)
		else
			Log.Error(`ObjectMap entry "%s" is a %s -- expected a ModuleScript or a nested table`, Address, typeof(Value))
		end
	end
end

----------------------------------------------------------

function Classes.Load()
	if Loaded then
		return
	end

	Loaded = true

	local Modules = {}
	Flatten(ObjectMap, "", Modules)

	for Address in pairs(Modules) do
		table.insert(Addresses, Address)
	end

	--  Ids come from this order and nothing else crosses the wire, so a mismatch
	--  here would construct the wrong class on the client without erroring.
	table.sort(Addresses)

	for Id, Address in ipairs(Addresses) do
		local Class = require(Modules[Address]) :: any

		if type(Class) ~= "table" or type(Class.new) ~= "function" then
			Log.Error(`ObjectMap class "%s" must return a table with a .new(Replicator) constructor`, Address)
		end

		local ClassDefinition = Definition.Get(Address)

		if ClassDefinition == nil then
			Log.Error(
				`ObjectMap class "%s" never called Definition.new("%s") -- declare its ReplicatedValues at module scope`,
				Address,
				Address
			)
		end

		ClassDefinition:Freeze()

		local Entry: Entry = {
			Address = Address,
			Id = Id,
			Class = Class,
			Definition = ClassDefinition,
		}

		ById[Id] = Entry
		ByAddress[Address] = Entry
	end
end

function Classes.IsLoaded(): boolean
	return Loaded
end

function Classes.All(): {Entry}
	return ById
end

function Classes.FromId(Id: any): Entry?
	if type(Id) ~= "number" then
		return nil
	end

	return ById[Id]
end

function Classes.FromAddress(Address: string): Entry?
	return ByAddress[Address]
end

function Classes.AddressList(): string
	if #Addresses == 0 then
		return "(ObjectMap is empty)"
	end

	return table.concat(Addresses, ", ")
end

----------------------------------------------------------

return Classes
