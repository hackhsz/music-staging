--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local InputStrategy = require(Shared:WaitForChild("Configurations"):WaitForChild("InputStrategy"))
local PlayerSettings = require(Shared:WaitForChild("Configurations"):WaitForChild("PlayerSettings"))
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local OnChange = Fusion.OnChange
local OnEvent = Fusion.OnEvent

local PAGE_SUFFIX = "Page"
local ROW_TEMPLATES =
	{ slider = "SliderRow", toggle = "ToggleRow", choice = "ChoiceRow", key = "KeyRow", button = "KeyRow" }

export type Props = {
	OnSection: (section: string) -> (),
	OnToggle: (id: string) -> (),
	OnCapture: (id: string) -> (),
	OnStep: (id: string, step: number) -> (),
	OnAdjust: (deltaSeconds: number) -> (),
	OnReset: () -> (),
	OnClose: () -> (),
	OnWindowHidden: () -> (),
	OnOffsetHover: () -> (),
}

export type Nodes = {
	-- Each slider row's track, which the screen follows the pointer along.
	tracks: { [string]: GuiObject },
}

type Scope = Fusion.Scope<typeof(Fusion)>

local function pageName(section: string): string
	return string.upper(string.sub(section, 1, 1)) .. string.sub(section, 2) .. PAGE_SUFFIX
end

local function attribute(instance: Instance?, name: string): string?
	local value = if instance ~= nil then instance:GetAttribute(name) else nil

	return if type(value) == "string" then value else nil
end

local function onActivated(scope: Scope, button: GuiButton?, callback: () -> (), hover: boolean?)
	if button == nil then
		return
	end

	if hover ~= false then
		Button.bindHover(button)
	end

	scope:Hydrate(button)({ [OnEvent("Activated")] = callback })
end

-- Lights a picked tab or an ON switch: an image button swaps to the tabs' picked art,
-- a styled one takes the lit look.
local function bindPicked(scope: Scope, button: GuiObject?, picked: Fusion.Computed<boolean>, art: { [boolean]: string? })
	if button == nil then
		return
	end

	scope:Observer(picked):onBind(function()
		local isPicked = Fusion.peek(picked)
		local image = art[isPicked]

		if image ~= nil and button:IsA("ImageButton") then
			UiKit.setImage(button, image)
		else
			Button.setLit(button, isPicked)
		end
	end)
end

local function bindOffset(scope: Scope, root: GuiObject?, values: Values.Values, props: Props, hover: boolean)
	local minus = UiKit.authored(root, "MinusButton", "GuiButton")
	local plus = UiKit.authored(root, "PlusButton", "GuiButton")

	Bind.props(scope, UiKit.authored(root, "Value", "TextLabel"), { Text = values.OffsetText })
	onActivated(scope, minus, function()
		props.OnAdjust(-InputStrategy.OffsetStepSeconds)
	end, hover)
	onActivated(scope, plus, function()
		props.OnAdjust(InputStrategy.OffsetStepSeconds)
	end, hover)

	if hover then
		Bind.props(scope, minus, { [OnEvent("MouseEnter")] = props.OnOffsetHover })
		Bind.props(scope, plus, { [OnEvent("MouseEnter")] = props.OnOffsetHover })
	end
end

local function bindRow(scope: Scope, setting: PlayerSettings.Setting, frame: GuiObject, values: Values.Values, props: Props): GuiObject?
	local entry = values.Settings[setting.id]
	local id = setting.id

	Bind.props(scope, UiKit.child(frame, "Label", "TextLabel"), { Text = setting.label })
	Bind.props(scope, UiKit.child(frame, "Blurb", "TextLabel"), { Text = setting.blurb })

	if setting.device ~= nil then
		Bind.props(scope, frame, {
			Visible = scope:Computed(function(use)
				return use(values.Device) == setting.device
			end),
		})
	end

	if setting.kind == "slider" then
		local track = UiKit.child(frame, "Track", "GuiObject")
		local fill = UiKit.child(track, "Fill", "GuiObject")
		local knob = UiKit.child(track, "Knob", "GuiObject")

		if fill ~= nil then
			local size = fill.Size

			scope:Hydrate(fill)({
				Size = scope:Computed(function(use)
					return UDim2.new(tonumber(use(entry.Value)) or 0, 0, size.Y.Scale, size.Y.Offset)
				end),
			})
		end

		if knob ~= nil then
			local position = knob.Position

			scope:Hydrate(knob)({
				Position = scope:Computed(function(use)
					return UDim2.new(tonumber(use(entry.Value)) or 0, 0, position.Y.Scale, position.Y.Offset)
				end),
			})
		end

		Bind.props(scope, UiKit.child(frame, "ValueLabel", "TextLabel"), { Text = entry.Text })

		return track
	elseif setting.kind == "toggle" then
		local switch = UiKit.child(frame, "Switch", "GuiButton")

		onActivated(scope, switch, function()
			props.OnToggle(id)
		end)
		bindPicked(scope, switch, scope:Computed(function(use)
			return use(entry.Value) == true
		end), {})
		Bind.props(scope, UiKit.child(switch, "PillLabel", "TextLabel"), { Text = entry.Text })
	elseif setting.kind == "key" or setting.kind == "button" then
		local keyButton = UiKit.child(frame, "KeyButton", "GuiButton")

		onActivated(scope, keyButton, function()
			props.OnCapture(id)
		end)
		Bind.props(scope, UiKit.child(keyButton, "PillLabel", "TextLabel"), { Text = entry.Text })
	else
		onActivated(scope, UiKit.child(frame, "PrevButton", "GuiButton"), function()
			props.OnStep(id, -1)
		end)
		onActivated(scope, UiKit.child(frame, "NextButton", "GuiButton"), function()
			props.OnStep(id, 1)
		end)
		Bind.props(scope, UiKit.child(frame, "ValueLabel", "TextLabel"), { Text = entry.Text })
	end

	return nil
