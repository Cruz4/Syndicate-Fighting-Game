class_name IsoAStar
extends RefCounted
## Grid A* aligned with Coke isoengine AStarBU (8-way, optional diagonals).

const DIRS_8: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, -1),
	Vector2i(1, 0),
	Vector2i(1, 1),
	Vector2i(0, 1),
	Vector2i(-1, 1),
	Vector2i(-1, 0),
	Vector2i(-1, -1),
]

const DIRS_4: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-1, 0),
]


static func find_path(
	from: Vector2i,
	to: Vector2i,
	cols: int,
	rows: int,
	blocked: Callable,
	use_diagonals: bool = true,
) -> Array[Vector2i]:
	if from == to:
		return []
	if not _in_bounds(to, cols, rows) or blocked.call(to):
		return []
	var dirs: Array[Vector2i] = DIRS_8 if use_diagonals else DIRS_4
	var open_list: Array[Vector2i] = []
	var came_from: Dictionary = {}
	var g_score: Dictionary = {from: 0.0}
	var f_score: Dictionary = {from: _heuristic(from, to)}
	open_list.append(from)
	while not open_list.is_empty():
		open_list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return float(f_score.get(a, 1e30)) < float(f_score.get(b, 1e30)))
		var current: Vector2i = open_list[0]
		open_list.remove_at(0)
		if current == to:
			return _reconstruct(came_from, current)
		for d: Vector2i in dirs:
			var n: Vector2i = current + d
			if not _in_bounds(n, cols, rows):
				continue
			if blocked.call(n):
				continue
			if use_diagonals and d.x != 0 and d.y != 0:
				if blocked.call(Vector2i(current.x + d.x, current.y)) or blocked.call(Vector2i(current.x, current.y + d.y)):
					continue
			var step_cost: float = 1.414 if (d.x != 0 and d.y != 0) else 1.0
			var tentative: float = float(g_score.get(current, 1e30)) + step_cost
			if tentative >= float(g_score.get(n, 1e30)):
				continue
			came_from[n] = current
			g_score[n] = tentative
			f_score[n] = tentative + _heuristic(n, to)
			if not open_list.has(n):
				open_list.append(n)
	return []


static func _in_bounds(g: Vector2i, cols: int, rows: int) -> bool:
	return g.x >= 0 and g.y >= 0 and g.x < cols and g.y < rows


static func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	return float(maxi(dx, dy)) + 0.414 * float(mini(dx, dy))


static func _reconstruct(came_from: Dictionary, current: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	while came_from.has(current):
		path.push_front(current)
		current = came_from[current]
	return path
