class_name Wrongness
extends Node
## Неправильность: редкие изменения мира. Хост решает, что и когда, остальные повторяют.
## Всё меняется, только пока на это никто не смотрит. Уведомлений нет.

# Паузы между попытками, секунды. Попытка может ничего не дать.
@export var first_pause := Vector2(50, 110)
@export var pause := Vector2(60, 160)
@export var chance := 0.75
@export var max_active := 2
@export var hidden_dist := 10.0        # ближе к игроку ничего не меняется

## weight - как часто, time - сколько длится, rest - пауза до повтора того же события
const EVENTS := {
	"missing_tree": {"weight": 3.0, "time": Vector2(100, 260), "rest": 240.0},
	"copy": {"weight": 3.0, "time": Vector2(100, 260), "rest": 240.0},
	"wrong_grass": {"weight": 2.0, "time": Vector2(80, 200), "rest": 200.0},
	"cut_wind": {"weight": 2.0, "time": Vector2(12, 35), "rest": 180.0},
}
const SKINS := ["bricks", "checkered", "wood1", "fabric", "concrete_tiles", "sand"]
const VIEW_ANGLE := 64.0               # половина обзора по диагонали, градусы
const VIEW_DIST := 112.0               # дальше туман
const COUNT_PAUSE := Vector2(25, 80)   # Different Count

var main: Node
var trees: Array[Node] = []            # деревья, которые можно менять
var row: Array[Node] = []              # деревья с тенями
var odd := 0                           # у этого тень неправильная
var tasks: Tasks
var _state := {}                       # ключ -> [kind, data], для тех, кто зашёл позже
var _active := {}                      # kind -> сколько осталось
var _rest := {}
var _pending := {}
var _next := 0.0
var _last := ""
var _made := {}                        # kind -> созданные узлы
var _count_t := 0.0
var _far: Array[Node] = []
var _wind: AudioStreamPlayer
var _sun: DirectionalLight3D
var _env: Environment
var _sky: Node3D


func _ready() -> void:
	var w := main.world as Node3D
	trees = w.get_node("Trees").get_children() + w.get_node("Repetition").get_children()
	row = w.get_node("Row").get_children()
	_far = w.get_node("FarGroup").get_children()
	_env = w.get_node("Env").environment
	_sun = w.get_node("Sun")
	_sky = w.get_node("SkyDome")
	Net.event_received.connect(_apply)
	Net.peer_ready.connect(_greet)
	tasks = Tasks.new()
	tasks.wrong = self
	add_child(tasks)
	_next = randf_range(first_pause.x, first_pause.y)
	_recount()
	# Своих звуков ветра в игре нет. Если положить assets/sounds/wind.wav, он заработает сам.
	if ResourceLoader.exists("res://assets/sounds/wind.wav"):
		_wind = AudioStreamPlayer.new()
		_wind.stream = load("res://assets/sounds/wind.wav")
		_wind.volume_db = -16.0
		_wind.bus = "World"
		add_child(_wind)
		_wind.finished.connect(func(): _wind.play())
		_wind.play()
	if Net.is_host():
		put("shadow", "shadow", [randi() % row.size()])
	_look(main.where)


## Общая рассылка. key хранится, чтобы новый игрок увидел тот же мир.
func put(key: String, kind: String, data: Array) -> void:
	_state[key] = [kind, data]
	Net.send_event(kind, data)


func drop(key: String, kind: String) -> void:
	_state.erase(key)
	Net.send_event("end_" + kind, [])


func _greet(id: int) -> void:
	var f: Freedom = main.freedom
	if f:
		Net.send_event("freedom", [f.phase, f.round_, f.t], id)
	for k in _state:
		Net.send_event(_state[k][0], _state[k][1], id)


# ---------- кто что видит ----------
## Игроки, которые сейчас на поле.
func on_field() -> Array:
	return main.players.values().filter(func(p): return not p.stunned and absf(p.global_position.x) < 130.0)


