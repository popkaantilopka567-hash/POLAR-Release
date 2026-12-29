extends Node
## Собирает scenes/test_polygon.tscn. Запуск: открыть tools/build_test_polygon.tscn и нажать F6.
## ВНИМАНИЕ: перезаписывает test_polygon.tscn. Если правишь карту руками в редакторе, не запускай.

const SHADER := preload("res://shaders/world.gdshader")
const SURF := {"grass": "grass", "grass2": "grass", "dirt": "grass", "sand": "grass", "fabric": "grass",
	"wood1": "wood", "wood2": "wood", "wood3": "wood", "wooden_crate": "wood", "ice": "ice"}
var root: Node3D
var mats := {}
var groups := {}


func _ready() -> void:
	root = Node3D.new()
	root.name = "World"
	add_child(root)
	_environment()
	_yard()
	_climb()
	_machine(Vector3(-12, 0.1, 5))
	_tunnel()
	_hall()
	var spawn := Marker3D.new()
	spawn.name = "Spawn"
	spawn.position = Vector3(0, 0.1, 17)
	root.add_child(spawn)
	var mon := Node3D.new()
	mon.name = "Overseer"
	_bake()
	root.add_child(mon)
	# скрипты вешаем вне дерева, чтобы их _ready не попал в сцену
	remove_child(root)
	mon.set_script(load("res://scripts/overseer.gd"))
	root.get_node("ColorMachine").set_script(load("res://scripts/color_machine.gd"))
	_own(root)
	var ps := PackedScene.new()
	print("pack ", ps.pack(root), " save ", ResourceSaver.save(ps, "res://scenes/test_polygon.tscn"))
	get_tree().quit()


func _own(n: Node) -> void:
	for c in n.get_children():
		c.owner = root
		_own(c)


func _g(name_: String) -> Node3D:
	if not groups.has(name_):
		var n := Node3D.new()
		n.name = name_
		root.add_child(n)
		groups[name_] = n
	return groups[name_]


func mat(tex: String, tile := 2.0, tint := Color.WHITE, emit := 0.0, box := false) -> ShaderMaterial:
	var key := "%s_%s_%s_%s_%s" % [tex, tile, tint.to_html(false), emit, box]
	if not mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		var path := tex if tex.begins_with("res://") else "res://assets/textures/%s.jpg" % tex
		m.set_shader_parameter("tex", load(path))
		m.set_shader_parameter("tile", tile)
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("emit", emit)
		m.set_shader_parameter("box", box)
		mats[key] = m
	return mats[key]


func box(group: String, pos: Vector3, size: Vector3, tex: String, tile := 2.0, tint := Color.WHITE, rot := Vector3.ZERO, emit := 0.0, local := false) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = tex.get_file().get_basename()
	b.position = pos
	b.rotation_degrees = rot
	b.set_meta("surf", SURF.get(tex, "default"))
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.name = "mesh"
	mi.mesh = bm
	mi.material_override = mat(tex, tile, tint, emit, local)
	b.add_child(mi)
	var bs := BoxShape3D.new()
	bs.size = size
	var cs := CollisionShape3D.new()
	cs.name = "shape"
	cs.shape = bs
	b.add_child(cs)
	_g(group).add_child(b, true)
	return b


func crate(group: String, pos: Vector3, s: float, yaw := 0.0) -> void:
	box(group, pos + Vector3(0, s / 2, 0), Vector3.ONE * s, "wooden_crate", s, Color.WHITE, Vector3(0, yaw, 0), 0.0, true)


func sign_(group: String, pos: Vector3, text: String, yaw := 0.0, size := 40, col := Color(0.95, 0.08, 0.05)) -> void:
	var l := Label3D.new()
	l.name = "sign"
	l.text = text
	l.font = load("res://materials/font_polar_bold.tres")
	l.font_size = size
	l.pixel_size = 0.006
	l.outline_size = 8
	l.modulate = col
	l.position = pos
	l.rotation_degrees.y = yaw
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_g(group).add_child(l, true)


func picture(group: String, pos: Vector3, tex: String, width: float, yaw := 0.0, bill := false, glow := true) -> Sprite3D:
	var s := Sprite3D.new()
	s.name = tex.get_basename()
	s.texture = load("res://assets/ui/" + tex)
	s.pixel_size = width / s.texture.get_width()
	s.position = pos
	s.rotation_degrees.y = yaw
	s.shaded = not glow
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	if bill:
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_g(group).add_child(s, true)
	return s


