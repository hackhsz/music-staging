--[[
	ReplicatedStorage.Game.Client.Interface.Utils.LazyFrame.README

	WHAT IT IS
	A card grid that builds cards on demand. Closed: nothing is built. Open: the
	window's rows (Buffer rows either side) are built inside Budget seconds a frame,
	nearest the middle first, with a skeleton in each cell still waiting. Scrolled
	out: a card lingers Linger seconds, then is spent. Grid closed: every card
	lingers CloseLinger seconds (a quick reopen is free), then is spent.

	PARTS
	  LazyFrame   the root a canvas owns; wires the parts, the public API
	  GridView    layout as arithmetic in WIDTH UNITS (fractions of the grid's width):
	              index -> cell, scroll -> index range, canvas height
	  Sequence    the shown order: stores' IndexTables in lane order, less what the
	              Filter hides; Ids[k] / Index[Id]; one rebuild a frame at most
	  Mounter     which ids have cards: window + pins + holds; budgeted builds,
	              lingering releases, skeletons
	  Types       Config, GridSpec, Adapter

	WHAT THE CANVAS KEEPS
	Its Values (SortTables, one per lane), its Filter, its card component and its
	signals. Sorting and filtering are unchanged: the frame reads SortTable.IndexTable
	and Filter:IsVisible, and listens to SortTable.Layout and Filter.VisibilityChanged.
	No card binds LayoutOrder or Visible any more -- the frame places and shows them.

	THE ADAPTER
	  Build(Scope, Id) -> Card        a new card (Card.Instance), built in Scope
	  Bind(Card, Id, Payload, Prev)   payload onto the card; Prev nil on a fresh card
	  Release(Card, Id)?              what the scope does not own, before it is spent
	  Skeleton(Scope) -> GuiObject?   a stand-in for a queued cell

	THE CANVAS'S DUTIES
	  store ItemChanged  -> Lazy:Refresh(Id)
	  store ItemRemoved  -> Lazy:Drop(Id) (the card comes back, for the canvas's signal)
	  anything held by reference (selection, drag, hover, tutorial) -> Pin / GetCard(Id, true)

	SCROLLER
	The canvas's own ScrollingFrame with no layout objects inside it (a template's
	Bare variant). The frame sets AutomaticCanvasSize to None and owns CanvasSize.

	A/B
	Config.Eager = true (or Lazy:SetEager(true)) builds every card at once, the old way.
	Lazy:Stats() -> {Shown, Built, Lingering, Queued}.
]]

return nil
