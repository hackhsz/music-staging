# Dance Dance Step

A 5x5 tile rhythm game for Roblox, written in Luau and synced into Studio with Argon
(`default.project.json`). A player picks a track and steps onto a lit dance floor. Each beat
telegraphs a target tile ahead of time; the player walks there and **stands** on it, and the beat is
judged by where they are standing and how long they settled. Hitting beats builds combo, crowd hype
and Fever, while misses drain a life gauge that can fail the run early. Coins, cosmetics, songs,
achievements, XP and lifetime stats persist between runs. The dance floor does not.

Two players can share a session in co-op or battle modes. A lone player can play any unlocked track
solo.

The design authority is [docs/MASTER_PLAN.md](docs/MASTER_PLAN.md); the other documents under
`docs/` serve it. Where a design document and the code disagree about something already built, the
code wins and the document needs updating: the core loop lives in `Server/Controllers/RunController` (the
judge) and `Shared/Core/Timing.luau`. Where the code simply has no opinion yet, the plan decides.

The working title is Dance Dance Step, which is what the code logs and what the DataStore is named.
Pitch material calls it *Encore*. Both stand until a final name is picked, so don't rename anything
in `src/` on the strength of either.

## The core loop, precisely

This is the part most likely to be misunderstood, so it is stated first.

**Plain steps are not tapped.** The server telegraphs the target tile a travel window ahead (4 beats
on easy, 3 on normal, hard and expert). The player walks onto it. When the beat lands, the server looks
at where the player is standing:

- Settled on the tile for at least half a beat: **Perfect**
- Settled for at least 150 ms: **Great**
- On the tile but only just arrived: **Good**
- Not on the tile, and still not there after a 140 ms late-arrival grace: **Miss**

That is the stand-and-wait mode. The default is the pad (`CoreRules.Modes.OnBeat` on the 5x5 floor), where
Perfect is kept for a step that **lands on the beat**: standing there early, or dodging a danger tile, is
`CoreRules.StandGrade` / `DodgeGrade` (Great).

**Holds and slides are started by an input.** The client sends `SubmitHit`; the server verifies the
player stays on the tile for the hold's duration, or that they crossed every tile of the slide path.
Leaving a hold early downgrades to Good at 60% held, otherwise Miss.

**Danger steps are judged by avoidance.** Standing anywhere except the danger tile when the beat
lands is a Perfect; standing on it is a Miss.

`Shared/Core/Timing.luau` owns every window and difficulty profile. Never hard-code a timing number
anywhere else.

## Layout