func lamp(group: String, pos: Vector3, col: Color, energy := 2.0, rng := 10.0) -> void:
	var l := OmniLight3D.new()
	l.name = "lamp"
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	_g(group).add_child(l, true)


func wall(pos: Vector3, size: Vector3) -> void:   # невидимая граница
	var b := StaticBody3D.new()
	b.name = "bound"
	b.collision_layer = 8
	b.position = pos
	var cs := CollisionShape3D.new()
	cs.name = "shape"
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	b.add_child(cs)
	_g("Bounds").add_child(b, true)


func _environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "Env"
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.5, 0.53, 0.47)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.78, 0.82, 0.8)
	e.ambient_light_energy = 0.75
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = e.background_color
	e.fog_depth_begin = 6.0
	e.fog_depth_end = 52.0
	e.fog_depth_curve = 1.0
	e.fog_sky_affect = 1.0
	we.environment = e
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.light_color = Color(1.0, 0.96, 0.82)
	sun.light_energy = 1.15
	sun.shadow_enabled = false
	root.add_child(sun)


func _yard() -> void:
	var g := "Yard"
	box(g, Vector3(0, -0.5, 0), Vector3(48, 1, 48), "grass", 5.0, Color(1.05, 1.25, 1.0))
	box(g, Vector3(0, 0.01, -3), Vector3(3.4, 0.06, 42), "pavement", 3.0)
	box(g, Vector3(-6.6, 0.012, 5), Vector3(9.8, 0.06, 2.4), "pavement", 3.0)
	# дома вокруг
	for s in [-1, 1]:
		box(g, Vector3(26 * s, 9, 0), Vector3(4, 18, 56), "apartament", 11.0)
		box(g, Vector3(13.5 * s, 9, -26), Vector3(21, 18, 4), "apartament", 11.0)
	box(g, Vector3(0, 9, 26), Vector3(56, 18, 4), "apartament", 11.0)
	box(g, Vector3(0, 11.5, -26), Vector3(6, 13, 4), "apartament", 11.0)
	wall(Vector3(0, 19, 0), Vector3(60, 1, 60))
	# деревья: ствол цепкий, крону можно использовать как площадку
	for t in [Vector3(-7, 0, 14), Vector3(7, 0, 15), Vector3(-18, 0, 13), Vector3(6, 0, -3), Vector3(-6, 0, -9), Vector3(18, 0, 17), Vector3(-19, 0, -3)]:
		var h: float = 5.0 + fmod(absf(t.x * 1.7 + t.z), 2.5)
		box(g, t + Vector3(0, h / 2, 0), Vector3(0.75, h, 0.75), "wood2", 2.0, Color(1.8, 1.7, 1.6), Vector3(0, t.x * 13, 0))
		box(g, t + Vector3(0.7, h * 0.55, 0), Vector3(1.8, 0.3, 0.35), "wood2", 2.0, Color(1.8, 1.7, 1.6), Vector3(0, t.z * 20, 8))
		box(g, t + Vector3(0, h + 0.7, 0), Vector3(3.4, 1.5, 3.2), "grass2", 2.5, Color(2, 2, 2), Vector3(0, t.z * 9, 0))
		box(g, t + Vector3(0.3, h + 2.0, -0.2), Vector3(2.0, 1.2, 2.1), "grass2", 2.5, Color(2, 2, 2), Vector3(0, t.z * 31, 0))
	# песочница и странные вещи
	box(g, Vector3(-13, 0.05, 15.5), Vector3(5, 0.12, 5), "sand", 2.5)
	for i in 4:
		var a := i * 90.0
		box(g, Vector3(-13, 0.15, 15.5) + Vector3(0, 0, 2.6).rotated(Vector3.UP, deg_to_rad(a)), Vector3(5.4, 0.35, 0.25), "wood1", 1.5, Color.WHITE, Vector3(0, a, 0))
	picture(g, Vector3(0, 13.2, -23.95), "eyes.png", 13.0)
	picture(g, Vector3(-23.95, 9, 6), "eyes.png", 5.0, 90)
	picture(g, Vector3(-13.6, 0.75, 15.2), "phone1.png", 1.3, 25)
	# одинокая дверь
	box(g, Vector3(12, 1.1, -19), Vector3(1.3, 2.2, 0.12), "wood3", 2.0, Color(0.8, 0.35, 0.3), Vector3(0, 20, 0))
	box(g, Vector3(12, 1.15, -19.12), Vector3(1.7, 2.45, 0.1), "weird1", 0.8, Color.WHITE, Vector3(0, 20, 0), 1.0)
	sign_(g, Vector3(0, 2.2, 12), "WASD  run on your hands\nSPACE  push off\nLMB / RMB  grab", 0, 44)
	box(g, Vector3(0, 2.2, 11.93), Vector3(3.9, 1.2, 0.08), "wood3", 2.0, Color(0.55, 0.5, 0.5))
	for s in [-1, 1]:
		box(g, Vector3(1.7 * s, 0.85, 11.9), Vector3(0.14, 1.7, 0.14), "wood2", 2.0, Color(1.8, 1.7, 1.6))


