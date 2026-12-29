extends "res://tools/build_test_polygon.gd"
## Собирает scenes/world.tscn - карту The Flat. Открыть tools/build_flat.tscn и нажать F6.
## ВНИМАНИЕ: перезаписывает world.tscn. Если правишь карту руками в редакторе, не запускай.

const SKY := Color(0.72, 0.85, 0.96)
const NARROW := Vector3(600, 0, 0)      # тесное место стоит далеко в стороне
const CELL := 1.3
const FREEDOM := Vector3(-600, 0, 0)    # пустота для пойманных
const HOME := Vector3(1200, 0, 0)       # дом
const TREE := Vector2(5.4, 7.2)
var _tree_mesh: ArrayMesh
var _sprite_mats := {}
var _wraith_data := {}


func _ready() -> void:
	root = Node3D.new()
	root.name = "World"
	add_child(root)
	_environment()
	_sky()
	_ground()
	_trees()
	_horizon()
	_row()
	_narrow()
	_freedom()
	_home()
	_memory()
	_far_group()
	_machine(Vector3(-7, 0, 39), true)
	var spawn := Marker3D.new()
	spawn.name = "Spawn"
	spawn.position = Vector3(0, 0.1, 46)
	root.add_child(spawn)
	_bake_zone(AABB(Vector3(-72, -12, -72), Vector3(144, 30, 144)))
	var grass := Node3D.new()
	grass.name = "Grass"
	root.add_child(grass)
	var mon := Node3D.new()
	mon.name = "Overseer"
	root.add_child(mon)
	var wr := Node3D.new()
	wr.name = "Wraith"
	root.add_child(wr)
	# скрипты вешаем вне дерева, чтобы их _ready не попал в сцену
	remove_child(root)
	grass.set_script(load("res://scripts/grass_field.gd"))
	var holes: Array[Vector3] = [Vector3(-7.6, 39, 2.6), Vector3(0, 46, 0.8)]
	grass.holes = holes
	mon.set_script(load("res://scripts/overseer.gd"))
	mon.visits = true
	mon.see_dist = 92.0
	wr.set_script(load("res://scripts/wraith.gd"))
	wr.origin = NARROW
	wr.cell = CELL
	wr.grid = _wraith_data["size"]
	wr.start = _wraith_data["start"]
	var cells: Array[Vector2i] = []
	cells.assign(_wraith_data["cells"])
	wr.cells = cells
	root.get_node("Freedom").set_script(load("res://scripts/freedom.gd"))
	root.get_node("Home").set_script(load("res://scripts/home.gd"))
	root.get_node("ColorMachine").set_script(load("res://scripts/color_machine.gd"))
	_own(root)
	var ps := PackedScene.new()
	print("pack ", ps.pack(root), " save ", ResourceSaver.save(ps, "res://scenes/world.tscn"))
	get_tree().quit()


func _sky() -> void:
	var e: Environment = root.get_node("Env").environment
	e.background_color = SKY
	e.fog_light_color = SKY
	e.fog_depth_begin = 14.0
	e.fog_depth_end = 112.0
	e.ambient_light_color = Color(0.86, 0.9, 0.9)
	e.ambient_light_energy = 0.62
	var sun: DirectionalLight3D = root.get_node("Sun")
	sun.light_color = Color(1, 0.95, 0.82)
	sun.light_energy = 1.35
	sun.rotation_degrees = Terrain.SUN
	# купол неба: синева, облака и солнце рисует шейдер
	var sm := SphereMesh.new()
	sm.radius = 240
	sm.height = 480
	sm.radial_segments = 24
	sm.rings = 12
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/sky.gdshader")
	m.set_shader_parameter("sun_dir", sun.basis.z)
	m.set_shader_parameter("haze", SKY)
	var dome := MeshInstance3D.new()
	dome.name = "SkyDome"
	dome.mesh = sm
	dome.material_override = m
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dome)


func _ground() -> void:
	var g := "Ground"
	var base := mat("grass", 4.0, Color(1.5, 1.75, 1.35))
	base.set_shader_parameter("wash", 0.6)
	var n := 13                              # клеток в куске, всего 8 на 8 кусков
	for cj in range(-4, 4):
		for ci in range(-4, 4):
			_land(g, Terrain.chunk(ci * n, cj * n, n, n), base)
	# столкновения одним телом, только там, куда можно дойти
	var body := StaticBody3D.new()
	body.name = "land_shape"
	body.set_meta("surf", "grass")
	var cs := CollisionShape3D.new()
	cs.name = "shape"
	cs.shape = Terrain.chunk(-32, -32, 64, 64).create_trimesh_shape()
	body.add_child(cs)
	_g(g).add_child(body)
	# куски земли, на которые текстуру натянули неправильно: x, z, ширина, длина в клетках
	for p in [
		[Rect2i(4, 7, 7, 10), "grass", 3.0, Vector2(1, 34)],
		[Rect2i(-20, 2, 12, 6), "grass2", 3.0, Vector2(40, 1)],
		[Rect2i(5, -17, 14, 12), "grass", 44.0, Vector2(1, 1)],
		[Rect2i(-16, -23, 10, 10), "dirt", 2.0, Vector2(1, 60)],
		[Rect2i(-24, 8, 6, 8), "grass2", 1.0, Vector2(1, 1)]]:
		var m: ShaderMaterial = mat(p[1], p[2], Color(1.9, 1.95, 1.7) if p[1] == "grass2" else Color(1.45, 1.6, 1.3)).duplicate()
		m.set_shader_parameter("stretch", p[3])
		m.set_shader_parameter("wash", 0.6)
		var r: Rect2i = p[0]
		_land(g, Terrain.chunk(r.position.x, r.position.y, r.size.x, r.size.y, 0.03), m)
	# круглая граница: углов нет, до леса на горизонте всегда не меньше 25 метров
	for i in 32:
		var a := TAU * i / 32.0
		var b := StaticBody3D.new()
		b.name = "bound"
		b.collision_layer = 8
		b.position = Vector3(sin(a) * (Terrain.RADIUS + 1.0), 12, cos(a) * (Terrain.RADIUS + 1.0))
		b.rotation.y = a
		var bs := CollisionShape3D.new()
		bs.name = "shape"
		var q := BoxShape3D.new()
		q.size = Vector3(16, 50, 2)
		bs.shape = q
		b.add_child(bs)
		_g("Bounds").add_child(b, true)


