extends SceneTree
## 世界构建脚本（改完 data/*_map.txt 后重新生成瓦片地图时使用）
## 用法:  godot --headless --path . --script res://tools/build_world.gd
##  1) 由瓦片图集生成 TileSet 资源 (resources/village_tileset.tres, 两张地图共用)
##  2) 由 data/village_map.txt 生成 scenes/village_map.tscn (青石村)
##  3) 由 data/wild_map.txt 生成 scenes/wild_map.tscn (苍狼岭)
## 输入映射 (WASD / E / Esc / 手柄) 早已写进 project.godot, 这里不再改动工程设置。

const T := 32
const ATLAS := "res://assets/art/tiles/village_tileset.png"
const OUT_TILESET := "res://resources/village_tileset.tres"
const MAPS := [
	{"file": "res://data/village_map.txt", "out": "res://scenes/village_map.tscn", "root": "VillageMap", "wild": false},
	{"file": "res://data/wild_map.txt", "out": "res://scenes/wild_map.tscn", "root": "WildMap", "wild": true},
]
## 新地图 (tools/gen_zones.py 生成的字符地图) 用另一套瓦片
const ZONE_ATLAS := "res://assets/art/tiles/zone_tileset.png"
const OUT_ZONE_TILESET := "res://resources/zone_tileset.tres"
const ZONE_MAPS := ["town", "fort", "swamp", "snow", "mech"]
## 新地图里不可走的瓦片: 木栅栏 / 沼泽水 / 雪松 / 发光池 / 铜墙 / 城墙
const ZONE_SOLID_TILES := [Vector2i(4, 1), Vector2i(5, 1), Vector2i(4, 2), Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 4),
		Vector2i(6, 4), Vector2i(7, 4), Vector2i(0, 5), Vector2i(1, 5)]
## 房子占位 (H) 底下垫什么地面
const HOUSE_GROUND := {"town": "l", "fort": "k", "swamp": "z", "snow": "n", "mech": "x"}
## 整格碰撞的瓦片: 森林 (3..7, 5) 与针叶林 (6, 6)
const SOLID_TILES := [Vector2i(3, 5), Vector2i(4, 5), Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5), Vector2i(6, 6)]


func _initialize() -> void:
	var ts := _build_tileset()
	for cfg: Dictionary in MAPS:
		_build_map(ts, cfg)
		print("[build_world] 完成: ", cfg["out"])
	var zts := _build_zone_tileset()
	for id: String in ZONE_MAPS:
		_build_zone_map(zts, id)
		print("[build_world] 完成: res://scenes/%s_map.tscn" % id)
	quit()


# ------------------------------------------------------------------ 瓦片集
func _build_tileset() -> TileSet:
	var tex: Texture2D = load(ATLAS)
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 1)
	ts.set_physics_layer_collision_mask(0, 0)

	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(T, T)
	for y in 7:
		for x in 16:
			# 水面第二帧 (奇数列) 不单独建瓦片, 它们属于动画帧
			if (y == 3 or y == 4) and x % 2 == 1:
				continue
			src.create_tile(Vector2i(x, y))

	# 水面: 横向相邻的两帧设为动画
	for mask in 16:
		var c := Vector2i((mask % 8) * 2, 3 + mask / 8)
		src.set_tile_animation_columns(c, 2)
		src.set_tile_animation_frames_count(c, 2)
		src.set_tile_animation_speed(c, 1.4)
		src.set_tile_animation_frame_duration(c, 0, 1.0)
		src.set_tile_animation_frame_duration(c, 1, 1.0)

	# 森林、针叶林与水面: 整格碰撞
	var solid := SOLID_TILES.duplicate()
	for mask in 16:
		solid.append(Vector2i((mask % 8) * 2, 3 + mask / 8))
	var box := PackedVector2Array([Vector2(-16, -16), Vector2(16, -16), Vector2(16, 16), Vector2(-16, 16)])
	# 注意: 必须先把图集源加入 TileSet, TileData 才能拿到物理层
	ts.add_source(src, 0)
	for c: Vector2i in solid:
		var td := src.get_tile_data(c, 0)
		td.add_collision_polygon(0)
		td.set_collision_polygon_points(0, 0, box)

	ResourceSaver.save(ts, OUT_TILESET)
	return load(OUT_TILESET)