func _climb() -> void:
	var g := "Polygon"
	# ящики и доски
	crate(g, Vector3(10, 0, 9), 1.0, 12)
	crate(g, Vector3(11.4, 0, 8.2), 1.5, -8)
	crate(g, Vector3(13.2, 0, 7), 2.2, 5)
	crate(g, Vector3(9.4, 0, 6.4), 1.2, 30)
	for i in 5:
		box(g, Vector3(15.5 + (i % 2) * 2.4, 2.9 + i * 0.95, 4.2 - i * 2.1), Vector3(2.2, 0.22, 1.6), "wood1", 1.6)
	# кирпичная стена для захватов
	box(g, Vector3(19, 3.6, -11), Vector3(3, 7.2, 8), "bricks", 3.0)
	box(g, Vector3(17.35, 2.4, -9), Vector3(0.4, 0.25, 2.0), "wood1", 1.6)
	box(g, Vector3(17.35, 4.7, -12.5), Vector3(0.4, 0.25, 2.0), "wood1", 1.6)
	sign_(g, Vector3(17.42, 1.6, -11), "HOLD LMB, PULL THE MOUSE DOWN\nTHEN RMB HIGHER", -90, 34)
	# шахта: прыжки от стены к стене
	for s in [-1, 1]:
		box(g, Vector3(-16 + s * 1.35, 4.2, -14), Vector3(0.9, 8.4, 4.5), "concrete", 3.0)
	box(g, Vector3(-16, 4.2, -16.5), Vector3(3.6, 8.4, 0.5), "dirty_concrete", 4.0, Color(1.6, 1.6, 1.6))
	box(g, Vector3(-12.6, 8.2, -14), Vector3(4.2, 0.35, 4.5), "blue_concrete", 3.0)
	picture(g, Vector3(-12.6, 9.1, -14), "phone2.png", 1.2, 0, true)
	sign_(g, Vector3(-16, 1.7, -16.22), "SPACE\nWALL\nTO WALL", 0, 40)
	# лёд
	box(g, Vector3(8, 1.35, -17), Vector3(4, 0.4, 9), "ice", 3.0, Color.WHITE, Vector3(-20, 0, 0))
	sign_(g, Vector3(8, 0.9, -11.7), "ICE DOES NOT HOLD", 0, 34, Color(0.6, 0.8, 1))


