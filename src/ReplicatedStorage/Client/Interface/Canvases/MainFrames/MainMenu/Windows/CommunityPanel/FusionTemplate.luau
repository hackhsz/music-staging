--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

-- The authored rows are named after the SocialRewards action they claim.
local SOCIAL_ROWS = { like = "Like", favorite = "Favorite", community = "Community" }

export type Props = {
	OnClaim: (socialId: string) -> (),
	OnGift: () -> (),
	OnClose: () -> (),
}

type Scope = Fusion.Scope<typeof(Fusion)>

-- Binds the Community window: the thank-you coin rows in Socials (Like, Favorite and
-- Community, with GroupPerks under them) and the daily gift card.
return function(scope: Scope, window: GuiObject?, values: Values.Values, props: Props)
	local socials = UiKit.authored(window, "Socials", "GuiObject")

	for id, rowName in SOCIAL_ROWS do
		local row = UiKit.authored(socials, rowName, "GuiObject")
		local claim = UiKit.child(row, "ClaimButton", "GuiButton")
		local social = scope:Computed(function(use)
			local all = use(values.Socials)

			return if all ~= nil then all[id] else nil
		end)

		Button.hydrate(scope, claim, {
			OnActivated = function()
				props.OnClaim(id)
			end,
			Lit = scope:Computed(function(use)
				local current = use(social)

				return if current ~= nil then not current.claimed else nil
			end),
		})
		Bind.text(scope, UiKit.child(claim, "ClaimLabel", "TextLabel"), scope:Computed(function(use)
			local current = use(social)

			return if current == nil then nil elseif current.claimed then "DONE" else "CLAIM"
		end))
		Bind.text(scope, UiKit.child(row, "RewardLabel", "TextLabel"), scope:Computed(function(use)
			local current = use(social)

			return if current ~= nil then current.rewardText else nil
		end))
	end

	local giftButton = UiKit.authored(window, "GiftCard.GiftButton", "GuiButton")

	local function fromGift(read: (Values.Gift) -> any)
		return scope:Computed(function(use)
			local gift = use(values.Gift)

			return if gift ~= nil then read(gift) else nil
		end)
	end

	Button.hydrate(scope, giftButton, {
		OnActivated = props.OnGift,
		Lit = fromGift(function(gift)
			return gift.ready
		end),
	})
	Bind.text(scope, UiKit.child(giftButton, "GiftLabel", "TextLabel"), fromGift(function(gift)
		return if gift.ready then "OPEN" else "WAIT"
	end))
	Bind.text(scope, UiKit.authored(window, "GiftCard.GiftReward", "TextLabel"), fromGift(function(gift)
		return gift.rewardText
	end))
	Bind.text(scope, UiKit.authored(window, "GiftCard.GiftState", "TextLabel"), fromGift(function(gift)
		return gift.stateText
	end))
	Bind.text(scope, UiKit.authored(window, "GroupPerks", "TextLabel"), values.GroupPerks)
	Button.hydrate(scope, UiKit.authored(window, "CloseButton", "GuiButton"), { OnActivated = props.OnClose })
end