# ------------------------------------------------------------------ 地图
func _read_map(path: String) -> Array:
	var rows := []
	var f := FileAccess.open(path, FileAccess.READ)
	if f != null:
		for line in f.get_as_text().split("\n"):
			line = line.strip_edges()
			if line != "" and not line.begins_with("#"):
				rows.append(line)
	return rows


func _at(rows: Array, x: int, y: int) -> String:
	if y < 0 or y >= rows.size() or x < 0 or x >= rows[y].length():
		return ""
	return rows[y][x]


## 四个方向是否为"同类" (bit0 北, bit1 东, bit2 南, bit3 西)
func _same_mask(rows: Array, x: int, y: int, same: String) -> int:
	var m := 0
	if not same.contains(_at(rows, x, y - 1)):
		m |= 1
	if not same.contains(_at(rows, x + 1, y)):
		m |= 2
	if not same.contains(_at(rows, x, y + 1)):
		m |= 4
	if not same.contains(_at(rows, x - 1, y)):
		m |= 8
	return m


func _hash(x: int, y: int) -> int:
	return absi((x * 73856093) ^ (y * 19349663) ^ 0x5bd1e995) % 100


func _grass(v: int) -> Vector2i:
	if v < 68:
		return Vector2i(0, 0)
	if v < 80:
		return Vector2i(1, 0)
	if v < 92:
		return Vector2i(2, 0)
	return Vector2i(3, 0)


## 荒野的荒草地 (图集第 7 行前四格)
func _wild_grass(v: int) -> Vector2i:
	if v < 68:
		return Vector2i(0, 6)
	if v < 80:
		return Vector2i(1, 6)
	if v < 92:
		return Vector2i(2, 6)
	return Vector2i(3, 6)


func _build_map(ts: TileSet, cfg: Dictionary) -> void:
	var wild: bool = cfg["wild"]
	var rows := _read_map(cfg["file"])
	if rows.is_empty():
		push_error("[build_world] 读不到地图文件: " + str(cfg["file"]))
		return
	var root := Node2D.new()
	root.name = cfg["root"]
	var base := TileMapLayer.new()
	base.name = "GroundBase"
	base.tile_set = ts
	var detail := TileMapLayer.new()
	detail.name = "GroundDetail"
	detail.tile_set = ts
	root.add_child(base)
	root.add_child(detail)
	base.owner = root
	detail.owner = root

	var ground := _wild_grass if wild else _grass
	for y in rows.size():
		var line: String = rows[y]
		for x in line.length():
			var pos := Vector2i(x, y)
			var ch := line[x]
			var v := _hash(x, y)
			match ch:
				"g", "o", "G":
					base.set_cell(pos, 0, ground.call(v))
				"d", "D":
					base.set_cell(pos, 0, ground.call(v))
					var m := _same_mask(rows, x, y, "dD")
					detail.set_cell(pos, 0, Vector2i(m % 8, 1 + m / 8))
				"w":
					base.set_cell(pos, 0, ground.call(v))
					var m := _same_mask(rows, x, y, "wTMB")
					detail.set_cell(pos, 0, Vector2i((m % 8) * 2, 3 + m / 8))
				"s", "S":
					detail.set_cell(pos, 0, Vector2i(4, 0))
				"t":
					base.set_cell(pos, 0, Vector2i(6, 0))
				"c":
					base.set_cell(pos, 0, Vector2i(7, 0))
				"T":
					base.set_cell(pos, 0, ground.call(v))
					detail.set_cell(pos, 0, Vector2i(0, 5))
				"M":
					base.set_cell(pos, 0, ground.call(v))
					detail.set_cell(pos, 0, Vector2i(1, 5))
				"B":
					base.set_cell(pos, 0, ground.call(v))
					detail.set_cell(pos, 0, Vector2i(2, 5))
				"F":
					base.set_cell(pos, 0, Vector2i(3 + v % 5, 5))
				"P":
					base.set_cell(pos, 0, Vector2i(6, 6))
				"r", "R":
					base.set_cell(pos, 0, Vector2i(4 + v % 2, 6))
				"m":
					base.set_cell(pos, 0, Vector2i(7, 6))

	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, cfg["out"])
	root.free()


