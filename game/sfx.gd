extends RefCounted
## Sound effects synthesized in code (original, no samples): square/sine sweeps and
## filtered noise rendered into 16-bit AudioStreamWAV buffers at startup.

const RATE := 22050


static func build_all() -> Dictionary:
	return {
		"jump": tone([[260.0, 620.0, 0.11]], "square", 0.22),
		"land": noise(0.07, 0.35, 900.0),
		"gem": tone([[988.0, 988.0, 0.06], [1319.0, 1319.0, 0.12]], "square", 0.18),
		"spring": tone([[180.0, 980.0, 0.22]], "sine", 0.45, 18.0),
		"checkpoint": tone([[523.0, 523.0, 0.07], [659.0, 659.0, 0.07], [784.0, 784.0, 0.16]], "square", 0.18),
		"death": mix(noise(0.30, 0.45, 1600.0), tone([[420.0, 70.0, 0.32]], "square", 0.22)),
		"respawn": tone([[330.0, 880.0, 0.16]], "sine", 0.35),
		"finish": tone([[523.0, 523.0, 0.09], [659.0, 659.0, 0.09], [784.0, 784.0, 0.09], [1047.0, 1047.0, 0.3]], "square", 0.2),
		"whirr": tone([[90.0, 140.0, 0.12], [140.0, 90.0, 0.12]], "square", 0.12, 30.0),
		"crumble": mix(noise(0.18, 0.4, 500.0), tone([[160.0, 60.0, 0.18]], "square", 0.12)),
		"ui_move": tone([[660.0, 660.0, 0.035]], "square", 0.12),
		"ui_ok": tone([[700.0, 1150.0, 0.08]], "square", 0.16),
		"ui_back": tone([[600.0, 380.0, 0.08]], "square", 0.14),
	}


## segments: [[f_start, f_end, seconds], ...] played back to back.
static func tone(segments: Array, wave: String, vol: float, vibrato := 0.0) -> AudioStreamWAV:
	var data := PackedFloat32Array()
	var phase := 0.0
	for seg in segments:
		var n := int(seg[2] * RATE)
		for i in n:
			var t := float(i) / n
			var f: float = lerpf(seg[0], seg[1], t)
			if vibrato > 0.0:
				f *= 1.0 + 0.03 * sin(TAU * vibrato * i / RATE)
			phase += f / RATE
			var v := signf(sin(TAU * phase)) * 0.6 if wave == "square" else sin(TAU * phase)
			var env := minf(1.0, i / (0.004 * RATE)) * pow(1.0 - t, 1.5)
			data.append(v * env * vol)
	return _wav(data)


static func noise(seconds: float, vol: float, cutoff: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var data := PackedFloat32Array()
	var n := int(seconds * RATE)
	var lp := 0.0
	var a := clampf(TAU * cutoff / RATE, 0.0, 1.0)
	for i in n:
		lp += a * (rng.randf_range(-1.0, 1.0) - lp)
		var t := float(i) / n
		data.append(lp * pow(1.0 - t, 2.0) * vol * 2.0)
	return _wav(data)


static func mix(a: AudioStreamWAV, b: AudioStreamWAV) -> AudioStreamWAV:
	var da := a.data
	var db := b.data
	var n := maxi(da.size(), db.size()) / 2
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var va := da.decode_s16(i * 2) / 32767.0 if i * 2 < da.size() else 0.0
		var vb := db.decode_s16(i * 2) / 32767.0 if i * 2 < db.size() else 0.0
		out[i] = va + vb
	return _wav(out)


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w
