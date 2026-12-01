--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- Sections drawn as Robux offers; every other section is rows of item cards.
local OFFER_SECTIONS: { [string]: boolean } = { featured = true, passes = true, coin_packs = true }

-- One row ShopController builds: a cosmetic or a song to unlock, a Robux offer (pass, bundle
-- or coin_pack) or the Set Road (set_road).
export type Entry = {
	kind: string,
	id: string,
	displayName: string?,
	glyph: string?,
	icon: string?,
	rarity: string?,
	category: string?,
	stateText: string?,
	-- Coins, for what is bought with coins; robux (and wasRobux before a discount) for an offer.
	price: number?,
	affordable: boolean?,
	robux: number?,
	wasRobux: number?,
	includes: { string }?,
	description: string?,
	badge: string?,
	-- Drawn as a wide banner rather than a card.
	hero: boolean?,
	oneTime: boolean?,
	coins: number?,
	bonus: string?,
	owned: boolean?,
	-- What the buy button says once owned, in place of OWNED.
	ownedText: string?,
	-- Opens the Stage Pass window rather than buying.
	opensPass: boolean?,
	equipped: boolean?,
	locked: boolean?,
	comingSoon: boolean?,
}
export type Section = { id: string, displayName: string?, entries: { Entry }? }
-- What the popup's button says, and whether pressing it does anything.
export type Action = { label: string, enabled: boolean }

export type Values = {
	-- nil until the first render, so the designer's tabs show as authored.
	Sections: Fusion.Value<{ Section }?>,
	-- The section in view, whose tab is lit; nil until the page is first laid out.
	InView: Fusion.Value<string?>,
	-- The item open in the popup.
	SelectedId: Fusion.Value<string?>,
	Balance: Fusion.Value<number?>,
	-- Whether the pedestal shows the item on the avatar; nil until an item first opens.
	Previewing: Fusion.Value<boolean?>,
	-- The open item's entry; nil when it has left the page.
	Selected: Fusion.Computed<Entry?>,
	Action: Fusion.Computed<Action>,
}

local Values = {}

function Values.isOffers(sectionId: string): boolean
	return OFFER_SECTIONS[sectionId] == true
end

function Values.group(sections: { Section }, sectionId: string): Section?
	for _, group in sections do
		if group.id == sectionId then
			return group
		end
	end

	return nil
end

-- An item card's entry; an offer is bought from its card and never opens.
function Values.item(sections: { Section }?, id: string?): Entry?
	if sections == nil or id == nil then
		return nil
	end

	for _, group in sections do
		if Values.isOffers(group.id) then
			continue
		end

		for _, entry in group.entries or {} do
			if entry.id == id then
				return entry
			end
		end
	end

	return nil
end

function Values.action(entry: Entry?): Action
	if entry == nil then
		return { label = "BUY", enabled = false }
	elseif entry.equipped == true then
		return { label = "EQUIPPED", enabled = false }
	elseif entry.owned == true then
		return { label = "EQUIP", enabled = true }
	elseif entry.comingSoon == true then
		return { label = "SOON", enabled = false }
	elseif entry.robux ~= nil then
		return { label = ("R$ %d"):format(entry.robux), enabled = true }
	elseif entry.locked == true then
		return { label = "LOCKED", enabled = false }
	elseif entry.price ~= nil then
		return { label = ("BUY %d"):format(entry.price), enabled = entry.affordable ~= false }
	end

	return { label = "CLAIM", enabled = true }
end

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	local sections = scope:Value(nil :: { Section }?)
	local selectedId = scope:Value(nil :: string?)
	local selected = scope:Computed(function(use): Entry?
		return Values.item(use(sections), use(selectedId))
	end)

	return {
		Sections = sections,
		InView = scope:Value(nil :: string?),
		SelectedId = selectedId,
		Balance = scope:Value(nil :: number?),
		Previewing = scope:Value(nil :: boolean?),
		Selected = selected,
		Action = scope:Computed(function(use): Action
			return Values.action(use(selected))
		end),
	}
end

return Values