func seen(point: Vector3, radius := 4.0) -> bool:
	for p: Player in main.players.values():
		if p.stunned:
			continue
		var to: Vector3 = point - p.eye()
		var d := to.length()
		if d < hidden_dist:
			return true
		if d < VIEW_DIST and rad_to_deg((-p.look_basis().z).angle_to(to)) < VIEW_ANGLE + rad_to_deg(atan(radius / d)):
			return true
	return false


func nearest(point: Vector3) -> float:
	var best := INF
	for p: Player in main.players.values():
		best = minf(best, p.global_position.distance_to(point))
	return best


# ---------- хост ----------
func _process(dt: float) -> void:
	_light(dt)
	_count(dt)
	if not Net.is_host() or on_field().is_empty():
		return
	dt *= main.fast
	for k in _rest.keys():
		_rest[k] -= dt
	for k in _active.keys():
		_active[k] -= dt
		if _active[k] <= 0.0 and (k == "cut_wind" or not seen(_place(k, _state[k][1]))):
			_active.erase(k)
			_rest[k] = EVENTS[k]["rest"]
			drop(k, k)
	if not _pending.is_empty():
		_pending["left"] -= dt
		if _pending["kind"] == "cut_wind" or not seen(_place(_pending["kind"], _pending["data"])):
			begin(_pending["kind"], _pending["data"])
			_pending = {}
		elif _pending["left"] <= 0.0:
			_pending = {}
		return
	_next -= dt
	if _next <= 0.0:
		_next = randf_range(pause.x, pause.y)
		if randf() < chance and _active.size() < max_active:
			_choose()


func begin(kind: String, data: Array) -> void:
	var t: Vector2 = EVENTS[kind]["time"]
	_active[kind] = randf_range(t.x, t.y)
	_last = kind
	put(kind, kind, data)


func _choose() -> void:
	var sum := 0.0
	var pool := []
	for k in EVENTS:
		if k != _last and not _active.has(k) and _rest.get(k, 0.0) <= 0.0:
			pool.append(k)
			sum += EVENTS[k]["weight"]
	var r := randf() * sum
	for k in pool:
		r -= EVENTS[k]["weight"]
		if r <= 0.0:
			_pending = {"kind": k, "data": make(k), "left": 60.0}
			return


## Готовит случайные данные события.
func make(kind: String) -> Array:
	match kind:
		"missing_tree", "copy":
			# занятое другим событием дерево не трогаем, берём не слишком далёкое
			var busy := []
			for k in ["missing_tree", "copy"]:
				if _state.has(k):
					busy.append(_state[k][1][0])
			var best := 0
			var score := INF
			for n in 14:
				var i := randi() % trees.size()
				var d := absf(nearest(trees[i].global_position) - 32.0)
				if d < score and not i in busy:
					score = d
					best = i
			return [best]
		"wrong_grass":
			var who: Player = on_field().pick_random()
			var a := randf() * TAU
			var at := who.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(14, 34)
			return [Terrain.on(Vector3(at.x, 0, at.z).limit_length(Terrain.RADIUS - 6.0)), randi(), randi() % SKINS.size()]
	return []


func _place(kind: String, data: Array) -> Vector3:
	match kind:
		"missing_tree", "copy":
			return trees[data[0]].global_position + Vector3.UP * 3.0
		"wrong_grass":
			return data[0]
	return Vector3.ZERO


# ---------- у всех ----------
func _apply(kind: String, data: Array) -> void:
	match kind:
		"missing_tree":
			_tree(data[0], false)
			_made[kind] = data[0]
		"end_missing_tree":
			_tree(_made.get("missing_tree", 0), true)
		"copy":
			_clear(kind)
			var src: Node3D = trees[data[0]]
			var list := []
			for s in [-1, 1]:
				var c: Node3D = src.duplicate()
				src.get_parent().add_child(c)
				c.position = Terrain.on(src.position + Vector3(3.4 * s, 0, 0.9 * s), -0.05)
				(c.get_node("shadow") as MeshInstance3D).mesh = Terrain.tree_shadow(c.position, Vector2(5.4, 7.2))
				list.append(c)
			_made[kind] = list
		"wrong_grass":
			_clear(kind)
			_made[kind] = [_wrong_patch(data[0], data[1], load("res://assets/textures/%s.jpg" % SKINS[data[2]]))]
		"cut_wind", "end_cut_wind":
			var on := kind != "cut_wind"
			get_tree().call_group("wind", "set_wind", 1.0 if on else 0.0)
			if _wind:
				_wind.stream_paused = not on
		"end_copy", "end_wrong_grass", "end_wait":
			_clear(kind.trim_prefix("end_"))
		"shadow":
			odd = data[0]
			for i in row.size():
				row[i].get_node("wrong_shadow").visible = i == odd
				row[i].get_node("shadow").visible = i != odd
		"phrase":
			if main.where == "flat":
				main.hud.phrase(data[0])
				main.settings.hint(data[0])
		"narrow":
			main.go(kind)
		"memory":
			tasks.show_memory(data[0])
		"wait":
			_clear(kind)
			var p := GrassField.patch(data[0], 1.6, data[1], null, Color(1.5, 0.75, 1.05))
			main.world.add_child(p)
			p.position = data[0]
			_made[kind] = [p]


