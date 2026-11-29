--!strict

local Path = {}

export type PathValue = {string | number} | string
export type PathObject = {string | number}

export type NodeInfo = {
	Path: {string | number},
	PathString: string,
	Key: string | number?,
	Value: any,
	Parent: any?,
	Depth: number,
	Type: string,
}

export type ExploreOptions = {
	MaxDepth: number?,
	IncludeRoot: boolean?,
	IncludeInstanceChildren: boolean?,
	IncludeTableChildren: boolean?,
}

local DEFAULT_SEPARATOR = "."

local PathMeta = {}
PathMeta.__index = PathMeta

local function CopyArray(Array: {any}): {any}
	local Result = table.create(#Array)

	for Index, Value in Array do
		Result[Index] = Value
	end

	return Result
end

local function MaybeNumber(Value: string): string | number
	local NumberValue = tonumber(Value)

	if NumberValue ~= nil and tostring(NumberValue) == Value then
		return NumberValue
	end

	return Value
end

--  Coercion is opt-in: "1" stays a string unless a caller asks for numbers,
--  because replicated data paths are compared and keyed as text.
local function NormalizeSegments(PathValue: any, Coerce: boolean?): {string | number}
	if typeof(PathValue) == "table" then
		return CopyArray(PathValue)
	end

	if typeof(PathValue) == "number" then
		return {PathValue}
	end

	if typeof(PathValue) ~= "string" then
		error(`Path must be string, number, or table, got {typeof(PathValue)}`, 3)
	end

	local Result = {}

	for Part in string.gmatch(PathValue, "[^%.%/]+") do
		table.insert(Result, if Coerce then MaybeNumber(Part) else Part)
	end

	return Result
end

local function BuildPath(Coerce: boolean?, Values: {any}): {string | number}
	local Result = {}

	for _, Value in Values do
		if Value == nil then
			continue
		end

		local Parts = NormalizeSegments(Value, Coerce)

		for _, Part in Parts do
			table.insert(Result, Part)
		end
	end

	return Result
end

local function CreatePath(PathValue: any): PathObject
	return setmetatable(CopyArray(PathValue), PathMeta) :: any
end

local function Read(Object: any, Key: any): any
	if Object == nil then
		return nil
	end

	if typeof(Object) == "table" then
		local Value = Object[Key]

		if Value ~= nil then
			return Value
		end

		if typeof(Key) == "string" then
			local NumberKey = tonumber(Key)

			if NumberKey ~= nil then
				return Object[NumberKey]
			end
		end

		return nil
	end

	if typeof(Object) == "Instance" then
		local Child = Object:FindFirstChild(tostring(Key))

		if Child then
			return Child
		end

		local Success, Value = pcall(function()
			return Object[Key]
		end)

		if Success then
			return Value
		end

		return nil
	end

	return nil
end

local function Write(Object: any, Key: any, Value: any)
	if Object == nil then
		error("Cannot write into nil object", 3)
	end

	if typeof(Object) == "table" then
		Object[Key] = Value
		return
	end

	if typeof(Object) == "Instance" then
		local Success = pcall(function()
			Object[Key] = Value
		end)

		if Success then
			return
		end

		if typeof(Value) == "Instance" then
			Value.Name = tostring(Key)
			Value.Parent = Object
			return
		end

		error(`Cannot write key "{tostring(Key)}" into Instance "{Object:GetFullName()}"`, 3)
	end

	error(`Cannot write key "{tostring(Key)}" into {typeof(Object)}`, 3)
end

local function PushPath(BasePath: {string | number}, Key: string | number): {string | number}
	local NewPath = CopyArray(BasePath)
	table.insert(NewPath, Key)
	return NewPath
end

--  `*` matches exactly one segment, `**` matches zero or more.
local function MatchSegments(Pattern: {string | number}, Target: {string | number}, PatternIndex: number, TargetIndex: number): boolean
	while true do
		local PatternSegment = Pattern[PatternIndex]
		local TargetSegment = Target[TargetIndex]

		if PatternSegment == nil then
			return TargetSegment == nil
		end

		if PatternSegment == "**" then
			if PatternIndex == #Pattern then
				return true
			end

			for SkipTo = TargetIndex, #Target + 1 do
				if MatchSegments(Pattern, Target, PatternIndex + 1, SkipTo) then
					return true
				end
			end

			return false
		end

		if TargetSegment == nil then
			return false
		end

		local PatternText = tostring(PatternSegment)

		if PatternText ~= "*" and PatternText ~= tostring(TargetSegment) then
			return false
		end

		PatternIndex += 1
		TargetIndex += 1
	end
end

function PathMeta.__add(Left: any, Right: any): PathObject
	return CreatePath(BuildPath(false, {Left, Right}))
end

function PathMeta.__tostring(PathValue: PathObject): string
	return Path.ToString(PathValue)
end

function PathMeta:Join(...: any): PathObject
	return CreatePath(BuildPath(false, {self, ...}))
end

function PathMeta:ToString(Separator: string?): string
	return Path.ToString(self, Separator)
end

function PathMeta:Raw(): {string | number}
	return CopyArray(self)
end

function PathMeta:Parent(): (PathObject, string | number?)
	local ParentPath, Key = Path.Parent(self)
	return CreatePath(ParentPath), Key
end

function Path.new(...: any): PathObject
	return CreatePath(BuildPath(false, {...}))
end

function Path.IsPath(PathValue: any): boolean
	return typeof(PathValue) == "table" and getmetatable(PathValue) == PathMeta
end

function Path.Normalize(PathValue: PathValue, CoerceNumbers: boolean?): {string | number}
	return BuildPath(CoerceNumbers, {PathValue})
end

--  A string path's default spelling never changes, and the same few are asked for
--  every frame (cooldown keys, field lookups), so each is worked out once and kept,
--  bounded like the read cache below. A table path is joined as given, uncopied.
local JoinCache: {[string]: string} = {}
local JoinCount = 0
local JOIN_CACHE_MAX = 4096

function Path.ToString(PathValue: PathValue, Separator: string?): string
	local Default = Separator == nil or Separator == DEFAULT_SEPARATOR

	if Default and typeof(PathValue) == "string" then
		local Cached = JoinCache[PathValue]

		if Cached ~= nil then
			return Cached
		end
	end

	local Parts = if typeof(PathValue) == "table" then PathValue else Path.Normalize(PathValue)
	local StringParts = table.create(#Parts)

	for Index, Value in Parts do
		StringParts[Index] = tostring(Value)
	end

	local Joined = table.concat(StringParts, Separator or DEFAULT_SEPARATOR)

	if Default and typeof(PathValue) == "string" then
		if JoinCount >= JOIN_CACHE_MAX then
			table.clear(JoinCache)
			JoinCount = 0
		end

		JoinCache[PathValue] = Joined
		JoinCount += 1
	end

	return Joined
end

function Path.Join(...: any): PathObject
	return CreatePath(BuildPath(false, {...}))
end

function Path.Parent(PathValue: PathValue): ({string | number}, string | number?)
	local Parts = Path.Normalize(PathValue)
	local Key = table.remove(Parts)

	return Parts, Key
end

function Path.Push(PathValue: PathValue, Key: string | number): {string | number}
	return PushPath(Path.Normalize(PathValue), Key)
end

function Path.Slice(PathValue: PathValue, StartIndex: number): {string | number}
	local Parts = Path.Normalize(PathValue)
	local Result = {}

	for Index = StartIndex, #Parts do
		Result[#Result + 1] = Parts[Index]
	end

	return Result
end

function Path.IsPrefix(PrefixValue: PathValue, FullValue: PathValue): boolean
	local Prefix = Path.Normalize(PrefixValue)
	local Full = Path.Normalize(FullValue)

	if #Prefix > #Full then
		return false
	end

	for Index = 1, #Prefix do
		if tostring(Prefix[Index]) ~= tostring(Full[Index]) then
			return false
		end
	end

	return true
end

function Path.HasWildcards(PathValue: PathValue): boolean
	for _, Segment in Path.Normalize(PathValue) do
		local Text = tostring(Segment)

		if Text == "*" or Text == "**" then
			return true
		end
	end

	return false
end

function Path.Match(PatternValue: PathValue, TargetValue: PathValue): boolean
	return MatchSegments(Path.Normalize(PatternValue), Path.Normalize(TargetValue), 1, 1)
end

--  Match for arrays that are already segments. Skips the two copies Match
--  makes, which is most of its cost in a dispatcher testing every leaf.
function Path.MatchSegments(Pattern: {string | number}, Target: {string | number}): boolean
	return MatchSegments(Pattern, Target, 1, 1)
end

function Path.Get(Root: any, PathValue: PathValue): any
	local Object = Root
	local Parts = Path.Normalize(PathValue)

	for _, Key in Parts do
		Object = Read(Object, Key)

		if Object == nil then
			return nil
		end
	end

	return Object
end

--  A read walks a path's segments without copying them: a table path is walked as
--  given (Normalize would only have copied it), and a string path is split once and
--  its segments kept, since the same few paths are read every frame. The cache is
--  bounded -- paths carrying ids are many -- and cleared whole when it fills.
local SplitCache: {[string]: {string | number}} = {}
local SplitCount = 0
local SPLIT_CACHE_MAX = 4096

local function ReadSegments(PathValue: any): {string | number}
	local Kind = typeof(PathValue)

	if Kind == "table" then
		return PathValue
	elseif Kind == "string" then
		local Cached = SplitCache[PathValue]

		if Cached == nil then
			Cached = NormalizeSegments(PathValue, false)

			if SplitCount >= SPLIT_CACHE_MAX then
				table.clear(SplitCache)
				SplitCount = 0
			end

			SplitCache[PathValue] = Cached
			SplitCount += 1
		end

		return Cached
	end

	return Path.Normalize(PathValue)
end

--  Tables only. Unlike Path.Get this never walks into Instances, so a
--  replicated data path cannot silently resolve to a child object.
function Path.GetRaw(Root: any, PathValue: PathValue): any
	local Object = Root

	for _, Key in ReadSegments(PathValue) do
		if typeof(Object) ~= "table" then
			return nil
		end

		Object = Object[Key]

		if Object == nil then
			return nil
		end
	end

	return Object
end

function Path.GetParent(Root: any, PathValue: PathValue): (any, string | number?, {string | number})
	local Parts = Path.Normalize(PathValue)

	if #Parts == 0 then
		return nil, nil, Parts
	end

	local Object = Root

	for Index = 1, #Parts - 1 do
		Object = Read(Object, Parts[Index])

		if Object == nil then
			return nil, Parts[#Parts], Parts
		end
	end

	return Object, Parts[#Parts], Parts
end

function Path.Set(Root: any, PathValue: PathValue, Value: any): any
	local Parent, Key = Path.GetParent(Root, PathValue)

	if Parent == nil or Key == nil then
		error(`Cannot set path "{Path.ToString(PathValue)}" because parent does not exist`, 2)
	end

	local PreviousValue = Read(Parent, Key)

	if PreviousValue == Value then
		return PreviousValue
	end

	Write(Parent, Key, Value)

	return PreviousValue
end

function Path.Exists(Root: any, PathValue: PathValue): boolean
	return Path.Get(Root, PathValue) ~= nil
end

function Path.GetChildren(Object: any): {{Key: string | number, Value: any}}
	local Children = {}

	if typeof(Object) == "table" then
		for Key, Value in Object do
			table.insert(Children, {
				Key = Key,
				Value = Value,
			})
		end
	elseif typeof(Object) == "Instance" then
		for _, Child in Object:GetChildren() do
			table.insert(Children, {
				Key = Child.Name,
				Value = Child,
			})
		end
	end

	return Children
end

function Path.Explore(Root: any, StartPath: PathValue?, Callback: ((NodeInfo) -> boolean?)?, Options: ExploreOptions?): {NodeInfo}
	Options = Options or {}

	local MaxDepth = Options.MaxDepth or math.huge
	local IncludeRoot = Options.IncludeRoot == true
	local IncludeInstanceChildren = Options.IncludeInstanceChildren ~= false
	local IncludeTableChildren = Options.IncludeTableChildren ~= false

	local Results = {}
	local RootPath = StartPath and Path.Normalize(StartPath) or {}
	local StartObject = #RootPath > 0 and Path.Get(Root, RootPath) or Root

	local function Visit(Value: any, CurrentPath: {string | number}, Parent: any?, Key: string | number?, Depth: number)
		if Depth > MaxDepth then
			return
		end

		local Info: NodeInfo = {
			Path = CurrentPath,
			PathString = Path.ToString(CurrentPath),
			Key = Key,
			Value = Value,
			Parent = Parent,
			Depth = Depth,
			Type = typeof(Value),
		}

		local ShouldStop = false

		if IncludeRoot or Depth > 0 then
			table.insert(Results, Info)

			if Callback then
				ShouldStop = Callback(Info) == true
			end
		end

		if ShouldStop then
			return
		end

		if typeof(Value) == "table" then
			if not IncludeTableChildren then
				return
			end

			for ChildKey, ChildValue in Value do
				Visit(ChildValue, PushPath(CurrentPath, ChildKey), Value, ChildKey, Depth + 1)
			end
		elseif typeof(Value) == "Instance" then
			if not IncludeInstanceChildren then
				return
			end

			for _, Child in Value:GetChildren() do
				Visit(Child, PushPath(CurrentPath, Child.Name), Value, Child.Name, Depth + 1)
			end
		end
	end

	Visit(StartObject, RootPath, nil, nil, 0)

	return Results
end

function Path.Discover(Root: any, StartPath: PathValue?, Options: ExploreOptions?): {NodeInfo}
	return Path.Explore(Root, StartPath, nil, Options)
end

function Path.Find(Root: any, StartPath: PathValue?, Predicate: (NodeInfo) -> boolean, Options: ExploreOptions?): NodeInfo?
	local FoundNode = nil

	Path.Explore(Root, StartPath, function(Info)
		if Predicate(Info) then
			FoundNode = Info
			return true
		end

		return false
	end, Options)

	return FoundNode
end

function Path.Filter(Root: any, StartPath: PathValue?, Predicate: (NodeInfo) -> boolean, Options: ExploreOptions?): {NodeInfo}
	local Found = {}

	Path.Explore(Root, StartPath, function(Info)
		if Predicate(Info) then
			table.insert(Found, Info)
		end

		return false
	end, Options)

	return Found
end

return Path
