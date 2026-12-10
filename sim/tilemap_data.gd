extends RefCounted
## Solid-tile grid parsed from an ASCII level. Engine-free: no TileMap, no physics server.
##
## Legend:
##   '#'      solid tile
##   'S'      player spawn (the player stands on the tile below)
##   'G'      level goal (game only)
##   'A'..'F' start cell of a hard-jump trial
##   'a'..'f' goal column of the matching trial (reached when grounded at or past it)
##   anything else is empty. Lines starting with ';' are metadata ("; name: Gaps").

const TILE := 16.0

var name := ""
var cols := 0
var rows := 0
var solid := PackedByteArray()
var spawn := Vector2i(1, 1)
var goal := Vector2i(-1, -1)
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
			if kv.begins_with("name:"):
				m.name = kv.substr(5).strip_edges()
			continue
		lines.append(line)
	while lines.size() > 0 and lines[lines.size() - 1].strip_edges() == "":
		lines.pop_back()
	m.rows = lines.size()
	for l in lines:
		m.cols = maxi(m.cols, l.length())
	m.solid.resize(m.cols * m.rows)
	m.solid.fill(0)
	var starts := {}
	var goals := {}
	for r in m.rows:
		var l: String = lines[r]
		for c in l.length():
			var ch := l[c]
			if ch == "#":
				m.solid[r * m.cols + c] = 1
			elif ch == "S":
				m.spawn = Vector2i(c, r)
			elif ch == "G":
				m.goal = Vector2i(c, r)
			elif ch >= "A" and ch <= "F":
				starts[ch] = Vector2i(c, r)
			elif ch >= "a" and ch <= "f":
				goals[ch.to_upper()] = c
	var keys := starts.keys()
	keys.sort()
	for k in keys:
		if goals.has(k):
			m.trials.append({"id": "%s/%s" % [m.name, k], "start": starts[k], "goal_col": goals[k]})
	return m


## Columns outside the map are walls; rows outside are open (falling out = death).
func is_solid(c: int, r: int) -> bool:
	if c < 0 or c >= cols:
		return true
	if r < 0 or r >= rows:
		return false
	return solid[r * cols + c] == 1


func height_px() -> float:
	return rows * TILE


func width_px() -> float:
	return cols * TILE
