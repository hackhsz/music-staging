--!strict
-- Builds the interface from the place's authored UI in ReplicatedStorage.Assets.UI. Every
-- ScreenGui is a layer: an empty ScreenGui in Layers (stacking, insets, its StyleLink),
-- cloned into the PlayerGui once. Every panel is a template in Designer carrying the layer
-- it belongs to; Load clones each one into its layer, in the order the attributes give, so
-- nothing is authored in StarterGui and a respawn never rebuilds a screen.
--
-- Template attributes: Layer (the layer's name), LayerOrder (draw order among the
-- layer's panels), Mount (a path inside the layer to clone into, for panels hosted by
-- another, such as the menu's windows in Root.Holder) and Lazy (not cloned by Load; a
-- module clones it when it needs it). A layer's CreateOrder decides which of two layers
-- with the same DisplayOrder draws on top: the one created later.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Utility.Signal)

local LAYER = "Layer"
local LAYER_ORDER = "LayerOrder"
local MOUNT = "Mount"
local LAZY = "Lazy"
local CREATE_ORDER = "CreateOrder"
-- Panels a designer has out for editing (Tools/UIPreview) sit in StarterGui inside a
-- ScreenGui with this prefix and remember where they came from.
local PREVIEW_PREFIX = "UIPreview_"
local PREVIEW_FROM = "PreviewFrom"
local WAIT_SECONDS = 10

export type Template = GuiObject

local UILoader = {}

-- [template or layer path] = why it is not on screen: missing, or no layer to go in.
UILoader.Failed = {} :: { [string]: string }

local state: "idle" | "loading" | "ready" = "idle"
local ready = Signal.new()
local ui: Instance? = nil
local layers: { [string]: ScreenGui } = {}
local previews: { [string]: Template } = {}

local function fail(what: string, why: string)
	UILoader.Failed[what] = why
	warn(`[DanceDanceStep] UI {what}: {why}`)
end

local function uiRoot(): Instance
	if ui == nil then
		local assets = ReplicatedStorage:WaitForChild("Assets", WAIT_SECONDS)
		ui = if assets ~= nil then assets:WaitForChild("UI", WAIT_SECONDS) else nil
		assert(ui ~= nil, "[DanceDanceStep] ReplicatedStorage.Assets.UI is missing; no screen can draw")
	end

	return ui :: Instance
end

local function folder(name: string): Instance?
	return uiRoot():FindFirstChild(name)
end

local function find(root: Instance?, path: string, separator: string): Instance?
	local node = root

	for _, name in string.split(path, separator) do
		node = if node ~= nil then node:FindFirstChild(name) else nil
	end

	return node
end

-- Where a template sits under Designer, as "MainFrames/MainMenu/Windows/Shop".
function UILoader.PathOf(template: Instance): string
	local designer = folder("Designer")
	local parts = {}
	local node: Instance? = template

	while node ~= nil and node ~= designer do
		table.insert(parts, 1, node.Name)
		node = node.Parent
	end

	return table.concat(parts, "/")
end