func _land(group: String, mesh: ArrayMesh, m: ShaderMaterial) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "land"
	mi.mesh = mesh
	mi.material_override = m
	_g(group).add_child(mi, true)


func _sprite_mat(tex: String, sway := 0.0, tint := Color.WHITE) -> ShaderMaterial:
	var key := "%s%s%s" % [tex, sway, tint]
	if not _sprite_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/cutout.gdshader")
		m.set_shader_parameter("tex", load("res://assets/sprites/%s.png" % tex))
		m.set_shader_parameter("sway", sway)
		m.set_shader_parameter("tint", tint)
		if tex == "tree":
			m.set_shader_parameter("near", 1.5)
		if tex == "grass":
			m.set_shader_parameter("pixels", 40.0)
		_sprite_mats[key] = m
	return _sprite_mats[key]


## Дерево: картинка крест-накрест и невидимый ствол, за который можно хвататься.
func tree(group: String, pos: Vector3, scale_ := 1.0, yaw := 0.0) -> void:
	if not _tree_mesh:
		_tree_mesh = GrassField.cross_mesh(TREE)
	var t := StaticBody3D.new()
	t.name = "tree"
	# корни чуть в земле: на склоне ствол не висит, но и дерево не проваливается
	var g := _g(group)
	t.position = pos + Vector3.UP * (Terrain.height(g.position.x + pos.x, g.position.z + pos.z) - 0.05 * scale_)
	t.rotation_degrees.y = yaw
	t.set_meta("surf", "wood")
	var mi := MeshInstance3D.new()
	mi.name = "mesh"
	mi.mesh = _tree_mesh
	mi.material_override = _sprite_mat("tree")
	mi.scale = Vector3.ONE * scale_
	t.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.name = "shape"
	var s := BoxShape3D.new()
	s.size = Vector3(0.26, TREE.y * 0.86, 0.26) * scale_
	cs.shape = s
	cs.position.y = s.size.y / 2
	t.add_child(cs)
	_shadow(t, "shadow", g.position + t.position, scale_, false)
	g.add_child(t, true)


## Тень лежит на земле заранее: солнце в игре теней не считает.
func _shadow(t: Node3D, name_: String, at: Vector3, scale_: float, wrong: bool) -> void:
	var m := ShaderMaterial.new()
	if _sprite_mats.has("shadow"):
		m = _sprite_mats["shadow"]
	else:
		m.shader = load("res://shaders/shadow.gdshader")
		m.set_shader_parameter("tex", load("res://assets/sprites/tree.png"))
		_sprite_mats["shadow"] = m
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = Terrain.tree_shadow(at, TREE * scale_, wrong)
	mi.material_override = m
	mi.basis = t.basis.inverse()
	t.add_child(mi)


func _trees() -> void:
	# редкие деревья рядом со стартом
	for t in [[9, 33, 20], [-19, 31, 70], [26, 50, 10], [-34, 55, 40], [3, 14, 0], [-14, 6, 55], [38, 16, 30], [-46, 24, 15], [54, 38, 80], [-52, 40, 5], [16, 64, 45]]:
		tree("Trees", Vector3(t[0], 0, t[1]), 1.0, t[2])
	# повтор: одно и то же дерево через равные промежутки
	for x in range(-60, 61, 15):
		for z in [-18, -33, -48, -63]:
			if Vector2(x, z).length() < Terrain.RADIUS - 2.0 and not (x == 30 and z == -33):        # одно место пустует
				tree("Repetition", Vector3(x, 0, z))
	# неправильный масштаб и положение
	tree("Wrong", Vector3(-62, 0, -6), 3.6, 25)
	tree("Wrong", Vector3(12, 0, 24), 0.16)
	tree("Wrong", Vector3(12.9, 0, 23.2), 0.13, 30)
	tree("Wrong", Vector3(52, 1.7, 2), 1.0, 15)
	tree("Wrong", Vector3(-28, -2.6, 40), 1.0, 60)
	var tuft := MeshInstance3D.new()
	tuft.name = "huge_grass"
	tuft.mesh = GrassField.cross_mesh(Vector2(7.5, 6.5))
	tuft.material_override = _sprite_mat("grass", 0.15)
	tuft.position = Terrain.on(Vector3(38, 0, 52), -0.4)
	_g("Wrong").add_child(tuft)


## Лес на горизонте: backgroundtrees.png по кругу в два слоя.
func _horizon() -> void:
	for layer in 2:
		var r := 100.0 + layer * 10.0
		var n := 18
		var w := TAU * r / n * 1.06
		var h := w * 41.0 / 128.0
		var qm := QuadMesh.new()
		qm.size = Vector2(w, h)
		for i in n:
			var a := TAU * (i + layer * 0.5) / n
			var mi := MeshInstance3D.new()
			mi.name = "forest"
			mi.mesh = qm
			mi.material_override = _sprite_mat("backgroundtrees")
			mi.position = Vector3(sin(a) * r, h * (0.5 - 5.0 / 41.0) + layer * 1.6 - 2.5, cos(a) * r)
			mi.rotation.y = a + PI
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_g("Horizon").add_child(mi, true)


## Задание «неправильная тень»: у каждого из пяти деревьев есть две тени, видна одна.
func _row() -> void:
	for i in 5:
		tree("Row", Vector3(8 + i * 8, 0, 5), 1.0, 0)
		var t: Node3D = _g("Row").get_child(i)
		_shadow(t, "wrong_shadow", t.position, 1.0, true)
		t.get_node("wrong_shadow").visible = false


