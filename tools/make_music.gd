extends SceneTree
## Renders the game's music loops (original, synthesized in code) to looping
## AudioStreamWAV resources in assets/music/. Run once after changing a song:
##   godot --headless --path . -s "$PWD/tools/make_music.gd"

const RATE := 22050
const SONGS := {
	# root notes (MIDI) per 2-bar chord, chord quality, tempo, seed, drums
	"title": {"chords": [[53, "maj"], [48, "maj"], [50, "min"], [46, "maj"]], "bpm": 100, "seed": 3, "drums": false, "lead": 0.10},
	"meadow": {"chords": [[48, "maj"], [43, "maj"], [45, "min"], [41, "maj"]], "bpm": 132, "seed": 7, "drums": true, "lead": 0.13},
	"desert": {"chords": [[45, "min"], [41, "maj"], [40, "maj"], [45, "min"]], "bpm": 124, "seed": 11, "drums": true, "lead": 0.12},
}
const QUALITY := {"maj": [0, 4, 7], "min": [0, 3, 7]}


func _initialize() -> void:
	for name in SONGS:
		var w := render(SONGS[name])
		var path := "res://assets/music/%s.res" % name
		ResourceSaver.save(w, path)
		print("wrote ", path, " (", w.data.size() / 2, " samples)")
	quit(0)


static func hz(m: float) -> float:
	return 440.0 * pow(2.0, (m - 69.0) / 12.0)


func render(song: Dictionary) -> AudioStreamWAV:
	var beat: float = 60.0 / song.bpm
	var bars := 8
	var n := int(bars * 4 * beat * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = song.seed
	var scale_steps := [0, 2, 4, 7, 9, 12, 14, 16]
	for bar in bars:
		var chord: Array = song.chords[(bar / 2) % song.chords.size()]
		var root: int = chord[0]
		var tones: Array = QUALITY[chord[1]]
		var t0: float = bar * 4 * beat
		# bass: eighth notes, root and octave
		for e in 8:
			var m: int = root - 12 + (12 if e % 4 == 2 else 0)
			_note(buf, t0 + e * beat * 0.5, beat * 0.45, hz(m), "tri", 0.30)
		# arpeggio: sixteenths through the chord, an octave up
		for s16 in 16:
			var m2: int = root + 12 + tones[s16 % 3] + (12 if (s16 / 3) % 2 == 1 else 0)
			_note(buf, t0 + s16 * beat * 0.25, beat * 0.2, hz(m2), "pulse", 0.06)
		# lead: a seeded walk over the chord's pentatonic, mostly eighths
		var pos := 0.0
		while pos < 4.0 - 0.01:
			var dur := 0.5 if rng.randf() < 0.7 else 1.0
			if rng.randf() < 0.18:
				pos += dur
				continue
			var m3: int = root + 24 + scale_steps[rng.randi_range(0, 5)] - (3 if chord[1] == "min" and rng.randf() < 0.3 else 0)
			_note(buf, t0 + pos * beat, dur * beat * 0.85, hz(m3), "square", song.lead)
			pos += dur
		if song.drums:
			for b in 4:
				var tb: float = t0 + b * beat
				if b % 2 == 0:
					_kick(buf, tb)
				else:
					_noise(buf, tb, 0.12, 0.22, 0.35)
				_noise(buf, tb + beat * 0.5, 0.03, 0.07, 0.9)
				_noise(buf, tb, 0.03, 0.05, 0.9)
	var peak := 0.0001
	for v in buf:
		peak = maxf(peak, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(buf[i] / peak * 0.8, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w


func _note(buf: PackedFloat32Array, start: float, dur: float, f: float, wave: String, vol: float) -> void:
	var i0 := int(start * RATE)
	var len := int(dur * RATE)
	var ph := 0.0
	for i in len:
		var k := i0 + i
		if k >= buf.size():
			return
		ph = fmod(ph + f / RATE, 1.0)
		var v: float
		match wave:
			"tri":
				v = 4.0 * absf(ph - 0.5) - 1.0
			"pulse":
				v = 1.0 if ph < 0.125 else -0.15
			_:
				v = 1.0 if ph < 0.5 else -1.0
		var env := minf(1.0, i / 60.0) * minf(1.0, (len - i) / 300.0) * (1.0 - 0.35 * float(i) / len)
		buf[k] += v * env * vol


func _kick(buf: PackedFloat32Array, start: float) -> void:
	var i0 := int(start * RATE)
	var len := int(0.14 * RATE)
	var ph := 0.0
	for i in len:
		if i0 + i >= buf.size():
			return
		var t := float(i) / len
		ph += lerpf(140.0, 40.0, t) / RATE
		buf[i0 + i] += sin(TAU * ph) * (1.0 - t) * 0.5


func _noise(buf: PackedFloat32Array, start: float, dur: float, vol: float, bright: float) -> void:
	var i0 := int(start * RATE)
	var len := int(dur * RATE)
	var lp := 0.0
	var seed := i0
	for i in len:
		if i0 + i >= buf.size():
			return
		seed = (seed * 1103515245 + 12345) & 0x7fffffff
		var r := float(seed) / 0x7fffffff * 2.0 - 1.0
		lp += bright * (r - lp)
		buf[i0 + i] += (r - lp if bright > 0.5 else lp) * pow(1.0 - float(i) / len, 2.0) * vol
