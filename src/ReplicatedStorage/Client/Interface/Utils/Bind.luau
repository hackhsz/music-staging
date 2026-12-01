--!strict
-- Hydrates a designer's node: a missing node (UiKit.authored already reported it) is skipped,
-- and while a bound value is nil the node keeps what the designer authored.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

type Scope = Fusion.Scope<typeof(Fusion)>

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

return Bind