## Тесное место: лабиринт из тех же материалов, что и поле, но натянутых слишком сильно.
func _narrow() -> void:
	const GW := 45
	const GH := 43
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var open := {}
	var stack := [Vector2i(1, 1)]
	open[stack[0]] = true
	while stack.size() > 0:
		var c: Vector2i = stack[-1]
		var ways := []
		for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			var n: Vector2i = c + d
			if n.x > 0 and n.y > 0 and n.x < GW - 1 and n.y < GH - 1 and not open.has(n):
				ways.append(d)
		if ways.is_empty():
			stack.pop_back()
			continue
		var w: Vector2i = ways[rng.randi() % ways.size()]
		open[c + w / 2] = true
		open[c + w] = true
		stack.append(c + w)
	for k in 215:                                   # пара петель, чтобы не было только тупиков
		var x := 1 + rng.randi() % (GW - 2)
		var y := 1 + rng.randi() % (GH - 2)
		if (x + y) % 2 == 1:
			open[Vector2i(x, y)] = true
	# самая далёкая точка от старта - выход
	var dist := {Vector2i(1, 1): 0}
	var queue := [Vector2i(1, 1)]
	var last := Vector2i(1, 1)
	while queue.size() > 0:
		last = queue.pop_front()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if open.has(last + d) and not dist.has(last + d):
				dist[last + d] = dist[last] + 1
				queue.append(last + d)
	print("narrow: path ", dist[last], " exit ", last)
	# ровно три текстуры: пол, потолок, стены. Всё одной высоты и слегка растянуто
	const H := 2.4
	var parts := [SurfaceTool.new(), SurfaceTool.new(), SurfaceTool.new()]
	for st in parts:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := CELL / 2.0
	for c in open:
		var o := NARROW + Vector3(c.x * CELL, 0, c.y * CELL)
		_quad(parts[0], o, Vector3(hw, 0, 0), Vector3(0, 0, hw), Vector3.UP)
		_quad(parts[1], o + Vector3.UP * H, Vector3(hw, 0, 0), Vector3(0, 0, hw), Vector3.DOWN)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not open.has(c + d):
				var out_ := Vector3(d.x, 0, d.y)
				for k in 2:
					_quad(parts[2], o + out_ * hw + Vector3.UP * H * (0.25 + 0.5 * k), out_.cross(Vector3.UP) * hw, Vector3.UP * H / 4, -out_)
	var looks := [_tight("concrete_tiles", 1.8, Vector2(1, 1.7), Color.WHITE), _tight("rust", 1.6, Vector2(1.8, 1), Color.WHITE), _tight("dirty_wall", 1.6, Vector2(1, 1.8), Color.WHITE)]
	for k in 3:
		looks[k].set_shader_parameter("grade", Vector2(1.9, 1.9))      # контраст и насыщенность
		_land("Narrow", parts[k].commit(), looks[k])
	# невидимые тела: пол, потолок и стены полосами
	var mid := NARROW + Vector3((GW - 1) * CELL / 2, 0, (GH - 1) * CELL / 2)
	_block("Narrow", mid + Vector3(0, -0.5, 0), Vector3(GW * CELL, 1, GH * CELL))
	_block("Narrow", mid + Vector3(0, H + 0.5, 0), Vector3(GW * CELL, 1, GH * CELL))
	for y in GH:
		var x := 0
		while x < GW:
			var x0 := x
			while x < GW and not open.has(Vector2i(x, y)):
				x += 1
			if x > x0:
				_block("Narrow", NARROW + Vector3((x0 + x - 1) * CELL / 2.0, H / 2, y * CELL), Vector3((x - x0) * CELL, H + 0.6, CELL))
			x += 1
	# в самой далёкой клетке стоит зажигалка (её ставит main.gd)
	var out := Marker3D.new()
	out.name = "NarrowExit"
	out.position = NARROW + Vector3(last.x * CELL, 0, last.y * CELL)
	root.add_child(out)
	var sp := Marker3D.new()
	sp.name = "NarrowSpawn"
	sp.position = NARROW + Vector3(CELL, 0.05, CELL)
	sp.rotation.y = -PI / 2 if open.has(Vector2i(2, 1)) else PI
	root.add_child(sp)
	_wraith_data = {"cells": open.keys(), "start": Vector2i(1, 1), "exit": last, "size": Vector2i(GW, GH)}


## FREEDOM: голый пол с надписями в полной темноте. Ни стен, ни потолка, только невидимые границы.
func _freedom() -> void:
	const W := 20.0
	const Z0 := 40.0
	const Z1 := -312.0
	var home := Node3D.new()
	home.name = "Freedom"
	home.position = FREEDOM
	root.add_child(home)
	groups["Freedom"] = home
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(st, Vector3(0, 0, (Z0 + Z1) / 2), Vector3(W + 25, 0, 0), Vector3(0, 0, (Z0 - Z1) / 2 + 25), Vector3.UP)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/freedom.gdshader")
	m.set_shader_parameter("tex", load("res://assets/textures/freedom_rocks.jpg"))
	m.set_shader_parameter("signs", load("res://assets/textures/freedom_weird1.jpg"))
	_land("Freedom", st.commit(), m)
	var mid := (Z0 + Z1) / 2
	var len_ := Z0 - Z1
	_block("Freedom", Vector3(0, -0.5, mid), Vector3(W * 2 + 2, 1, len_ + 2))
	for s in [-1.0, 1.0]:
		_block("Freedom", Vector3((W + 0.5) * s, 6, mid), Vector3(1, 12, len_ + 2))
		_block("Freedom", Vector3(0, 6, mid + (len_ / 2 + 0.5) * s), Vector3(W * 2 + 2, 12, 1))
	_marker("FreedomSpawn", FREEDOM + Vector3(0, 0.05, -6), 0.0)
	_marker("FreedomExit", FREEDOM + Vector3(0, 0, -302), 0.0)


