--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local AbilityCatalog = require(Shared.Catalogs.AbilityCatalog)

export type SlotState = { id: string, readyIn: number, beatsLeft: number?, usesLeft: number?, onFloor: boolean? }
export type State = { charge: number, maxCharge: number, beatSeconds: number, slots: { SlotState } }
-- What a slot's card shows: its ability, and what that ability is doing.
export type Card = {
	ability: AbilityCatalog.Ability,
	-- How much of its cost the charge has built, 0 to 1.
	share: number,
	running: boolean,
	onFloor: boolean,
	cooling: boolean,
	charging: boolean,
	secondsLeft: number,
	readyIn: number,
}

type Scope = Fusion.Scope<typeof(Fusion)>

export type Values = {
	-- The ability id in each slot; nil until the first loadout, which keeps the authored cards.
	Loadout: Fusion.Value<{ string }?>,
	State: Fusion.Value<State?>,
	-- Which layout's cards draw: Desktop or PhoneLandscape on the pad, Highway otherwise.
	Active: Fusion.Value<string?>,
	Shown: Fusion.Value<boolean>,
	-- Per slot, what its card shows; nil with no ability or no state for it.
	Cards: { Fusion.Computed<Card?> },
}

local Values = {}

function Values.abilityOf(loadout: { string }, index: number): AbilityCatalog.Ability?
	local id = loadout[index]

	return if id ~= nil then AbilityCatalog.get(id) else nil
end

function Values.card(state: State?, loadout: { string }?, index: number): Card?
	local slot = if state ~= nil then state.slots[index] else nil
	local ability = if loadout ~= nil then Values.abilityOf(loadout, index) else nil

	if state == nil or slot == nil or ability == nil then
		return nil
	end

	local running = slot.beatsLeft ~= nil
	local onFloor = slot.onFloor == true
	local cooling = slot.readyIn > 0

	return {
		ability = ability,
		share = math.clamp(state.charge / ability.cost, 0, 1),
		running = running,
		onFloor = onFloor,
		cooling = cooling,
		charging = not running and not onFloor and not cooling,
		secondsLeft = if running then math.max((slot.beatsLeft :: number) * state.beatSeconds, 0) else 0,
		readyIn = slot.readyIn,
	}
end

function Values.new(scope: Scope): Values
	local loadout = scope:Value(nil :: { string }?)
	local state = scope:Value(nil :: State?)
	local cards = {}

	for index = 1, AbilityCatalog.Slots do
		cards[index] = scope:Computed(function(use): Card?
			return Values.card(use(state), use(loadout), index)
		end)
	end

	return {
		Loadout = loadout,
		State = state,
		Active = scope:Value(nil :: string?),
		Shown = scope:Value(false),
		Cards = cards,
	}
end

return Values
