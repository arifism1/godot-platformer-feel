# godot-platformer-feel

[![ci](https://github.com/arifism1/godot-platformer-feel/actions/workflows/ci.yml/badge.svg)](https://github.com/arifism1/godot-platformer-feel/actions/workflows/ci.yml)

A deterministic platformer controller written in plain GDScript (Godot 4.7.2), with seeded benchmarks that pick the coyote time and jump buffer windows and the game-loop timestep from measurements instead of habit.

![Bot demo running in the web build: debug overlay with coyote and buffer timers, frame-time sparkline, movement trail and the ghost of the previous attempt](docs/screenshot.png)

> **Key findings** (from [`results/summary.json`](results/summary.json))
> - **Coyote 6 / buffer 8 ticks** (100 ms / 133 ms at 60 Hz) is the knee of the 6 × 6 sweep. Hard-jump success goes from **27.7% → 83.1%** with no windows vs chosen windows, on held-out seeds, with 200 bot attempts per hard jump per seed and σ = 50 ms.
> - **Maxing both windows barely helps and costs more.** At 10 / 10 held-out success is 84.9% [84.0%, 85.4%], against 83.1% [81.6%, 83.8%] for the chosen pair. Ledge reach grows to +13.1 px (vs +11.0 px) and a buffered press loses 7.6 px of apex (vs 3.4 px).
> - **18/18 fixed-step replays match** the recorded end-state hash at 30/60/144 fps with jittered frames. Variable dt matched 0/18 (up to 124.34 px off), and its jump apex ranges 49.48–55.88 px across fps.

## Overview

Two questions every platformer has to answer:

1. **How forgiving should jumping be?**
   - *Coyote time* lets you jump for a few ticks after walking off a ledge.
   - A *jump buffer* remembers a press made a few ticks before landing.

   Both make a game feel fair, but both can be abused.
2. **How should physics be tied to the frame rate?**
   - Fixed step with interpolation, fixed step without it, or variable dt.

This repo answers both with a controller whose state is a pure function of its inputs:

- No `move_and_slide` and no scene tree in the sim.
- A seeded input bot that plays the hard jumps the way a slightly imprecise human would.
- Benchmarks that report the mean with a 95% bootstrap CI over seeds.

The windows are tuned on seeds 1, 2 and 3, then confirmed on held-out seeds 101, 102 and 103.

## Play

**[Play in the browser](https://gamedev-portfolio-eight.vercel.app/play/godot-platformer-feel/index.html)** (Godot web export, single-threaded, so no special headers are needed).

It starts in **bot demo** mode: the benchmark bot attempts each hard jump twice. The ghost shows the previous attempt, so you can see how timing errors change the arc. Any movement key hands control to you.

| Key | Action |
|---|---|
| Arrows or A / D | move |
| Space / Z / W / Up | jump (hold for a higher jump) |
| R | restart |
| G | toggle the ghost of the last attempt |
| B | toggle the bot demo |
| 1 / 2 / 3 | level: Gaps, Pillars, Mixed |

The overlay shows:

- the coyote and buffer windows draining in real time;
- ground or air state, the sim tick and FPS;
- a frame-time sparkline;
- the hitbox and a velocity vector;
- the hard-jump markers the benchmark uses.

## Tech

- **Godot 4.7.2**, GDScript only, GL Compatibility renderer. All drawing uses `_draw()` with shapes, so there are no assets or licences.
- **`sim/`** is engine-free `RefCounted` code that never touches the scene tree:
  - `tilemap_data.gd`: ASCII levels with hard-jump markers, parsed into a solid grid.
  - `player_sim.gd`:
    - `step(input_bitmask, dt)` with AABB versus tiles and axis-separated resolution;
    - variable jump height (gravity is tripled while rising without the button);
    - coyote and buffer windows in ticks.
    - Position and velocity are 64-bit floats, not `Vector2`, which is 32-bit.
  - `fixed_stepper.gd`: an accumulator that returns the number of ticks per frame and an interpolation `alpha`.
  - `replay.gd`:
    - records per-tick input;
    - plays it back under any frame clock in three loop modes;
    - `state_hash()` is an MD5 of fixed-precision state.
  - `input_bot.gd`: a seeded `RandomNumberGenerator` with Gaussian press-timing error.
  - `frame_clock.gd`: seeded, jittered render frame times.
- **`game/`**:
  - `main.gd` runs the sim from a `FixedStepper` in `_process` and draws the state interpolated between the last two ticks.
  - `hud.gd` is the overlay.
  - The bot demo computes an attempt headlessly, then replays its input tape live. That only works because the sim is deterministic.
- **`tests/run_tests.gd`**: a `SceneTree` script, run with `godot --headless -s`. It covers:
  - the replay hash;
  - fps independence of fixed step;
  - variable-dt divergence;
  - exact coyote and buffer edges (k ticks allowed, k+1 refused);
  - every hard jump solvable with perfect timing;
  - the bot giving the same errors for the same seed.
- **`bench/bench.gd`** writes raw JSON per experiment per seed, including Godot version, OS, CPU and git SHA. `bench/calibrate.gd` prints, for each hard jump, which timing errors succeed; it was used to build the levels.
- **Node is used for tooling only.** `tools/summarize.mjs` uses the shared `stats.mjs` (seeded bootstrap) and `svgchart.mjs` (dark-card SVG). Playwright 1.65.2 runs the web smoke test. GitHub Actions downloads the official Linux Godot 4.7.2 and runs the headless tests and a quick benchmark.

```mermaid
flowchart LR
  subgraph SIM["sim/ (RefCounted, no scene tree)"]
    TM["TilemapData<br/>ASCII levels + hard-jump markers"] --> PS["PlayerSim.step(input, dt)<br/>AABB vs tiles, coyote, buffer"]
    BOT["InputBot<br/>seeded Gaussian timing error"] -->|input bitmask per tick| PS
    PS --> RP["Replay<br/>per-tick inputs + state_hash()"]
  end
  FS["FixedStepper<br/>accumulator + alpha"] -->|n ticks per frame| PS
  PS -->|previous + current state| R["game/main.gd _draw()<br/>lerp by alpha"]
  RP --> GH["ghost of the last attempt"]
  RP --> T["tests/run_tests.gd"]
  PS --> B["bench/bench.gd<br/>raw JSON per seed"]
  B --> S["tools/summarize.mjs<br/>bootstrap CI, knee rule, SVG"]
  S --> J["results/summary.json"] --> SITE["portfolio site"]
```

## Experiments

### 1 · Coyote time × jump buffer

**Hard jumps.** There are 9 hard jumps over 3 levels, listed per jump in the Results:

- **Edge jumps:** take off at the last tick on a ledge.
- **Land jumps:** hop again the moment you land on a narrow pillar, in chains of up to three jumps.

**Bot model.** The bot holds right. For each jump it presses at the ideal tick plus a Gaussian error:

- σ = 50 ms.
- Bias 0 ms for edge jumps.
- Bias −33 ms for land jumps, because players anticipate landings. This is what exercises the buffer.
- Each press is held for 18 ticks.

It reacts to what actually happened: each press is scheduled from a prediction made when the previous jump takes off.

**Sweep.** Coyote {0, 2, 4, 6, 8, 10} × buffer {0, 2, 4, 6, 8, 10} ticks, with 200 attempts per hard jump per seed. Success is the mean over the 9 hard jumps.

Every attempt's error vector is shared by all 36 window pairs (common random numbers), so differences between cells are not sampling noise. The sim is deterministic, so outcomes are memoised on the integer tick-error vector.

**Cost of large windows**, measured deterministically:

- **Coyote:** how much further past a ledge the player can still clear, when jumping at the last allowed coyote tick.
- **Buffer:** how much lower a buffered jump comes out. A press made early has already spent part of its hold time before the jump fires.

### 2 · Game-loop timestep

**Setup.**

- Render at 30, 60 and 144 fps, with each frame's duration jittered by 20% SD using a seeded RNG.
- A 2.6 s scenario: run, a full jump, then a short hop.
- Three loops:
  - fixed 60 Hz with accumulator and interpolation;
  - fixed 60 Hz drawn at the latest tick;
  - variable dt (one step per frame).

**Metrics.**

- **On-screen speed jitter:** the SD of displayed speed while running at constant speed.
- **Jump apex height.**
- **Replay determinism:** a 156-tick recording, made in fixed-step mode at 60 fps, is played back at every fps in every mode. We compare its end-state hash and its position.

## Decisions

### Coyote time and jump buffer

- **Options:** 36 window pairs, coyote {0…10} × buffer {0…10} ticks.
- **Numbers:** Knee rule on tuning seeds: smallest total window within 2 pp of the best cell (coyote 10 / buffer 10: 85.3% [84.3%, 85.9%]). Chosen cell: 83.7% [83.1%, 84.2%] vs 28.1% [27.3%, 29.0%] with no windows. Held-out seeds: 83.1% [81.6%, 83.8%] vs held-out best 84.9% [84.0%, 85.4%] (coyote 10 / buffer 10); the held-out seeds agree. Cost: +11.0 px of ledge reach (vs +13.1 px at 10 ticks), 3.4 px lower apex for a buffered press (vs 7.6 px at 10 ticks).
- **Choice:** coyote 6 ticks (100 ms), buffer 8 ticks (133 ms). This is the demo's default (`game/main.gd`).
- **Why:**
  - **Coyote.** Past 6 ticks the success curve is flat (row 6 vs rows 8 and 10 in the sweep table), but ledge reach keeps growing.
  - **Buffer.** The buffer has a hidden cost: with a fixed hold, an early press has spent part of its hold time by the time the buffered jump fires, so the jump is lower. That loss is 0.0 px up to 4 ticks, 3.4 px at 8 and 7.6 px at 10.
  - **The rule.** It is mechanical and was fixed before looking at the held-out seeds, and the held-out seeds agree.
- **What a less experienced developer would get wrong:**
  - **Maxing out the windows because "more forgiving is better".** Going to 10 / 10 gains less than the 2 pp knee threshold, while players can jump from thin air +13.1 px past a ledge (gaps designed without coyote reach become trivial) and buffered jumps come out 7.6 px lower.
  - **Tuning and reporting on the same seeds.** The knee was picked on seeds 1–3 and only then measured on 101–103.
  - **Counting the windows in render frames instead of sim ticks**, so the window shrinks to less than half its length on a 144 Hz display.

### Game loop

- **Options:** fixed 60 Hz with accumulator and interpolation, fixed 60 Hz without interpolation, or variable dt.
- **Numbers:** Rule: among loops whose replays reproduce the recorded hash at every fps, pick the least on-screen speed jitter at 144 fps. Speed SD at 144 fps: interpolated 0.00 [0.00, 0.00] px/s, no interpolation 183.88 [182.51, 185.50] px/s, variable dt 0.00 [0.00, 0.00] px/s. Replay hash matches: fixed step 18/18, variable dt 0/18 (max divergence 124.34 px). Variable-dt apex ranges 49.48–55.88 px across 30/60/144 fps; fixed step 53.67–53.67 px.
- **Choice:** fixed 60 Hz + interpolation.
- **Why the jitter metric only rules out one option:**
  - Interpolation and variable dt both show 0.00 px/s at constant velocity, and that is expected, not a measurement artefact:
    - Interpolation draws a point between the last two ticks at `alpha = accumulator / tick`. At constant speed that position is exactly linear in wall-clock time, just one tick behind.
    - Variable dt moves by `v · dt` each frame, which is also exact.
  - So jitter only separates *no interpolation* (183.88 [182.51, 185.50] px/s at 144 fps, where frames get 0, 1 or 2 ticks) from the other two.
  - Variable dt at 30 fps shows 0.15 [0.05, 0.25] px/s. Frames longer than its max-delta clamp advance the sim by less than the frame took.
  - The real choice between interpolation and variable dt rests on **replay determinism** (18/18 vs 0/18) and **consistent jumps**: the apex is 53.67 px at every fps with fixed step, against 49.48 px at 30 fps and 55.88 px at 144 fps with variable dt.
- **The 124.34 px divergence** is a collision failure, not drift. At 30 fps one long frame let the falling player move far enough in a single step that the simple tile resolver snapped it onto the row *below* the floor surface. It then stood stuck against the next floor tile until the short hop lifted it out. The fixed 60 Hz tick bounds how far the player moves per step, which is what the resolver relies on.
- **What a less experienced developer would get wrong:**
  - **Tying physics to render dt.** Then replays stop reproducing, jump height depends on the player's monitor, and collision correctness depends on frame rate.
  - **Dropping interpolation** "because the sim is at 60 Hz anyway". On a 144 Hz display that is 183.88 px/s of speed judder.

### Also decided along the way

- **Godot's exit code is not trusted in CI.** A `godot --headless -s script.gd` whose script fails to parse exits **0**, so a broken test file would pass CI. `npm test` and CI check for the `0 failed` summary line, and the benchmark queue checks that every raw file exists.
- **Scripts use `preload` constants, not `class_name`.** That way `-s` scripts work on a fresh clone before the global class cache exists.
- **Position and velocity are `float` fields, not `Vector2`.** `Vector2` is 32-bit in standard builds, and the hash is over 64-bit state formatted at fixed precision.

## Results

All numbers come from `results/raw/*.json` through `tools/summarize.mjs`. They are tables over seeds, as mean [95% bootstrap CI] where marked.

### Hard-jump success rate by coyote (rows) × buffer (columns), ticks, mean of tuning seeds 1, 2, 3

| coyote \ buffer | 0 | 2 | 4 | 6 | 8 | 10 |
|---|---|---|---|---|---|---|
| 0 | 28.1% | 33.4% | 39.5% | 44.6% | 46.1% | 46.5% |
| 2 | 43.2% | 50.7% | 59.2% | 66.3% | 68.6% | 69.2% |
| 4 | 51.8% | 60.1% | 69.3% | 77.1% | 79.9% | 80.5% |
| 6 | 54.8% | 63.3% | 72.9% | 80.9% | 83.7% | 84.3% |
| 8 | 55.4% | 64.0% | 73.6% | 81.7% | 84.6% | 85.2% |
| 10 | 55.5% | 64.1% | 73.7% | 81.7% | 84.6% | 85.3% |

![Hard-jump success by coyote × buffer window](results/success_heatmap.svg)

### Window pairs compared (mean [95% bootstrap CI] over seeds)

| Coyote / buffer (ticks) | Success, tuning seeds | Success, held-out seeds | Extra ledge reach (px) | Buffered jump apex loss (px) |
|---|---|---|---|---|
| 0 / 0 | 28.1% [27.3%, 29.0%] | 27.7% [26.8%, 28.7%] | 0.0 | 0.0 |
| 6 / 8 (chosen) | 83.7% [83.1%, 84.2%] | 83.1% [81.6%, 83.8%] | 11.0 | 3.4 |
| 10 / 10 (best) | 85.3% [84.3%, 85.9%] | 84.9% [84.0%, 85.4%] | 13.1 | 7.6 |

![Success vs window size](results/success_vs_window.svg)

### Success per hard jump, held-out seeds

| Hard jump | Jumps (kind) | No windows | Chosen 6/8 |
|---|---|---|---|
| Gaps/A | edge | 52.0% | 96.5% |
| Gaps/B | edge | 34.3% | 78.0% |
| Gaps/C | edge | 57.3% | 98.5% |
| Pillars/A | edge → land → land | 4.2% | 66.5% |
| Pillars/B | edge → land → land | 5.3% | 91.8% |
| Pillars/C | edge → land → land | 3.2% | 72.8% |
| Mixed/A | edge → land | 14.2% | 69.7% |
| Mixed/B | edge → edge | 21.3% | 78.5% |
| Mixed/C | edge | 57.7% | 95.3% |

### What large windows cost (deterministic, same for every seed)

| Window (ticks) | Coyote: extra ledge reach (px) | Buffer: apex loss of a buffered press (px) |
|---|---|---|
| 0 | 0.0 | 0.0 |
| 2 | 4.4 | 0.0 |
| 4 | 8.2 | 0.0 |
| 6 | 11.0 | 1.0 |
| 8 | 12.8 | 3.4 |
| 10 | 13.1 | 7.6 |

![What large windows cost](results/window_cost.svg)

### Game loop modes with jittered frame times (mean [95% CI] over 6 seed(s), 20 runs each)

| Loop | Render fps | On-screen speed SD (px/s) | Jump apex (px) | Apex SD within fps (px) | Replay hash match | Replay divergence (px) |
|---|---|---|---|---|---|---|
| fixed 60 Hz + interpolation | 30 | 0.00 [0.00, 0.00] | 53.67 [53.67, 53.67] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| fixed 60 Hz + interpolation | 60 | 0.00 [0.00, 0.00] | 53.67 [53.67, 53.67] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| fixed 60 Hz + interpolation | 144 | 0.00 [0.00, 0.00] | 53.67 [53.67, 53.67] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| fixed 60 Hz, no interpolation | 30 | 33.67 [31.74, 35.62] | 53.67 [53.67, 53.67] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| fixed 60 Hz, no interpolation | 60 | 60.29 [58.73, 61.65] | 53.67 [53.67, 53.67] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| fixed 60 Hz, no interpolation | 144 | 183.88 [182.51, 185.50] | 53.67 [53.67, 53.67] | 0.000 [0.000, 0.000] | 100% | 0.000 [0.000, 0.000] |
| variable dt | 30 | 0.15 [0.05, 0.25] | 49.48 [49.39, 49.61] | 0.616 [0.551, 0.679] | 0% | 11.347 [5.832, 16.837] |
| variable dt | 60 | 0.00 [0.00, 0.00] | 53.50 [53.49, 53.52] | 0.214 [0.197, 0.232] | 0% | 0.086 [0.072, 0.100] |
| variable dt | 144 | 0.00 [0.00, 0.00] | 55.88 [55.87, 55.88] | 0.054 [0.049, 0.059] | 0% | 0.666 [0.664, 0.669] |

![On-screen speed jitter by loop mode and fps](results/jitter_by_mode.svg)

![Jump apex height by loop mode and fps](results/apex_by_fps.svg)

### Replay determinism: one 156-tick recording (fixed_interp at 60 fps) played back at each fps; reference hash per seed

| Seed | Reference hash | fixed 60 Hz + interpolation @ 30 | fixed 60 Hz + interpolation @ 60 | fixed 60 Hz + interpolation @ 144 | fixed 60 Hz, no interpolation @ 30 | fixed 60 Hz, no interpolation @ 60 | fixed 60 Hz, no interpolation @ 144 | variable dt @ 30 | variable dt @ 60 | variable dt @ 144 |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 1548421593335667 | match | match | match | match | match | match | differs (124.34 px max) | differs (0.32 px max) | differs (0.73 px max) |
| 2 | 1548421593335667 | match | match | match | match | match | match | differs (1.64 px max) | differs (0.27 px max) | differs (0.70 px max) |
| 3 | 1548421593335667 | match | match | match | match | match | match | differs (104.79 px max) | differs (0.19 px max) | differs (0.71 px max) |
| 101 | 1548421593335667 | match | match | match | match | match | match | differs (105.00 px max) | differs (0.20 px max) | differs (0.70 px max) |
| 102 | 1548421593335667 | match | match | match | match | match | match | differs (123.36 px max) | differs (0.16 px max) | differs (0.72 px max) |
| 103 | 1548421593335667 | match | match | match | match | match | match | differs (116.29 px max) | differs (0.23 px max) | differs (0.70 px max) |

The reference hash is identical for every seed because the recorded scenario is the same input timeline. Only the frame jitter is seeded, and fixed step makes the sim independent of it.

## Reproduce

Requirements: Godot 4.7.2 on `PATH` as `godot`, or set `GODOT=/path/to/Godot`. Node 20 or later is only needed for the summary and the smoke test.

```bash
npm install                                  # @playwright/test only
npm test                                     # headless tests; passes only if the output says "0 failed"
npm run bench:quick                          # 1 seed, short run -> build/quick-raw, build/quick-results
npm run bench                                # full run: seeds 1,2,3,101,102,103 -> results/raw/*.json
npm run summarize                            # results/summary.json, results/tables.md, results/*.svg
npm run export:web                           # build/web/index.html (needs the 4.7.2 web export templates)
npx playwright install chromium && npm run smoke   # serves build/web, checks canvas, frames, no page errors
godot --path .                               # play locally
godot --headless --path . -s res://bench/calibrate.gd   # which timing errors each hard jump tolerates
```

Results are deterministic. The same seeds give the same raw numbers on any machine; only `elapsed_ms` changes.

## Limitations

- **The bot is a model of a human.** It has Gaussian timing error, one press per jump, a fixed hold, an early bias on landings and always runs right. Real players re-press, vary their hold and steer in the air. The success rates describe this bot on these levels, not playtest data.
- **The knee depends on the level design.** 9 hard jumps on 3 hand-built levels were calibrated to be hard, so different levels or a different σ would move it.
- **Frame timing is simulated, not measured.** It comes from a seeded jitter model: no vsync, no display presentation, no input latency. The runs were on one machine (Godot 4.7.2 on macOS, Apple M2, per the raw files). The metrics are deterministic counts and positions, not wall-clock timings.
- **The tile resolver is not swept.** It is correct when a step moves less than a tile, which the fixed 60 Hz tick guarantees here. Large variable-dt steps break it; that is the 30 fps outlier above.
- **The speed-jitter metric uses a constant-velocity segment.** That is why interpolation and variable dt both read 0. It does not capture acceleration-phase artefacts or the one-tick display latency interpolation adds.
- **The web build is single-threaded and draws shapes only.** The ghost replays only the last attempt. Nothing was cut from the planned scope.

Built with Claude Code assistance.