```
src/
  ServerScriptService/Server.server.luau   the server's only Script: boots ServerStorage.Server.Inits
  StarterPlayerScripts/Client.client.luau  the client's only LocalScript: boots ReplicatedStorage.Client.Inits
  ReplicatedStorage/Shared/        loaded by both sides; plain ModuleScripts, every one inside a folder
    Packages/                      third-party code, verbatim but for require paths: Loader (sleitnick 2.0.0),
                                   LemonSignal (1.11.0), Fusion (0.3.0), Replica (ReplicaClient, ReplicaShared),
                                   ByteNet, and from AB Testing Place ObjectScope, LazyFrame, collector,
                                   persistentcollector
    Utility/                       Lifecycle (the boot), SafeLoader, Signal (wraps LemonSignal), Maid, Stepper, Solvers,
                                   Ease (the easing curves the client animates with), CullingOptimizer (CullerStates:
                                   something runs or draws only near the camera or player and while its activation
                                   functions agree, and optionally while on screen (SetViewRadius), checked on a Stepper),
                                   TickClock (waits and repeats on one Heartbeat, either side)
    Network/RemoteContract         THE network contract: every RemoteEvent, its direction and rate limit
    Network/Packets                the ByteNet packets, which only ObjectScope's field writes use; Define declares
                                   one, Resolver flattens them into paths, Namespace builds them, Signals re-fires
                                   them on the client by path
    Objects/                       replicated classes (ObjectScope), one folder per namespace: Run.RunObject (one
                                   player's run: identity, score, combo, grades, life, hype, Fever, pause, abilities),
                                   Testing.MockObject
    Core/                          the judge's rules, the same on server and client
      Timing                       judgement windows, difficulty profiles, stand-and-wait grading
      CoreRules                    the play modes and the grade each gives
      RhythmSession  AudioClock    per-run beat clock and step cursor; where the music is
      HitValidator                 judges one submitted hit against one step
      ArrivalLedger                the client's landing reports, held until the server's view confirms them
      Scoring  ScoreSummary        points, combo, per-grade counters, end-of-run rank
    Gameplay/                      LifeGauge, CrowdHype, FeverSystem (the three run-state meters); Abilities (charge,
                                   cooldowns, timed effects, verdict changes); HighwayLanes; MultiplayerModes
    Floor/                         Board (floor maths for the active layout; coord <-> world; a floor per player),
                                   BoardLayouts (the floor shapes and the chart remap onto each), TileState,
                                   StepPlanner (neighbours, tap paths, the buffered step queue), StraightSteps (easy and
                                   normal targets on the dancer's row or column), StageBlockout (where the arena's zones sit)
    Music/                         SongSchema (chart validation), SongMapCatalog (the catalog), SongCollection (unlock
                                   rules), TutorialChart (the first-join lesson: one drill per step type)
      Songs/                       the charts in the catalog, written by scripts/ and never by hand; for now
                                   Our Hearts, I Don't Wait, Under the Starlight, Just a Little Static and Do You Read Me
    Configurations/                PlayerSettings (every Settings window option; the server checks changes against it),
                                   InputStrategy (per-device modes and input tunables), PerformanceBudget, HudContract,
                                   Testers (who may run Cmdr commands in a live server)
    Avatar/                        CosmeticBuilds (how a cosmetic looks on a character, real avatar and try-on preview),
                                   DancePoses
    Catalogs/                      cosmetics, emotes, characters, stages, themes, audio, VFX, abilities
                                   (AbilityCatalog), achievements, economy, levels and the other content tables
    Policies/                      rights, UGC and monetization guardrails (see Rights, below)
  ServerStorage/Server/            server-only modules, never replicated
    Packages/                      third-party code: ProfileStore (1.0.3), ReplicaServer, Cmdr (AB Testing Place's copy)
    Cmdr/                          this game's Cmdr: GameHooks (Permissions: Studio or a tester), GameTypes (songId),
                                   GameCommands (givecoins, unlocksong, playsong, setrank); each command is a
                                   definition module and its <name>Server module, calling the same public methods
    Inits/CmdrInit                 registers Cmdr's types, hooks and commands and stamps testers on join
    Network/Signals                the server's signal registry: every server event other modules listen to
    Network/NetworkController      the one listener for every ask (rate limit, payload check) and the one sender
    Inits/Priority/CoreInit        turns player join and leave and character spawns into Network/Signals (runs first)
    Inits/Priority/NetworkInit     creates every RemoteEvent from RemoteContract, builds the ByteNet packets and
                                   starts ObjectScope
    Inits/Priority/DataInit        loads each player's profile on join, releases it on leave, autosaves on TickClock;
                                   Get() hands out PlayerDataService, ObserveLoaded(fn) each loaded profile
    Inits/Doors/                   one per system (Shop, Rewards, Profile, Match, Market, World, Onboarding, Run):
                                   binds its asks on NetworkController and hands each to its owner
    Inits/Systems                  starts the Cores and MatchHarness
    Core/                          one singleton per system, each owning its services (Start() is idempotent):
                                   Rewards (payouts, codes), Shop (equip, cosmetic and song purchases, Robux),
                                   ProfileView (builds the client's profile view and pushes it), World (cosmetics on
                                   the character, stations, the arena each player sees), Leaderboards (boards,
                                   league, podium, leaderstats), Market, Onboarding, Funnels, and RunResults (what a
                                   finished run pays, ranks and reports to the match)
    Data/                          the one writer of each profile record: Wallet (coins), Songs (unlocks),
                                   Preferences (play mode, stage marks, ability loadout, settings, timing offset)
    Harnesses/MatchHarness         owns MultiplayerService: adds each loaded player, clears them on leave
    Inits/RunInit                  starts RunHarness
    Harnesses/RunHarness           players and their runs: starts a song solo or for a match, pauses, ends a run on
                                   leave, and steps every run's judge each Heartbeat
    Controllers/RunController      one run: its state and its Run object (Sync writes the meters); beside it the
                                   judge, split by job: Judge (the per-frame step), OnBeatJudge, HighwayJudge,
                                   Inputs (run input), Verdicts (scoring a verdict, the end of a run), Audit
                                   (position and anti-cheat), TimingOffsets, Context (what they share)
    Inits/FeatureRegistry          requires the catalog modules so they load and validate
    Inits/BootLog                  a boot log line
    Inits/World/                   the island's tagged props: photo-pose flowers, star flashes, sparks, teleport doors,
                                   the band switch (a part tagged BandSwitch flips its parent's Active attribute)
    Services/                      classes constructed with .new() by the Core or harness that owns them
      PlayerDataService            profiles on ProfileStore (session-locked), schema migration, the old-store import
      ProfileViewService           replicates each player's profile view through Replica, changed keys only
      RewardService                song payouts, achievements, XP, daily challenges, the play-time gifts
      InventoryService             cosmetic purchase and equip
      LeaderboardService           OrderedDataStore boards, weekly rotation
      MultiplayerService           queue, parties, matches, rematch
      CosmeticVisualsService       welds lightsticks, trails and auras to the character
      RateLimiter                  per-player, per-key request buckets
      AbilityService               fires a run's abilities and applies them to its verdicts (for RunController)
      StationService               in a hub place, the stations' Pick a Song prompts and the trip back from the stage
      DataStoreRetry               the shared DataStore budget wait and retry loop
      FunnelService                logs FunnelCatalog's funnels to AnalyticsService
      OnboardingService            lesson drills passed, steps and tips done, the one-time gift; pushed to the client
  ReplicatedStorage/Client/        client-only modules, started by the Client entry script
    Inits/Priority/CoreInit        turns the local character's spawns into Network/Signals (runs first)
    Inits/Priority/NetworkInit     starts NetworkController (the packet listeners) and ObjectScope
    Inits/CmdrInit                 opens the F2 command panel for testers and in Studio
    Inits/Main                     wiring only: builds the views and controllers, hands each its deps, starts them
    Core/                          a client Core per system, the client's view of it: ClientProfile (the profile view),
                                   ClientRun (the local player's Run object: Get, Watch(field, fn), Changed), and
                                   Frame, the rhythm's per-frame loop (Bind(phase, fn) runs the mover, the run, the
                                   audio clock and held input in a fixed order; Count() for frame-rate checks)
    Inits/StageBlockoutRenderer    binds Workspace.Arena and keeps it on the beat
    Inits/FarVFXCuller  FallGuard  Bouncy    distance culling of StreamedVFX, the fall reset, bouncy pads
    Inits/PropMotion  BandRings  LoopAnimations    island motion on this client only, near and on screen: props
                                   tagged PropMotion spin and bob, rings tagged BandRing pulse while their band is
                                   Active, models tagged LoopAnimation play their Animation on a loop
    Inits/PropMotion               spins and bobs PropMotion-tagged props (SpinSpeed, SpinWorld, BobHeight, BobSpeed) while near and on screen
    Debug/FpsLog                   Studio frame-rate lines per state; measure() for A/B checks
    Controllers/                   the game logic, one concern each; the only code that touches remotes
      RunController                one run: session clock, telegraph, settle ring, verdict feedback
      LobbyController              song list, picking a track, play mode, lobby rewards
      ShopController               profile mirror, shop rows, purchase and equip
      CalibrationController        the player's input-latency offset
      FloorController              which floor is the player's own, the camera, and the rival's ghost floor
      SettingsController           applies the Settings window's volumes, quality, blur and camera shake, and saves them
      HighwayController            the highway mode: lane presses to the server, notes on screen, the dance step
      AbilityController            the floor pickup and the ability cards (abilities fire by stepping on them), the loadout picker
      HubController                in a hub place, island (free walk, own camera and lighting) versus stage
      ProgressController           queues what a run gained: the stage-up reveal, then achievement and daily toasts
      StagesController             Stage Challenge between runs: the stages snapshot onto the Stages screens, the play mode
      OnboardingController         first join: lesson drills, timing check, first song, then tips as they become useful
      AutoplayController           Studio only: plays the chart (Workspace.Autoplay) and steps onto ability
                                   pickups (Workspace.AutoplayAbilities) through the real input, for playtests
    Input/                         devices; they turn presses and taps into intents
      InputController              WASD/arrows/D-pad/stick/on-screen pad to steps, taps to tiles
      StepMover                    moves the local character tile to tile; buffers presses
      HotkeyController             keyboard shortcuts that forward to the controllers
      DeviceMode                   touch, keyboard or gamepad
    UI/                            drawing only: no remotes, no game rules
      HUDController                composes the screens; owns run mode and photo mode
      UiKit                        colours, label and button builders, key hints, viewport helpers
      TweenSlots  TextStyles       one tween per key; combo tiers, the rainbow and the grade palette
      HudFx  HudWave  GradeLine    the pad HUD's parts: fades and sprite effects, the music-driven equalizer
                                   bars, and the chrome grade call-out; NeonPanel animates the outlined panels
      AvatarPuppet                 a copy of an avatar in a ViewportFrame that mirrors the live dancer
      VisibleCullState             a GuiObject's visibility and screen rect, kept from property events (ported from
                                   AB Testing Place); read GetRect() instead of AbsolutePosition in a frame loop
      Screens/                     RunHud, HintBar, SideMenu, MultiplayerPanel, SongSelectScreen,
                                   ResultsScreen, PauseOverlay, ShopPanel, SettingsPanel, StepPad, NoteHighway, SongBar, PadHud,
                                   RivalPortrait, AbilityBar, AbilityPicker, MenuScreen, ProgressPopups, StagesScreen, StagePanels
                                   (MenuScreen also runs the Menu's FeaturedStage card, MenuOpenFx burst and MenuDrift layers)
    Network/                       NetworkController (every remote goes through it), Telemetry, Signals (the
                                   client's signal registry)
    Floor/                         BoardView (the dance floor: tile states, telegraph, timing ring, hit
                                   flashes; copies the authored Workspace.DanceFloor) and RivalFloor (the
                                   rival's ghost floor and bot)
    Audio/                         AudioController (the song track, one prepared asset at a time), SFXController,
                                   SoundGroups (the music, effects, dance and menu volumes)
    Dance/                         the dancer: DanceAnimator, the pad's PadDanceMoves, DanceRig (joint posing),
                                   AvatarReactionController (catalog emotes at milestones)
    Effects/                       VFXController (particles, performance tier watchdog)
    World/                         the arena: build (authors Workspace.Arena) and bind (animates it: the street
                                   stage Arena.Street through ArenaStreet, the disco stage and truss through
                                   ArenaStage and ArenaDisco), plus StageLighting and
                                   CameraController (the floor overview, or the highway's stage shot)
  ServerStorage/Tests/             specs for the pure Shared modules; Runner runs them in Studio Edit mode
  ServerStorage/ArchivedSongs/     every other song and the old ChartGenerator, out of the catalog, kept to bring back
docs/MASTER_PLAN.md                the design authority: the bet, the pillars, the roadmap
docs/GAMEPLAY_PLAN.md              the plan to make the core loop fun first, then build on it; start here to continue
docs/REFERENCE_GAMES.md            what other rhythm games do and what we take from each
docs/PLAYER_PROGRESSION.md         difficulty scaling, mastery tracks, level rewards, UGC
docs/HUB_LAYOUT.md                 the hub's stations, NPCs and size budget
docs/SELLING_ANIMATIONS.md         what animation content is sold and where it fires
docs/MILESTONES.md                 contract milestones and payments, separate from the roadmap
docs/OPEN_QUESTIONS_AND_RISKS.md   decisions taken and what is still unanswered
docs/UI_REQUIREMENTS_CORE_LOOP.md  what must be on screen through the loop, and each screen's states
docs/UI_STYLE.md                   how the HUD and stage look
docs/CHANGELOG.md                  what changed and why, newest first
scripts/                           hygiene check, git hook setup, the chart generators, and push-to-studio.py
                                   (makes the open place match src/ through `argon exec` when Argon stops syncing)
tools/scripts/                     image helpers for UI art
```

