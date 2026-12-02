# Run HUD (pad)

**What it is.** What the player sees while dancing: song card and difficulty, score, life, a timeline, the combo (right of the dancer, mid-height), a call-out line for combo breaks, shield saves and floor events, the on-screen WASD and CLAP keys, the rival card in versus, the ability cards, and a song bar with accuracy, rank and Fever. The floor itself is a world object, not UI. Each step's grade is not on this HUD: `Client/Effects/GradePop` pops it in two words at most (PERFECT, GREAT EARLY, GOOD LATE, MISS) under the dancer's feet.

**Where.** One template per layout, `Designer.HUD.Run.Pad.Desktop` and `PhoneLandscape`, in the PadHud layer, and the highway's `Designer.HUD.Run.Classic.HUD` in the Derail layer. Bound by these, under `Client/Interface/Canvases/HUD/Run`:

| Module | Part |
| --- | --- |
| `Pad/PadHud` | the top block |
| `Pad/StepPad` | the keys |
| `Pad/RivalPortrait` | the `RivalCard` |
| `AbilityBar` | each layout's `Abilities` frame |
| `Pad/SongBar` | `Designer.HUD.Run.Pad.SongBar` (Built layer) off the pad, and each layout's thin `TimeLine` and `VersusLine` on it |
| `Pad/StepPad` grid | `Designer.HUD.Run.Pad.StepPad` (Built layer), whose `Cell` each tile copies |
| `Classic/AuthoredRunHud` | the `HUD` template, and the surface `RunController` calls; it hands the pad layouts to `PadHud` |

**Names the code needs.** A layout missing a required one warns and does not draw.

- PadHud, per layout: `SongCard.{Title, Difficulty.Label}`, `ScorePanel.Value`, `LifePanel.Track.Fill`, `Pause`, `Combo.{Body.Number, Row.{Label, Multiplier, Shield}}`, `GradeLine.{Grade, Detail}`, `TimeLine.{Head, Fill}`, `VersusLine.{You, Rival, RivalFill}` with `Face` and `Initial` under each of You and Rival. Optional: `LifePanel.Track.Ghost`, `Fill.Shine`, `Combo.Body.Burst`, `Combo.{BeatRing, Sparkle, Shatter, HitBurst}`, `EdgeGlow.{Fever, Danger, Break}`, `TimeLine.{Elapsed, Total}`.
- StepPad, per layout: `Keys` cluster with `Clap`, `Up`, `Left`, `Down`, `Right`; each key needs `Back.Fill`, `Cap`, `Flash` (optional `Letter`).
- RivalPortrait: `RivalCard.{Back, Avatar (ViewportFrame), Bubble.{Light, Dark, Text}, Headshot, RivalName}`, optional `Art`.
- AbilityBar: `Abilities.Slot1..Slot4`, each with `Icon` (holding `Glyph` and its `Art`), `Title`, `Timer`; optional `Badge`, `Charge.Fill`.
- SongBar: `Time.{Fill, Head, Clock}` (Time with a UIStroke), `FeverGlow`, `Stats.{Rank, Accuracy, Misses}`, `Versus.{RivalFill, RivalName, You, Rival}` with `Face` and `Initial` under each of You and Rival.
- Derail `HUD`: tagged roles (`Shared/Configurations/HudContract`), `ComboCallout.{Title, Detail}`, and `ComboMultiplier` and `ComboShield` inside the ComboGroup; beside it in the layer, `ComboMilestone` and `ScreenFlash`.

**States.** Layout by viewport (desktop or phone landscape); block and keys shown separately (`BlockShown`, `KeysShown` attributes); solo or versus; combo tiers, milestones, break; low life; Fever; keys guided (tile, clap), pressed; ability cards idle, running, on the floor.

**Still needed.** From `docs/UI_REQUIREMENTS_CORE_LOOP.md` 3.4: a title card and entrance sequence at song start (only a count-in text exists, `AuthoredRunHud.showCountdown`), a fail sequence before Results, and a reduced-motion mode (nothing in the run HUD reads `ReducedMotionEnabled`).
