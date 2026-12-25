# Afterlight Expressway — Phase 2 handling handoff

## Delivered

- The existing car/chassis placeholder is unchanged. No car-model generation, replacement, or Phase 1 visual work was performed.
- The existing raycast chassis was retained and improved rather than replaced. The controller now has four independent suspension/contact rays, spring/damper state, anti-roll load transfer, a combined longitudinal/lateral grip curve, weight transfer, drivetrain choices, automatic/manual gears, engine braking, aerodynamic drag/downforce, surface multipliers, assists, and a fixed-step accumulator.
- `src/shared/Tuning.luau` is the single vehicle tuning-values file. `src/shared/Handling.luau` contains behaviour and pure maths, not another tuning file.
- `src/client/InputActions.luau` adapts keyboard, gamepad, and touch to Roblox's Input Action System. Its scriptable touch axes are cleared when the adapter is reinitialized so a missed release cannot leave a stale steer or pedal applied on a restart. `src/client/DebugOverlay.luau` shows wheel load/combined slip, RPM, gear, and the handling settings. `default.project.json` sets `Workspace.PlayerScriptsUseInputActionSystem` to `Enabled`; this is an IAS opt-in, not Server Authority.
- The separate place is **`phase2/afterlight.rbxl`**. The root places and Phase 1 artifact were not overwritten.

## Network model decision

**Kept for this build:** the existing hybrid model with immediate client-side chassis prediction/network ownership and server-owned run/reward state. This preserves driver responsiveness without waiting for a server round trip.

