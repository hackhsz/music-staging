--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local UiSound = require(Client.Interface.Utils.UiSound)

local WINDOW = "community"

export type Social = Values.Social
export type Gift = Values.Gift

type Fields = {
	scope: Fusion.Scope<typeof(Fusion)>,
	menu: MenuScreen.MenuScreen,
	values: Values.Values,
	Claimed: Signal.Signal<string>,
	GiftOpened: Signal.Signal<>,
}

-- The Community window: the thank-you coin rows and the daily gift card. Drawing and
-- taps only; CommunityController sends the claims.
local CommunityPanel = {}
CommunityPanel.__index = CommunityPanel

export type CommunityPanel = typeof(setmetatable({} :: Fields, CommunityPanel))

function CommunityPanel.new(menu: MenuScreen.MenuScreen): CommunityPanel
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields: Fields = {
		scope = scope,
		menu = menu,
		values = values,
		Claimed = Signal.new(),
		GiftOpened = Signal.new(),
	}
	local self = setmetatable(fields, CommunityPanel)

	FusionTemplate(scope, menu:window(WINDOW), values, {
		OnClaim = function(socialId: string)
			local socials = Fusion.peek(values.Socials)
			local social = if socials ~= nil then socials[socialId] else nil

			if social == nil or social.claimed then
				UiSound.play("uiDenied")
			else
				self.Claimed:Fire(socialId)
			end
		end,
		OnGift = function()
			local gift = Fusion.peek(values.Gift)

			if gift == nil or not gift.ready then
				UiSound.play("uiDenied")
			else
				self.GiftOpened:Fire()
			end
		end,
		OnClose = function()
			menu:close(WINDOW)
		end,
	})

	return self
end

function CommunityPanel.isVisible(self: CommunityPanel): boolean
	return self.menu:isOpen(WINDOW)
end

function CommunityPanel.setVisible(self: CommunityPanel, visible: boolean)
	if visible then
		self.menu:open(WINDOW)
	else
		self.menu:close(WINDOW)
	end
end

function CommunityPanel.bindClaim(self: CommunityPanel, callback: (socialId: string) -> ())
	self.Claimed:Connect(callback)
end

function CommunityPanel.bindGift(self: CommunityPanel, callback: () -> ())
	self.GiftOpened:Connect(callback)
end

function CommunityPanel.renderSocials(self: CommunityPanel, socials: { Social })
	local byId = {}

	for _, social in socials do
		byId[social.id] = social
	end

	self.values.Socials:set(byId)
end

function CommunityPanel.setGroupPerks(self: CommunityPanel, text: string)
	self.values.GroupPerks:set(text)
end

function CommunityPanel.renderGift(self: CommunityPanel, gift: Gift)
	self.values.Gift:set(gift)
end

function CommunityPanel.Destroy(self: CommunityPanel)
	self.Claimed:Destroy()
	self.GiftOpened:Destroy()
	Fusion.doCleanup(self.scope)
end

return CommunityPanel