`src/ReplicatedFirst` holds the loading screen script, which shows a copy of `ReplicatedFirst.Loading` (authored in the place file, so it is up from the first frame). Everything not under `src/` lives in the place file and is edited in Studio. Place assets the code loads sit under `ReplicatedStorage.Assets` (Arenas, AnimationPacks, BurstVfx, and UI with UIStyles and FadeGui); content nobody has sorted yet goes in `ServerStorage.Misc`, and retired content in `ServerStorage.Archive`. Anything under
`src/` is overwritten by Argon, so edit it here, not in Studio.

## Architecture

The code follows the lifecycle used in AB Testing Place: two entry scripts, everything else a
ModuleScript started by them. The packages agreed for the framework port are ProfileStore, Replica, Fusion and
ObjectScope; there is no Knit and no Janitor, and don't introduce another framework or package without asking.

- **Two entry scripts, nothing else runs on its own.** `ServerScriptService.Server` (a Script) and
  `StarterPlayerScripts.Client` (a LocalScript) call `Shared/Utility/Lifecycle.Boot` on
  `ServerStorage.Server.Inits` and `ReplicatedStorage.Client.Inits`. Never add another Script or
  LocalScript under `src/`: a Script does not run in ServerStorage and a LocalScript does not run in
  ReplicatedStorage, and a stray one runs outside the boot order.
