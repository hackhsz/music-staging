--!strict
-- Hydrates a designer's node: a missing node (UiKit.authored already reported it) is skipped,
-- and while a bound value is nil the node keeps what the designer authored.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local UiKit = require(Client.Interface.Utils.UiKit)

type Scope = Fusion.Scope<typeof(Fusion)>

export type Under<T> = {
	-- What read makes of the source's value; nil while the source is nil.
	from: (read: (value: T) -> any) -> Fusion.Computed<any>,
	-- The text of the label at path.
	text: (path: string, read: (value: T) -> string?) -> (),
	-- Whether the piece at path shows.
	shows: (path: string, read: (value: T) -> boolean?) -> (),
}

local Bind = {}

function Bind.props(scope: Scope, instance: Instance?, props: Fusion.PropertyTable)
	if instance ~= nil then
		scope:Hydrate(instance)(props)
	end
end

function Bind.authored(scope: Scope, instance: Instance?, property: string, value: Fusion.UsedAs<any>)
	if instance == nil then
		return
	end

	local authored = (instance :: any)[property]

	scope:Hydrate(instance)({
		[property] = scope:Computed(function(use)
			local current = use(value)

			return if current == nil then authored else current
		end),
	})
end

function Bind.text(scope: Scope, label: Instance?, value: Fusion.UsedAs<string?>)
	Bind.authored(scope, label, "Text", value)
end

-- The labels and pieces under root, by path, drawn from what source holds.
function Bind.under<T>(scope: Scope, root: Instance?, source: Fusion.UsedAs<T?>): Under<T>
	local function from(read: (value: T) -> any): Fusion.Computed<any>
		return scope:Computed(function(use)
			local value = use(source)

			return if value ~= nil then read(value) else nil
		end)
	end

	return {
		from = from,
		text = function(path: string, read: (value: T) -> string?)
			Bind.text(scope, UiKit.authored(root, path, "TextLabel"), from(read))
		end,
		shows = function(path: string, read: (value: T) -> boolean?)
			Bind.authored(scope, UiKit.authored(root, path, "GuiObject"), "Visible", from(read))
		end,
	}
end

return Bind
