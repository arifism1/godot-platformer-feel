extends RefCounted
## Deterministic kinematic platformer controller.
## AABB versus solid tiles, axis-separated resolution, semi-implicit Euler.
## No scene tree, no move_and_slide: the same inputs and dts always give the same state.
## Positions and velocities are 64-bit floats (not Vector2, which is 32-bit).

const LEFT := 1
const RIGHT := 2
const JUMP := 4
const TilemapData = preload("res://sim/tilemap_data.gd")
const TICK := 1.0 / 60.0
const TILE := TilemapData.TILE
const EPS := 1e-6
const RESPAWN_TICKS := 36

# Tunables. Units: px, px/s, px/s^2. Windows are in 60 Hz ticks.
var width := 12.0
var height := 16.0
var run_speed := 160.0
var ground_accel := 1900.0
var air_accel := 1400.0
var ground_decel := 2600.0
var air_decel := 900.0
var gravity := 2000.0
var release_gravity_mult := 3.0  # variable jump height: rising without the button held falls faster
var fall_gravity_mult := 1.2  # falls a little faster than it rises: snappier arcs
var apex_gravity_mult := 0.6  # brief hang near the apex while the button is held
var apex_speed := 60.0
var jump_speed := 520.0
var spring_speed := 760.0
var max_fall := 620.0
var coyote_ticks := 6
var buffer_ticks := 8
var auto_respawn := false  # game: respawn at the last checkpoint; bench: death ends the attempt

var map  # TilemapData

# State
var x := 0.0
var y := 0.0
var vx := 0.0
var vy := 0.0
var on_floor := false
var dead := false
var tick := 0
var time := 0.0
var jump_held := false
var jumped_since_floor := false
var last_floor_time := -1e9  # time of the last step that started on the floor
var last_press_time := -1e9  # time of the last unconsumed jump press
var jump_count := 0
var last_jump_tick := -1
var landings := 0
var spring_launch := false
var deaths := 0
var respawn_timer := 0
var checkpoint := -1
var gem_taken := PackedByteArray()
var gems_collected := 0
var finished := false
var finish_tick := -1
var facing := 1
var land_speed := 0.0  # vertical speed at the last landing (for juice)
## Events raised during the last step: "jump", "land", "spring", "gem", "checkpoint",
## "death", "respawn", "finish". The renderer turns them into particles and sound.
var events: Array[String] = []


func _init(tilemap = null) -> void:
	map = tilemap
	if map != null:
		gem_taken.resize(map.gems.size())
		gem_taken.fill(0)


## Place the player standing in a tile cell (feet on the cell's bottom edge).
func place_at_cell(cell: Vector2i) -> void:
	x = cell.x * TILE + (TILE - width) * 0.5
	y = (cell.y + 1) * TILE - height
	vx = 0.0
	vy = 0.0
	on_floor = true
	dead = false


func clone():
	var c = get_script().new(map)
	for p in ["width", "height", "run_speed", "ground_accel", "air_accel", "ground_decel", "air_decel",
			"gravity", "release_gravity_mult", "jump_speed", "max_fall", "coyote_ticks", "buffer_ticks",
			"fall_gravity_mult", "apex_gravity_mult", "apex_speed", "spring_speed", "auto_respawn",
			"x", "y", "vx", "vy", "on_floor", "dead", "tick", "time", "jump_held", "jumped_since_floor",
			"last_floor_time", "last_press_time", "jump_count", "last_jump_tick", "landings",
			"spring_launch", "deaths", "respawn_timer", "checkpoint", "gems_collected", "finished",
			"finish_tick", "facing", "land_speed"]:
		c.set(p, get(p))
	c.gem_taken = gem_taken.duplicate()
	return c


func coyote_remaining() -> float:
	## Fraction of the coyote window left (for the overlay). 0 when grounded or used.
	if on_floor or jumped_since_floor or coyote_ticks <= 0:
		return 0.0
	return clampf(1.0 - (time - last_floor_time) / (coyote_ticks * TICK), 0.0, 1.0)


func buffer_remaining() -> float:
	if buffer_ticks <= 0 or last_press_time < -1e8:
		return 0.0
	return clampf(1.0 - (time - last_press_time) / (buffer_ticks * TICK), 0.0, 1.0)