# ------------------------------------------------------------------ 新地图
func _build_zone_tileset() -> TileSet:
	var tex: Texture2D = load(ZONE_ATLAS)
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 1)
	ts.set_physics_layer_collision_mask(0, 0)
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(T, T)
	for y in 6:
		for x in 8:
			# 沼泽水与发光池的第二帧是动画帧, 不单独建瓦片
			if (y == 2 or y == 4) and x == 5:
				continue
			src.create_tile(Vector2i(x, y))
	for c: Vector2i in [Vector2i(4, 2), Vector2i(4, 4)]:
		src.set_tile_animation_columns(c, 2)
		src.set_tile_animation_frames_count(c, 2)
		src.set_tile_animation_speed(c, 1.2)
		src.set_tile_animation_frame_duration(c, 0, 1.0)
		src.set_tile_animation_frame_duration(c, 1, 1.0)
	var box := PackedVector2Array([Vector2(-16, -16), Vector2(16, -16), Vector2(16, 16), Vector2(-16, 16)])
	ts.add_source(src, 0)
	for c: Vector2i in ZONE_SOLID_TILES:
		var td := src.get_tile_data(c, 0)
		td.add_collision_polygon(0)
		td.set_collision_polygon_points(0, 0, box)
	ResourceSaver.save(ts, OUT_ZONE_TILESET)
	return load(OUT_ZONE_TILESET)


## 字符 -> 图集坐标。below 是下面一格的字符 (墙的正面要露出来)
func _zone_tile(ch: String, v: int, below: String) -> Vector2i:
	match ch:
		"p": return Vector2i(v % 4, 0)
		"l": return Vector2i(4 + v % 2, 0)
		"b": return Vector2i(6 + v % 2, 0)
		"k": return Vector2i(v % 4, 1)
		"V": return Vector2i(4, 1) if below == "V" else Vector2i(5, 1)
		"r": return Vector2i(6 + v % 2, 1)
		"z": return Vector2i(v % 4, 2)
		"a": return Vector2i(4, 2)
		"u": return Vector2i(6 + v % 2, 2)
		"n": return Vector2i(v % 4, 3)
		"i": return Vector2i(4 + v % 2, 3)
		"s": return Vector2i(6 + v % 2, 3)
		"x": return Vector2i(v % 2, 4)
		"y": return Vector2i(2 + v % 2, 4)
		"v": return Vector2i(4, 4)
		"w": return Vector2i(6, 4) if below == "w" else Vector2i(7, 4)
		"W": return Vector2i(0, 5) if below == "W" else Vector2i(1, 5)
		"q": return Vector2i(2 + v % 2, 5)
	return Vector2i(-1, -1)


func _build_zone_map(ts: TileSet, id: String) -> void:
	var rows := _read_map("res://data/%s_map.txt" % id)
	if rows.is_empty():
		push_error("[build_world] 读不到地图文件: " + id)
		return
	var root := Node2D.new()
	root.name = id.capitalize() + "Map"
	var base := TileMapLayer.new()
	base.name = "GroundBase"
	base.tile_set = ts
	root.add_child(base)
	base.owner = root
	for y in rows.size():
		var line: String = rows[y]
		for x in line.length():
			var ch := line[x]
			if ch == "H":
				ch = str(HOUSE_GROUND.get(id, "l"))
			var c := _zone_tile(ch, _hash(x, y), _at(rows, x, y + 1))
			if c.x >= 0:
				base.set_cell(Vector2i(x, y), 0, c)
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, "res://scenes/%s_map.tscn" % id)
	root.free()
