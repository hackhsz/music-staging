# Note highway

**What it is.** The highway mode's lanes: arrows fall down each lane onto a receptor set into the on-screen key. On touch the whole lane is the button.

**Where.** `Designer.HUD.Run.Highway.HighwayLayer` in the Derail layer, bound by `Interface/Canvases/HUD/Run/Highway/NoteHighway` and set up in `Client/Inits/Main` with the run HUD's lane keys (`hud.run:getLaneKeys()`). `Controllers/HighwayController.luau` decides what is on it.

**Names the code needs.** The lanes draw only when all four `LaneKey` roles are tagged in the HUD. `HighwayLayer` holds the hidden pieces every lane, note and effect copies: `Track` and `SplashRing` (each with a UIStroke), `Note` (with `Arrow`, `Mark`, `Tail.Core`), `BeatLine`, `Splash`, `Receptor` and `Glow`.

**States.** Hidden; shown with lanes; notes falling, held (tail) and hit; lane pressed or released.

**Still needed.** Nothing known. Drawing only, so any grading rule belongs in `Timing.luau`.
