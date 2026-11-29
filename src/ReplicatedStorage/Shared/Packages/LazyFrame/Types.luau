--  ReplicatedStorage.Game.Client.Interface.Utils.LazyFrame.Types
--
--  The contract between a LazyFrame and the canvas that owns one. Types only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fusion = require(ReplicatedStorage.Shared.Packages.Fusion)

--  EVERY LENGTH IS IN WIDTH UNITS: a fraction of the scroller's width. 0.2 is a
--  fifth of the grid's width, at any resolution and under any UIScale.
export type GridSpec = {
	Columns: number,
	PadLeft: number?,   --left of the first column (default 0)
	PadRight: number?,  --right of the last (default PadLeft)
	Gap: number?,       --between columns (default 0)
	RowGap: number?,    --between rows (default Gap)
	CellWidth: number?, --a fixed width; default fills the row between the pads
	Aspect: number?,    --cell width / height (default 1)
	Top: number?,       --above the first row (default 0)
	Bottom: number?,    --below the last row (default 0)
	Breaks: {{Index: number, Height: number}}?, --extra height above a row (GridView's BREAKS)
	Center: boolean?,   --fewer cells than Columns: the row is centred (GridView's CENTER; default off)
}

--  Whatever a canvas builds, as long as it has an Instance.
export type Card = {Instance: GuiObject, [any]: any}

export type Adapter = {
	--  A new card for Id, built in Scope; the frame places, binds and parents it.
	Build: (Scope: Fusion.Scope<any>, Id: any) -> Card,
	--  Payload onto the card. Previous is what this card was last bound with (nil
	--  for a fresh card), so a canvas can apply only what differs.
	Bind: (Card: Card, Id: any, Payload: any, Previous: any?) -> (),
	--  Anything the scope does not own, before the card is spent.
	Release: ((Card: Card, Id: any) -> ())?,
	--  A skeleton for a cell whose card is still queued; nil draws none.
	Skeleton: ((Scope: Fusion.Scope<any>) -> GuiObject)?,
}

export type Config = {
	Scroller: ScrollingFrame,         --the canvas's scroller, holding no layout of its own
	Grid: GridSpec,
	Stores: {any},                    --Utils.SortTable stores, in lane order (equipped first)
	Filter: any?,                     --Utils.Filter over the same stores
	Adapter: Adapter,
	Active: Fusion.UsedAs<boolean>?,  --default: the scroller truly on screen (VisibleCullState)
	Eager: boolean?,                  --every card built at once, the old way (A/B, fallback)
	Buffer: number?,                  --rows kept beyond the window (default 1)
	Budget: number?,                  --seconds of building per frame (default 0.004)
	Linger: number?,                  --seconds a scrolled-out card survives (default 2)
	CloseLinger: number?,             --seconds cards survive the grid leaving the screen (default 20)
	Hold: number?,                    --seconds a card asked for by GetCard(Id, true) stays (default 10)
}

return {}
