extends RefCounted
## Tile grid parsed from an ASCII level. Engine-free: no TileMap, no physics server.
##
## Legend:
##   '#'      solid ground
##   '^'      spikes (hazard; the sim kills on contact with the lower part of the tile)
##   'T'      spring (solid; landing on it launches the player)
##   '*'      gem (collectible)
##   'K'      checkpoint (respawn point once touched)
##   'S'      player spawn (the player stands on the tile below)
##   'G'      level exit door
##   '%'      crumbling block (solid until stood on, then breaks and later returns)
##   'O'      saw (static hazard)   'Q' saw moving horizontally
##   '>'      moving platform, horizontal (a run of '>' is one platform)
##   'v'      moving platform, vertical
##   'I'      sign; its text is the level's "; signN:" line (N counts signs left to right)
##   'A'..'F' start cell of a benchmark hard-jump trial
##   'a'..'f' goal column of the matching trial (reached when grounded at or past it)
##   anything else is empty. Lines starting with ';' are metadata ("; name: Gaps").

const TILE := 18.0

const EMPTY := 0
const SOLID := 1
const SPIKE := 2
const SPRING := 3
const CRUMBLE := 4
const MOVER_TILES_PER_TICK := 1.0 / 20.0  # moving platforms and saws: 0.9 px per tick

var name := ""
var meta := {}
var cols := 0
var rows := 0
var kind := PackedByteArray()
var spawn := Vector2i(1, 1)
var goal := Vector2i(-1, -1)
var gems: Array[Vector2i] = []
var checkpoints: Array[Vector2i] = []
var crumbles: Array[Vector2i] = []
var crumble_index := {}  # Vector2i -> index into crumbles
var saws: Array = []  # [{cell: Vector2i, range: int}] (range 0 = static)
var platforms: Array = []  # [{cell: Vector2i, width: int, axis: Vector2i, range: int}]
var signs: Array = []  # [{cell: Vector2i, text: String}]
## [{id: String, start: Vector2i, goal_col: int}]
var trials: Array = []


static func load_file(path: String):
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("cannot open level %s" % path)
		return null
	return from_text(f.get_as_text(), path.get_file().get_basename())


static func from_text(text: String, fallback_name := "level"):
	var m = new()
	m.name = fallback_name
	var lines: Array[String] = []
	for raw in text.split("\n"):
		var line := raw.rstrip("\r")
		if line.begins_with(";"):
			var kv := line.substr(1).strip_edges()
			var colon := kv.find(":")
			if colon > 0:
				m.meta[kv.substr(0, colon).strip_edges()] = kv.substr(colon + 1).strip_edges()
			continue
		lines.append(line)
	if m.meta.has("name"):
		m.name = m.meta["name"]
	while lines.size() > 0 and lines[lines.size() - 1].strip_edges() == "":
		lines.pop_back()
	m.rows = lines.size()
	for l in lines:
		m.cols = maxi(m.cols, l.length())
	m.kind.resize(m.cols * m.rows)
	m.kind.fill(EMPTY)
	var starts := {}
	var goals := {}
	for r in m.rows:
		var l: String = lines[r]
		for c in l.length():
			var ch := l[c]
			match ch:
				"#":
					m.kind[r * m.cols + c] = SOLID
				"^":
					m.kind[r * m.cols + c] = SPIKE
				"T":
					m.kind[r * m.cols + c] = SPRING
				"%":
					m.kind[r * m.cols + c] = CRUMBLE
					m.crumble_index[Vector2i(c, r)] = m.crumbles.size()
					m.crumbles.append(Vector2i(c, r))
				"O":
					m.saws.append({"cell": Vector2i(c, r), "range": 0})
				"Q":
					m.saws.append({"cell": Vector2i(c, r), "range": int(m.meta.get("saw_range", "4"))})
				"I":
					m.signs.append({"cell": Vector2i(c, r), "text": ""})
				">", "v":
					var axis := Vector2i(1, 0) if ch == ">" else Vector2i(0, -1)
					if c > 0 and l[c - 1] == ch:
						m.platforms[m.platforms.size() - 1].width += 1
					else:
						m.platforms.append({"cell": Vector2i(c, r), "width": 1, "axis": axis, "range": int(m.meta.get("mover_range", "4"))})
				"*":
					m.gems.append(Vector2i(c, r))
				"K":
					m.checkpoints.append(Vector2i(c, r))
				"S":
					m.spawn = Vector2i(c, r)
				"G":
					m.goal = Vector2i(c, r)
				_:
					if ch >= "A" and ch <= "F":
						starts[ch] = Vector2i(c, r)
					elif ch >= "a" and ch <= "f":
						goals[ch.to_upper()] = c
	for i in m.signs.size():
		m.signs[i].text = str(m.meta.get("sign%d" % i, ""))
	var keys := starts.keys()
	keys.sort()
	for k in keys:
		if goals.has(k):
			m.trials.append({"id": "%s/%s" % [m.name, k], "start": starts[k], "goal_col": goals[k]})
	return m


func kind_at(c: int, r: int) -> int:
	if c < 0 or c >= cols:
		return SOLID
	if r < 0 or r >= rows:
		return EMPTY
	return kind[r * cols + c]


## Columns outside the map are walls; rows outside are open (falling out = death).
func is_solid(c: int, r: int) -> bool:
	var k := kind_at(c, r)
	return k == SOLID or k == SPRING or k == CRUMBLE


## Offset (px) of a moving thing at a tick: constant-speed ping-pong over range tiles.
static func mover_offset(tick: int, range_tiles: int) -> float:
	if range_tiles <= 0:
		return 0.0
	var half := int(round(range_tiles / MOVER_TILES_PER_TICK))
	var ph := tick % (2 * half)
	var f := float(ph) / half if ph < half else 2.0 - float(ph) / half
	return f * range_tiles * TILE


func platform_pos(i: int, tick: int) -> Vector2:
	var p: Dictionary = platforms[i]
	return Vector2(p.cell) * TILE + Vector2(p.axis) * mover_offset(tick, p.range)


func saw_center(i: int, tick: int) -> Vector2:
	var s: Dictionary = saws[i]
	return (Vector2(s.cell) + Vector2(0.5, 0.5)) * TILE + Vector2(mover_offset(tick, s.range), 0.0)


func height_px() -> float:
	return rows * TILE


func width_px() -> float:
	return cols * TILE
