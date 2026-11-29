--  ReplicatedStorage.Game.Client.Interface.Utils.LazyFrame.GridView
--
--  A grid's layout as arithmetic. No ids and no cards: a cell index in, a place
--  out, plus the two things it owns on the scroller -- the canvas height, and
--  which cells the window covers.
--
--  EVERY LENGTH IS IN WIDTH UNITS (Types.GridSpec). Cards are placed with Scale
--  against the canvas, so a panel springing open under a UIScale never re-lays
--  out a card; only the count, the columns or the scroller's shape do.
--
--  Roblox never lets a canvas be shorter than its window, and scales children
--  against the clamped size, so placement divides by Extent: the taller of the
--  content and the window. CanvasSize's Scale is a fraction of the scroller's
--  PARENT, not of the scroller, so the canvas is sized off that (Span).
--
--  OnResize(Moved) runs whenever the scroller or its parent changes size; Moved
--  is true when every placed card has to be placed again.
--
--  CENTER (optional, off by default): while there are fewer cells than Columns, the one row is centred
--  instead of starting at PadLeft -- a picker that usually holds a handful (the skip card's tickets).
--
--  BREAKS (optional, none by default): a band of extra height above a row, for a
--  heading between two lanes -- Feed/Fuse's "Unavailable" before the units it
--  cannot use. A break is {Index, Height}: Index is the first cell of a row and
--  Height is in width units. Every row from there down moves by it; BreakTop
--  says where a band starts, so the caller can put its heading in it.

local GridView = {}
GridView.__index = GridView

function GridView.new(Scroller: ScrollingFrame, Spec)
	local self = setmetatable({}, GridView)

	self.Scroller = Scroller
	self.Spec = table.clone(Spec)
	self.Count = 0
	self.Ratio = 1 --scroller width over its height
	self.Span = nil --scroller width over its parent's height; nil until measured
	self.Extent = 1
	self.CanvasScale = nil
	self.OnResize = nil
	self.Connections = {}
	self.ParentConnection = nil
	self.Breaks = {}

	Scroller.AutomaticCanvasSize = Enum.AutomaticSize.None

	if Spec.Breaks ~= nil then
		self.Breaks = table.clone(Spec.Breaks)
	end

	self:_Derive()

	table.insert(self.Connections, Scroller:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_Changed()
	end))

	table.insert(self.Connections, Scroller.AncestryChanged:Connect(function()
		self:_Hook()
	end))

	self:_Hook()

	return self
end

function GridView:_Hook()
	if self.ParentConnection ~= nil then
		self.ParentConnection:Disconnect()
		self.ParentConnection = nil
	end

	local Parent = self.Scroller.Parent

	if Parent ~= nil and Parent:IsA("GuiBase2d") then
		self.ParentConnection = Parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			self:_Changed()
		end)
	end

	self:_Changed()
end

function GridView:_Changed()
	local Moved = self:Resized()

	if self.OnResize ~= nil then
		self.OnResize(Moved)
	end
end

function GridView:_Derive()
	local Spec = self.Spec
	local Columns = math.max(math.floor(Spec.Columns or 1), 1)
	local Left = Spec.PadLeft or 0
	local Right = Spec.PadRight or Left
	local Gap = Spec.Gap or 0

	self.Columns = Columns
	self.Center = Spec.Center == true
	self.Left = Left
	self.Gap = Gap
	self.Width = Spec.CellWidth or (1 - Left - Right - Gap * (Columns - 1)) / Columns
	self.Height = self.Width / (Spec.Aspect or 1)
	self.Pitch = self.Height + (Spec.RowGap or Gap)
	self.Top = Spec.Top or 0
	self.Bottom = Spec.Bottom or 0
end

--  The height of every break at or before Index, in width units. Nil Index is
--  every break that falls among the cells there are.
function GridView:_Above(Index: number?): number
	local Total = 0

	for _, Break in self.Breaks do
		if (Index ~= nil and Break.Index <= Index) or (Index == nil and Break.Index <= self.Count) then
			Total += Break.Height
		end
	end

	return Total
end

--  True when Extent moved, which is what every placed card is divided by.
function GridView:_Fit(): boolean
	local Rows = math.ceil(self.Count / self.Columns)
	local Content = self.Top + self.Bottom + (if Rows > 0 then Rows * self.Pitch - (self.Pitch - self.Height) else 0) + self:_Above(nil)
	local Extent = math.max(Content, 1 / self.Ratio)
	local Scale = if self.Span ~= nil then Extent * self.Span else nil

	if Scale ~= nil and Scale ~= self.CanvasScale then
		self.CanvasScale = Scale
		self.Scroller.CanvasSize = UDim2.fromScale(0, Scale)
	end

	local Moved = Extent ~= self.Extent

	self.Extent = Extent

	return Moved
end

