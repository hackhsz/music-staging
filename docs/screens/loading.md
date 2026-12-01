# Loading

**What it is.** The first thing a player sees: the logo over the stage art, a progress bar with a spinning record, a status line and a percentage, a rotating tip, and a SKIP button that appears late. A wipe carries it off when the client is ready.

**Where.** `ReplicatedFirst.Loading` (place file), so it reaches the client first. `src/ReplicatedFirst/LoadingScreen.client.luau` shows a copy of it, waiting up to 10 s for it to replicate. If it is missing, the script warns, removes the default screen and sets `LoadingDone` anyway.

**Names the code needs.**

| Path | Type |
| --- | --- |
| `Root` | CanvasGroup (hidden behind the closing wipe) |
| `Root.Backdrop.Art` | ImageLabel; an optional `Root.Backdrop.Deck` turns slowly |
| `Root.Column.Logo`, `Root.Column.Tagline` | ImageLabel (the logo beats) |
| `Root.Column.Bar.Fill` with `FillArt` | Frame (width is the progress) |
| `Root.Column.Bar.Vinyl` | ImageLabel (spins) |
| `Root.Column.Bar.Status`, `Root.Column.Bar.Percent` | TextLabel |
| `Root.Tip` | TextLabel |
| `Root.Skip` | TextButton |

**States.**

- Loading: the bar fills in three phases: the place (30%), the art of the layers in `PRELOAD_GUIS` (to 90%), then it waits for the player's `ClientReady` attribute.
- Skippable: SKIP shows after 6 s and ends every wait.
- Done: shown at least 4.5 s, the logo punches, then a slanted pink sheet wipes across and the screen is dropped behind it. The GUI is destroyed and the player's `LoadingDone` attribute is set (onboarding waits for it).

Tunables (seconds, tip text, preloaded layers) are constants at the top of `LoadingScreen.client.luau`: `MIN_SHOW_SECONDS`, `SKIP_AFTER_SECONDS`, `TIP_SECONDS`, `TIPS`, `PRELOAD_GUIS`.

**Still needed.** Nothing known. The tips are hard-coded in the script, so they will not follow a rule change in `Timing.luau` on their own.