## Компьютер: экран на столе и клавиатура, по которой стучат руками.
func _machine(at: Vector3, plain := false) -> void:
	if not plain:
		box("Yard", at + Vector3(0, -0.05, 0), Vector3(7, 0.12, 7), "checkered", 4.0)
	var m := Node3D.new()
	m.name = "ColorMachine"
	m.position = at + Vector3(-1.2, 0, 0)
	m.rotation_degrees.y = 90
	root.add_child(m)
	groups["_m"] = m
	var plastic := Color(1.9, 1.85, 1.65)
	# стол
	box("_m", Vector3(0, 0.27, -0.05), Vector3(1.7, 0.06, 1.0), "wood1", 1.0)
	for x in [-0.76, 0.76]:
		box("_m", Vector3(x, 0.12, -0.05), Vector3(0.08, 0.26, 0.9), "wood1", 1.0)
	# монитор: рамка, экран в глубине, сужение сзади, подставка
	box("_m", Vector3(0, 0.36, -0.25), Vector3(0.5, 0.14, 0.4), "concrete", 0.7, plastic)
	box("_m", Vector3(0, 0.83, -0.33), Vector3(0.94, 0.7, 0.26), "concrete", 0.7, plastic)
	box("_m", Vector3(0, 0.82, -0.52), Vector3(0.66, 0.5, 0.24), "concrete", 0.7, plastic * 0.8)
	for q in [[Vector3(0, 1.15, -0.19), Vector3(0.94, 0.06, 0.06)], [Vector3(0, 0.51, -0.19), Vector3(0.94, 0.06, 0.06)], [Vector3(-0.44, 0.83, -0.19), Vector3(0.06, 0.6, 0.06)], [Vector3(0.44, 0.83, -0.19), Vector3(0.06, 0.6, 0.06)]]:
		box("_m", q[0], q[1], "concrete", 0.7, plastic)
	var glass := MeshInstance3D.new()
	glass.name = "Glass"
	var gq := QuadMesh.new()
	gq.size = Vector2(0.84, 0.6)
	glass.mesh = gq
	glass.position = Vector3(0, 0.83, -0.195)
	glass.material_override = _plain(Color(0.0, 0.05, 0.025))
	m.add_child(glass)
	var l := Label3D.new()
	l.name = "Screen"
	l.font = load("res://materials/font_polar.tres")
	l.font_size = 40
	l.pixel_size = 0.0017
	l.outline_size = 0
	l.shaded = false
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	l.modulate = Color(0.3, 1.0, 0.45)
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	l.position = Vector3(-0.37, 1.1, -0.188)
	m.add_child(l)
	var sw := MeshInstance3D.new()
	sw.name = "Swatch"
	var sq := QuadMesh.new()
	sq.size = Vector2(0.2, 0.2)
	sw.mesh = sq
	sw.position = Vector3(0.26, 0.9, -0.188)
	sw.material_override = _plain(Color.GRAY)
	m.add_child(sw)
	# клавиатура
	var k := Node3D.new()
	k.name = "Keys"
	k.position = Vector3(0, 0.37, 0.24)
	k.rotation_degrees.x = -62
	m.add_child(k)
	groups["_k"] = k
	box("_k", Vector3(0, 0, -0.03), Vector3(1.24, 0.38, 0.05), "concrete", 0.7, plastic)
	var cap := Color(0.85, 0.84, 0.78)
	for i in 10:
		_button(k, "btn_%d" % i, Vector3(-0.54 + i * 0.12, 0.1, 0.02), Vector3(0.105, 0.13, 0.05), cap, str(i))
	var x := -0.51
	for b in [["R", "R", 0.16, Color(1, 0.25, 0.2)], ["G", "G", 0.16, Color(0.3, 0.95, 0.3)], ["B", "B", 0.16, Color(0.35, 0.5, 1)], ["MINUS", "-", 0.14, cap], ["PLUS", "+", 0.14, cap], ["RND", "RANDOM", 0.33, cap]]:
		var w: float = b[2]
		_button(k, "btn_" + b[0], Vector3(x + w / 2 - 0.08, -0.08, 0.02), Vector3(w, 0.13, 0.05), b[3], b[1])
		x += w + 0.018


