--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local PlayerSettings = require(Shared:WaitForChild("Configurations"):WaitForChild("PlayerSettings"))

local CAPTURE_TEXT = { key = "PRESS A KEY", button = "PRESS A BUTTON" }

type Scope = Fusion.Scope<typeof(Fusion)>

-- A setting's value and the words its row shows for it.
export type Setting = {
	Value: Fusion.Value<any>,
	Text: Fusion.Computed<string>,
}

export type Values = {
	Section: Fusion.Value<string>,
	-- The device whose controls rows show: keyboard, gamepad or touch.
	Device: Fusion.Value<string>,
	-- The key or button row waiting for its new binding.
	Capturing: Fusion.Value<string?>,
	Settings: { [string]: Setting },
	-- The timing offset in seconds.
	Offset: Fusion.Value<number>,
	OffsetText: Fusion.Computed<string>,
	PauseShown: Fusion.Value<boolean>,
	Heading: Fusion.Value<string?>,
	About: Fusion.Value<string?>,
}

local Values = {}

local function settingText(scope: Scope, setting: PlayerSettings.Setting, value: Fusion.Value<any>, capturing: Fusion.Value<string?>)
	return scope:Computed(function(use): string
		local current = use(value)

		if setting.kind == "slider" then
			return ("%d%%"):format(math.floor((tonumber(current) or 0) * 100 + 0.5))
		elseif setting.kind == "toggle" then
			return if current then "ON" else "OFF"
		elseif setting.kind == "key" or setting.kind == "button" then
			if use(capturing) == setting.id then
				return CAPTURE_TEXT[setting.kind]
			end

			return if setting.kind == "button"
				then PlayerSettings.buttonLabel(tostring(current))
				else string.upper(tostring(current))
		end

		return (setting.optionLabels or {})[current] or string.upper(tostring(current))
	end)
end

function Values.add(scope: Scope, values: Values, setting: PlayerSettings.Setting, initial: any): Setting
	local value = scope:Value(initial)
	local entry = { Value = value, Text = settingText(scope, setting, value, values.Capturing) }

	values.Settings[setting.id] = entry

	return entry
end

function Values.new(scope: Scope, section: string, device: string): Values
	local offset = scope:Value(0)
	local values: Values = {
		Section = scope:Value(section),
		Device = scope:Value(device),
		Capturing = scope:Value(nil :: string?),
		Settings = {},
		Offset = offset,
		OffsetText = scope:Computed(function(use): string
			local offsetMs = math.floor(use(offset) * 1000 + 0.5)

			return ("%s%dMS"):format(if offsetMs >= 0 then "+" else "", offsetMs)
		end),
		PauseShown = scope:Value(false),
		Heading = scope:Value(nil :: string?),
		About = scope:Value(nil :: string?),
	}
	local defaults = PlayerSettings.resolve(nil)

	for _, setting in PlayerSettings.Settings do
		Values.add(scope, values, setting, defaults[setting.id])
	end

	return values
end

return Values
