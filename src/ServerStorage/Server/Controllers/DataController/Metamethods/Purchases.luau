--!strict
-- What the player bought with Robux: the game pass offers owned (passes) and the one-time offers
-- bought (boughtOffers), by offer id, and the developer product receipts already granted, kept
-- private, so a retried ProcessReceipt never grants twice.
local Purchases = {}

function Purchases.OwnsPass(self: any, offerId: string): boolean
	return self:Get({ "passes", offerId }) == true
end

-- True when it was not marked before.
function Purchases.MarkPass(self: any, offerId: string): boolean
	if Purchases.OwnsPass(self, offerId) then
		return false
	end

	return self:Set({ "passes", offerId }, true)
end

function Purchases.MarkOfferBought(self: any, offerId: string): boolean
	return self:Set({ "boughtOffers", offerId }, true)
end

function Purchases.HasReceipt(self: any, purchaseId: string): boolean
	return self:GetPrivate({ "receipts", purchaseId }) ~= nil
end

-- Records the receipt and lets the oldest go once there are more than keep.
function Purchases.RecordReceipt(self: any, purchaseId: string, grantedAt: number, keep: number)
	self:SetPrivate({ "receipts", purchaseId }, grantedAt)

	local receipts = self:GetPrivate("receipts")
	local ids = {}

	for id in receipts do
		table.insert(ids, id)
	end

	if #ids <= keep then
		return
	end

	table.sort(ids, function(a, b)
		return receipts[a] < receipts[b]
	end)

	for index = 1, #ids - keep do
		self:SetPrivate({ "receipts", ids[index] }, nil)
	end
end

-- Anything bought with Robux at all.
function Purchases.HasPaid(self: any): boolean
	for _, record in { self:GetPrivate("receipts"), self:Get("passes"), self:Get("boughtOffers") } do
		if type(record) == "table" and next(record) ~= nil then
			return true
		end
	end

	return false
end

return Purchases