- **Inits are the lifecycle.** An init is a ModuleScript under `Inits/` that returns a table with
  `Start()`. Its module scope holds requires, remote lookups, constants, state and functions;
  `Start()` holds the wiring (event connections, loops, handlers). Modules under `Inits/Priority`
  run first, one at a time in name order, through `Init()`; an `Init()` that returns false stops the
  boot. Every other init is then loaded with `SafeLoader` (a module that fails to load is named and
  skipped) and its `Start()` is spawned, so inits start concurrently and one that yields never holds
  up the rest. Module scope must never wait on something another init creates: the loader requires
  the inits one after another.
- **Requires are absolute from a root, or between siblings.** A module names its root once
  (`local Client = ReplicatedStorage:WaitForChild("Client")`, likewise `Shared` and `Server`) and
  requires from it (`require(Client.UI.UiKit)`); siblings use `require(script.Parent.Timing)`. Never
  walk ancestors with `script.Parent.Parent`: it encodes today's depth and breaks on the next move.
  There is no require-by-string and no `@game/...` alias in this project.
- **Signals are declared, then used by path.** `Server/Network/Signals` and `Client/Network/Signals`
  list every event other modules listen to, as a nested table with a comment giving the payload.
  Listen with `Signals:On("Player.OnPlayerRemoving", fn)` and fire with `Signals:Fire(path, ...)`;
  firing a path that is not declared does nothing, so declare it beside the others first. A service never
  takes a callback field (`service.onSomething = fn`) for others to fill in: a second listener would
  replace the first. It fires a declared signal (`Match.OnChanged`, `Match.OnRematch`,
  `Shop.OnRobuxGranted`, `Data.OnProfileChanged`) and whoever cares listens.
