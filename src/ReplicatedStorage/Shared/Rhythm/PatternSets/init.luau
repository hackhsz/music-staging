--!strict
-- Pattern sets: patterns that play back to back as one unit, with settings and a payoff of their
-- own. The generator places sets before single patterns; IN-START opens every chart. A set is
-- cleared when every step in it is hit, at any grade.
local PatternSets = {}

export type Slot = { pick: { string }, stretch: number?, sym: string? }
-- emerge: a bonus pattern placed after the set, which plays only when the set was cleared.
export type Payoff = {
	score: number?,
	fever: number?,
	hype: number?,
	effect: string?,
	crowd: string?,
	emerge: { pid: string, stretch: number?, after: number? }?,
}
export type Set = {
	id: string,
	version: number,
	tags: { string },
	place: string,
	diff: { string },
	weight: number,
	-- A rare set's chance to be placed at each place it may go, rolled when the chart is made.
	chance: number?,
	slots: { Slot },
	startTile: { number }?,
	countIn: number?,
	firstStep: { [string]: string }?,
	payoff: Payoff?,
}

PatternSets.Version = 1
PatternSets.Places = { start = true, chorus = true, anywhere = true }
PatternSets.Intro = "IN-START"

local byId: { [string]: Set } = {}
local ids: { string } = {}

for _, module in script:GetChildren() do
	if module:IsA("ModuleScript") then
		local set = require(module) :: any
		byId[set.id] = set
		table.insert(ids, set.id)
	end
end

table.sort(ids)

function PatternSets.get(id: string): Set?
	return byId[id]
end

function PatternSets.ids(): { string }
	return table.clone(ids)
end

function PatternSets.intro(): Set
	return byId[PatternSets.Intro] :: Set
end

function PatternSets.validate(set: any, patterns: any): (boolean, string)
	local function fail(reason: string): (boolean, string)
		return false, ("%s: %s"):format(tostring(set.id), reason)
	end

	if type(set.id) ~= "string" or not PatternSets.Places[set.place] then
		return fail("needs an id and a known place")
	end

	if type(set.slots) ~= "table" or #set.slots == 0 then
		return fail("needs slots")
	end

	if set.place ~= "start" and (type(set.chance) ~= "number" or set.chance <= 0 or set.chance > 1) then
		return fail("a rare set needs a chance above 0, up to 1")
	end

	for index, slot in set.slots do
		if type(slot.pick) ~= "table" or #slot.pick == 0 then
			return fail(("slot %d picks nothing"):format(index))
		end

		for _, pid in slot.pick do
			if patterns.get(pid) == nil then
				return fail(("slot %d names unknown pattern %s"):format(index, pid))
			end
		end
	end

	local emerge = set.payoff and set.payoff.emerge

	if emerge ~= nil and patterns.get(emerge.pid) == nil then
		return fail("its emerged pattern is unknown")
	end

	return true, "ok"
end

return PatternSets
