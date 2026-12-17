class_name Pathfinder
extends RefCounted
## 网格 A* 寻路 + 视线拉直。
## 网格与瓦片一一对应 (32px), 可走/不可走由地图文件和场景里的碰撞体共同决定。

const CELL := 32
const MARGIN := 6.0

var astar := AStarGrid2D.new()
var size := Vector2i.ZERO


func setup(map_size: Vector2i, solid: Dictionary) -> void:
	size = map_size
	if map_size.x <= 0 or map_size.y <= 0:
		push_error("[Pathfinder] 地图尺寸无效: %s" % str(map_size))
		astar.region = Rect2i()
		astar.update()
		return
	astar.region = Rect2i(Vector2i.ZERO, map_size)
	astar.cell_size = Vector2(CELL, CELL)
	astar.offset = Vector2(CELL * 0.5, CELL * 0.5)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for cell: Vector2i in solid.keys():
		if astar.is_in_boundsv(cell):
			astar.set_point_solid(cell, true)


## 运行时把某一格设为不可走 (例如刚放下的 NPC)
func block_cell(c: Vector2i) -> void:
	if astar.is_in_boundsv(c):
		astar.set_point_solid(c, true)


## 运行时把某一格恢复为可走 (例如 NPC 离开后)
func unblock_cell(c: Vector2i) -> void:
	if astar.is_in_boundsv(c):
		astar.set_point_solid(c, false)


func world_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL))).clamp(Vector2i.ZERO, size - Vector2i.ONE)


func cell_to_world(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * CELL, (c.y + 0.5) * CELL)


func is_in_bounds(c: Vector2i) -> bool:
	return astar.is_in_boundsv(c)


func is_solid(c: Vector2i) -> bool:
	return not astar.is_in_boundsv(c) or astar.is_point_solid(c)


## 世界坐标所在的格是否可走
func is_free_world(p: Vector2) -> bool:
	var c := world_to_cell(p)
	return astar.is_in_boundsv(c) and not astar.is_point_solid(c)


## 离 c 最近的可走格 (c 本身可走则原样返回)
func nearest_free(c: Vector2i) -> Vector2i:
	return _nearest_free(c, cell_to_world(c))


## 离世界坐标 p 最近的可走格 (p 所在格可走则原样返回)
func nearest_free_near(p: Vector2) -> Vector2i:
	return _nearest_free(world_to_cell(p), p)


## 越界的格先夹回地图内, 再一圈一圈往外找可走格 (按到 near 的距离取最近的)
func _nearest_free(c: Vector2i, near: Vector2) -> Vector2i:
	if not astar.is_in_boundsv(c):
		if size == Vector2i.ZERO:
			return c
		c = c.clamp(Vector2i.ZERO, size - Vector2i.ONE)
	if not astar.is_point_solid(c):
		return c
	for r in range(1, 10):
		var best := c
		var best_d := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := c + Vector2i(dx, dy)
				if not astar.is_in_boundsv(n) or astar.is_point_solid(n):
					continue
				var d := cell_to_world(n).distance_squared_to(near)
				if d < best_d:
					best_d = d
					best = n
		if best_d < INF:
			return best
	return c


## 返回从 from 到 to 的世界坐标路径 (未拉直); 找不到返回空数组。
## exact_end 为真时 (走向可交互物), 即使 to 落在障碍格里, 最后也会补一段走到精确站位。
func find_path(from: Vector2, to: Vector2, exact_end := false) -> PackedVector2Array:
	if size == Vector2i.ZERO:
		return PackedVector2Array()
	var a := world_to_cell(from)
	var b := world_to_cell(to)
	var a_fixed := nearest_free(a)
	var b_fixed := nearest_free_near(to)
	if not astar.is_in_boundsv(a_fixed) or not astar.is_in_boundsv(b_fixed):
		return PackedVector2Array()
	var pts := astar.get_point_path(a_fixed, b_fixed)
	if pts.is_empty():
		return PackedVector2Array()
	var out := PackedVector2Array()
	if a_fixed != a:
		out.append(cell_to_world(a_fixed))
	out.append_array(pts)
	if out.size() > 1 and out[0].distance_to(from) < 3.0:
		out.remove_at(0)
	out[0] = from
	if b == b_fixed:
		out[out.size() - 1] = to
	elif exact_end:
		out.append(to)
	return out


## 视线拉直: 能直达的中间点全部跳过, 走出的路线更自然
func smooth(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.size() <= 2:
		return pts
	var out := PackedVector2Array()
	var i := 0
	out.append(pts[0])
	while i < pts.size() - 1:
		var j := pts.size() - 1
		while j > i + 1 and not line_clear(pts[i], pts[j]):
			j -= 1
		out.append(pts[j])
		i = j
	return out


## 两点之间是否没有障碍 (带一点身位余量)
func line_clear(a: Vector2, b: Vector2) -> bool:
	var dir := b - a
	var length := dir.length()
	if length < 0.01:
		return true
	var side := Vector2(-dir.y, dir.x) / length * MARGIN
	var steps := int(ceil(length / 8.0))
	for s in range(steps + 1):
		var t := float(s) / float(steps)
		var p := a.lerp(b, t)
		if astar.is_point_solid(world_to_cell(p)):
			return false
		# 起点和终点附近只查中线, 避免贴着墙站时永远判定为"不通"
		if t * length > 10.0 and (1.0 - t) * length > 10.0:
			if astar.is_point_solid(world_to_cell(p + side)) or astar.is_point_solid(world_to_cell(p - side)):
				return false
	return true