- **Repeating or delayed work goes on `Shared/Utility/TickClock`** (Delay, Wait, Every, Cancel on one
  Heartbeat, on either side), or on a `Stepper` for work at a fixed rate; never in a `while true do
  task.wait()` loop of its own. Autosave, the leaderboard refresh and the client's panel timers run on it.
- **Nothing connects to RenderStepped or Heartbeat for itself.** Work the rhythm needs every frame binds a
  phase on the client's `Core/Frame` (add the phase to its ordered list); anything that can run slower,
  such as a HUD animation, goes on a `Stepper` at the rate it needs and is removed while hidden. The
  camera's `BindToRenderStep` and the dance rig's `PreSimulation` hook stay where they are, because the
  engine phase is the point.
- **Player and character events come from CoreInit**, never from `Players` or `LocalPlayer` directly.
  A module that needs every player calls `CoreInit.ObservePlayers(fn)` (the players already here,
  then each new one) and listens to `Player.OnPlayerRemoving`; on the client,
  `CoreInit.ObserveCharacter(fn)` or `Character.OnCharacterAdded`.
- **Services are classes, each owned by one Core.** `RewardService.new(playerData)` is built once, by
  the Core that owns it (`Core/Rewards` holds it as `Rewards.Service`), and everyone else reaches it
  through that Core. A door decides nothing: it resolves the player and calls the owner. Each Core's
  `Start()` is idempotent, and `Inits/Systems` starts them all.
- **Modules reach each other by require.** A Core is a module-level singleton, so requiring it is
  enough, and `DataInit.Get()` hands out the profiles. There are no globals.
- **Every Shared module lives in a folder**, never loose at the root of `Shared`. Put a new one in
  the folder it belongs to (`Core`, `Gameplay`, `Floor`, `Music`, `Configurations`, `Avatar`,
  `Network`, `Utility`, `Catalogs`, `Policies`), or make a new folder when none fits.
- **Shared/Packages** and **Server/Packages** hold third-party code verbatim (`Loader`, `LemonSignal`, `Fusion`,
  Replica, `ProfileStore` 1.0.3, and AB's `ObjectScope`, `LazyFrame`, `collector`, `persistentcollector`); don't
  edit it. Only require paths were changed when they came in, and ObjectScope's `Wire` (its writes go through
  `NetworkController.SendPacketAll`) and `ObjectMap` (this game's classes) are ours.
  **Shared/Utility** holds `Maid`, `SafeLoader`, `Stepper` and `Solvers` (ported from AB Testing
  Place), `Lifecycle`, `Ease`, `CullingOptimizer`, `Path` (dotted paths, from AB), `SignalRegistry`,
  `TickClock` (from AB, without its tick speed), and `Signal`, the wrapper over LemonSignal. Make signals with
  `Signal.new()`, never with LemonSignal directly.

### Networking

1. **Declare the event in `Shared/Network/RemoteContract.luau` first.** Give it a `name` (the same as its
   key), a `direction` and its `payload`. A client-to-server event also gets a `rateLimitPerSecond`, and its
   `payload` maps each key to a type: `"string"`, `"number"` (finite), `"boolean"`, `"table"` or `"any"`,
   with a trailing `?` for an optional key. Entries are keyed by name, so you may add one anywhere.
2. The `NetworkInit` priority init creates every RemoteEvent under `ReplicatedStorage.Remotes` at boot.
   You never create, look up or connect to a RemoteEvent by hand.
3. **On the server**, `Server/Network/NetworkController` is the only `OnServerEvent` listener. It rate
   limits each ask and checks its payload against the contract before any handler runs; a payload that
   fails is dropped and announced on `Network.OnRejected`. Bind the handler in its system's door under
   `Inits/Doors`, check only what the contract cannot say, and answer
   with `NetworkController.SendTo` or `SendAll`.

```lua
NetworkController.On("SomeEvent", function(player: Player, payload: any)
	-- payload.someId is already a string
	local ok, reason = Something.DoIt(player, payload.someId)

	NetworkController.SendTo(player, "SomeResult", { ok = ok, reason = reason })
end)
```

4. **On the client**, a controller gets `deps.network` (`Client/Network/NetworkController`) from `Main`:
   `Send(name, payload)` for an ask, `On(name, fn)` for a moment such as `HitResult`, and `Observe(name, fn)`
   for state the server pushes, which also hands over the latest payload already heard.
5. **ByteNet is ObjectScope's transport only.** `Shared/Network/Packets` declares one packet per ObjectScope
   wire kind and nothing else: asks, answers and moments stay RemoteEvents in `RemoteContract`. Never call a
   packet's `listen` (it can't be disconnected); the client's NetworkController is the one listener and
   re-fires each packet on `Shared/Network/Signals.ByteNet`. Packet and struct ids come from the sorted
   paths, so the tree must be identical on both sides: never branch it on `RunService:IsServer()`.

