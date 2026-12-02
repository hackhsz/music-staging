--!strict
-- The old rhythm game's progress, kept its own stores keyed player_<UserId>. On a live server it
-- folds into this profile once, the first time the player loads: its XP and coins are added, and
-- what has no home here yet (its grade, crowns and shop items) is kept, private, under legacy.
local RunService = game:GetService("RunService")

local Migration = require(script.Parent.Parent.Migration)

local PROGRESSION_STORE = "DDSProgression"
local SHOP_STORE = "DDSShop"

local Legacy = {}

function Legacy.OnStart(self: any)
	if RunService:IsStudio() or self:GetPrivate("legacyImported") == true then
		return
	end

	local key = "player_" .. self.Player.UserId
	local progressionOk, progression = Migration.ReadStore(PROGRESSION_STORE, key)
	local shopOk, shop = Migration.ReadStore(SHOP_STORE, key)

	-- A failed read waits for the next join rather than marking the import done with nothing in it.
	if not progressionOk or not shopOk then
		return
	end

	if progression ~= nil then
		self.Methods.Progression:AddXp(math.max(0, math.floor(tonumber(progression.Xp) or 0)))
		self:SetPrivate({ "legacy", "grade" }, progression.Grade)
		self:SetPrivate({ "legacy", "crowns" }, progression.Crowns)
		self:SetPrivate({ "legacy", "rewards" }, progression.Rewards)
	end

	if shop ~= nil then
		self.Methods.Wallet:Add(math.max(0, math.floor(tonumber(shop.Coins) or 0)), "LegacyImport")
		self:SetPrivate({ "legacy", "shop" }, shop)
	end

	self:SetPrivate("legacyImported", true)
end

return Legacy