func _marker(name_: String, at: Vector3, yaw: float) -> void:
	var mk := Marker3D.new()
	mk.name = name_
	mk.position = at
	mk.rotation.y = yaw
	root.add_child(mk)


# ---------- home ----------
const HH := 2.7                # высота комнат
const CELLAR := -2.7           # где пол подвала
# стены: ось, координата, от, до, проёмы [середина, половина ширины, низ, верх]
const WALLS := [
	["z", 10.0, 0.0, 12.0, [[6.0, 0.6, 0.0, 2.05], [2.2, 0.75, 0.75, 1.9]]],
	["z", 0.0, 0.0, 12.0, [[2.3, 0.6, 0.8, 1.8]]],
	["x", 0.0, 0.0, 10.0, [[7.3, 0.9, 0.7, 1.95]]],
	["x", 12.0, 0.0, 10.0, [[7.2, 0.7, 0.95, 1.9], [1.0, 0.92, -2.7, -0.4]]],
	["x", 4.5, 0.0, 10.0, [[7.0, 0.5, 0.0, 2.0], [2.2, 0.45, 0.0, 1.95]]],
	["x", 7.5, 0.0, 10.0, [[7.6, 0.55, 0.0, 2.05], [3.2, 0.42, 0.0, 1.9], [1.0, 0.45, 0.0, 1.95]]],
	["z", 4.5, 0.0, 4.5, []],
	["z", 4.5, 7.5, 12.0, []],
	["z", 2.0, 7.5, 12.0, []],
]


## Дом кривой: стены и потолок гуляют, потолок провис.
func _warp(v: Vector3) -> Vector3:
	var o := v
	if v.y > 0.4:
		var k := clampf(v.y / HH, 0.0, 1.0)
		o.x += sin(v.z * 1.9 + v.y * 2.3) * 0.055 * k
		o.z += sin(v.x * 1.7 + v.y * 1.9 + 1.0) * 0.055 * k
	if v.y > HH - 0.1:
		o.y -= 0.16 * absf(sin(v.x * 0.72) * sin(v.z * 0.63)) + 0.05 * sin(v.x * 2.1 + v.z * 1.3)
	return o


## Лист от угла a со сторонами u и v лицом к n, мелко нарезанный: свет считается по вершинам.
func _sheet(st: SurfaceTool, a: Vector3, u: Vector3, v: Vector3, n: Vector3) -> void:
	if u.length() < 0.001 or v.length() < 0.001:
		return
	if u.cross(v).dot(n) > 0.0:
		a += u
		u = -u
	var nu := maxi(1, ceili(u.length() / 0.45))
	var nv := maxi(1, ceili(v.length() / 0.45))
	for i in nu:
		for j in nv:
			var h := []
			for c in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
				h.append(_warp(a + u * c.x / nu + v * c.y / nv))
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(n)
				st.add_vertex(h[k])


## Делит отрезок стены на прямоугольники вокруг проёмов: [от, до, низ, верх].
func _cuts(from: float, to: float, y0: float, y1: float, holes: Array) -> Array:
	var out := []
	var at := from
	holes = holes.duplicate()
	holes.sort_custom(func(a, b): return a[0] < b[0])
	for h in holes:
		if h[0] < from or h[0] > to or h[2] >= y1 or h[3] <= y0:
			continue
		out.append([at, h[0] - h[1], y0, y1])
		if h[2] > y0:
			out.append([h[0] - h[1], h[0] + h[1], y0, h[2]])
		if h[3] < y1:
			out.append([h[0] - h[1], h[0] + h[1], h[3], y1])
		at = h[0] + h[1]
	out.append([at, to, y0, y1])
	return out


func _skin(tex: String, tile: float, stretch: Vector2, tint: Color, grade := Vector2(1.35, 1.2)) -> ShaderMaterial:
	var m := _tight(tex, tile, stretch, tint)
	m.set_shader_parameter("grade", grade)
	return m


func _room(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, wall_: ShaderMaterial, floor_: ShaderMaterial, top: ShaderMaterial, hole := Rect2()) -> void:
	const T := 0.07
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [["x", x0, 1.0], ["x", x1, -1.0], ["z", z0, 1.0], ["z", z1, -1.0]]:
		var ax: bool = side[0] == "x"
		var holes := []
		for w in WALLS:
			if w[0] == side[0] and is_equal_approx(w[1], side[1]):
				holes += w[4]
		var c: float = side[1] + T * side[2]
		var n := Vector3(side[2], 0, 0) if ax else Vector3(0, 0, side[2])
		for q in _cuts(z0 if ax else x0, z1 if ax else x1, y0, y1, holes):
			var a := Vector3(c, q[2], q[0]) if ax else Vector3(q[0], q[2], c)
			_sheet(st, a, (Vector3(0, 0, 1) if ax else Vector3(1, 0, 0)) * (q[1] - q[0]), Vector3(0, q[3] - q[2], 0), n)
	_land("Home", st.commit(), wall_)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if hole.has_area():
		_sheet(st, Vector3(x0, y0, z0), Vector3(hole.position.x - x0, 0, 0), Vector3(0, 0, z1 - z0), Vector3.UP)
	else:
		_sheet(st, Vector3(x0, y0, z0), Vector3(x1 - x0, 0, 0), Vector3(0, 0, z1 - z0), Vector3.UP)
	_land("Home", st.commit(), floor_)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_sheet(st, Vector3(x0, y1, z0), Vector3(x1 - x0, 0, 0), Vector3(0, 0, z1 - z0), Vector3.DOWN)
	_land("Home", st.commit(), top)


func _thing(pos: Vector3, size: Vector3, tex: String, tile: float, tint := Color.WHITE, rot := Vector3.ZERO) -> void:
	box("Home", pos, size, tex, tile, tint, rot)


