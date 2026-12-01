# Hints

**What it is.** The controls hint and the onboarding tip line, in the lobby and during a run.

**Where.** `Interface/Canvases/HUD/Lobby/HintBar`. In a run: `Designer.HUD.Run.Overlay.RunHint` (GameHud layer). In the lobby and on results: `Designer.HUD.Lobby.Hint` and `Onboarding` (Lobby layer). A bar missing from its template is skipped with a warning; nothing stands in for it.

**Names the code needs.**

| Place | Paths |
| --- | --- |
| Lobby | `Hint.HintLabel`, `Onboarding.OnboardingLabel` |
| GameHud | `RunHint.ControlsHint`, `RunHint.Onboarding` (both TextLabel) |

**States.** Lobby, run and results layouts; small, touch and phone flags in `HintBar.luau` (the hint text can differ by device); onboarding tip shown or faded out.

**Still needed.** Nothing known.
