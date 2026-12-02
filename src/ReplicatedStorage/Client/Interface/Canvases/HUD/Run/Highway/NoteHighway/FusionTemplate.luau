--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

type Scope = Fusion.Scope<typeof(Fusion)>

-- The authored HighwayLayer and the hidden pieces in it that the highway copies.
export type Parts = {
	layer: Frame,
	track: Frame,
	note: Frame,
	beatLine: Frame,
	splash: Frame,
	ring: Frame,
	receptor: ImageLabel,
	glow: ImageLabel,
}

local FusionTemplate = {}

-- The highway's layer, authored as HighwayLayer in the same layer as the lane keys, shown while
-- the highway runs. Without it, or without one of its pieces, the highway does not draw.
function FusionTemplate.Layer(scope: Scope, layer: Frame?, values: Values.Values): Parts?
	if layer == nil then
		return nil
	end

	local parts = {
		layer = layer,
		track = UiKit.authored(layer, "Track", "Frame"),
		note = UiKit.authored(layer, "Note", "Frame"),
		beatLine = UiKit.authored(layer, "BeatLine", "Frame"),
		splash = UiKit.authored(layer, "Splash", "Frame"),
		ring = UiKit.authored(layer, "SplashRing", "Frame"),
		receptor = UiKit.authored(layer, "Receptor", "ImageLabel"),
		glow = UiKit.authored(layer, "Glow", "ImageLabel"),
	}

	for _, piece in { "track", "note", "beatLine", "splash", "ring", "receptor", "glow" } do
		if (parts :: any)[piece] == nil then
			return nil
		end
	end

	if parts.track:FindFirstChildOfClass("UIStroke") == nil or parts.ring:FindFirstChildOfClass("UIStroke") == nil then
		warn("[DanceDanceStep] HighwayLayer's Track and SplashRing each need a UIStroke; the highway will not draw")
		return nil
	end

	Bind.props(scope, layer, { Visible = values.Shown })

	return parts :: any
end

-- A copy of one of the layer's hidden pieces, given props and owned by scope.
function FusionTemplate.copy(scope: Scope, template: Instance, props: Fusion.PropertyTable): any
	return scope:Hydrate(template:Clone())(props)
end

return FusionTemplate
