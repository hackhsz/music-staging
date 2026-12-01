--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- Windows opened from one dock button, sharing a tab strip (Holder.GroupTabs) along their top.
export type Group = { { key: string, label: string } }

local GROUPS: { Group } = {
	{ { key = "wardrobe", label = "WARDROBE" }, { key = "loadout", label = "LOADOUT" } },
}

export type Values = {
	-- The open window's key; nil while the menu is closed.
	Open: Fusion.Value<string?>,
	-- The window on screen: the open one, kept through the close motion until the menu hides.
	Shown: Fusion.Value<string?>,
	-- A run blocks the menu.
	Blocked: Fusion.Value<boolean>,
	-- Whether the phone layout applies; it follows the viewport.
	Phone: Fusion.Value<boolean>,
	-- The open window's group; nil for a window on its own.
	Group: Fusion.Computed<Group?>,
}

local Values = {}

function Values.groupOf(key: string?): Group?
	for _, group in GROUPS do
		for _, entry in group do
			if entry.key == key then
				return group
			end
		end
	end

	return nil
end

-- A rail button stays lit on any window of its group (STYLE while Loadout is open).
function Values.lights(open: string?, key: string): boolean
	if open == key then
		return true
	end

	for _, entry in Values.groupOf(open) or {} do
		if entry.key == key then
			return true
		end
	end

	return false
end

function Values.new(scope: Fusion.Scope<typeof(Fusion)>, phone: boolean): Values
	local open = scope:Value(nil :: string?)

	return {
		Open = open,
		Shown = scope:Value(nil :: string?),
		Blocked = scope:Value(false),
		Phone = scope:Value(phone),
		Group = scope:Computed(function(use): Group?
			return Values.groupOf(use(open))
		end),
	}
end

return Values