func _lamp(at: Vector3, col: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.name = "lamp"
	l.position = at
	l.light_color = col
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 0.9
	_g("Home").add_child(l, true)
	# голая лампочка на проводе
	for q in [[Vector3(0, 0.17, 0), Vector3(0.012, 0.36, 0.012), Color(0.02, 0.02, 0.02)], [Vector3(0, -0.04, 0), Vector3(0.07, 0.1, 0.07), col.lightened(0.5)]]:
		var mi := MeshInstance3D.new()
		mi.name = "bulb"
		var b := BoxMesh.new()
		b.size = q[1]
		mi.mesh = b
		mi.position = at + q[0]
		mi.material_override = _plain(q[2])
		_g("Home").add_child(mi, true)


## home: уродливый дом. За дверью и за окнами только бетон. В подвале нет пола.
func _home() -> void:
	var h := Node3D.new()
	h.name = "Home"
	h.position = HOME
	root.add_child(h)
	groups["Home"] = h
	# ---- тела стен
	for w in WALLS:
		var low := CELLAR if w[1] == 12.0 and w[0] == "x" else 0.0
		for q in _cuts(w[2], w[3], low, HH, w[4]):
			if q[1] - q[0] < 0.01:
				continue
			var a: float = (q[0] + q[1]) / 2
			var y: float = (q[2] + q[3]) / 2
			_block("Home", Vector3(w[1], y, a) if w[0] == "x" else Vector3(a, y, w[1]), Vector3(0.14, q[3] - q[2], q[1] - q[0]) if w[0] == "x" else Vector3(q[1] - q[0], q[3] - q[2], 0.14))
		# косяки: закрывают толщину стены
		for o in w[4]:
			if o[2] < -1.0:
				continue
			for e in [-1.0, 1.0]:
				_frame_box(w, o[0] + (o[1] + 0.03) * e, (o[2] + o[3]) / 2, 0.08, o[3] - o[2] + 0.12)
			_frame_box(w, o[0], o[3] + 0.03, o[1] * 2 + 0.2, 0.08)
			if o[2] > 0.1:
				_frame_box(w, o[0], o[2] - 0.03, o[1] * 2 + 0.24, 0.07)
				_frame_box(w, o[0], (o[2] + o[3]) / 2, 0.045, o[3] - o[2])      # переплёт
				_frame_box(w, o[0], (o[2] + o[3]) / 2 + 0.12, o[1] * 2, 0.045)
	# ---- бетон снаружи: сразу за дверью и окнами
	for c in [[Vector3(6, 1.2, 10.75), Vector3(16, 4, 0.5)], [Vector3(6, 1.2, -0.65), Vector3(16, 4, 0.5)], [Vector3(-0.65, 1.2, 5), Vector3(0.5, 4, 12)], [Vector3(12.65, 1.75, 6.4), Vector3(0.5, 3, 8.6)]]:
		_thing(c[0], c[1], "concrete", 2.6, Color(0.75, 0.75, 0.7))
	_thing(Vector3(6, -0.06, 10.3), Vector3(1.6, 0.12, 0.6), "dirt", 1.0)
	# ---- пол и потолок телами, над лестницей дыра
	_block("Home", Vector3(3.75, -0.5, 5), Vector3(7.8, 1, 10.4))
	_block("Home", Vector3(9.83, -0.5, 6.05), Vector3(4.4, 1, 8.1))
	_block("Home", Vector3(6, HH + 0.4, 5), Vector3(13, 1, 11))
	# ---- комнаты
	var old := _skin("dirty_wall", 3.4, Vector2(1, 1.5), Color(1.0, 0.92, 0.55))
	_room(4.5, 7.5, 0, 10, 0, HH, old, _skin("wood1", 1.7, Vector2(1, 2.4), Color(0.6, 0.42, 0.25)), _skin("rust", 3.0, Vector2(2, 1), Color(0.75, 0.65, 0.5)))
	_room(0, 4.5, 4.5, 10, 0, HH, _skin("fabric", 1.3, Vector2(0.6, 3), Color(0.62, 0.62, 0.2)), _skin("fabric", 1.1, Vector2(2, 1), Color(0.5, 0.16, 0.12)), _skin("dirty_wall", 2.6, Vector2.ONE, Color(0.9, 0.85, 0.65)))
	_room(7.5, 12, 4.5, 10, 0, HH, _skin("checkered", 1.5, Vector2(1, 1.7), Color(0.75, 0.85, 0.55)), _skin("checkered", 2.2, Vector2(1.6, 1), Color(0.8, 0.45, 0.3)), _skin("rust", 2.0, Vector2.ONE, Color(0.9, 0.8, 0.6)))
	_room(0, 4.5, 0, 4.5, 0, HH, _skin("apartament", 1.9, Vector2(1.5, 1), Color(0.95, 0.6, 0.62)), _skin("wood3", 1.8, Vector2(1, 2), Color(0.7, 0.55, 0.42)), _skin("fabric", 1.6, Vector2(1, 2), Color(0.55, 0.42, 0.45)))
	_room(7.5, 12, 2, 4.5, 0, HH, _skin("concrete_tiles", 0.7, Vector2(1, 1.4), Color(0.5, 0.95, 0.72)), _skin("pavement", 1.4, Vector2.ONE, Color(0.65, 0.75, 0.6)), _skin("dirty_concrete", 2.4, Vector2.ONE, Color(1.2, 1.4, 1.1)))
	# лестница вниз и подвал
	_room(7.5, 12, 0, 2, 0, HH, _skin("bricks", 1.6, Vector2(1.6, 1), Color(0.75, 0.6, 0.5)), _skin("concrete", 1.5, Vector2.ONE, Color(0.6, 0.6, 0.55)), _skin("dirty_concrete", 2.0, Vector2.ONE, Color(1, 1, 0.9)), Rect2(7.85, 0, 4, 2))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [[0.07, 1.0], [1.93, -1.0]]:
		_sheet(st, Vector3(7.5, CELLAR, s[0]), Vector3(4.6, 0, 0), Vector3(0, -CELLAR, 0), Vector3(0, 0, s[1]))
	_land("Home", st.commit(), _skin("bricks", 1.6, Vector2(1.6, 1), Color(0.6, 0.48, 0.4)))
	_block("Home", Vector3(9.75, CELLAR / 2, -0.06), Vector3(4.5, -CELLAR, 0.14))
	_block("Home", Vector3(9.75, CELLAR / 2, 2.06), Vector3(4.5, -CELLAR, 0.14))
	for i in 13:
		var sx := 7.85 + i * 0.32
		var top := -(i + 1) * 0.2
		var mi := MeshInstance3D.new()
		mi.name = "step"
		var bm := BoxMesh.new()
		bm.size = Vector3(0.34, 0.24, 1.9)
		mi.mesh = bm
		mi.position = Vector3(sx + 0.16, top + 0.06, 1.0)
		mi.rotation_degrees = Vector3(randf_range(-2, 2), randf_range(-3, 3), randf_range(-2, 2))
		mi.material_override = mat("wood2", 1.2, Color(2.4, 2.0, 1.6))
		h.add_child(mi, true)
	var ramp := StaticBody3D.new()
	ramp.name = "ramp"
	ramp.set_meta("surf", "wood")
	var a := Vector3(7.85, 0, 1)
	var b := Vector3(12.1, CELLAR, 1)
	var rs := CollisionShape3D.new()
	rs.name = "shape"
	var rb := BoxShape3D.new()
	rb.size = Vector3(a.distance_to(b), 0.3, 1.95)
	rs.shape = rb
	ramp.add_child(rs)
	ramp.rotation.z = atan2(b.y - a.y, b.x - a.x)
	ramp.position = (a + b) / 2 - ramp.basis.y * 0.15
	h.add_child(ramp)
	# подвал: пол нарисован, но его нет
	_room(12, 16.5, -1.5, 3.5, CELLAR, -0.4, _skin("dirty_concrete", 2.2, Vector2(1, 1.5), Color(1.5, 1.4, 1.2)), _skin("dirt", 1.5, Vector2.ONE, Color(0.8, 0.7, 0.6)), _skin("metal2", 1.8, Vector2.ONE, Color(1.6, 1.4, 1.2)))
	for q in [[Vector3(12.0, -4.5, -0.75), Vector3(0.14, 8.2, 1.7)], [Vector3(12.0, -4.5, 2.75), Vector3(0.14, 8.2, 1.7)], [Vector3(16.5, -4.5, 1), Vector3(0.14, 8.2, 5.2)], [Vector3(14.2, -4.5, -1.5), Vector3(4.6, 8.2, 0.14)], [Vector3(14.2, -4.5, 3.5), Vector3(4.6, 8.2, 0.14)], [Vector3(14.3, 0.1, 1), Vector3(4.8, 1, 5.2)]]:
		_block("Home", q[0], q[1])
	_furnish()
	# ---- свет: больной, жёлто-зелёный
	_lamp(Vector3(6, 2.05, 7.6), Color(1.0, 0.86, 0.45), 1.5, 5.5)
	_lamp(Vector3(6.1, 2.1, 2.0), Color(0.95, 0.8, 0.4), 1.0, 4.5)
	_lamp(Vector3(2.1, 2.0, 7.2), Color(0.9, 1.0, 0.45), 1.5, 5.0)
	_lamp(Vector3(9.9, 2.0, 7.2), Color(0.75, 1.0, 0.7), 1.5, 5.0)
	_lamp(Vector3(2.2, 2.0, 2.1), Color(1.0, 0.5, 0.4), 1.2, 4.6)
	_lamp(Vector3(9.8, 2.1, 3.3), Color(0.6, 1.0, 0.8), 1.2, 3.6)
	_lamp(Vector3(14.6, -0.95, 1), Color(1.0, 0.55, 0.25), 0.8, 4.2)
	_marker("HomeSpawn", HOME + Vector3(6, 0.05, 8.9), 0.0)


func _frame_box(w: Array, at: float, y: float, wide: float, tall: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "frame"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.3, tall, wide) if w[0] == "x" else Vector3(wide, tall, 0.3)
	mi.mesh = bm
	mi.position = Vector3(w[1], y, at) if w[0] == "x" else Vector3(at, y, w[1])
	mi.rotation_degrees = Vector3(sin(at * 7.0 + y) * 1.6, 0, cos(at * 5.0 + y) * 1.6)
	mi.material_override = mat("wood3", 1.0, Color(0.42, 0.3, 0.2))
	_g("Home").add_child(mi, true)


## Мебель: просевшая, кривая, не на своих местах.
func _furnish() -> void:
	var wood := Color(0.55, 0.38, 0.24)
	# гостиная: диван лицом в стену, стол на трёх ногах, шкаф завалился, телевизор на полу
	var sofa := Color(0.45, 0.36, 0.14)
	_thing(Vector3(1.6, 0.2, 5.55), Vector3(2.1, 0.36, 0.85), "fabric", 0.7, sofa, Vector3(0, 6, -3))
	_thing(Vector3(1.55, 0.55, 5.98), Vector3(2.1, 0.75, 0.22), "fabric", 0.7, sofa, Vector3(9, 6, -3))
	_thing(Vector3(0.5, 0.42, 5.6), Vector3(0.24, 0.5, 0.85), "fabric", 0.7, sofa, Vector3(0, 6, 7))
	_thing(Vector3(2.3, 0.44, 8.1), Vector3(1.3, 0.06, 0.8), "wood1", 1.0, wood, Vector3(5, 24, 7))
	for l in [Vector3(1.85, 0.22, 7.65), Vector3(2.85, 0.2, 8.05), Vector3(1.75, 0.22, 8.3)]:
		_thing(l, Vector3(0.07, 0.42, 0.07), "wood1", 1.0, wood, Vector3(4, 0, -5))
	_thing(Vector3(3.85, 0.95, 9.2), Vector3(0.95, 1.9, 0.5), "wood3", 1.1, Color(0.45, 0.28, 0.2), Vector3(0, -12, 11))
	_thing(Vector3(0.6, 0.27, 9.3), Vector3(0.7, 0.52, 0.5), "metal", 0.9, Color(0.35, 0.33, 0.3), Vector3(0, 140, 4))
	_picture(Vector3(0.7, 1.55, 4.59), Vector2(0.9, 0.62), 0.0, 5.0)
	# кухня: шкафы, ржавая плита, холодильник поперёк, стол со стульями на столе
	for i in 4:
		_thing(Vector3(8.2 + i * 0.86, 0.42 - 0.02 * i, 9.55), Vector3(0.82, 0.84, 0.6), "wood3" if i != 2 else "rust", 0.9, Color(0.5, 0.52, 0.34) if i != 2 else Color(0.8, 0.7, 0.6), Vector3(0, 0, [0, 1.5, 0, -3][i]))
	_thing(Vector3(9.5, 0.88, 9.52), Vector3(3.6, 0.07, 0.68), "metal", 1.4, Color(0.6, 0.62, 0.55), Vector3(0, 0, -1.2))
	for i in 3:
		_thing(Vector3(8.3 + i * 1.0, 1.75 + 0.06 * i, 9.72), Vector3(0.9, 0.62, 0.34), "wood3", 0.9, Color(0.5, 0.52, 0.34), Vector3(0, 0, [2, -4, 9][i]))
	_thing(Vector3(11.35, 0.85, 5.5), Vector3(0.8, 1.7, 0.75), "metal", 1.8, Color(0.75, 0.72, 0.55), Vector3(0, 28, -4))
	_thing(Vector3(9.4, 0.62, 6.2), Vector3(1.2, 0.06, 0.8), "wood1", 1.0, Color(0.6, 0.5, 0.35), Vector3(0, -14, 2))
	for l in [[-0.5, -0.3], [0.5, -0.3], [-0.5, 0.3], [0.5, 0.3]]:
		_thing(Vector3(9.4 + l[0], 0.3, 6.2 + l[1]), Vector3(0.06, 0.62, 0.06), "wood1", 1.0, Color(0.6, 0.5, 0.35))
	_chair(Vector3(9.35, 0.66, 6.15), Vector3(0, 30, 0))
	_chair(Vector3(10.4, 0.2, 7.6), Vector3(88, 40, 0))
	_chair(Vector3(8.2, 0.0, 5.2), Vector3(0, 200, 5))
	# спальня: кровать стоит посреди, матрас сполз, шкаф закрывает окно наполовину
	_thing(Vector3(2.2, 0.17, 2.7), Vector3(1.5, 0.2, 2.2), "wood2", 1.0, Color(2.2, 1.7, 1.4), Vector3(0, 14, 2))
	_thing(Vector3(2.4, 0.38, 2.75), Vector3(1.45, 0.24, 2.1), "fabric", 0.8, Color(0.62, 0.56, 0.38), Vector3(3, 21, -5))
	_thing(Vector3(2.75, 0.56, 1.95), Vector3(0.75, 0.16, 0.42), "fabric", 0.5, Color(0.42, 0.36, 0.22), Vector3(4, 30, 6))
	_thing(Vector3(1.2, 1.0, 0.5), Vector3(1.0, 2.0, 0.55), "wood1", 0.9, Color(0.42, 0.3, 0.24), Vector3(0, 5, -4))
	_thing(Vector3(4.0, 0.3, 4.0), Vector3(0.5, 0.55, 0.45), "wooden_crate", 0.6, Color(0.8, 0.7, 0.6), Vector3(0, 20, 0))
	_picture(Vector3(0.09, 1.5, 3.1), Vector2(1.3, 0.9), PI / 2, -7.0)
	# ванная: ванна с чем-то тёмным, унитаз посреди, раковина криво
	var tub := Color(0.75, 0.78, 0.62)
	for q in [[Vector3(11.0, 0.12, 3.95), Vector3(1.7, 0.1, 0.75)], [Vector3(11.0, 0.32, 3.6), Vector3(1.7, 0.45, 0.07)], [Vector3(11.0, 0.32, 4.3), Vector3(1.7, 0.45, 0.07)], [Vector3(10.17, 0.32, 3.95), Vector3(0.07, 0.45, 0.75)], [Vector3(11.83, 0.32, 3.95), Vector3(0.07, 0.45, 0.75)]]:
		_thing(q[0], q[1], "dirty_wall", 0.9, tub)
	_thing(Vector3(11.0, 0.3, 3.95), Vector3(1.6, 0.05, 0.66), "red", 0.6, Color(1.6, 1.0, 0.7))
	_thing(Vector3(9.5, 0.2, 2.95), Vector3(0.36, 0.4, 0.46), "dirty_wall", 0.8, tub, Vector3(0, 24, 5))
	_thing(Vector3(9.42, 0.5, 2.7), Vector3(0.42, 0.42, 0.18), "dirty_wall", 0.8, tub, Vector3(-6, 24, 5))
	_thing(Vector3(8.2, 0.78, 2.3), Vector3(0.55, 0.16, 0.42), "dirty_wall", 0.8, tub, Vector3(0, 0, 10))
	_thing(Vector3(8.2, 0.36, 2.25), Vector3(0.12, 0.72, 0.12), "rust", 0.8, Color.WHITE)
	# прихожая: хлам и доска поперёк двери
	_thing(Vector3(5.0, 0.35, 9.3), Vector3(0.62, 0.7, 0.62), "wooden_crate", 0.7, Color(0.8, 0.7, 0.55), Vector3(0, 15, 0))
	_thing(Vector3(5.0, 0.92, 9.3), Vector3(0.45, 0.42, 0.45), "wooden_crate", 0.5, Color(0.7, 0.6, 0.5), Vector3(0, 40, 6))
	_thing(Vector3(6.0, 1.25, 9.86), Vector3(1.7, 0.2, 0.05), "wood1", 1.0, wood, Vector3(0, 0, 17))
	_thing(Vector3(7.2, 0.5, 5.4), Vector3(0.4, 1.0, 0.9), "wood3", 0.9, Color(0.4, 0.3, 0.2), Vector3(0, 4, -3))
	_picture(Vector3(4.59, 1.5, 4.4), Vector2(0.62, 0.85), PI / 2, 9.0, "weird2")
	# подвал: полки у стены
	_thing(Vector3(16.1, CELLAR + 0.9, 0.2), Vector3(0.45, 0.06, 2.0), "wood2", 1.0, Color(2.2, 1.8, 1.4), Vector3(4, 0, 0))
	_thing(Vector3(16.1, CELLAR + 1.5, 0.3), Vector3(0.45, 0.06, 2.0), "wood2", 1.0, Color(2.2, 1.8, 1.4), Vector3(-7, 0, 0))


func _chair(at: Vector3, rot: Vector3) -> void:
	var c := Transform3D(Basis.from_euler(rot * PI / 180.0), at)
	for q in [[Vector3(0, 0.42, 0), Vector3(0.42, 0.05, 0.42)], [Vector3(0, 0.72, 0.19), Vector3(0.42, 0.5, 0.05)], [Vector3(-0.18, 0.2, -0.18), Vector3(0.05, 0.42, 0.05)], [Vector3(0.18, 0.2, -0.18), Vector3(0.05, 0.42, 0.05)], [Vector3(-0.18, 0.2, 0.18), Vector3(0.05, 0.42, 0.05)], [Vector3(0.18, 0.2, 0.18), Vector3(0.05, 0.42, 0.05)]]:
		_thing(c * q[0], q[1], "wood3", 0.8, Color(0.45, 0.3, 0.2), rot)


## Картина висит криво. На портретах та же фигура, что и на экране смерти.
func _picture(at: Vector3, size: Vector2, yaw: float, tilt: float, tex := "res://assets/ui/death_screen.png") -> void:
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.name = "picture"
		var q := QuadMesh.new()
		q.size = size + Vector2(0.12, 0.12) * (1 - k)
		mi.mesh = q
		mi.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, deg_to_rad(tilt))
		mi.position = at + mi.basis.z * (0.07 + 0.012 * k)
		if k == 0:
			mi.material_override = mat("wood3", 0.8, Color(0.3, 0.2, 0.12))
		else:
			var m := StandardMaterial3D.new()
			m.albedo_texture = load(tex if tex.begins_with("res://") else "res://assets/textures/%s.jpg" % tex)
			m.albedo_color = Color(0.75, 0.7, 0.5)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			m.roughness = 1.0
			mi.material_override = m
		_g("Home").add_child(mi, true)