func step(input: int, dt: float) -> void:
	events.clear()
	if dead:
		if auto_respawn and respawn_timer > 0:
			respawn_timer -= 1
			if respawn_timer == 0:
				_respawn()
		tick += 1
		time += dt
		return
	var held := (input & JUMP) != 0
	var pressed := held and not jump_held
	jump_held = held
	var started_on_floor := on_floor
	if started_on_floor:
		last_floor_time = time
		jumped_since_floor = false
	if pressed:
		last_press_time = time

	# Horizontal
	var dir := int((input & RIGHT) != 0) - int((input & LEFT) != 0)
	if dir != 0:
		facing = dir
	var rate: float
	if dir != 0:
		rate = ground_accel if started_on_floor else air_accel
	else:
		rate = ground_decel if started_on_floor else air_decel
	vx = move_toward(vx, dir * run_speed, rate * dt)

	# Jump: grounded, or within the coyote window after walking off a ledge;
	# the press may be up to buffer_ticks old.
	var can_jump := started_on_floor or (not jumped_since_floor and time - last_floor_time <= coyote_ticks * TICK + EPS)
	if can_jump and time - last_press_time <= buffer_ticks * TICK + EPS:
		vy = -jump_speed
		jumped_since_floor = true
		last_press_time = -1e9
		jump_count += 1
		last_jump_tick = tick
		spring_launch = false
		events.append("jump")

	# Gravity (stronger while rising without the button: variable jump height)
	var g := gravity
	if vy < 0.0 and not held and not spring_launch:
		g *= release_gravity_mult
	elif vy > 0.0:
		g *= fall_gravity_mult
	if held and absf(vy) < apex_speed and not started_on_floor:
		g *= apex_gravity_mult
	var vy_before := vy
	vy = minf(vy + g * dt, max_fall)
	if vy >= 0.0:
		spring_launch = false

	var was_on_floor := on_floor
	_move_x(vx * dt)
	_move_y(vy * dt)
	if on_floor and not was_on_floor:
		landings += 1
		land_speed = vy_before
		events.append("land")
	_touch_entities()
	if y > map.height_px() + 64.0:
		_die()
	tick += 1
	time += dt


func _overlaps(rx: float, ry: float, rw: float, rh: float) -> bool:
	return x < rx + rw and x + width > rx and y < ry + rh and y + height > ry


func _touch_entities() -> void:
	if dead:
		return
	# Spikes: only the lower part of the tile hurts.
	var cc := _cols_overlapping()
	var rr := _rows_overlapping()
	for r in range(rr.x, rr.y + 1):
		for c in range(cc.x, cc.y + 1):
			if map.kind_at(c, r) == TilemapData.SPIKE and _overlaps(c * TILE + 3.0, r * TILE + 9.0, TILE - 6.0, TILE - 9.0):
				_die()
				return
	for i in map.gems.size():
		if gem_taken[i] == 0:
			var g: Vector2i = map.gems[i]
			if _overlaps(g.x * TILE + 3.0, g.y * TILE + 3.0, TILE - 6.0, TILE - 6.0):
				gem_taken[i] = 1
				gems_collected += 1
				events.append("gem")
	for i in map.checkpoints.size():
		if i != checkpoint:
			var k: Vector2i = map.checkpoints[i]
			if _overlaps(k.x * TILE, k.y * TILE, TILE, TILE):
				checkpoint = i
				events.append("checkpoint")
	if not finished and map.goal.x >= 0 and _overlaps(map.goal.x * TILE + 4.0, map.goal.y * TILE, TILE - 8.0, TILE):
		finished = true
		finish_tick = tick
		events.append("finish")


func _die() -> void:
	if dead:
		return
	dead = true
	deaths += 1
	events.append("death")
	if auto_respawn:
		respawn_timer = RESPAWN_TICKS


func _respawn() -> void:
	place_at_cell(map.checkpoints[checkpoint] if checkpoint >= 0 else map.spawn)
	jumped_since_floor = false
	last_press_time = -1e9
	last_floor_time = -1e9
	spring_launch = false
	events.append("respawn")


func _rows_overlapping() -> Vector2i:
	return Vector2i(int(floor(y / TILE)), int(ceil((y + height) / TILE)) - 1)


func _cols_overlapping() -> Vector2i:
	return Vector2i(int(floor(x / TILE)), int(ceil((x + width) / TILE)) - 1)


func _move_x(dx: float) -> void:
	if dx == 0.0:
		return
	x += dx
	var rr := _rows_overlapping()
	if dx > 0.0:
		var c := int(ceil((x + width) / TILE)) - 1
		for r in range(rr.x, rr.y + 1):
			if map.is_solid(c, r):
				x = c * TILE - width
				vx = 0.0
				return
	else:
		var c := int(floor(x / TILE))
		for r in range(rr.x, rr.y + 1):
			if map.is_solid(c, r):
				x = (c + 1) * TILE
				vx = 0.0
				return


func _move_y(dy: float) -> void:
	on_floor = false
	if dy == 0.0:
		return
	y += dy
	var cc := _cols_overlapping()
	if dy > 0.0:
		var r := int(ceil((y + height) / TILE)) - 1
		for c in range(cc.x, cc.y + 1):
			if map.is_solid(c, r):
				y = r * TILE - height
				if map.kind_at(c, r) == TilemapData.SPRING:
					vy = -spring_speed
					spring_launch = true
					jumped_since_floor = true
					events.append("spring")
				else:
					vy = 0.0
					on_floor = true
				return
	else:
		var r := int(floor(y / TILE))
		for c in range(cc.x, cc.y + 1):
			if map.is_solid(c, r):
				y = (r + 1) * TILE
				vy = 0.0
				return


## Fixed-precision state digest: equal inputs must give equal hashes on every run.
func state_string() -> String:
	return "%d|%.4f|%.4f|%.4f|%.4f|%d|%d|%d|%d|%d|%d|%d" % [tick, x, y, vx, vy, int(on_floor), int(dead), jump_count, landings, deaths, gems_collected, finish_tick]


func state_hash() -> String:
	return state_string().md5_text().substr(0, 16)


func center_x() -> float:
	return x + width * 0.5


func feet_y() -> float:
	return y + height