-- A panel being previewed in Studio is taken from the preview, so a playtest during an
-- edit shows the edit; the preview's own copy in the PlayerGui is removed.
local function adoptPreviews(playerGui: Instance)
	for _, gui in playerGui:GetChildren() do
		if not (gui:IsA("ScreenGui") and string.sub(gui.Name, 1, #PREVIEW_PREFIX) == PREVIEW_PREFIX) then
			continue
		end

		for _, panel in gui:GetDescendants() do
			local from = panel:GetAttribute(PREVIEW_FROM)

			if panel:IsA("GuiObject") and type(from) == "string" then
				panel.Parent = nil
				previews[from] = panel
			end
		end

		gui:Destroy()
		warn(`[DanceDanceStep] {gui.Name} is out for editing; close it with Tools.UIPreview before publishing`)
	end
end

-- The authored template at path under Designer, or a panel out for preview; nil if neither.
function UILoader.Template(path: string): Template?
	local preview = previews[path]

	if preview ~= nil then
		return preview
	end

	local template = find(folder("Designer"), path, "/")

	return if template ~= nil and template:IsA("GuiObject") then template else nil
end

-- A fresh copy of the template at path, for a module that builds it itself.
function UILoader.Clone(path: string): Template?
	local template = UILoader.Template(path)

	if template == nil then
		fail(path, "no template")
		return nil
	end

	return template:Clone()
end

-- The player's ScreenGui for a layer, once Load has made it; a missing one is reported.
function UILoader.Layer(name: string): ScreenGui?
	local layer = layers[name]

	if layer == nil and state == "ready" and UILoader.Failed[name] == nil then
		fail(name, "no such layer in Assets.UI.Layers")
	end

	return layer
end

local function sortedLayers(): { ScreenGui }
	local list = {}
	local source = folder("Layers")

	if source == nil then
		fail("Layers", "folder missing")
		return list
	end

	for _, layer in source:GetChildren() do
		if layer:IsA("ScreenGui") then
			table.insert(list, layer)
		end
	end

	table.sort(list, function(a, b)
		return (tonumber(a:GetAttribute(CREATE_ORDER)) or 0) < (tonumber(b:GetAttribute(CREATE_ORDER)) or 0)
	end)

	return list
end

local function eagerTemplates(): { Template }
	local list: { Template } = {}
	local seen: { [string]: boolean } = {}
	local designer = folder("Designer")

	if designer == nil then
		fail("Designer", "folder missing")
		return list
	end

	for _, node in designer:GetDescendants() do
		if node:IsA("GuiObject") and node:GetAttribute(LAYER) ~= nil and node:GetAttribute(LAZY) ~= true then
			local path = UILoader.PathOf(node)
			seen[path] = true
			table.insert(list, previews[path] or node)
		end
	end

	-- A previewed panel is no longer under Designer while it is out.
	for path, panel in previews do
		if not seen[path] and panel:GetAttribute(LAZY) ~= true then
			table.insert(list, panel)
		end
	end

	-- Panels straight in a layer first, then those mounted inside them; each in its order.
	table.sort(list, function(a, b)
		local aMounted, bMounted = a:GetAttribute(MOUNT) ~= nil, b:GetAttribute(MOUNT) ~= nil

		if aMounted ~= bMounted then
			return bMounted
		end

		return (tonumber(a:GetAttribute(LAYER_ORDER)) or 0) < (tonumber(b:GetAttribute(LAYER_ORDER)) or 0)
	end)

	return list
end

-- Clones template into its layer (or the place inside it that Mount names) and returns
-- the copy, or nil when there is nowhere to put it.
function UILoader.Mount(template: Template): Template?
	local layerName = template:GetAttribute(LAYER)
	local layer = if type(layerName) == "string" then layers[layerName] else nil
	local path = template:GetAttribute(PREVIEW_FROM) or UILoader.PathOf(template)

	if layer == nil then
		fail(tostring(path), `no layer {tostring(layerName)}`)
		return nil
	end

	local mount = template:GetAttribute(MOUNT)
	local parent = if type(mount) == "string" then find(layer, mount, ".") else layer

	if parent == nil then
		fail(tostring(path), `no {tostring(mount)} in layer {layerName}`)
		return nil
	end

	local copy = template:Clone()
	copy:SetAttribute(PREVIEW_FROM, nil)
	copy.Parent = parent

	return copy
end

-- Makes every layer in the PlayerGui and mounts every panel that is not Lazy. Runs once;
-- a call made while it runs waits for it, and later calls return straight away.
function UILoader.Load()
	if state == "ready" then
		return
	elseif state == "loading" then
		ready:Wait()
		return
	end

	state = "loading"

	if not game:IsLoaded() then
		game.Loaded:Wait()
	end

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	adoptPreviews(playerGui)

	for _, source in sortedLayers() do
		local layer = source:Clone()
		layer:SetAttribute(CREATE_ORDER, nil)
		layer.Parent = playerGui
		layers[layer.Name] = layer
	end

	for _, template in eagerTemplates() do
		UILoader.Mount(template)
	end

	state = "ready"
	ready:Fire()
end

return UILoader