func _tree(i: int, on: bool) -> void:
	trees[i].visible = on
	trees[i].collision_layer = 1 if on else 0


func _clear(kind: String) -> void:
	if _made.get(kind) is Array:
		for n in _made[kind]:
			n.queue_free()
	_made.erase(kind)


func _wrong_patch(pos: Vector3, seed_: int, tex: Texture2D) -> Node3D:
	var n := GrassField.patch(pos, 2.6, seed_, tex, Color.WHITE)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/world.gdshader")
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("tile", 2.5)
	var a := float(seed_ % 628) / 100.0
	var along := Vector3(sin(a), 0, cos(a)) * 5.0
	var mi := MeshInstance3D.new()
	mi.material_override = m
	mi.position = -along / 2.0
	# лоскут начинается от края, поэтому пересчитываем его от сдвинутого центра
	var c := pos - along / 2.0
	mi.mesh = Terrain.sheet(Vector3(c.x, pos.y, c.z), along, along.cross(Vector3.UP), 10, 0.05)
	n.add_child(mi)
	main.world.add_child(n)
	n.position = pos
	return n


# ---------- только у себя ----------
## Different Count: число деревьев в дальней группе у каждого своё.
func _count(dt: float) -> void:
	_count_t -= dt * main.fast
	var me: Player = main.local_player
	if _count_t > 0.0 or not me:
		return
	var to: Vector3 = _far[3].global_position + Vector3.UP * 3.0 - me.eye()
	if rad_to_deg((-me.look_basis().z).angle_to(to)) > VIEW_ANGLE + rad_to_deg(atan(18.0 / to.length())) or to.length() > VIEW_DIST + 20.0:
		_recount()


func _recount() -> void:
	_count_t = randf_range(COUNT_PAUSE.x, COUNT_PAUSE.y)
	var order := range(_far.size())
	order.shuffle()
	var n := randi_range(4, 7)
	for i in order.size():
		_far[order[i]].visible = i < n


func far_count() -> int:
	return _far.filter(func(t): return t.visible).size()


## Небо едет за камерой.
func _light(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		_sky.global_position = cam.global_position


## Свет и туман места: на поле день, в тесном месте и во FREEDOM тьма, в доме больной свет ламп.
func _look(where: String) -> void:
	var day := where == "flat"
	var haze: Color = {"flat": Color(0.72, 0.85, 0.96), "home": Color(0.05, 0.05, 0.025)}.get(where, Color.BLACK)
	var fog: Vector2 = {"flat": Vector2(22, 118), "narrow": Vector2(0.5, 3.4), "freedom": Vector2(3, 30), "home": Vector2(4, 22)}[where]
	_env.background_color = haze
	_env.fog_light_color = haze
	_env.fog_depth_begin = fog.x
	_env.fog_depth_end = fog.y
	_env.ambient_light_color = Color(0.8, 0.85, 0.6) if where == "home" else Color(0.72, 0.83, 1.0)
	_env.ambient_light_energy = {"flat": 0.6, "narrow": 0.0, "freedom": 0.03, "home": 0.22}[where]
	_sun.visible = day
	_sky.visible = day
	Player.dark = where == "narrow" or where == "freedom"