func _tight(tex: String, tile: float, stretch: Vector2, tint: Color) -> ShaderMaterial:
	var m: ShaderMaterial = mat(tex, tile, tint).duplicate()
	m.set_shader_parameter("stretch", stretch)
	m.set_shader_parameter("pixels", 64.0)
	return m


func _block(group: String, pos: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.name = "block"
	b.position = pos
	b.set_meta("surf", "default")
	var cs := CollisionShape3D.new()
	cs.name = "shape"
	var q := BoxShape3D.new()
	q.size = size
	cs.shape = q
	b.add_child(cs)
	_g(group).add_child(b, true)


## Четырёхугольник лицом к n, поделённый на 4 части, чтобы свет по вершинам ложился плавнее.
func _quad(st: SurfaceTool, c: Vector3, u: Vector3, v: Vector3, n: Vector3) -> void:
	if u.cross(v).dot(n) > 0.0:
		u = -u
	for i in 2:
		for j in 2:
			var o := c + u * (i - 0.5) + v * (j - 0.5)
			var h := [o - u / 2 - v / 2, o + u / 2 - v / 2, o + u / 2 + v / 2, o - u / 2 + v / 2]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(n)
				st.add_vertex(h[k])


## Место для задания Remember This Place: несколько мелочей, которые легко запомнить.
func _memory() -> void:
	var c := Vector3(-14, 0, 57)
	var n := _g("Memory")
	n.position = c
	tree("Memory", Vector3(0.4, 0, -1.2), 0.17, 10)
	tree("Memory", Vector3(-1.6, 0, 0.2), 0.11, 50)
	var bush := MeshInstance3D.new()
	bush.name = "bush"
	bush.mesh = GrassField.cross_mesh(Vector2(1.7, 1.3))
	bush.material_override = _sprite_mat("grass", 0.0, Color(0.75, 0.9, 0.55))
	bush.position = Vector3(1.7, 0, 0.6)
	n.add_child(bush, true)
	for p in [Vector3(-0.5, 0, 1.3), Vector3(0.9, 0, 1.6)]:
		var t := MeshInstance3D.new()
		t.name = "tuft"
		t.mesh = GrassField.cross_mesh(Vector2(0.95, 0.8))
		t.material_override = _sprite_mat("grass")
		t.position = p
		n.add_child(t, true)


## Группа за границей карты: до неё не дойти, поэтому каждый игрок может видеть своё число деревьев.
func _far_group() -> void:
	for i in 7:
		var mi := MeshInstance3D.new()
		mi.name = "far"
		mi.mesh = _tree_mesh
		mi.material_override = _sprite_mat("tree")
		mi.position = Terrain.on(Vector3(-82.0 - (i % 2) * 1.5, 0, -8 + i * 4.6), -0.1)
		_g("FarGroup").add_child(mi, true)


func _bake_zone(aabb: AABB) -> void:
	_bake()
	var r: NavigationRegion3D = root.get_node("MonsterNav")
	r.navigation_mesh.filter_baking_aabb = aabb
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(r.navigation_mesh, src, root)
	NavigationServer3D.bake_from_source_geometry_data(r.navigation_mesh, src)
	print("flat nav polys: ", r.navigation_mesh.get_polygon_count())
