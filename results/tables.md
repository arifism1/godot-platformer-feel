### Hard-jump success rate by coyote (rows) × buffer (columns), ticks, mean of tuning seeds 1, 2, 3

| coyote \ buffer | 0 | 2 | 4 | 6 | 8 | 10 |
|---|---|---|---|---|---|---|
| 0 | 29.1% | 34.8% | 41.2% | 46.3% | 48.0% | 48.4% |
| 2 | 44.2% | 51.7% | 60.0% | 66.5% | 68.7% | 69.2% |
| 4 | 52.8% | 61.5% | 70.8% | 78.3% | 80.9% | 81.5% |
| 6 | 56.3% | 65.2% | 74.9% | 82.6% | 85.4% | 86.0% |
| 8 | 57.0% | 65.9% | 75.6% | 83.4% | 86.2% | 86.9% |
| 10 | 57.0% | 66.0% | 75.7% | 83.5% | 86.3% | 86.9% |

### Window pairs compared (mean [95% bootstrap CI] over seeds)

| Coyote / buffer (ticks) | Success, tuning seeds | Success, held-out seeds | Extra ledge reach (px) | Buffered jump apex loss (px) |
|---|---|---|---|---|
| 0 / 0 | 29.1% [27.8%, 30.4%] | 28.7% [28.3%, 29.6%] | 0.0 | 0.0 |
| 6 / 8 (chosen) | 85.4% [84.6%, 85.9%] | 85.4% [84.3%, 86.1%] | 11.9 | 6.2 |
| 10 / 10 (best) | 86.9% [85.6%, 87.8%] | 87.2% [86.6%, 87.6%] | 14.3 | 11.0 |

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

### Replay determinism: one 156-tick recording (fixed_interp at 60 fps) played back at each fps; reference hash per seed

| Seed | Reference hash | fixed 60 Hz + interpolation @ 30 | fixed 60 Hz + interpolation @ 60 | fixed 60 Hz + interpolation @ 144 | fixed 60 Hz, no interpolation @ 30 | fixed 60 Hz, no interpolation @ 60 | fixed 60 Hz, no interpolation @ 144 | variable dt @ 30 | variable dt @ 60 | variable dt @ 144 |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (120.82 px max) | differs (0.32 px max) | differs (0.80 px max) |
| 2 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (121.61 px max) | differs (0.35 px max) | differs (0.80 px max) |
| 3 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (118.56 px max) | differs (0.20 px max) | differs (0.81 px max) |
| 101 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (85.50 px max) | differs (0.21 px max) | differs (0.79 px max) |
| 102 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (118.08 px max) | differs (0.18 px max) | differs (0.81 px max) |
| 103 | 7031bc864fa2f750 | match | match | match | match | match | match | differs (120.49 px max) | differs (0.24 px max) | differs (0.79 px max) |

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
