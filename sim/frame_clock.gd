extends RefCounted
## Seeded render-frame times: nominal 1/fps with Gaussian jitter, clamped so a
## frame never takes less than half or more than 1.8x its nominal time.

const JITTER_SD := 0.20  # relative standard deviation of a frame's duration


static func frame_times(fps: float, seconds: float, seed: int, jitter_sd := JITTER_SD) -> PackedFloat64Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var out := PackedFloat64Array()
	var nominal := 1.0 / fps
	var t := 0.0
	while t < seconds:
		var dt := nominal * clampf(1.0 + rng.randfn(0.0, jitter_sd), 0.5, 1.8)
		out.append(dt)
		t += dt
	return out
