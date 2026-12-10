### Hard-jump success rate by coyote (rows) × buffer (columns), ticks, mean of tuning seeds 1, 2, 3

| coyote \ buffer | 0 | 2 | 4 | 6 | 8 | 10 |
|---|---|---|---|---|---|---|
| 0 | 28.1% | 33.4% | 39.5% | 44.6% | 46.1% | 46.5% |
| 2 | 43.2% | 50.7% | 59.2% | 66.3% | 68.6% | 69.2% |
| 4 | 51.8% | 60.1% | 69.3% | 77.1% | 79.9% | 80.5% |
| 6 | 54.8% | 63.3% | 72.9% | 80.9% | 83.7% | 84.3% |
| 8 | 55.4% | 64.0% | 73.6% | 81.7% | 84.6% | 85.2% |
| 10 | 55.5% | 64.1% | 73.7% | 81.7% | 84.6% | 85.3% |

### Window pairs compared (mean [95% bootstrap CI] over seeds)

| Coyote / buffer (ticks) | Success, tuning seeds | Success, held-out seeds | Extra ledge reach (px) | Buffered jump apex loss (px) |
|---|---|---|---|---|
| 0 / 0 | 28.1% [27.3%, 29.0%] | 27.7% [26.8%, 28.7%] | 0.0 | 0.0 |
| 6 / 8 (chosen) | 83.7% [83.1%, 84.2%] | 83.1% [81.6%, 83.8%] | 11.0 | 3.4 |
| 10 / 10 (best) | 85.3% [84.3%, 85.9%] | 84.9% [84.0%, 85.4%] | 13.1 | 7.6 |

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

### Replay determinism: one 156-tick recording (fixed_interp at 60 fps) played back at each fps; reference hash per seed

| Seed | Reference hash | fixed 60 Hz + interpolation @ 30 | fixed 60 Hz + interpolation @ 60 | fixed 60 Hz + interpolation @ 144 | fixed 60 Hz, no interpolation @ 30 | fixed 60 Hz, no interpolation @ 60 | fixed 60 Hz, no interpolation @ 144 | variable dt @ 30 | variable dt @ 60 | variable dt @ 144 |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 1548421593335667 | match | match | match | match | match | match | differs (124.34 px max) | differs (0.32 px max) | differs (0.73 px max) |
| 2 | 1548421593335667 | match | match | match | match | match | match | differs (1.64 px max) | differs (0.27 px max) | differs (0.70 px max) |
| 3 | 1548421593335667 | match | match | match | match | match | match | differs (104.79 px max) | differs (0.19 px max) | differs (0.71 px max) |
| 101 | 1548421593335667 | match | match | match | match | match | match | differs (105.00 px max) | differs (0.20 px max) | differs (0.70 px max) |
| 102 | 1548421593335667 | match | match | match | match | match | match | differs (123.36 px max) | differs (0.16 px max) | differs (0.72 px max) |
| 103 | 1548421593335667 | match | match | match | match | match | match | differs (116.29 px max) | differs (0.23 px max) | differs (0.70 px max) |