end

-- Binds the Settings window (a tab and a page of rows per PlayerSettings section, each row
-- authored on its page under the setting's id, or copied from its kind's template in
-- Templates) and the pause screen's own small offset panel in the GameHud.
return function(scope: Scope, gui: ScreenGui?, window: GuiObject?, values: Values.Values, props: Props): Nodes
	local pausePanel = UiKit.authored(gui, "Settings", "GuiObject")
	local pagesFrame = UiKit.authored(window, "Pages", "GuiObject")
	local gameplay = UiKit.authored(pagesFrame, "GameplayPage", "GuiObject")
	local tabsFrame = UiKit.authored(window, "Tabs", "GuiObject")
	local templates = UiKit.authored(window, "Templates", "Folder")
	local hint = UiKit.authored(pausePanel, "Hint", "TextLabel")
	local tabArt = { [false] = attribute(tabsFrame, "TabImage"), [true] = attribute(tabsFrame, "PickedTabImage") }
	local rangeMs = math.floor(InputStrategy.MaxOffsetSeconds * 1000 + 0.5)
	local pages: { [string]: GuiObject } = {}
	local tracks: { [string]: GuiObject } = {}

	Bind.props(scope, pausePanel, { Visible = values.PauseShown })
	Bind.props(scope, hint, { Text = if hint ~= nil then hint.Text .. UiKit.keyHint("  /  O CLOSE") else nil })
	bindOffset(scope, pausePanel, values, props, false)
	bindOffset(scope, gameplay, values, props, true)
	Bind.props(scope, UiKit.authored(gameplay, "Meter.Marker", "GuiObject"), {
		Position = scope:Computed(function(use)
			local share = math.clamp(use(values.Offset) / InputStrategy.MaxOffsetSeconds, -1, 1)

			return UDim2.fromScale(0.5 + share / 2, 0.5)
		end),
	})
	Bind.props(scope, UiKit.authored(gameplay, "EarlyLabel", "TextLabel"), { Text = ("%+dMS"):format(-rangeMs) })
	Bind.props(scope, UiKit.authored(gameplay, "LateLabel", "TextLabel"), { Text = ("%+dMS"):format(rangeMs) })
	Bind.text(scope, UiKit.authored(window, "Heading", "TextLabel"), values.Heading)
	Bind.text(scope, UiKit.authored(window, "Footer.About", "TextLabel"), values.About)

	for index, section in PlayerSettings.Sections do
		local sectionId = section.id
		local shown = scope:Computed(function(use)
			return use(values.Section) == sectionId
		end)
		local page = UiKit.authored(pagesFrame, pageName(sectionId), "GuiObject")
		local tab = UiKit.authored(tabsFrame, "Tab" .. index, "GuiButton")

		if page ~= nil then
			pages[sectionId] = page
			scope:Hydrate(page)({ Visible = shown })
		end

		onActivated(scope, tab, function()
			props.OnSection(sectionId)
		end)
		bindPicked(scope, tab, shown, tabArt)
	end

	for order, setting in PlayerSettings.Settings do
		local page = pages[setting.section]
		local authored = if page ~= nil then page:FindFirstChild(setting.id) else nil
		local frame: GuiObject? = if authored ~= nil and authored:IsA("GuiObject") then authored else nil

		if frame == nil and page ~= nil then
			local template = UiKit.authored(templates, ROW_TEMPLATES[setting.kind], "GuiObject")

			if template ~= nil then
				frame = scope:Hydrate(template:Clone())({
					Name = setting.id,
					LayoutOrder = order,
					-- A device's row shows by the device; bindRow owns its Visible.
					Visible = if setting.device == nil then true else nil,
					Parent = page,
				}) :: GuiObject
			end
		end

		if frame ~= nil then
			tracks[setting.id] = bindRow(scope, setting, frame, values, props)
		end
	end

	onActivated(scope, UiKit.authored(window, "Footer.ResetTabButton", "GuiButton"), props.OnReset)
	onActivated(scope, UiKit.authored(window, "CloseButton", "GuiButton"), props.OnClose)
	Bind.props(scope, window, { [OnChange("Visible")] = props.OnWindowHidden })

	return { tracks = tracks }
end
