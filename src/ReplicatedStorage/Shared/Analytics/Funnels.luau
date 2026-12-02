--!strict
-- Every funnel reported to Roblox Analytics and its steps, in the order a player meets them
-- (after AB Testing Place's Shared.Analytics.Funnels). A step's place in its list is its step
-- number, so add new steps at the end. Roblox counts 10 funnels at most, so loading fails past
-- MaxFunnels. Server/Services/FunnelService decides when a step counts and sends it.
--
-- kind: "Onboarding" (each step once per player, ever), "Once" (a funnel each player walks once)
-- or Recurring when unset (a session per attempt). One-time steps are for new players only
-- (analytics.since), who would otherwise land midway. life: a Recurring session's idle seconds.
-- Steps: client (a client may report it), opens (starts a session), requires (only after that
-- step in the session), firstTag (field 1 is "First" or "Repeat"), minutes (total playtime).
-- Custom fields hold names from fixed lists only: Roblox keeps 8,000 distinct values in all.
export type Step = {
	key: string,
	name: string,
	client: boolean?,
	opens: boolean?,
	requires: string?,
	firstTag: boolean?,
	minutes: number?,
}
export type Definition = { kind: string?, life: number?, steps: { Step } }

local Funnels = {}

Funnels.MaxFunnels = 10

Funnels.DefaultLife = 15 * 60

Funnels.Definitions = {
	-- The first visit, from the first join through the lesson and the first song to the first
	-- tips. The drill steps follow TutorialChart.Drills; the tips follow OnboardingCatalog.Tips.
	Onboarding = {
		kind = "Onboarding",
		steps = {
			{ key = "joined", name = "Joined Game" },
			{ key = "loaded", name = "Finished Loading", client = true },
			{ key = "tutorial_started", name = "Started Lesson" },
			{ key = "drill_step", name = "Passed Step Drill" },
			{ key = "drill_either", name = "Passed Either Tile Drill" },
			{ key = "drill_zone", name = "Passed Zone Drill" },
			{ key = "drill_hold", name = "Passed Hold Drill" },
			{ key = "tutorial_done", name = "Finished Lesson" },
			{ key = "timing_checked", name = "Checked Timing" },
			{ key = "first_song_started", name = "Started First Song" },
			{ key = "first_song_cleared", name = "Cleared First Song" },
			{ key = "tip_quests", name = "Saw Quests Tip" },
			{ key = "tip_shop", name = "Saw Shop Tip" },
			{ key = "tip_wardrobe", name = "Saw Wardrobe Tip" },
		},
	},

	-- Total time in game across every visit (analytics.playedSeconds).
	Playtime = {
		kind = "Once",
		steps = {
			{ key = "played_2", name = "Played 2 Minutes", minutes = 2 },
			{ key = "played_5", name = "Played 5 Minutes", minutes = 5 },
			{ key = "played_10", name = "Played 10 Minutes", minutes = 10 },
			{ key = "played_20", name = "Played 20 Minutes", minutes = 20 },
			{ key = "played_30", name = "Played 30 Minutes", minutes = 30 },
			{ key = "played_60", name = "Played 60 Minutes", minutes = 60 },
		},
	},

	-- A visit to the shop that ends in a purchase, with coins or Robux. Opened carries whether
	-- the player has paid Robux before; later steps carry the item or offer.
	Shop = {
		steps = {
			{ key = "opened", name = "Opened Shop", client = true, opens = true, firstTag = true },
			{ key = "item_viewed", name = "Viewed Item", client = true },
			{ key = "purchase_requested", name = "Asked To Buy" },
			{ key = "purchased", name = "Purchased" },
		},
	},

	-- One run, from its start to a clear. The run's own id is its session.
	Run = {
		steps = {
			{ key = "started", name = "Started Run", opens = true },
			{ key = "first_hit", name = "First Hit" },
			{ key = "halfway", name = "Reached Halfway" },
			{ key = "finished", name = "Finished Run" },
			{ key = "cleared", name = "Cleared Run" },
		},
	},

	-- A visit to the Stage Pass window, and whether it became a purchase or a claim.
	StagePass = {
		life = 30 * 60,
		steps = {
			{ key = "opened", name = "Opened Pass", client = true, opens = true, firstTag = true },
			{ key = "purchase_requested", name = "Pass Purchase Prompted" },
			{ key = "purchased", name = "Bought Pass" },
			{ key = "claimed", name = "Claimed A Pass Reward" },
		},
	},
} :: { [string]: Definition }

-- [funnel] = { [step key] = number }, built once.
local index: { [string]: { [string]: number } } = {}
local count = 0

for name, definition in Funnels.Definitions do
	count += 1
	index[name] = {}

	for number, step in definition.steps do
		assert(index[name][step.key] == nil, ("[Funnels] %s lists step %q twice"):format(name, step.key))
		index[name][step.key] = number
	end

	for _, step in definition.steps do
		assert(
			step.requires == nil or index[name][step.requires] ~= nil,
			("[Funnels] %s.%s requires an unknown step"):format(name, step.key)
		)
	end
end

assert(count <= Funnels.MaxFunnels, ("[Funnels] %d funnels declared; Roblox drops every funnel past %d"):format(count, Funnels.MaxFunnels))

function Funnels.Get(name: string?): Definition?
	return if type(name) == "string" then Funnels.Definitions[name] else nil
end

-- A step's number and definition, or nil.
function Funnels.StepOf(name: string?, key: string?): (number?, Step?)
	local steps = if type(name) == "string" then index[name] else nil
	local number = if steps ~= nil and type(key) == "string" then steps[key] else nil

	if number == nil then
		return nil, nil
	end

	return number, Funnels.Definitions[name :: string].steps[number]
end

-- "Onboarding", "Once" or "Recurring"; nil for an unknown funnel.
function Funnels.KindOf(name: string?): string?
	local definition = Funnels.Get(name)

	return if definition ~= nil then definition.kind or "Recurring" else nil
end

function Funnels.LifeOf(name: string?): number
	local definition = Funnels.Get(name)

	return if definition ~= nil and definition.life ~= nil then definition.life else Funnels.DefaultLife
end

function Funnels.IsClientStep(name: string?, key: string?): boolean
	local _, step = Funnels.StepOf(name, key)

	return step ~= nil and step.client == true
end

return Funnels