### Replicated objects

A live thing with state that both sides read (a run, a match, a session) is an ObjectScope object, not a set
of remotes. Declare its fields once with `Definition.new("<Namespace>.<Name>")` in
`Shared/Objects/<Namespace>/<Name>`, register the module in `Packages/ObjectScope/ObjectMap` under the same
address, and name in a comment there the one server module that creates and ends it. The server makes it with
`ObjectScope.CreateReplicator(address, id, initialValues)` (initial values ride the creation) and writes with
`:Set` or `:SetMany` (one message); both sides read with `:Get` and listen with `:OnSet`, so a read written in
the shared half answers the same on both. Sized and native fields ride ByteNet, composites ride Replica, and a
late joiner gets every field in the creation. `ObjectScope.Start` runs once per side, in `NetworkInit`.

The run is the first: `Run.RunObject`, written by the server's `RunController` (`Sync` after each verdict,
item, ability change and pause) and read on the client through `Core/ClientRun`. Pause state comes only from
it. `HitResult` still carries the totals its verdict was scored with, and `AbilityState` the bar and its
moments, because the current HUD reconciles its predicted combo in the same frame; a HUD built on `ClientRun`
reads the object and leaves those remotes to the verdict and the ability moments.

### Server authority

The server decides every outcome. This is not negotiable and it is the review bar for any change
under `src/`.

- **The server judges every step.** The client animates the board and submits holds and slides; it
  never decides a grade. The run's `Audit` reads the player's real character position through
  `Board.worldToCoord` and judges against that.
- **Position is never fabricated.** A player with no character or standing off the board is judged a
  Miss with reason `no_position`, never given an assumed tile.
- **Anti-cheat is recorded, not just rejected.** `recordSuspicious` counts
  `impossible_tile_travel`, `tile_dwell_too_short`, `repeated_step_attempt`,
  `stale_or_future_step_index`, `non_adjacent_tile_move_request` and `malformed_payload` (run input
  that failed the contract check) on the session. Keep adding to that table rather than silently
  dropping bad input.
- **Currency, ownership, unlocks and rewards are server-side.** The client gates the UI for
  friendliness; the server rejects the request regardless.
- **Timing offset is clamped** to +/- 0.25 s, and a device default never overrides a calibration the
  player set. After each onBeat run the client tunes it toward the player's median timed press
  (`Timing.AutoTune`), through the same remote as a manual change.

### Data

- `PlayerDataService` keeps each profile in a session-locked ProfileStore session (store
  `DanceDanceStepProfiles`), so two servers never hold the same player's data. A player whose session
  can't start, or whose session another server takes, is kicked with a message rather than playing
  on unsaved. On a player's first session their profile from the old raw store,
  `DanceDanceStepProfilesV1`, replaces the fresh one once (`v1Imported`); a failed read kicks and
  retries on the next join, so the import can never overwrite newer progress.
- The schema is `DEFAULT_PROFILE` at the top of that file, with `CURRENT_SCHEMA_VERSION`. Add a key
  by adding it there with a default; `mergeDefaults` backfills it into existing profiles on load.
  Never rename or remove a saved key without a migration in `migrate`.
- `:get(player)` returns the live table. Mutate it, then call `:markDirty(player)`. ProfileStore saves
  every session on its own timer and when the session ends on leave; dirty sessions are also saved
  every 60 s, and `:save(player)` forces one after a purchase.
- `Inits/Priority/DataInit` loads a profile as its player joins and releases it as they leave. Read one
  with `DataInit.Get():get(player)`, and wait for it with `DataInit.ObserveLoaded(fn)` (the profiles
  already loaded, then each new one), not on the join itself.
- **Each record has one writer** under `Server/Data`: `Wallet` for coins, `Songs` for unlocks,
  `Preferences` for the player's own choices. Write through it, never to the key directly, so a rule
  about a record lives in one place.
- `:markDirty` fires `Data.OnProfileChanged`, which the profile view, the arena and the leaderstats
  follow, so a write needs no push of its own. `ProfileView.Sync(player)` pushes at once, for an answer
  that must not reach the client before the view.
