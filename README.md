# GOD AIM – modular billiards aiming assistant (Roblox / Luau)

A client-side aiming assistant: a smooth, frame-independent cue-rotation engine,
a geometry-based trajectory/ghost-ball/pocket predictor, and a draggable dark UI.
It **draws guides and rotates the cue through the game's own aiming call. It never takes a shot.**

## Read this first: what "universal" really means

GOD AIM is **not** a drop-in tool for every billiards game. Every game stores its
table, balls and cue differently, and a script cannot legitimately know any of that
without the game exposing it. So the project is split in two:

* **Universal part (this package):** UI, aiming engine, physics, visuals.
* **Game-specific part (an adapter, ~60 lines):** tells GodAim where the table,
  balls and cue are, and how to apply a new aim angle.

If a game has no adapter, GodAim shows "This game isn't supported" and does nothing.
It does not guess object names, read other games' internals, fire RemoteEvents, or
interfere with other players.

**Intended use:** your own game, or a game whose developer gave you permission and
a public interface. In a competitive game, ship it as an opt-in practice/accessibility
feature and use `adapter.Policy` to switch off whatever shouldn't be allowed
(e.g. `Bank = false`, `Pocket = false`). Running aim assists inside someone else's
competitive experience without their consent breaks Roblox's rules and ruins the
game for others; this package is not built for that and has no adapters for such games.

## Install (Studio)

1. In `StarterPlayer ▸ StarterPlayerScripts` create a **LocalScript** named `GodAim`.
2. Paste the contents of `init.client.lua` into it.
3. Add these **ModuleScripts as children of that LocalScript**, same names, pasting the matching file:
   `Config`, `Physics`, `AimEngine`, `AimAssist`, `Visuals`, `UI`, `AdapterRegistry`.
4. Add a **Folder** named `Adapters` as a child of the LocalScript, and put
   `SandboxAdapter` and `TemplateAdapter` (ModuleScripts) inside it.
5. Press Play. In Studio the **Sandbox adapter** builds a demo pool table at `(0, 6, 0)`.
   Walk to it, then drag the on-screen **Aim Pad** or use the arrow keys.

Rojo users: copy the `GodAim` folder into `src/StarterPlayer/StarterPlayerScripts/`
(`init.client.lua` becomes the LocalScript, the other files become its children).

## Controls

| Input | Action |
|---|---|
| Aim Pad (drag) | rotate cue (touch or mouse) |
| ← / → | rotate cue, frame-independent |
| ↑ / ↓ | cue elevation (if the adapter supports pitch) |
| Hold Ctrl | temporary fine aim |
| Right Shift | show/hide the window |
| Title bar drag | move window; **–** minimize; **+** normal/large |

## Aim modes

| Mode | Sensitivity | Smoothing floor | Extras |
|---|---|---|---|
| Free | your setting | none | fully manual |
| Smooth | 1.0x | 55% | natural interpolation |
| Precision | 0.35x | 70% | slow max speed, maximum stability |
| Sniper | *Sniper Reduction* slider (default 0.12x) | 50% | very fine control |
| Predictive | 0.8x | 55% | forces trajectory, collision, ghost ball, pocket suggestion on |

## How the aiming feels (engine summary)

* Input → target angle → **critically damped spring**, solved in closed form, so motion is identical at 30/60/240 FPS, never overshoots, and accelerates/decelerates smoothly.
* Smoothing 0–100% sets the spring frequency; **0 / Smooth Aim off = instant response** (no spring, no speed cap).
* Max rotation speed clamps the step in smoothed modes. Yaw is unwrapped so the cue always takes the shortest path.
* The camera is never touched.

## Writing an adapter

Copy `Adapters/TemplateAdapter.lua`; the header documents the full contract.
Summary:

```lua
Adapter = {
  Capabilities = { Pitch, ReadBack, RebindOnRespawn },
  Policy       = { Trajectory, Collision, Bank, Ghost, Pocket, Align },  -- false = disabled by the game
  GetTable()   -> { SurfaceY, Center, HalfX, HalfZ, BallRadius, PocketRadius, Pockets = {Vector3} }
  GetBalls()   -> { {Id, Position, IsCue, Legal?} }
  IsMyTurn()   -> boolean
  GetAim()     -> yaw, pitch
  SetAim(yaw, pitch)      -- the game's own authorized aiming call
  Attach(api)  -- optional, if the game supplies its own input deltas
}
```

* **Yaw convention:** shot direction = `Vector3.new(cos a, 0, sin a)`. Convert inside `GetAim`/`SetAim`.
* **HalfX/HalfZ** are extents for ball *centres* (cushion face minus ball radius).
* `GetAim()` must return what `SetAim()` just set. If the game applies aim asynchronously, set `Capabilities.ReadBack = false`.
* Every adapter call is `pcall`-protected; 20 consecutive errors disable the adapter and show a message.

## Physics model and limits

Ideal elastic equal-mass balls, no friction, no spin/english, no throw. It predicts
**geometry** (directions, contact points, ghost-ball position, cushion rebounds,
pocket approach), not speed or distance. Cushion rebound direction is a mirror
reflection; real cushions and spin will differ. `PocketRadius` is a capture radius
you tune per table. Depth is limited to the cue ball plus two chained collisions.

## Troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| "This game isn't supported" | No adapter claimed the game. Write one (Template) or press *Retry detection* after the table loads. |
| Nothing appears in Studio | The Sandbox adapter is Studio-only; check the Output for `[GodAim] Sandbox table created`. Look near `(0, 6, 0)`. |
| Guides float above/below the felt | `SurfaceY` must be the world Y of the ball-resting surface. |
| Rebounds happen in the wrong place | `HalfX/HalfZ` must be ball-centre extents, `Center` the middle of the playable area. |
| Cue jumps back each frame | `GetAim()` doesn't reflect `SetAim()`. Make it read back, or set `ReadBack = false`. |
| Cue rotates the wrong way | Flip `InvertX` or fix the yaw convention in the adapter. |
| Aim Pad steals touches | Turn it off in *Advanced* and use `adapter:Attach(api)` or arrow keys. |
| Assist hidden mid-game | `IsMyTurn()` returned false, or the game's `Policy` disables the feature. |
| Adapter disabled message | It errored 20 times in a row; open Output and fix the reported error. |
| Slider drag scrolls the page (touch) | Drag horizontally; the page locks scrolling while a slider is held. |

Settings are per session (not persisted). Add a DataStore/`SetAttribute` layer in
`Config.newSettings()` if you want saving.

## Files

```
init.client.lua       wiring, RenderStep loop, respawn, cleanup
Config.lua            defaults, mode profiles, settings store
Physics.lua           vector math, ghost ball, collisions, rebounds, pocket solver
AimEngine.lua         input -> critically damped spring -> yaw/pitch
AimAssist.lua         adapter data -> prediction + pocket suggestion (cached)
Visuals.lua           pooled local neon lines and markers
UI.lua                floating window, tabs, sliders, toggles, aim pad
AdapterRegistry.lua   adapter detection and validation
Adapters/SandboxAdapter.lua   working demo table (Studio only)
Adapters/TemplateAdapter.lua  skeleton + full contract
```