**Server Authority was evaluated, not enabled.** The [Server Authority guide](https://create.roblox.com/docs/projects/server-authority) requires a server-owned core simulation, fixed simulation, per-player input contexts, and rollback/resimulation through `RunService:BindToSimulation`. The current `Run.PreSimulation` plus network-owned chassis is not that implementation. A full migration would need a server vehicle simulation and Studio multiplayer/rollback testing; it was not claimed or partially switched on here.

The [Input Action System guide](https://create.roblox.com/docs/input/input-action-system) and [InputBinding reference](https://create.roblox.com/docs/reference/engine/classes/InputBinding) were checked before using `InputContext`, `InputAction`, `InputBinding`, typed `GetState`, and scriptable `Fire`. Keyboard pedals are Bool actions; analog/touch pedals are Direction1D actions; steering uses Bool/Direction2D/Direction1D actions. This avoids the negative value produced by a Direction1D composite `Down` binding. The context is created under `PlayerScripts` when available (still a descendant of `Player`) and new instances are configured before being parented. A future Server Authority migration must clone the context per player on the server, as that guide specifies. The IAS workspace opt-in does not enable Server Authority; interaction with the existing custom camera/HUD still needs Studio testing.

No client remote accepts a lap time, best time, points, combo, or reward. The server uses `workspace:GetServerTimeNow()`, its own `q.run`, road projection, and traffic state. Points/combo now live in server-side session fields and are only published to Player attributes by the server. This does **not** claim full anti-cheat against a manipulated network-owned physics body; that requires the server-authoritative migration above.

## Tuning diff

### Existing values retained

No original powertrain or suspension baseline was retuned. These existing values were retained (and, where applicable, moved into `Tuning.luau` without a numeric change):

`REDLINE=6800`, `IDLE=850`, `RATIOS={5.67,3.70,2.71,2.08,1.65,1.37,1.13}`, `WHEEL_RADIUS=1.27`, `MAX_STEER=31°`, `SPRING=100`, `DAMP=18`, `MAX_CORNER_ACCEL=105`, `FRICTION=1.11`, `LAUNCH=23.6`, `BRAKE=30`, `AIR_DRAG=.000328`, `ROLL_DRAG=.52`, `STROKE=1.19`, `REST=1.17`, `GAS_RESPONSE=7`, `BRAKE_RESPONSE=11`, `STEER_RESPONSE=7.5`, `STEER_SPEED_FALLOFF=58`, `STEER_ANGLE_FALLOFF=1.56`, `WHEEL_RESPONSE=19`, `RPM_RESPONSE=12`, `SLIP_FALLOFF=.12`, `LATERAL_GRIP=7.1`, `ABS_CAP=.92`, `LOW_SPEED_BRAKE=2`, `ROLLING_RESISTANCE=.37`, `BRAKE_FRONT=.29`, `BRAKE_REAR=.21`, `YAW_DEADZONE=.16`, `YAW_STEER_GAIN=1.1`, and `YAW_DAMP=14`.

### New or redistributed values

| Tuning value | Final value | Why |
|---|---:|---|
| `FIXED_STEP` | `1/120` | Fixed simulation step for frame-rate-independent handling. |
| `MAX_FRAME_STEP` | `.1` | Bounds a stalled frame; replaces the old client-side `1/30` clamp. |
| `MAX_SUBSTEPS` | `16` | Caps catch-up work and prevents a spiral of death. |
| `STEER_RESPONSE_MIN` | `3.2` | Prevents high-speed steering smoothing from becoming unresponsive. |
| `STEER_RESPONSE_EXPONENT` | `1.3` | Speed-sensitive smoothing curve for keyboard and touch. |
| `WHEELBASE` | `9.05` | Derived from the existing front/rear hardpoints; used for load transfer only. |
| `TRACK` | `5.92` | Derived from the existing left/right hardpoints; used for lateral load transfer. |
| `CG_HEIGHT` | `1.15` | New approximate centre-of-gravity input for load transfer; no model change. |
| `WEIGHT_TRANSFER_LONG` | `.55` | Strength of bounded braking/acceleration load transfer. |
| `WEIGHT_TRANSFER_LAT` | `.35` | Strength of bounded cornering load transfer. |
| `ANTI_ROLL_STIFFNESS` | `35` | Compression-difference anti-roll response. |
| `ANTI_ROLL_DAMP` | `4` | Compression-velocity anti-roll damping. |
| `ANTI_ROLL_MAX` | `.28` | Caps anti-roll load transfer as a fraction of static corner weight. |
| `MAX_NORMAL_LOAD` | `2.5` | Safety cap per contact patch, in static corner-weight multiples; applies after spring load, weight transfer, and anti-roll; reduces kerb rollover risk. |
| `SLIP_PEAK` | `1` | Makes the existing tyre-curve peak explicit. |
| `SLIP_MIN` | `.88` | Makes the existing gentle post-peak minimum explicit. |
| `DRIVETRAIN` | `AWD` | Selectable default; preserves the old all-wheel-drive intent while balancing the rear axle. |
| `TRANSMISSION` | `AUTO` | Preserves automatic shifting as the default; manual mode is selectable. |
| `ENGINE_BRAKE` | `.16` | New coast engine-braking strength; the controller scales it with the existing `BRAKE=30` force baseline. |
| `DOWNFORCE` | `.000008` | New speed-squared downforce coefficient, kept modest for the existing speed units. |
| `SURFACE_OVERRIDE` | `AUTO` | Allows the overlay to select a surface without changing road geometry. |
| `ABS_THRESHOLD` | `.82` | ABS combined-slip intervention threshold. |
| `ABS_STRENGTH` | `.65` | ABS intervention strength. |
| `TC_THRESHOLD` | `.78` | Traction-control combined-slip intervention threshold. |
| `TC_STRENGTH` | `.55` | Traction-control intervention strength. |
| `STABILITY_THRESHOLD` | `.20` | Stability-assist slide threshold. |
| `STABILITY_STRENGTH` | `8` | Stability-assist yaw correction strength. |
| `STEERING_ASSIST_SLIP` | `.18` | Steering-assist response to slide. |
| `DEBUG_RATE` | `.1` | Overlay refresh interval in seconds. |

### Drivetrain weights

| Mode | FL | FR | RL | RR | Change |
|---|---:|---:|---:|---:|---|
| AWD | `.215` | `.215` | `.25` | `.25` | Rear-left `.215 → .25`; rear-right `.285 → .25`; equal left/right drive, total `.93` unchanged. |
| FWD | `.465` | `.465` | `0` | `0` | New selectable front-wheel-drive layout. |
| RWD | `0` | `0` | `.465` | `.465` | New selectable rear-wheel-drive layout. |

### Surface multipliers

`grip` scales tyre friction, `roll` scales rolling resistance, and `bump` now scales suspension damping rather than multiplying normal force.

| Surface | grip | roll | bump/damping |
|---|---:|---:|---:|
| asphalt | `1` | `1` | `1` |
| wet | `.78` | `.92` | `.8` |
| kerb | `.92` | `1.15` | `1.8` |
| grass | `.55` | `3.2` | `2.4` |
| gravel | `.68` | `2` | `2.8` |

All four assists start **on**: `abs=true`, `tc=true`, `stability=true`, `steering=true`.

### Behaviour fixes accompanying those values

- ABS now limits brake force only while ABS is enabled; the old path capped it even when disabled.
- Surface bump no longer multiplies spring/normal load, which could launch the chassis on a kerb.
- Engine braking is applied as a meaningful force using the existing brake baseline.
- The client no longer truncates frame delta to `1/30` before the controller; the controller owns fixed-step accumulation and backlog limiting.
- A late-arriving real chassis replaces the stand-in controller core instead of leaving the controller attached to the anchored stand-in.
- Anti-roll spring/damper deltas are multiplied by corner mass before applying load transfer; the previous unit mismatch made the bars negligible. The final contact-load cap is applied after weight transfer and anti-roll.

## Validation performed

- All **12** tests in `tests/*.luau` exited `0` against the new packaged place in `phase2/`. The new `tests/input.luau` checks that reinitializing the adapter clears stale touch steering/throttle/brake state and still accepts new input.
- The new `tests/phase2.luau` executes the real handling maths and `Drive.update` with a deterministic mock planar physics world. It checks the slip curve/shared grip limit, load transfer, surfaces, drivetrain/assist defaults, 20–240 render-FPS accumulator consistency, straight-line settling, braking, countersteer, and a one-sided kerb impact.
- `tools/check_world.luau` passed: 184 asphalt slabs and the expected world/lighting content.
- All 22 source Luau files compile. Place readback found 4,223 workspace parts, 184 road slabs, 22 scripts, and four lighting children.
- New place: `phase2/afterlight.rbxl`, 146,091 bytes, SHA-256 `2257ccfb1a9bca1aaaa773c7388042da5b262b36cc0f68973c2cc77b447bcf64`.
- Existing root place SHA-256 remains `4b78e603a308c1e874e2e4e2d7203280083d8e6b058c84fecbfc40e8e1381de7`; the Phase 1 artifact was not modified.

## Not tested / limitations

Roblox Studio is unavailable in this environment. These are **offline mock/package checks, not Roblox engine acceptance tests**. Actual raycast physics, suspension feel, network ownership/replication, Input Action System hardware bindings, touch/gamepad devices, GUI rendering, low/high device performance, server reward execution, and Server Authority rollback were not tested. The mock uses simplified planar ground and rigid-body integration.

**Engine stepping caveat:** the controller has a deterministic 120 Hz accumulator for the offline harness, but the client currently uses `RunService.PreSimulation`, which is frame-based. Multiple accumulator substeps in one callback do not advance Roblox physics between impulses. This prototype does not enable `Workspace.UseFixedSimulation`; a production fixed-physics build should move the vehicle callback to `RunService:BindToSimulation` with fixed simulation enabled and a supported `StepFrequency` (the engine pipeline is 60 Hz). Manual `Workspace:StepPhysics` is plugin-only. The offline 120 Hz settling/braking numbers are therefore controller-mock results, not 120 Hz Roblox physics results.

The controller recognizes a `Surface` attribute/name/material and provides an overlay override for asphalt, wet, kerb, grass, and gravel. No road geometry was added because roads were outside this Phase 2 scope; actual tagged surface patches still need Studio testing. The existing asset test also records one unrelated unverified concrete albedo.

## Short driving checklist

1. Open `phase2/afterlight.rbxl` in Studio and confirm the placeholder car is unchanged.
2. Drive with **W/Up** throttle, **S/Down** brake, and **A/D or arrows** steering; use the on-screen pedals/steering pad on touch. Switch the overlay to **MANUAL** for **Q/E** shifting.
3. **F1** ABS, **F2** traction control, **F3** stability control, **F4** steering assist, **F5** hide/show the debug overlay. All assists start on.
4. Use the overlay to cycle **AWD/RWD/FWD**, **AUTO/MANUAL**, and **AUTO/asphalt/wet/kerb/grass/gravel**; use **−/+** for manual shifts and inspect wheel loads, slip, RPM, and gear.
5. In Studio, check straight-line top speed, progressive braking, countersteer recovery, kerb impacts, and low/high frame rates. Treat the offline results above as preliminary until those engine checks are done.
