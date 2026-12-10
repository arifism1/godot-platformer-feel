extends RefCounted
## Sprite-sheet access for Kenney "Pixel Platformer" (CC0): tile, character and
## background atlases, plus the autotiling rule used to draw ASCII levels.

const TilemapData = preload("res://sim/tilemap_data.gd")

const TILES := preload("res://assets/kenney_pixel_platformer/tilemap_packed.png")
const CHARS := preload("res://assets/kenney_pixel_platformer/tilemap-characters_packed.png")
const BACKS := preload("res://assets/kenney_pixel_platformer/tilemap-backgrounds_packed.png")
const T := 18.0
const C := 24.0

# Tile indices in tilemap_packed.png (20 per row)
const GRASS_SINGLE := 0
const GRASS_LEFT := 1
const GRASS_MID := 2
const GRASS_RIGHT := 3
const DIRT := [4, 5, 24, 25]
const DIRT_LEFT := 120
const DIRT_RIGHT := 123
const SPIKES := 68
const GEM := 67
const SPRING_DOWN := 107
const SPRING_UP := 108
const FLAG_A := 111
const FLAG_B := 112
const POLE := 131
const DOOR_TOP := 130
const DOOR_BOTTOM := 150
const HEART := 44
const DECOR := [124, 125, 126, 128, 124, 125, 105, 106]
const DECOR_DESERT := [127, 127, 124, 129, 105]
const SAND := [40, 41, 42, 43]  # single, left, mid, right
const CRUMBLE := 6
const PLANK := [48, 49, 50]
const SIGN := 86
const SAW_CHAR := 8

# Character indices in tilemap-characters_packed.png (9 per row)
const PLAYER := [0, 1]
const GHOST := [2, 3]


static func tile_rect(i: int) -> Rect2:
	return Rect2((i % 20) * T, (i / 20) * T, T, T)


static func char_rect(i: int) -> Rect2:
	return Rect2((i % 9) * C, (i / 9) * C, C, C)


static func back_rect(i: int) -> Rect2:
	return Rect2((i % 8) * C, (i / 8) * C, C, C)


static func atlas(tex: Texture2D, r: Rect2) -> AtlasTexture:
	var a := AtlasTexture.new()
	a.atlas = tex
	a.region = r
	a.filter_clip = true
	return a


static func draw_tile(ci: CanvasItem, i: int, pos: Vector2, mod := Color.WHITE) -> void:
	ci.draw_texture_rect_region(TILES, Rect2(pos, Vector2(T, T)), tile_rect(i), mod)


## Grass on exposed tops, dirt underneath, edge pieces where a side is open.
static func ground_tile(map, c: int, r: int) -> int:
	var up: bool = map.kind_at(c, r - 1) == TilemapData.SOLID and r > 0
	var l: bool = map.kind_at(c - 1, r) == TilemapData.SOLID
	var rt: bool = map.kind_at(c + 1, r) == TilemapData.SOLID
	if not up:
		var top: Array = SAND if map.meta.get("theme", "meadow") == "desert" else [GRASS_SINGLE, GRASS_LEFT, GRASS_MID, GRASS_RIGHT]
		if not l and not rt:
			return top[0]
		if not l:
			return top[1]
		if not rt:
			return top[3]
		return top[2]
	if not l and c > 0:
		return DIRT_LEFT
	if not rt and c < map.cols - 1:
		return DIRT_RIGHT
	return DIRT[(c * 7 + r * 13) % DIRT.size()]
