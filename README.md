# Coyote Time · godot-platformer-feel

[![ci](https://github.com/arifism1/godot-platformer-feel/actions/workflows/ci.yml/badge.svg)](https://github.com/arifism1/godot-platformer-feel/actions/workflows/ci.yml)

**Coyote Time** is a short, tight precision platformer for the browser, made in Godot 4.7.2: 8 levels across a meadow and a desert, a ghost of your best run, medals, and a speedrun mode. Under the hood it is a deterministic, engine-free controller with seeded benchmarks that choose the coyote time, the jump buffer, the game loop, the level order and the medal times from measurements.

![Coyote Time: the desert level Saw Mill, with HUD timer, gold target, gems and parallax background](docs/screenshot.png)

> **Key findings**: pending. They are refreshed from [`results/summary.json`](results/summary.json) after the final benchmark run on the tuned physics.

## Overview

You play a small astronaut crossing two worlds. Each level teaches one idea, then tests it:

- **Meadow:** running and jumping, springs, cracked blocks, and pillar hops that need coyote time.
- **Desert:** lifts, moving platforms, saws, and a finale that combines everything.

Runs are timed per level, with gold, silver and bronze medals. Your best run comes back as a ghost to race. Finish the last level and a full-game speedrun mode unlocks, with splits.

The engineering is the other half of the project:

- The sim is a pure-GDScript, fixed-step controller with replay hashes.
- A seeded input bot plays the levels with human-like timing error.
- A level solver proves every level is beatable and supplies the demo runs.
- Benchmarks report means with 95% bootstrap CIs on tuning seeds 1, 2, 3, confirmed on held-out seeds 101, 102, 103.

## Play

**[Play in the browser](https://gamedev-portfolio-eight.vercel.app/play/godot-platformer-feel/index.html)**. It is a single-threaded web export, so no special headers are needed, and it works with keyboard, gamepad or touch.

- `index.html#attract`: trailer mode. The solver's runs play every level back to back, opening on the desert saws.
- `index.html#demo=N`: autoplay one level (N from 0 to 7).
- `index.html#speedrun-demo`: autoplay a whole speedrun through to the ending.

## The game

![Overworld map: a winding path from the meadow into the desert, with medal and gem badges on each level](docs/overworld.png)

- **8 levels in 2 worlds**, unlocked in sequence on an overworld map. Each level node shows its medal and gem badges, and the preview card shows best time, medal, gems and whether a ghost is ready.
  - **Meadow:** 1-1 First Steps, 1-2 Spring Loaded, 1-3 Crumble Path, 1-4 Mind the Gap.
  - **Desert:** 2-1 Sky Climb, 2-2 Moving Day, 2-3 Saw Mill, 2-4 The Gauntlet.
- **Mechanics:** gems, checkpoint flags, spikes, saws (fixed and sliding), springs, crumbling blocks, and moving platforms and lifts. Wooden signs explain each new idea when you walk up to them.
- **Medals and targets:** the HUD shows the gold target and your ghost's best time. Medal times are derived from the level solver's time by a fixed rule (see Decisions).
- **Ghost:** your best run is saved as a per-tick input tape. Because the sim is deterministic, replaying the tape through a second sim reproduces the run exactly. G toggles it.
- **Speedrun:** unlocks after The Gauntlet. One in-game timer runs across all 8 levels; restarts still cost time. You get splits, a local best and an ending screen with the totals.
- **Feel:** coyote time and a jump buffer at the measured windows, variable jump height, a short hang at the apex, a camera with lookahead, squash and stretch, dust, death and respawn effects, hit-stop and a screen flash on death. A rising chime rewards consecutive gems.
- **Menus:** title, overworld, pause (also automatic when the tab loses focus), settings, How to play, credits, a level-complete card and the ending. Settings and progress are saved locally.
- **Audio:** sound effects and three music loops (title, meadow, desert) that crossfade between scenes. Audio starts on your first input.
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

## Tech

- **Godot 4.7.2**, GDScript only, GL Compatibility renderer. The web export is single-threaded and uses a custom loading screen (`web/shell.html`).
- **`sim/`**: engine-free `RefCounted` code that never touches the scene tree. The renderer only reads it.
  - `player_sim.gd` (`step(input_bitmask, dt)`):
    - AABB versus tiles with axis-separated resolution;
    - coyote and buffer windows in ticks;
    - springs, crumbling blocks, one-way moving platforms and saws;
    - checkpoints and respawn;
    - per-tick events (`jump`, `land`, `gem`, `death` …) that the game turns into particles and sound.
    - Position and velocity are 64-bit floats.
  - `tilemap_data.gd`: ASCII levels. Moving things follow a fixed ping-pong path that is a function of the tick, so they need no state.
  - `fixed_stepper.gd`, `replay.gd`, `frame_clock.gd`: the fixed timestep, per-tick replays with `state_hash()`, and seeded frame jitter.
  - `input_bot.gd`: seeded Gaussian press-timing error.
- **`game/`**: scenes built in code. A `FixedStepper` drives the sim at 60 Hz and the renderer interpolates between ticks. There is a procedural parallax backdrop, a 1-px outline shader on the hero, synthesized sound effects (`sfx.gd`) and an autoload for settings, progress, music crossfades and scene fades.
- **`bench/solve_levels.gd`**: a beam search over "jump at tick t, hold h" and "stand still" actions that proves each level is finishable.
  - A robustness pass then slides every jump to the middle of the range of ticks that still works. The difficulty bot therefore measures the level, not the luck of a frame-perfect plan.
  - It writes the plan, the solver time and the medal times into the level file.
- **`tests/run_tests.gd`** (headless) checks:
  - replay hashes;
  - fps independence of fixed step;
  - variable-dt divergence;
  - exact coyote and buffer edges;
  - crumble, platform and saw determinism;
  - respawn restoring crumbled blocks;
  - solvability of the benchmark hard jumps.
- **`npm run qa`** plays every level to the exit through the real game scene at 30, 60 and 144 fixed fps. It requires identical results and end-state hashes at all three.
- **CI** (GitHub Actions, official Linux Godot 4.7.2): headless tests, all 8 levels solvable, the QA run at 3 frame rates, and a quick benchmark plus summary.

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
  B --> S["tools/summarize.mjs<br/>bootstrap CI, knee rule, SVG"]
  S --> J["results/summary.json"] --> SITE["portfolio site"]
```

### Credits

- **Art:** "Pixel Platformer" by Kenney, from [OpenGameArt](https://opengameart.org/content/pixel-platformer-0), CC0. Licence file in `assets/kenney_pixel_platformer/`.
- **Fonts:** "Kenney Fonts" by Kenney, from [OpenGameArt](https://opengameart.org/content/kenney-fonts), CC0. Licence file in `assets/kenney_fonts/`.
- **Music:** original, synthesized and rendered to looping resources by `tools/make_music.gd`.
- **Sound effects:** original, synthesized at startup by `game/sfx.gd`.
- **Everything else:** design, levels and code are original to this project.

## Experiments

All three experiments run headless through `bench/bench.gd` and write raw JSON per seed. They use seeds 1, 2, 3 for tuning and 101, 102, 103 held out.

1. **Coyote time × jump buffer.**
   - **Setup:** 9 calibrated hard jumps on 3 test levels, with a coyote window of {0…10} ticks × a buffer window of {0…10} ticks.
   - **Bot model:** a seeded bot presses at the ideal tick plus Gaussian timing error (σ = 50 ms). On landings it is biased early, so it exercises the buffer.
   - **Measured:** success rate, plus what big windows cost: extra ledge reach from late coyote jumps, and the apex lost by buffered presses.
2. **Game-loop timestep.** Fixed 60 Hz with interpolation, fixed without interpolation, and variable dt, each at 30, 60 and 144 fps with seeded frame-time jitter. Measured:
   - on-screen speed jitter;
   - jump apex height;
   - replay determinism (end-state hash and divergence in px).
3. **Level difficulty and medals.**
   - **Setup:** the seeded bot replays each level's centered solver plan with σ = 50 ms error on every jump press, with no deaths allowed.
   - **Measured:** clear rate per level and per jump. This sets the level order within each world.
   - **Medals:** gold, silver and bronze are the solver's time multiplied by a fixed factor each.

## Decisions

The numbers are refreshed from `results/summary.json` after the final run on the tuned physics. These are the rules each decision follows.

### Coyote time and jump buffer

- **Rule:** knee of the sweep on the tuning seeds. That is the smallest total window within 2 percentage points of the best cell, with ties going to the smaller coyote window. The held-out seeds must agree.
- **What a less experienced developer would get wrong:**
  - Maxing out both windows. Players can then take off from thin air well past a ledge, and buffered jumps come out lower.
  - Tuning and reporting on the same seeds.
  - Counting windows in render frames, so they shrink on 144 Hz displays.

### Game loop

- **Rule:** among loops whose replays reproduce the recorded hash at every fps, pick the one with the least on-screen speed jitter.
- **Why the rule rests on replay determinism:** at constant velocity, interpolation and variable dt both show zero speed jitter, and that is exact. So jitter alone cannot separate them; replay determinism and jump consistency across fps do.
- **What a less experienced developer would get wrong:** tying physics to render dt. Then replays, jump heights, and even collision correctness at low fps depend on the player's monitor.

### Level order and medal times

- **Order:** each world opens with its intro level, then levels go easiest first by measured bot clear rate.
- **Medal times:** the solver's time × fixed factors, rounded up to half a second.
- **The plans are centered first**, so difficulty reflects the level and not one lucky frame-perfect path.
- **What a less experienced developer would get wrong:** ordering levels by gut feel, and setting medal times by hand that the designer can only just hit.

### Also decided along the way

- **Godot's exit code is not trusted in CI.** `godot --headless -s script.gd` exits 0 when the script fails to parse, so CI checks the `0 failed` summary line and the expected output files instead.
- **Scripts use `preload` constants, not `class_name`,** so `-s` scripts work on a fresh clone.
- **Crumbled blocks come back on respawn,** so a checkpoint can never strand you.
- **Demo playback reads the input tape per tick, not per render frame.** Per-frame polling made autoplay diverge from the solver's run.

## Results

Pending the final benchmark run. `node tools/summarize.mjs` writes `results/summary.json`, `results/tables.md` and these charts:

- `results/success_heatmap.svg`
- `results/success_vs_window.svg`
- `results/window_cost.svg`
- `results/jitter_by_mode.svg`
- `results/apex_by_fps.svg`
- `results/level_difficulty.svg`

## Reproduce

Requirements: Godot 4.7.2 on `PATH` as `godot` (or set `GODOT=/path/to/Godot`), and Node 20 or later for the summary and the web smoke test.

```bash
npm install                                  # @playwright/test only
npm test                                     # headless tests; passes only if the output says "0 failed"
npm run qa                                   # every level to the exit, identical at 30/60/144 fps
godot --headless --path . -s res://bench/solve_levels.gd            # prove all levels are solvable
godot --headless --path . -s res://bench/solve_levels.gd -- --write # also rewrite demo plans and medals
npm run bench:quick                          # 1 seed, short run -> build/quick-results
npm run bench                                # full run, all experiments and seeds -> results/raw/*.json
npm run summarize                            # results/summary.json, results/tables.md, results/*.svg
godot --headless --path . -s "$PWD/tools/make_music.gd"             # re-render the music loops
npm run export:web                           # build/web/index.html (needs the 4.7.2 web export templates)
npx playwright install chromium && npm run smoke
godot --path .                               # play locally
```

## Limitations

- **The bot is a model of a human.** It has Gaussian timing error, one press per jump, a fixed hold, and follows the solver's route. Real players wait, re-press and take other lines. Clear rates describe this bot, not playtest data.
- **The solver only holds right, jumps or stands still.** Levels are designed to be finishable that way; it does not explore backtracking.
- **Frame timing in the timestep experiment is simulated** with seeded jitter. There is no vsync, display presentation or input latency. The runs come from one machine, but the metrics are deterministic counts and positions.
- **The tile resolver is not swept.** It is correct when one step moves less than a tile, which the fixed 60 Hz tick guarantees. Large variable-dt steps break it.
- **The hero has two animation frames in the art pack;** poses come from squash, stretch and tilt.
- **Touch controls were tested with emulated touch,** not on a physical phone.

Built with Claude Code assistance.
