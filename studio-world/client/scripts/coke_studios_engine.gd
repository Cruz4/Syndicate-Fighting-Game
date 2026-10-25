class_name CokeStudiosEngine
extends RefCounted
## Behavioral port of jtieri/Coke-Studios-Source isoengine (Lingo) — no Coke IP assets.
## Reference: Recycler/.../IsoConstants.ls, IsoGrid.doDepthCalcs, IsoScene.calcGridToViewPoint.

const SCENE_WIDTH := 760
const SCENE_HEIGHT := 520
const DEFAULT_SQ_SIZE := 34
const LG_SQ_SIZE := 51
const LG_ROWS := 15
const LG_COLS := 15
const Y_ROT_DEG := 45.0
const X_ROT_DEG := 30.0
const LAYERS_PER_MAP := 20
const MAX_STACK_HEIGHT := 20
const LAYERS_PER_SQUARE := LAYERS_PER_MAP * (MAX_STACK_HEIGHT + 1)

## Draw-order channel names from IsoConstants.aLayerMap (subset used in Studio World).
const LAYER_MAP := {
	"Base": 1,
	"sd": 3,
	"a": 4,
	"avsd": 6,
	"av": 7,
}

## Furni behavior tags — IsoScene loads script("TYPE_" & sType) in original client.
enum FurniType {
	GENERIC,
	CHAIR,
	SOFA,
	DESK,
	TV,
	MIXER,
	BED,
	RUG,
	WALL_ITEM,
}

const FURNI_TYPE_NAMES := {
	FurniType.GENERIC: "Generic",
	FurniType.CHAIR: "Chair",
	FurniType.SOFA: "Sofa",
	FurniType.DESK: "Desk",
	FurniType.TV: "Tv",
	FurniType.MIXER: "Mixer",
	FurniType.BED: "Bed",
	FurniType.RUG: "Rug",
	FurniType.WALL_ITEM: "WallItem",
}

static var _base_depth: Dictionary = {} # Vector2i -> int (Coke iBaseDepth index)


static func clear_depth_map() -> void:
	_base_depth.clear()


## Port of IsoGrid.doDepthCalcs — diagonal sweep assigns per-tile base depth.
static func build_depth_map(cols: int, rows: int, layers_per_square: int = LAYERS_PER_SQUARE) -> void:
	_base_depth.clear()
	var i_index := 1
	for _i_row in range(1, rows + 1):
		var _i_col := 0
		for i_temp_row in range(_i_row, 0, -1):
			_i_col += 1
			var g := Vector2i(_i_col - 1, i_temp_row - 1)
			_base_depth[g] = i_index * layers_per_square
			i_index += 1
	for _i_col in range(2, cols + 1):
		var _i_row := rows + 1
		for i_temp_col in range(_i_col, cols + 1):
			_i_row -= 1
			var g := Vector2i(i_temp_col - 1, _i_row - 1)
			_base_depth[g] = i_index * layers_per_square
			i_index += 1


static func base_depth_at(g: Vector2i) -> int:
	return int(_base_depth.get(g, 0))


static func depth_sort_key(g: Vector2i, layer: String = "av") -> int:
	var layer_i: int = int(LAYER_MAP.get(layer, 1))
	return base_depth_at(g) + layer_i


## 3D grid corner math from IsoSquare (sq size + row/col), then IsoScene calcViewX/Y.
static func calc_grid_to_view(col_1: int, row_1: int, sq_size: int = DEFAULT_SQ_SIZE, x_off: float = 377.0, y_off: float = -1.0) -> Vector2:
	var i_min_x := sq_size * (col_1 - 1)
	var i_min_z := -(sq_size * (row_1 - 1)) - sq_size
	var i_max_z := -(sq_size * (row_1 - 1))
	var cx := float(i_min_x) + sq_size * 0.5
	var cz := float(i_min_z) + (i_max_z - i_min_z) * 0.5
	return calc_view_point(Vector3(cx, 0.0, cz), x_off, y_off)


static func calc_view_point(p3: Vector3, x_off: float = 377.0, y_off: float = -1.0) -> Vector2:
	var y_rad := deg_to_rad(Y_ROT_DEG)
	var x_rad := deg_to_rad(X_ROT_DEG)
	var sin_y := sin(y_rad)
	var cos_y := cos(y_rad)
	var sin_x := sin(x_rad)
	var cos_x := cos(x_rad)
	var vx := x_off + (p3.z * sin_y) + (p3.x * cos_y)
	var vy := y_off + (p3.y * cos_x) - (((p3.z * cos_y) - (p3.x * sin_y)) / 2.0)
	return Vector2(vx, vy)


static func furni_type_from_string(name: String) -> FurniType:
	var key := name.to_lower()
	match key:
		"chair":
			return FurniType.CHAIR
		"sofa", "couch":
			return FurniType.SOFA
		"desk":
			return FurniType.DESK
		"tv", "television":
			return FurniType.TV
		"mixer", "studio_pc":
			return FurniType.MIXER
		"bed":
			return FurniType.BED
		"rug":
			return FurniType.RUG
		"wallitem", "wall_item":
			return FurniType.WALL_ITEM
		_:
			return FurniType.GENERIC