- **The client never gets the raw profile.** `Core/ProfileView` builds a view of it and
  `ProfileViewService` replicates that view through Replica, sending only the top-level keys that
  changed. On the client, `Core/ClientProfile.Observe(fn)` hands a reader the whole view now and after
  each change (a fresh copy, at most once a frame).
- **In Studio, ProfileStore runs on its in-memory mock** so play tests start from a fresh default profile.
  Leaderboards fall back to in-memory boards for the same reason. Test persistence in a real server.
- Match state is never saved. Score, combo, life, hype, Fever and the step cursor live in the player's
  `RunController` (held by `RunHarness`) and its Run object, and are dropped when the next run starts or
  the player leaves.

### Client

Controllers display and predict; they never decide. The client is layered, and a layer only reaches
down:

- `UI/` draws state and reports taps. A screen never requires a controller, a remote or a game rule.
- `Input/` turns devices into intents (a step, a tapped tile). It does not know what a step means.
- `Controllers/` hold the logic and are the only place a remote is fired or listened to, through
  `deps.network`; a controller never looks one up itself.
- The `Main` init builds everything and passes each controller what it needs. Add a controller by
  writing the module and wiring it there. Don't grow `Main` or `HUDController` with logic.

`RunController` holds a local `RhythmSession` purely to drive the telegraph and animation ahead of the
server's verdict. When a `HitResult` arrives, the server's numbers win.

The client moves its own character: `StepMover` steps it tile to tile at the difficulty's
`Timing.getStepSeconds`, and Roblox's default WASD and thumbstick walking is disabled. The server still
judges the replicated position, so nothing the client does can award a grade.

