# Coyote Time · godot-platformer-feel

[![ci](https://github.com/arifism1/godot-platformer-feel/actions/workflows/ci.yml/badge.svg)](https://github.com/arifism1/godot-platformer-feel/actions/workflows/ci.yml)

**Coyote Time** is a short, tight precision platformer for the browser, made in Godot 4.7.2. You get two worlds on an overworld map, medal times, a ghost of your best run, and a speedrun mode. Under the hood is a deterministic, engine-free controller. Seeded benchmarks choose the coyote time, the jump buffer, the game loop, the level order and the medal times.

![Trailer: the attract mode playing the desert saws, the finale and the meadow levels](media/trailer.gif)

> **Key findings** (from [`results/summary.json`](results/summary.json))
> - **Chosen jump windows: coyote 6 / buffer 8 ticks** (100 ms / 133 ms at 60 Hz; knee of the sweep on tuning seeds, confirmed on held-out seeds).
> - **Hard-jump success: 28.7% → 85.4%** (no windows vs chosen windows, held-out seeds, 200 bot attempts per hard jump per seed, σ = 50 ms).
> - **Replay determinism: 18/18 fixed-step replays match** (same end-state hash at 30/60/144 fps with jittered frames; variable dt matched 0/18, up to 121.61 px off).

## Overview

You guide a small astronaut across a meadow and a desert. Each level teaches one idea, then tests it:

- **Meadow:** running and jumping, springs, cracked blocks, and pillar hops that need coyote time.
- **Desert:** lifts, moving platforms, saws, and a finale that combines everything.

Every level is timed, with gold, silver and bronze medals, and your best run comes back as a ghost to race. Clear the finale and a full-game speedrun mode unlocks, with splits.

The engineering is the other half of the project:

- The sim is a pure-GDScript, fixed-step controller whose replays are checked by state hash.
- A seeded input bot plays with human-like timing error.
- A level solver proves every level is beatable, and its runs power the demo and the trailer.
- Benchmarks report the mean with a 95% bootstrap CI. Choices are made on tuning seeds 1, 2, 3 and confirmed on held-out seeds 101, 102, 103.

## Play

**[Play in the browser](https://gamedev-portfolio-eight.vercel.app/play/godot-platformer-feel/)** with keyboard, gamepad or touch. The single-threaded web export needs no special headers.

- `#attract` is the trailer mode: the solver's runs play the levels back to back, starting with the desert saws.
- `#demo=N` autoplays one level (N from 0 to 7).
- `#speedrun-demo` autoplays a full speedrun through to the ending.

## The game

![Overworld map: a winding path from the meadow into the desert, with medal and gem badges on each level](docs/overworld.png)

- **Two worlds, unlocked in sequence on an overworld map.** Each level node shows its medal and gem badges. The preview card shows your best time, medal, gems and whether a ghost is ready.
  - **Meadow:** 1-1 First Steps, 1-2 Spring Loaded, 1-3 Crumble Path, 1-4 Mind the Gap.
  - **Desert:** 2-1 Sky Climb, 2-2 Moving Day, 2-3 Saw Mill, 2-4 The Gauntlet.
- **Mechanics:** gems, checkpoint flags, spikes, saws (fixed and sliding), springs, crumbling blocks, and moving platforms and lifts. A wooden sign explains each new idea when you walk up to it.
- **Medals and targets:** the HUD shows the gold target and your ghost's best time. Medal times come from the level solver's time by a fixed rule (see Decisions).
- **Ghost:** your best run is saved as a per-tick input tape. Because the sim is deterministic, a second sim replays it exactly. Press G to toggle it.
- **Speedrun:** unlocked after The Gauntlet. One in-game timer runs across every level, and restarts still cost time. You get splits, a local best and an ending screen with the totals.
- **Feel:**
  - the measured coyote and buffer windows, variable jump height and a short hang at the apex;
  - camera lookahead, squash and stretch, dust, outlines and shadows;
  - death and respawn effects with hit-stop and a screen flash;
  - a chime that rises in pitch when you collect gems in quick succession.
- **Menus:** title, overworld, pause (also automatic when the tab loses focus), settings, How to play, credits, a level-complete card and an ending. Settings and progress are saved locally.
- **Audio:** sound effects plus title, meadow and desert music loops that crossfade between scenes. Audio starts on your first input.
- **Engineering overlay** (F1 or `): coyote and buffer timers, sim tick, FPS, a frame-time sparkline, the state hash, ghost status and hitboxes.

| Action | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Move | Arrows or A / D | D-pad or left stick | ◀ ▶ buttons |
| Jump (hold for higher) | Space, Z, W, Up | A | ▲ button |
| Restart level | R | Y | pause menu |
| Pause | Esc or P | Start | II button |
| Ghost on / off | G | | |
| Engineering overlay | F1 or ` | Back | |
| Mute / fullscreen | M / F11 | | |

![Gameplay in the meadow: tall cliffs, a spring and spike pits under a parallax sky](docs/meadow.png)

## Tech

- **Godot 4.7.2**, GDScript only, GL Compatibility renderer. The web export is single-threaded and has a custom loading screen (`web/shell.html`).
- **`sim/`** is engine-free `RefCounted` code that never touches the scene tree; the renderer only reads it.
  - `player_sim.gd`, with `step(input_bitmask, dt)`:
    - AABB versus tiles, resolved one axis at a time;
    - coyote and buffer windows counted in ticks;
    - springs, crumbling blocks, one-way moving platforms and saws;
    - checkpoints and respawn;
    - per-tick events that the game turns into particles and sound.
  - `tilemap_data.gd`: ASCII levels. Moving things follow a fixed ping-pong path computed from the tick.
  - `fixed_stepper.gd`: the fixed timestep.
  - `replay.gd`: per-tick replays with `state_hash()`.
  - `frame_clock.gd`: seeded frame jitter.
  - `input_bot.gd`: seeded Gaussian press-timing error.
- **`game/`** builds its scenes in code:
  - a `FixedStepper` runs the sim at 60 Hz and the renderer interpolates between ticks;
  - a procedural parallax backdrop and a 1-px outline shader on the hero;
  - sound effects synthesized in `sfx.gd`;
  - an autoload for settings, progress, music crossfades and scene fades.
- **`bench/solve_levels.gd`** is a beam search over "jump at tick t, hold h ticks" and "stand still" actions. It proves each level can be finished.
  - A robustness pass then slides every jump to the middle of the range of ticks that still works. That way the difficulty bot measures the level, not the luck of a frame-perfect plan.
  - It writes the plan, the solver's time and the medal times into the level file.
- **`tests/run_tests.gd`** (headless) checks:
  - replay hashes;
  - fixed step behaving the same at every fps;
  - variable dt diverging;
  - the exact edges of the coyote and buffer windows;
  - crumble, platform and saw determinism;
  - respawn restoring crumbled blocks;
  - that the benchmark hard jumps are solvable.
- **`npm run qa`** plays every level to the exit through the real game scene at 30, 60 and 144 fixed fps. Results and end-state hashes must be identical at all three.
- **CI** (GitHub Actions, official Linux Godot 4.7.2) runs:
  - the headless tests;
  - the solver on every level;
  - the QA run at three frame rates;
  - a quick benchmark plus the summary.

```mermaid
flowchart LR
  subgraph SIM["sim/ (RefCounted, no scene tree)"]
    TM["TilemapData<br/>ASCII levels: tiles, gems, saws, lifts, crumbles"] --> PS["PlayerSim.step(input, dt)<br/>AABB vs tiles, coyote, buffer, events"]
    BOT["InputBot<br/>seeded Gaussian timing error"] -->|input per tick| PS
    PS --> RP["Replay<br/>per-tick inputs + state_hash()"]
  end
  FS["FixedStepper<br/>accumulator + alpha"] -->|n ticks per frame| PS
  PS -->|state + events| R["game/play.gd<br/>interpolated draw, particles, audio"]
  RP --> GH["ghost of your best run"]
  SOL["bench/solve_levels.gd<br/>beam search + centering"] -->|demo plan, solver time, medals| TM
  PS --> B["bench/bench.gd<br/>raw JSON per seed"]
  B --> S["tools/summarize.mjs<br/>bootstrap CI, knee rule, tie rule, SVG"]
  S --> J["results/summary.json"] --> SITE["portfolio site"]
```

### Credits

| Asset | Author | Source | Licence |
|---|---|---|---|
| Pixel Platformer (tiles, characters, backgrounds) | Kenney | [opengameart.org/content/pixel-platformer-0](https://opengameart.org/content/pixel-platformer-0) | CC0 (`assets/kenney_pixel_platformer/License.txt`) |
| Kenney Fonts | Kenney | [opengameart.org/content/kenney-fonts](https://opengameart.org/content/kenney-fonts) | CC0 (`assets/kenney_fonts/license.txt`) |
| Music (title, meadow, desert) | original | rendered in code by `tools/make_music.gd` | this repository |
| Sound effects | original | synthesized at startup by `game/sfx.gd` | this repository |
| Design, levels, code | original | this repository | this repository |

## Experiments

All three experiments run headless through `bench/bench.gd` and write raw JSON per seed (tuning seeds 1, 2, 3; held-out seeds 101, 102, 103).

1. **Coyote time × jump buffer.** 9 calibrated hard jumps on 3 test levels, with a coyote window of {0…10} ticks × a buffer window of {0…10} ticks.
   - A seeded bot presses at the ideal tick plus Gaussian timing error (σ = 50 ms). On landings it is biased early, so the buffer gets exercised.
   - Each attempt's error vector is shared across all window pairs, so differences between cells are not sampling noise.
   - The cost of large windows is measured deterministically: the extra ledge reach of a late coyote jump, and the apex a buffered press loses.
2. **Game-loop timestep.** Three loops: fixed 60 Hz with interpolation, fixed without interpolation, and variable dt. Each is run at 30, 60 and 144 fps with seeded frame-time jitter. We measure:
   - on-screen speed jitter;
   - jump apex height;
   - replay determinism (end-state hash and divergence in px).
3. **Level difficulty and medals.** The seeded bot replays each level's centered solver plan with σ = 50 ms error on every jump press, and no deaths are allowed. This gives the clear rate per level and per jump, which sets the level order. Medal times are the solver's time times fixed factors.

## Decisions

### 1 · Coyote time and jump buffer

- **Options:** 36 window pairs, coyote {0…10} × buffer {0…10} ticks.
- **Numbers:** Knee rule on tuning seeds: smallest total window within 2 pp of the best cell (coyote 10 / buffer 10: 86.9% [85.6%, 87.8%]). Chosen cell: 85.4% [84.6%, 85.9%] vs 29.1% [27.8%, 30.4%] with no windows. Held-out seeds: 85.4% [84.3%, 86.1%] vs held-out best 87.2% [86.6%, 87.6%] (coyote 10 / buffer 10); the held-out seeds agree. Cost: +11.9 px of ledge reach (vs +14.3 px at 10 ticks), 6.2 px lower apex for a buffered press (vs 11.0 px at 10 ticks).
- **Choice:** coyote 6 ticks (100 ms), buffer 8 ticks (133 ms). These are the game's defaults.
- **Why:** past the knee the success curve flattens (see the sweep table), but the costs keep climbing. Ledge reach and the apex a buffered press loses both rise with the window size (see the cost table). The rule was fixed before the held-out seeds were looked at, and they agree.
- **What a less experienced developer would get wrong:**
  - **Maxing out both windows because "more forgiving is better".** 10 / 10 adds less than the 2 pp threshold. It also lets players take off +14.3 px past a ledge, and buffered jumps come out 11.0 px lower.
  - **Tuning and reporting on the same seeds.**
  - **Counting the windows in render frames.** They then shrink on high-refresh displays.

### 2 · Game loop

- **Options:** fixed 60 Hz with accumulator and interpolation, fixed 60 Hz without interpolation, or variable dt.
- **Numbers:** Rule: among loops whose replays reproduce the recorded hash at every fps, pick the least on-screen speed jitter at 144 fps. Speed SD at 144 fps: interpolated 0.00 [0.00, 0.00] px/s, no interpolation 196.14 [194.67, 197.87] px/s, variable dt 0.00 [0.00, 0.00] px/s. Replay hash matches: fixed step 18/18, variable dt 0/18 (max divergence 121.61 px). Variable-dt apex ranges 58.89–66.20 px across 30/60/144 fps; fixed step 63.78–63.78 px.
- **Choice:** fixed 60 Hz + interpolation.
- **Why the jitter metric only rules out one option.** At constant velocity, interpolation and variable dt both show 0.00 px/s, and that is exact, not a measurement artefact:
  - Interpolation draws the position between the last two ticks, so it is linear in wall-clock time, just one tick behind.
  - Variable dt moves by `v · dt` each frame.

  So jitter only separates *no interpolation*, where frames get 0, 1 or 2 ticks. The real decision rests on replay determinism (18/18 vs 0/18) and consistent jumps: 63.78 px at every fps with fixed step, against 58.89–66.20 px with variable dt.
- **The variable-dt divergence at 30 fps is a collision failure, not drift.** One long frame let the falling player move far enough in a single step for the simple tile resolver to snap it onto the row below the floor surface. It then stood stuck until the next hop. The fixed tick bounds how far the player moves per step, which is what the resolver relies on.
- **What a less experienced developer would get wrong:**
  - **Tying physics to render dt.** Replays then stop reproducing, jump height depends on the monitor, and collision correctness depends on frame rate.
  - **Dropping interpolation because "the sim is at 60 Hz anyway".** On a 144 Hz display that is 196.14 px/s of judder.

### 3 · Level order

- **Options:** the order in which mechanics are introduced, or ordering by measured bot clear rate within each world.
- **Numbers:** Tuning seeds, adjacent levels after each world's intro: Spring Loaded 46.3% [44.5%, 47.5%] then Crumble Path 48.8% [46.5%, 53.0%]: tied (CIs overlap), mechanic-introduction order kept; Crumble Path 48.8% [46.5%, 53.0%] then Mind the Gap 28.5% [28.0%, 29.0%]: in order; Moving Day 37.5% [37.0%, 38.0%] then Saw Mill 20.2% [19.5%, 21.0%]: in order; Saw Mill 20.2% [19.5%, 21.0%] then The Gauntlet 6.2% [5.0%, 7.5%]: in order. Shipped order is consistent with the measurements. Held-out clear rates are reported alongside in the table.
- **Choice:** each world opens with its intro level, then easiest first by measured bot clear rate; statistical ties keep the mechanic-introduction order.
- **Why:** each world opens with its intro level; the rest go easiest first by measured clear rate. When two adjacent levels are a statistical tie, the order in which the mechanics are introduced wins. Ties are defined as overlapping 95% CIs, or a paired per-seed difference whose CI includes 0. Spring Loaded and Crumble Path are such a tie: 46.3% [44.5%, 47.5%] and 48.8% [46.5%, 53.0%] on tuning seeds, and 46.7% each on held-out seeds. So springs stay before cracked blocks.
- **What a less experienced developer would get wrong:**
  - **Reordering levels on a noise-level difference.** With three seeds, a gap of a few points between overlapping CIs is not evidence.
  - **Ordering by gut feel.** Here the measurements caught real cases. Mind the Gap (28.5% [28.0%, 29.0%]) is clearly harder than Crumble Path, so it closes the meadow. Saw Mill (20.2% [19.5%, 21.0%]) sits before The Gauntlet (6.2% [5.0%, 7.5%]).

### 4 · Medal thresholds

- **Options:** hand-set times, or times derived from the solver's run.
- **Numbers:** First Steps: solver 10.75 s → 13.5 / 17.5 / 24 s; Spring Loaded: solver 11.32 s → 14.5 / 18.5 / 25 s; Crumble Path: solver 11.77 s → 15 / 19 / 26 s; Mind the Gap: solver 11.65 s → 15 / 19 / 26 s; Sky Climb: solver 10.18 s → 13 / 16.5 / 22.5 s; Moving Day: solver 11.62 s → 15 / 19 / 26 s; Saw Mill: solver 11.65 s → 15 / 19 / 26 s; The Gauntlet: solver 13.92 s → 17.5 / 22.5 / 31 s.
- **Choice:** solver time × 1.25 / 1.6 / 2.2 (gold / silver / bronze), rounded up to 0.5 s.
- **Why:** the solver plays the level cleanly while holding right. A fixed factor over its time gives every level a gold target in proportion to how long the level is. When a level changes, the medal times update with the next `solve_levels.gd --write`.
- **Plans are centered first.** Each jump in the solver's plan is moved to the middle of its working window before the difficulty bot replays it. Otherwise the bench measures the luck of one frame-perfect path, not the level.
- **What a less experienced developer would get wrong:** setting medal times by hand that only the designer can hit, or measuring difficulty with a frame-perfect plan.

### Also decided along the way

- **Godot's exit code is not trusted in CI.** `godot --headless -s script.gd` exits 0 even when the script fails to parse. So `npm test` and CI check for the `0 failed` summary line and the expected output files instead.
- **Scripts use `preload` constants, not `class_name`,** so `-s` scripts work on a fresh clone.
- **Crumbled blocks come back on respawn,** so a checkpoint can never strand you.
- **Demo playback reads the input tape once per tick, not once per render frame.** Polling once per frame made autoplay diverge from the solver's run.

## Results

All tables are copied from `results/tables.md`, which `tools/summarize.mjs` generates from `results/raw/*.json`.

### Hard-jump success rate by coyote (rows) × buffer (columns), ticks, mean of tuning seeds 1, 2, 3

| coyote \ buffer | 0 | 2 | 4 | 6 | 8 | 10 |
|---|---|---|---|---|---|---|
| 0 | 29.1% | 34.8% | 41.2% | 46.3% | 48.0% | 48.4% |
| 2 | 44.2% | 51.7% | 60.0% | 66.5% | 68.7% | 69.2% |
| 4 | 52.8% | 61.5% | 70.8% | 78.3% | 80.9% | 81.5% |
| 6 | 56.3% | 65.2% | 74.9% | 82.6% | 85.4% | 86.0% |
| 8 | 57.0% | 65.9% | 75.6% | 83.4% | 86.2% | 86.9% |
| 10 | 57.0% | 66.0% | 75.7% | 83.5% | 86.3% | 86.9% |

![Hard-jump success by coyote × buffer window](results/success_heatmap.svg)

### Window pairs compared (mean [95% bootstrap CI] over seeds)

| Coyote / buffer (ticks) | Success, tuning seeds | Success, held-out seeds | Extra ledge reach (px) | Buffered jump apex loss (px) |
|---|---|---|---|---|
| 0 / 0 | 29.1% [27.8%, 30.4%] | 28.7% [28.3%, 29.6%] | 0.0 | 0.0 |
| 6 / 8 (chosen) | 85.4% [84.6%, 85.9%] | 85.4% [84.3%, 86.1%] | 11.9 | 6.2 |
| 10 / 10 (best) | 86.9% [85.6%, 87.8%] | 87.2% [86.6%, 87.6%] | 14.3 | 11.0 |

![Success vs window size](results/success_vs_window.svg)

### Success per hard jump, held-out seeds

| Hard jump | Jumps (kind) | No windows | Chosen 6/8 |
|---|---|---|---|
| Gaps/A | edge | 53.5% | 98.0% |
| Gaps/B | edge | 34.3% | 78.0% |
| Gaps/C | edge | 57.8% | 99.0% |
| Pillars/A | edge → land → land | 6.2% | 91.7% |
| Pillars/B | edge → land → land | 4.7% | 86.8% |
| Pillars/C | edge → land → land | 2.5% | 50.3% |
| Mixed/A | edge → land | 16.8% | 81.8% |
| Mixed/B | edge → edge | 25.0% | 84.3% |
| Mixed/C | edge | 57.7% | 98.7% |

### What large windows cost (deterministic, same for every seed)

| Window (ticks) | Coyote: extra ledge reach (px) | Buffer: apex loss of a buffered press (px) |
|---|---|---|
| 0 | 0.0 | 0.0 |
| 2 | 4.8 | 0.0 |
| 4 | 8.8 | 0.8 |
| 6 | 11.9 | 2.8 |
| 8 | 13.9 | 6.2 |
| 10 | 14.3 | 11.0 |

![What large windows cost](results/window_cost.svg)

### Game loop modes with jittered frame times (mean [95% CI] over 6 seed(s), 20 runs each)

| Loop | Render fps | On-screen speed SD (px/s) | Jump apex (px) | Apex SD within fps (px) | Replay hash match | Replay divergence (px) |
|---|---|---|---|---|---|---|
| fixed 60 Hz + interpolation | 30 | 0.00 [0.00, 0.00] | 63.78 [63.78, 63.78] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| fixed 60 Hz + interpolation | 60 | 0.00 [0.00, 0.00] | 63.78 [63.78, 63.78] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| fixed 60 Hz + interpolation | 144 | 0.00 [0.00, 0.00] | 63.78 [63.78, 63.78] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| fixed 60 Hz, no interpolation | 30 | 35.91 [33.86, 37.99] | 63.78 [63.78, 63.78] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| fixed 60 Hz, no interpolation | 60 | 64.31 [62.65, 65.76] | 63.78 [63.78, 63.78] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| fixed 60 Hz, no interpolation | 144 | 196.14 [194.67, 197.87] | 63.78 [63.78, 63.78] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| variable dt | 30 | 0.16 [0.05, 0.27] | 58.89 [58.79, 59.01] | 0.671 [0.607, 0.724] | 0% | 23.133 [16.295, 29.398] |
| variable dt | 60 | 0.00 [0.00, 0.00] | 63.44 [63.42, 63.47] | 0.275 [0.244, 0.302] | 0% | 0.095 [0.093, 0.097] |
| variable dt | 144 | 0.00 [0.00, 0.00] | 66.20 [66.19, 66.21] | 0.104 [0.096, 0.113] | 0% | 0.751 [0.747, 0.755] |

![On-screen speed jitter by loop mode and fps](results/jitter_by_mode.svg)

![Jump apex height by loop mode and fps](results/apex_by_fps.svg)

### Replay determinism: one 156-tick recording (fixed_interp at 60 fps) played back at each fps; reference hash per seed

| Seed | Reference hash | fixed 60 Hz + interpolation @ 30 | fixed 60 Hz + interpolation @ 60 | fixed 60 Hz + interpolation @ 144 | fixed 60 Hz, no interpolation @ 30 | fixed 60 Hz, no interpolation @ 60 | fixed 60 Hz, no interpolation @ 144 | variable dt @ 30 | variable dt @ 60 | variable dt @ 144 |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (120.82 px max) | differs (0.32 px max) | differs (0.80 px max) |
| 2 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (121.61 px max) | differs (0.35 px max) | differs (0.80 px max) |
| 3 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (118.56 px max) | differs (0.20 px max) | differs (0.81 px max) |
| 101 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (85.50 px max) | differs (0.21 px max) | differs (0.79 px max) |
| 102 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (118.08 px max) | differs (0.18 px max) | differs (0.81 px max) |
| 103 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (120.49 px max) | differs (0.24 px max) | differs (0.79 px max) |

The reference hash is the same for every seed because the recorded scenario is the same input timeline. Only the frame jitter is seeded, and the fixed step makes the sim independent of it.

### Level difficulty: seeded bot replays each level's solver plan with σ = 50 ms press error, no deaths allowed (200 attempts per level per seed)

| Level | Theme | Clear rate, tuning seeds | Clear rate, held-out seeds | Hardest jump clear rate | Solver time (s) | Gold / silver / bronze (s) |
|---|---|---|---|---|---|---|
| First Steps | meadow | 72.7% [67.5%, 76.0%] | 69.5% [68.5%, 70.5%] | 88.9% [87.1%, 90.7%] | 10.75 | 13.5 / 17.5 / 24 |
| Spring Loaded | meadow | 46.3% [44.5%, 47.5%] | 46.7% [41.5%, 51.0%] | 58.8% [55.5%, 61.8%] | 11.32 | 14.5 / 18.5 / 25 |
| Crumble Path | meadow | 48.8% [46.5%, 53.0%] | 46.7% [44.0%, 48.5%] | 81.7% [78.9%, 84.1%] | 11.77 | 15 / 19 / 26 |
| Mind the Gap | meadow | 28.5% [28.0%, 29.0%] | 28.0% [25.0%, 31.5%] | 65.2% [64.0%, 66.6%] | 11.65 | 15 / 19 / 26 |
| Sky Climb | desert | 76.8% [74.0%, 79.0%] | 74.0% [67.5%, 79.5%] | 75.6% [72.2%, 78.4%] | 10.18 | 13 / 16.5 / 22.5 |
| Moving Day | desert | 37.5% [37.0%, 38.0%] | 42.2% [38.0%, 47.5%] | 67.2% [65.1%, 69.6%] | 11.62 | 15 / 19 / 26 |
| Saw Mill | desert | 20.2% [19.5%, 21.0%] | 20.5% [18.0%, 24.5%] | 27.1% [25.5%, 28.6%] | 11.65 | 15 / 19 / 26 |
| The Gauntlet | desert | 6.2% [5.0%, 7.5%] | 6.3% [5.5%, 7.0%] | 30.6% [26.8%, 34.2%] | 13.92 | 17.5 / 22.5 / 31 |

![Level clear rate (difficulty curve)](results/level_difficulty.svg)

## Reproduce

Requirements: Godot 4.7.2 on `PATH` as `godot` (or set `GODOT=/path/to/Godot`), and Node 20 or later for the summary and the web smoke test.

```bash
npm install                                  # @playwright/test only
npm test                                     # headless tests; passes only if the output says "0 failed"
npm run qa                                   # every level to the exit, identical at 30/60/144 fps
godot --headless --path . -s res://bench/solve_levels.gd            # prove every level is solvable
godot --headless --path . -s res://bench/solve_levels.gd -- --write # also rewrite demo plans and medal times
npm run bench:quick                          # 1 seed, short run -> build/quick-results
npm run bench                                # full run, all experiments and seeds -> results/raw/*.json
npm run summarize                            # results/summary.json, results/tables.md, results/*.svg
godot --headless --path . -s "$PWD/tools/make_music.gd"             # re-render the music loops
npm run export:web                           # build/web/index.html (needs the 4.7.2 web export templates)
npx playwright install chromium && npm run smoke
godot --path .                               # play locally
```

The full benchmark used for the results above is split into chunks (`--exp coyote|timestep|levels --seeds …`). Same seeds give the same raw numbers on any machine; only `elapsed_ms` changes.

## Limitations

- **The bot is a model of a human.** It uses Gaussian timing error, one press per jump and a fixed hold. In the levels it follows the solver's route. Real players wait, re-press and take other lines, so the clear rates describe this bot, not playtests.
- **The solver only holds right, jumps or stands still.** The levels are designed to be finishable that way.
- **Single machine.** All runs were on one machine (Godot 4.7.2 on macOS, Apple M2, per the raw files). The metrics are deterministic counts and positions, not wall-clock timings.
- **Simulated frame timing.** The timestep experiment uses seeded jitter; it does not model vsync, display presentation or input latency.
- **The tile resolver is not swept.** It is correct when one step moves less than a tile, which the fixed 60 Hz tick guarantees. Large variable-dt steps break it.
- **Touch controls were only tested with emulated touch,** not on a physical phone. Gamepad bindings exist but were not tested with a physical gamepad.
- **The hero has two animation frames in the art pack.** Poses come from squash, stretch and tilt.

Built with Claude Code assistance.