func _plain(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _button(m: Node3D, n: String, pos: Vector3, size: Vector3, col: Color, text: String) -> void:
	groups["_btn"] = m
	var b := box("_btn", pos, size, "concrete", 0.6, Color(col.r * 1.7, col.g * 1.7, col.b * 1.7), Vector3.ZERO, 0.25)
	b.name = n
	b.collision_layer = 4
	var l := Label3D.new()
	l.name = "text"
	l.text = text
	l.font = load("res://materials/font_polar.tres")
	l.font_size = 48 if text.length() < 3 else 38
	l.pixel_size = 0.0016
	l.outline_size = 0
	l.modulate = Color.BLACK
	l.shaded = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	l.position.z = size.z / 2 + 0.004
	b.get_node("mesh").add_child(l)


func _tunnel() -> void:
	var g := "Tunnel"
	box(g, Vector3(0, -0.5, -34), Vector3(6, 1, 20), "concrete_tiles", 3.0)
	for s in [-1, 1]:
		box(g, Vector3(3.5 * s, 2.5, -36), Vector3(1, 6, 16), "dirty_concrete", 4.0, Color(1.5, 1.5, 1.5))
	box(g, Vector3(0, 5.25, -36), Vector3(8, 0.5, 16), "metal2", 3.0, Color(1.6, 1.6, 1.6))
	sign_(g, Vector3(0, 5.6, -23.9), "DO NOT LOOK AWAY", 0, 90)
	box(g, Vector3(2.96, 2.4, -34), Vector3(0.1, 2.2, 4.5), "weird1", 1.5, Color.WHITE, Vector3.ZERO, 1.0)
	picture(g, Vector3(-2.97, 2.3, -38), "eyes.png", 3.0, 90)
	crate(g, Vector3(-2, 0, -30), 1.1, 14)
	lamp(g, Vector3(0, 4.3, -30), Color(0.85, 0.95, 0.7), 1.6, 9)
	lamp(g, Vector3(0, 4.3, -41), Color(1, 0.15, 0.1), 2.0, 9)


func _hall() -> void:
	var g := "Hall"
	var h := 7.0
	box(g, Vector3(0, -0.5, -66), Vector3(46, 1, 44), "checkered", 5.0, Color(0.5, 0.42, 0.4))
	box(g, Vector3(0, h + 0.5, -66), Vector3(46, 1, 44), "rust", 6.0, Color(0.7, 0.6, 0.6))
	for s in [-1, 1]:
		box(g, Vector3(22.5 * s, h / 2, -66), Vector3(1, h, 44), "dirty_wall", 7.0)
		box(g, Vector3(12.75 * s, h / 2, -44), Vector3(19.5, h, 1), "dirty_wall", 7.0)
	box(g, Vector3(0, 6, -44), Vector3(6, 2, 1), "dirty_wall", 7.0)
	box(g, Vector3(0, h / 2, -88), Vector3(46, h, 1), "dirty_wall", 7.0, Color(1.0, 0.8, 0.75))
	# внутренние стены: [центр, размер]
	for w in [
		[Vector3(-14, 0, -54), Vector3(16, h, 1)], [Vector3(14, 0, -54), Vector3(16, h, 1)],
		[Vector3(0, 0, -65), Vector3(20, h, 1)],
		[Vector3(-15.5, 0, -76), Vector3(13, h, 1)], [Vector3(15.5, 0, -76), Vector3(13, h, 1)],
		[Vector3(-15, 0, -62.5), Vector3(1, h, 6)], [Vector3(15, 0, -69), Vector3(1, h, 6)]]:
		box(g, w[0] + Vector3(0, h / 2, 0), w[1], "dirty_wall", 7.0, Color(0.85, 0.8, 0.75))
	for p in [Vector3(-8, 0, -49), Vector3(8, 0, -49), Vector3(-6, 0, -71), Vector3(6, 0, -71), Vector3(-6, 0, -82), Vector3(6, 0, -82), Vector3(-18, 0, -70), Vector3(18, 0, -60)]:
		box(g, p + Vector3(0, h / 2, 0), Vector3(1.2, h, 1.2), "rocks", 3.0, Color(2.2, 2.0, 2.0))
	crate(g, Vector3(-19, 0, -48), 1.6, 20)
	crate(g, Vector3(-17, 0, -47), 1.1, 50)
	crate(g, Vector3(19, 0, -81), 1.8, 8)
	crate(g, Vector3(10, 0, -58), 1.3, 33)
	# алтарь в конце
	box(g, Vector3(0, 0.25, -86), Vector3(5, 0.5, 2.6), "red", 2.0, Color(3, 2.4, 2.4))
	box(g, Vector3(0, 1.1, -86.4), Vector3(1.6, 1.2, 1.2), "res://assets/ui/meat_banner.jpg", 1.6, Color(0.8, 0.8, 0.8))
	for x in [-14, 14]:
		picture(g, Vector3(x, 3.4, -53.45), "eyes.png", 2.4)
	lamp(g, Vector3(0, 6, -49), Color(1, 0.8, 0.5), 3.0, 14)
	lamp(g, Vector3(-16, 5.5, -58), Color(1, 0.75, 0.45), 1.8, 11)
	lamp(g, Vector3(16, 5.5, -64), Color(1, 0.2, 0.1), 2.2, 13)
	lamp(g, Vector3(0, 6, -71), Color(0.9, 0.85, 0.6), 3.0, 14)
	lamp(g, Vector3(0, 5.6, -85), Color(1, 0.45, 0.32), 4.0, 14)
	lamp(g, Vector3(-17, 5, -82), Color(0.7, 0.8, 0.5), 1.4, 9)


func _bake() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 3.0
	nm.agent_max_climb = 0.25
	nm.filter_baking_aabb = AABB(Vector3(-23, -0.6, -88.5), Vector3(46, 4, 46))
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, root)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	print("nav polys: ", nm.get_polygon_count())
	var r := NavigationRegion3D.new()
	r.name = "MonsterNav"
	r.navigation_mesh = nm
	root.add_child(r)
