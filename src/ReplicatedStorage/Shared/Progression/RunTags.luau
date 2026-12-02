--!strict
-- What a run counts for, decided by the server as the run starts and carried on its Run object.
-- Every kind is declared here with its fields, and a tag is built only through New, which checks
-- them, so a misspelt field fails where the tag is made rather than where it is read. The client
-- never sends a tag: it asks for a song, and the server decides what that run is.
local Types = require(script.Parent.Types)

local RunTags = {}

RunTags.Kinds = table.freeze({
	-- One level of a stage the player owns. Level is Stages.LevelKey(song, difficulty).
	StageLevel = table.freeze({ Stage = "string", Level = "string" }),
	-- The stage's Keeper challenge: open and not yet beaten. Grade is the grade to reach.
	Keeper = table.freeze({ Stage = "string", Keeper = "string", Grade = "string" }),
})

function RunTags.New(kind: string, fields: { [string]: any }): Types.Tag
	local declared = RunTags.Kinds[kind]

	if declared == nil then
		error(`[DanceDanceStep] {kind} is not a declared run tag`, 2)
	end

	local tag: Types.Tag = { Kind = kind }

	for name, valueType in declared do
		if type(fields[name]) ~= valueType then
			error(`[DanceDanceStep] run tag {kind} needs {name} as a {valueType}`, 2)
		end

		tag[name] = fields[name]
	end

	for name in fields do
		if declared[name] == nil then
			error(`[DanceDanceStep] run tag {kind} has no field {name}`, 2)
		end
	end

	return table.freeze(tag)
end

function RunTags.Find(tags: { Types.Tag }?, kind: string): Types.Tag?
	for _, tag in tags or {} do
		if tag.Kind == kind then
			return tag
		end
	end

	return nil
end

function RunTags.Has(tags: { Types.Tag }?, kind: string): boolean
	return RunTags.Find(tags, kind) ~= nil
end

return RunTags
