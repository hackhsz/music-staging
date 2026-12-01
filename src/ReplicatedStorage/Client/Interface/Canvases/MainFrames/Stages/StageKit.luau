--!strict
-- What the Stages screens share: challenge scores as text, and the challengers' portraits.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Bind = require(Client.Interface.Utils.Bind)
local Format = require(Client.Interface.Utils.Format)
local UiKit = require(Client.Interface.Utils.UiKit)

local PORTRAIT_SPRITE = "Stage_Portrait"

local StageKit = {}

function StageKit.scoreText(score: number): string
	return ("%s.%02d"):format(Format.commas(score), math.floor(score * 100 + 0.5) % 100)
end

-- A challenger's picture is the Stage_Portrait sprite named after them; without a name it hides.
function StageKit.portrait(scope: Fusion.Scope<typeof(Fusion)>, image: ImageLabel?, name: Fusion.UsedAs<string?>)
	if image == nil then
		return
	end

	local current = scope:Computed(function(use): string?
		return use(name)
	end)

	Bind.props(scope, image, {
		Visible = scope:Computed(function(use)
			return use(current) ~= nil
		end),
	})
	scope:Observer(current):onBind(function()
		local value = Fusion.peek(current)

		if value ~= nil then
			local sprite = string.upper(string.sub(value, 1, 1)) .. string.lower(string.sub(value, 2))

			UiKit.setImage(image, PORTRAIT_SPRITE .. sprite)
		end
	end)
end

return StageKit