-- // How many cells there are. True when every placed card must be placed again.
function GridView:SetCount(Count: number): boolean
	if Count == self.Count then
		return false
	end

	--  A centred short row moves sideways whenever its count does.
	local Shifted = self.Center and math.min(Count, self.Columns) ~= math.min(self.Count, self.Columns)

	self.Count = Count

	return self:_Fit() or Shifted
end

-- // The scroller changed shape (never merely scale). True when cards must move.
function GridView:Resized(): boolean
	local Size = self.Scroller.AbsoluteSize
	local Parent = self.Scroller.Parent
	local Height = if Parent ~= nil and Parent:IsA("GuiBase2d") then Parent.AbsoluteSize.Y else 0

	if Size.X <= 0 or Size.Y <= 0 or Height <= 0 then
		return false
	end

	self.Ratio = Size.X / Size.Y
	self.Span = Size.X / Height

	return self:_Fit()
end

function GridView:SetColumns(Columns: number): boolean
	Columns = math.max(math.floor(Columns), 1)

	if Columns == self.Columns then
		return false
	end

	self.Spec.Columns = Columns
	self:_Derive()
	self:_Fit()

	return true
end

-- // Index's cell, top-left, in width units.
function GridView:CellOf(Index: number): (number, number)
	local Slot = Index - 1
	local Shift = if self.Center and self.Count < self.Columns then (self.Columns - self.Count) * (self.Width + self.Gap) / 2 else 0

	return self.Left + Shift + (Slot % self.Columns) * (self.Width + self.Gap), self.Top + (Slot // self.Columns) * self.Pitch + self:_Above(Index)
end

-- // The breaks, replaced. True when every placed card must be placed again.
function GridView:SetBreaks(Breaks: {{Index: number, Height: number}}?): boolean
	local Next = if Breaks ~= nil then table.clone(Breaks) else {}

	if #Next == #self.Breaks then
		local Same = true

		for K, Break in Next do
			local Was = self.Breaks[K]

			if Was.Index ~= Break.Index or Was.Height ~= Break.Height then
				Same = false

				break
			end
		end

		if Same then
			return false
		end
	end

	self.Breaks = Next
	self:_Fit()

	return true
end

-- // Where the band above Index's row begins and how tall it is, in width units, and the Extent
-- // to divide by when placing something in it (as Place does).
function GridView:BreakTop(Index: number): (number, number, number)
	local Height = 0

	for _, Break in self.Breaks do
		if Break.Index == Index then
			Height += Break.Height
		end
	end

	local _, Y = self:CellOf(Index)

	return Y - Height, Height, self.Extent
end

function GridView:Place(Instance: GuiObject, Index: number)
	local X, Y = self:CellOf(Index)
	local Extent = self.Extent

	Instance.AnchorPoint = Vector2.zero
	Instance.Position = UDim2.fromScale(X, Y / Extent)
	Instance.Size = UDim2.fromScale(self.Width, self.Height / Extent)
end

-- // The cells the window covers, Buffer rows either side, as an index range.
-- // Empty (1, 0) when there is nothing to show or nothing measured yet.
function GridView:Range(Buffer: number): (number, number)
	local Scroller = self.Scroller
	local Width = Scroller.AbsoluteSize.X

	if Width <= 0 or self.Count == 0 then
		return 1, 0
	end

	local Rows = math.ceil(self.Count / self.Columns)

	--  Breaks only push rows down, so taking all of them off the top end of the
	--  window can only widen the range -- a row or so more built, never one missed.
	local Top = Scroller.CanvasPosition.Y / Width - self.Top - self:_Above(nil)
	local Bottom = Top + Scroller.AbsoluteWindowSize.Y / Width
	local First = math.clamp(math.floor(Top / self.Pitch) - Buffer, 0, Rows - 1)
	local Last = math.clamp(math.floor(Bottom / self.Pitch) + Buffer, 0, Rows - 1)

	return First * self.Columns + 1, math.min((Last + 1) * self.Columns, self.Count)
end

-- // The CanvasPosition.Y that centres Index's row, clamped to the canvas.
function GridView:CentreOf(Index: number): number
	local Scroller = self.Scroller
	local Width = Scroller.AbsoluteSize.X
	local _, Y = self:CellOf(Index)
	local Window = Scroller.AbsoluteWindowSize.Y
	local Limit = math.max(Scroller.AbsoluteCanvasSize.Y - Window, 0)

	return math.clamp((Y + self.Height / 2) * Width - Window / 2, 0, Limit)
end

function GridView:Destroy()
	for _, Connection in self.Connections do
		Connection:Disconnect()
	end

	table.clear(self.Connections)

	if self.ParentConnection ~= nil then
		self.ParentConnection:Disconnect()
		self.ParentConnection = nil
	end

	self.OnResize = nil
end

return GridView
