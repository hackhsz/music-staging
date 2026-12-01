--!strict
-- Studio only, run from the command bar (docs/UI_STYLE.md). Studio draws ScreenGuis only under
-- StarterGui, so open moves a Designer template, named by its path such as
-- MainFrames/MainMenu/Windows/Shop, into StarterGui inside a copy of its layer (and of the
-- panel it mounts into, for a window) to edit it in place; close moves every open one back.
-- A playtest with a template still out shows the edit and warns.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local PREFIX = "UIPreview_"
local PREVIEW_FROM = "PreviewFrom"
local SCAFFOLD = "PreviewScaffold"

local UIPreview = {}

local function ui(): Instance
	return ReplicatedStorage:WaitForChild("Assets"):WaitForChild("UI")
end

local function find(root: Instance?, path: string, separator: string): Instance?
	local node = root

	for _, name in string.split(path, separator) do
		node = if node ~= nil then node:FindFirstChild(name) else nil
	end

	return node
end

local function previewGuis(): { ScreenGui }
	local guis = {}

	for _, gui in StarterGui:GetChildren() do
		if gui:IsA("ScreenGui") and string.sub(gui.Name, 1, #PREFIX) == PREFIX then
			table.insert(guis, gui)
		end
	end

	return guis
end

local function openPanel(path: string): GuiObject?
	for _, gui in previewGuis() do
		for _, node in gui:GetDescendants() do
			if node:GetAttribute(PREVIEW_FROM) == path and node:IsA("GuiObject") then
				return node
			end
		end
	end

	return nil
end

-- A window lays out inside the panel it mounts into, so the preview holds a copy of that host.
local function host(gui: ScreenGui, designer: Instance, template: GuiObject): Instance
	local mount = template:GetAttribute("Mount")

	if type(mount) ~= "string" then
		return gui
	end

	local parts = string.split(mount, ".")
	local hostName = table.remove(parts, 1) :: string
	local scaffold = gui:FindFirstChild(hostName)

	if scaffold == nil or scaffold:GetAttribute(SCAFFOLD) ~= true then
		local source: Instance? = nil

		for _, node in designer:GetDescendants() do
			if node.Name == hostName and node:IsA("GuiObject") and node:GetAttribute("Layer") == gui:GetAttribute("Layer") then
				source = node
				break
			end
		end

		assert(source ~= nil, `no {hostName} panel in Designer to hold this window`)
		scaffold = source:Clone()
		local copy = scaffold :: Instance
		copy:SetAttribute(SCAFFOLD, true)
		copy.Parent = gui
	end

	local inner = if #parts > 0 then find(scaffold, table.concat(parts, "."), ".") else scaffold
	assert(inner ~= nil, `the {hostName} copy has no {mount}`)

	return inner :: Instance
end

function UIPreview.open(path: string): GuiObject
	local already = openPanel(path)

	if already ~= nil then
		return already
	end

	local designer = ui():FindFirstChild("Designer")
	local template = find(designer, path, "/")
	assert(template ~= nil and template:IsA("GuiObject"), `no template at Assets.UI.Designer/{path}`)

	local layerName = template:GetAttribute("Layer")
	assert(type(layerName) == "string", `{path} has no Layer attribute`)

	local layers = ui():FindFirstChild("Layers")
	local source = if layers ~= nil then layers:FindFirstChild(layerName) else nil
	assert(source ~= nil and source:IsA("ScreenGui"), `no layer {layerName} in Assets.UI.Layers`)

	local guiName = PREFIX .. layerName
	local gui = StarterGui:FindFirstChild(guiName) :: ScreenGui?

	if gui == nil then
		local copy = source:Clone()
		copy.Name = guiName
		copy.Enabled = true
		copy:SetAttribute("CreateOrder", nil)
		copy:SetAttribute("Layer", layerName)
		copy.Parent = StarterGui
		gui = copy
	end

	local parent = host(gui :: ScreenGui, designer :: Instance, template)
	template:SetAttribute(PREVIEW_FROM, path)
	template.Parent = parent

	return template
end

-- Puts every previewed template back in its Designer folder; returns how many.
function UIPreview.close(): number
	local designer = ui():FindFirstChild("Designer")
	local moved = 0

	for _, gui in previewGuis() do
		for _, node in gui:GetDescendants() do
			local from = node:GetAttribute(PREVIEW_FROM)

			if type(from) ~= "string" then
				continue
			end

			local parts = string.split(from, "/")
			table.remove(parts)
			local home = if #parts > 0 then find(designer, table.concat(parts, "/"), "/") else designer
			assert(home ~= nil, `Designer/{from} has no folder to go back to`)
			node:SetAttribute(PREVIEW_FROM, nil)
			node.Parent = home
			moved += 1
		end

		gui:Destroy()
	end

	return moved
end

-- Every template's path, for open().
function UIPreview.list(): { string }
	local designer = ui():FindFirstChild("Designer")
	local paths = {}

	if designer == nil then
		return paths
	end

	for _, node in designer:GetDescendants() do
		if node:IsA("GuiObject") and node:GetAttribute("Layer") ~= nil then
			local parts = {}
			local at: Instance? = node

			while at ~= nil and at ~= designer do
				table.insert(parts, 1, at.Name)
				at = at.Parent
			end

			table.insert(paths, table.concat(parts, "/"))
		end
	end

	table.sort(paths)

	return paths
end

return UIPreview