The HUD is **built in code**, one module per screen under `UI/Screens/`, except the pad run HUD and
its on-screen keys: those are authored in `StarterGui.PadHud` (in the place file, not under `src/`), and
`PadHud`, `StepPad`, `SongBar`, `RivalPortrait` (the `RivalCard`) and `AbilityBar` (each layout's `Abilities`
cards, and `Derail.HUD.HudFrame` off the pad) bind to them by name. The other in-run screens (pause, settings, the
run's hints and the floor-event banner) are authored the same way in `StarterGui.GameHud`, bound by `PauseOverlay`,
`SettingsPanel`, `HintBar` and `EventBanner`, and the song picker is `StarterGui.Songs`, bound by
`SongSelectScreen`. The lesson card and timing-check tap pad are `StarterGui.Lesson`, bound by `TutorialOverlay`, and the rank-up card and toasts are `StarterGui.Progress`, bound by `ProgressPopups`. The stage screens (mode tile and PLAY, mode list, setlist board, stage-up reveal) are `StarterGui.Stages`, bound by `StagesScreen`, with its song browser, roadmap, challenge prompt and results XP panel bound by `StagePanels`. The lobby HUD (icon rail, player card, daily challenges, mode button, hint) is
`StarterGui.Lobby`, bound by `SideMenu`, `MultiplayerPanel` and `HintBar`, and the windows its rail opens
(Loadout, Shop, Settings) are `StarterGui.Menu`, bound by `MenuScreen`, `AbilityPicker`, `ShopPanel` and
`SettingsPanel`. The arena is the other way round: it is parts in `Workspace.Arena`,
authored once from `World/` and edited in Studio, and the `StageBlockoutRenderer` init only binds
and animates them. If a place has no arena it is built at runtime from the same code. Where the stage sits is Workspace's `DanceFloorOrigin` attribute (default the world origin). A place
with `DanceHub` set is a hub: the stage is visited from a station rather than being the whole world, and
`Arena` and `DanceFloor` must be Persistent models stamped with a `Parts` attribute so streaming always
delivers them (`World/StreamedModel`). The dance floor works the same way: `Workspace.DanceFloor`
is authored by `BoardView.authorFloor`, and each player's floor is a copy of it snapped to the board's
origin, so moving the model never moves where a step is judged.
The authored screens share one style sheet, `ReplicatedStorage.Assets.UI.UIStyles` (in the place file): tag an element
(`Card`, `Chip`, `Pill`...) for its look, and toggle state by tag, not colour.
See [docs/UI_STYLE.md](docs/UI_STYLE.md) before changing how anything looks.

## Luau style

- Start a new module with `--!strict`. Much of the existing code predates this and is untyped; that
  is a known gap, not a licence to add more. Type public function parameters and returns. Use
  `:: any` only at real boundaries (remote payloads, vendored APIs).
- Indent with tabs. Double quotes. Lines up to about 120 characters (`stylua.toml`).
- Names: `PascalCase` modules, types and public methods; `camelCase` locals and local functions;
  `UPPER_SNAKE` constants. Services end in `Service`, controllers in `Controller`.
- File order: `game:GetService` calls, then requires, then remote lookups, then constants, then the
  module table, then state, then functions, then the return.
- No globals. No `shared`.
- `task.wait`/`task.spawn`/`task.delay`, never `wait`/`spawn`/`delay`.
- Prefer early returns and guard clauses to nested `if`s.
- Tag warnings with the game name: `warn("[DanceDanceStep] ...")`.
- Clear per-player tables on `Player.OnPlayerRemoving`. Every service that keys state by `Player` already
  has a `:clear(player)`; call it from the `Player.OnPlayerRemoving` handler of the Core or harness
  that owns it.
- Wrap `DataStore`, `MarketplaceService` and asset loads in `pcall` and handle the failure path.
- Don't invent Roblox APIs.

## Comments: default to none

Write **very few** comments. Code that needs explaining should be rewritten, not annotated: good
names, small functions, named constants. Add a comment **only** for a non-obvious *why*: an engine
quirk, a race condition, a security reason, or a value that has to stay what it is. Most files
deserve zero to three.

Never write comments that restate the code, section banners, commented-out code, changelog or
history comments, `TODO`/`FIXME` without a concrete description, or module header essays. The
pre-commit hook rejects most of these. Don't start comment-only cleanups nobody asked for.

## Rights and content policy

This matters more here than in most projects, because it is a music game.

- **No real K-pop, no licensed music, no celebrity likeness, no real brand or label.** Tracks are
  repo-generated and owned, and every entry in `AudioCatalog` carries a `rights` field and a
  `rightsProof`. `RightsPolicy.luau` lists the rules; `AudioCatalog.isPublicReleaseReady` is the
  gate.
- Art is original pixel art. Characters are fictional placeholders until something is licensed.
- `MonetizationPolicy` keeps gacha disabled and cosmetic-only, and a run that used an ability (`AbilityCatalog`)
  pays but never ranks on a leaderboard. Don't flip those without the policy review the files describe.
- Audio loads one prepared asset at a time (`AudioCatalog.LibraryPolicy`), so a large catalog never
  loads at startup.

## Performance

`PerformanceBudget.luau` holds the targets: 30 fps floor, 60 fps target, 340 runtime stage parts,
170 dance floor parts, 16 stage lights. `VFXController` picks a quality tier at startup and a
watchdog drops it when frame rate sags. New stage decoration goes through a quality profile, and
anything decorative and distant gets the `StreamedVFX` tag so `FarVFXCuller` can cull it.
Anything that animates or draws only for a place or a state (the arena runs only at the stage) gets a
`CullerState` on a `CullingOptimizer` rather than its own distance loop. In world UI, give shapes one shared
image (sliced for rounded corners) instead of a `UICorner`: each UICorner shape is its own draw call.
Never read `AbsolutePosition` or `AbsoluteSize` in a per-frame loop after writing UI: each read forces a layout.
Keep the rect with a `VisibleCullState` (or a property-changed connection) and read that, and pause UI tweens
while their screen is hidden. A spinning or bobbing prop gets the `PropMotion` tag, not its own script.

## Repo hygiene

- Keep diffs minimal and on-task. Don't reformat or rename code you aren't changing.
- No stray files: no `_old`, `backup`, `copy`, `_audit`, `test123` or scratch files. Scratch work
  goes in a temp directory outside the repo.
- Never commit place or model files (`.rbxl`, `.rbxm`) or large binaries.
- Documentation lives in `docs/`. Don't create new `.md` files unless asked; update the existing one.
- Run `scripts/check-clean.sh` (or `scripts/check-clean.ps1`) before finishing a task.
- Turn on the pre-commit hook once per clone: `sh scripts/setup-hooks.sh` or
  `powershell scripts/setup-hooks.ps1`.

## Git

- Small, focused commits, each doing one logical thing.
- Short subject, phrased as a command, no trailing full stop: `Add expert difficulty`, not
  `Added expert difficulty` or `Updates`. Aim for a handful of words; 72 characters is the ceiling,
  not the target.
- Add a body only when the why isn't obvious, wrapped at 72 columns. A couple of plain sentences.
  Say why, not what the diff already shows.
- Check `git status` and `git diff --cached` before committing, and stage only what you meant to
  change.
- Don't commit unless asked. Never skip hooks (`--no-verify`) and never rewrite published history.

### Changelog

Anything a player or another developer would notice gets **one line** in
[docs/CHANGELOG.md](docs/CHANGELOG.md), under **Unreleased**, in the same change that causes it.
That means features, behaviour and balance changes, removals, fixes, and anything that alters the
build or the workflow. Refactors, comment edits and formatting do not.

Write it the way you would tell a teammate: what changed and what it means, in plain words. One
line, two if it genuinely needs it. No restating the diff, no paragraph of justification. When a
place is published, rename **Unreleased** to the version and date and open a fresh one above it.
