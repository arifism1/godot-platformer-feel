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
##   'A'..'F' start cell of a benchmark hard-jump trial
##   'a'..'f' goal column of the matching trial (reached when grounded at or past it)
##   anything else is empty. Lines starting with ';' are metadata ("; name: Gaps").

const TILE := 18.0

const EMPTY := 0
const SOLID := 1
const SPIKE := 2
const SPRING := 3

var name := ""
var meta := {}
var cols := 0
var rows := 0
var kind := PackedByteArray()
var spawn := Vector2i(1, 1)
var goal := Vector2i(-1, -1)
var gems: Array[Vector2i] = []
var checkpoints: Array[Vector2i] = []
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
	return k == SOLID or k == SPRING


func height_px() -> float:
	return rows * TILE


func width_px() -> float:
	return cols * TILE
