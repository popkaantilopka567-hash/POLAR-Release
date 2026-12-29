class_name Wraith
extends Node3D
## Wraith живёт в тесном месте. Он очень быстрый и охотится на слух.
## В темноте видно только глаза и слышно хруст. Услышал - сразу бросается и убивает.
## Голос (V), бег, прыжок и громкий захват он слышит, SHIFT - нет. Кто лежит лицом в пол (CTRL), того не замечает.
## Решает хост, остальные повторяют.

enum Mode { AWAY, ROAM, LISTEN, RUSH, ATTACK }
const ROAM_SPEED := 5.5        # ползёт по коридорам
const RUSH_SPEED := 14.0       # бросок (игрок бежит до 6.8)
const CREEP := 0.5             # подбирается ближе, пока слушает
const SEE := 6.4               # с какого расстояния он и игрок видят друг друга
const HEAR := 11.0             # слышит за углом и сразу бросается
const LISTEN := Vector2(4.5, 8.0)
const KILL := 0.85
const FIRST := Vector2(14, 24) # первая встреча не раньше
const PAUSE := Vector2(12, 26) # отдых между встречами
const SCALE := 1.1
const SHIFT := 0.28            # у него одна рука: ставим так, чтобы он целиком влезал в проход
const ANIM := {Mode.AWAY: "Idle", Mode.ROAM: "Crawl", Mode.LISTEN: "Idle", Mode.RUSH: "Chase", Mode.ATTACK: "Attack"}

@export var origin := Vector3.ZERO
@export var cell := 1.3
@export var grid := Vector2i(27, 25)
@export var start := Vector2i(1, 1)
@export var cells: Array[Vector2i] = []

var main: Node
var mode := Mode.AWAY
var enabled := true
var anim: AnimationPlayer
var target: Player
var _map := AStarGrid2D.new()
var _path: Array[Vector2i] = []
var _t := 0.0
var _lost := 0.0
var _calm := 0.0               # уходит и пока никого не замечает
var _repath := 0.0
var _walked := 0.0
var _crack_t := 0.0
var _send := 0.0
var _was_here := false
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _skins: Array[ShaderMaterial] = []


func _ready() -> void:
	var m: Node3D = preload("res://assets/models/wraith.glb").instantiate()
	m.scale = Vector3.ONE * SCALE
	m.position.x = SHIFT * SCALE
	add_child(m)
	anim = m.find_child("AnimationPlayer", true, false)
	var img := Image.create(grid.x, grid.y, false, Image.FORMAT_R8)
	for c in cells:
		img.set_pixelv(c, Color.WHITE)
	var open_cells := ImageTexture.create_from_image(img)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 2.0
		# тело чёрное и прижимается к стенам, глаза видно издалека
		var mat := ShaderMaterial.new()
		if mi.name == "Wraith_Eyes":
			mat.shader = preload("res://shaders/wraith_eyes.gdshader")
			mat.set_shader_parameter("tex", (mi.mesh.surface_get_material(0) as BaseMaterial3D).emission_texture)
		else:
			mat.shader = preload("res://shaders/wraith.gdshader")
		mat.set_shader_parameter("open_cells", open_cells)
		mat.set_shader_parameter("origin", origin)
		mat.set_shader_parameter("cell", cell)
		mi.material_override = mat
		_skins.append(mat)
	_map.region = Rect2i(Vector2i.ZERO, grid)
	_map.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_map.update()
	_map.fill_solid_region(_map.region, true)
	for c in cells:
		_map.set_point_solid(c, false)
	visible = false
	Net.monster_received.connect(_on_net)


func at(c: Vector2i) -> Vector3:
	return origin + Vector3(c.x * cell, 0, c.y * cell)


func cell_of(p: Vector3) -> Vector2i:
	var c := Vector2i(roundi((p.x - origin.x) / cell), roundi((p.z - origin.z) / cell))
	if _map.is_in_boundsv(c) and not _map.is_point_solid(c):
		return c
	var best := start
	for k in cells:
		if at(k).distance_squared_to(p) < at(best).distance_squared_to(p):
			best = k
	return best


func _play(m: Mode) -> void:
	mode = m
	anim.speed_scale = {Mode.ROAM: 1.7, Mode.RUSH: 1.5}.get(m, 1.0)
	if m == Mode.LISTEN:          # заметил: беззвучно кричит и замирает
		anim.play("Scream", 0.1)
		anim.queue("Idle")
		return
	if anim.current_animation != ANIM[m] or m == Mode.ATTACK:
		anim.play(ANIM[m], 0.0 if m == Mode.ATTACK else 0.15)


func _physics_process(dt: float) -> void:
	_crack_t -= dt
	var here: bool = main != null and enabled and (not _players().is_empty() if Net.is_host() else main.where == "narrow")
	if not here:
		visible = false
		_was_here = false
		return
	if not _was_here:
		_was_here = true
		_t = randf_range(FIRST.x, FIRST.y)
		target = null
		_play(Mode.AWAY)
	if Net.is_host():
		_think(dt)
		_send -= dt
		if _send <= 0.0:
			_send = 0.05
			Net.send_monster(1, global_position, rotation.y, mode)
	else:
		_follow(dt)
	visible = mode != Mode.AWAY


func _process(_dt: float) -> void:
	if visible:
		for m in _skins:
			m.set_shader_parameter("center", Vector2(global_position.x, global_position.z))


# ---------- хост ----------
## Кто сейчас в тесном месте.
func _players() -> Array:
	return main.players.values().filter(func(p): return absf(p.global_position.x - origin.x - 30.0) < 45.0)


## Кого он может заметить: лежащих лицом в пол - нет.
func _alive() -> Array:
	return _players().filter(func(p): return not p.stunned and not p.prone())


## Есть ли прямая видимость между ним и игроком.
func clear(p: Player) -> bool:
	if p.global_position.distance_to(global_position) > SEE:
		return false
	var q := PhysicsRayQueryParameters3D.create(p.eye(), global_position + Vector3.UP * 0.5, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Видит ли его игрок: прямая видимость и он в поле зрения.
func watched_by(p: Player) -> bool:
	if not clear(p):
		return false
	return rad_to_deg((-p.look_basis().z).angle_to(global_position + Vector3.UP * 0.5 - p.eye())) < 66.0


func _think(dt: float) -> void:
	var list := _alive()
	if mode == Mode.ROAM or mode == Mode.LISTEN:
		for p: Player in list:
			if p.noisy() and p.global_position.distance_to(global_position) < HEAR:
				_rush(p)
				return
	match mode:
		Mode.AWAY:
			_t -= dt * main.fast
			if _t <= 0.0 and not list.is_empty():
				_appear(list.pick_random())
		Mode.ROAM:
			_t -= dt
			_calm -= dt
			for p: Player in list:
				if _calm > 0.0:
					break
				if watched_by(p) or (clear(p) and p.global_position.distance_to(global_position) < 3.0):
					_listen(p)
					return
			if _walk(dt, ROAM_SPEED * (1.7 if _calm > 0.0 else 1.0)):
				if _t <= 0.0 and (_calm > 0.0 or not _seen(list)):
					_leave()
				elif not list.is_empty():
					var p: Player = list.pick_random()
					_go(_near(cell_of(p.global_position), 0, 7))
		Mode.LISTEN:
			_t -= dt
			if not is_instance_valid(target) or target.stunned:
				_go_away()
				return
			var d := global_position.distance_to(target.global_position)
			_face(target.global_position, dt * 7.0)
			if d > 1.9 and clear(target):
				global_position = global_position.move_toward(Vector3(target.global_position.x, origin.y, target.global_position.z), CREEP * dt)
			if _t <= 0.0:
				_go_away()
		Mode.RUSH:
			if not is_instance_valid(target) or target.stunned:
				_go_away()
				return
			if target.prone():                          # лёг: пробегает по последнему следу и уходит
				if _walk(dt, RUSH_SPEED):
					_go_away()
				return
			_lost = 0.0 if clear(target) or target.noisy() else _lost + dt
			if _lost > 2.0:                             # потерял из виду, и тот притих
				_play(Mode.ROAM)
				_t = 6.0
				return
			var gap := target.global_position - global_position
			if Vector2(gap.x, gap.z).length() < KILL:
				_face(target.global_position, 1.0)
				_t = 1.6
				Net.kill(target.id)
				_play(Mode.ATTACK)
				return
			_repath -= dt
			if _repath <= 0.0:
				_repath = 0.12
				_go(cell_of(target.global_position))
			if clear(target) and gap.length() < 1.6:
				global_position = global_position.move_toward(Vector3(target.global_position.x, origin.y, target.global_position.z), RUSH_SPEED * dt)
				_face(target.global_position, 1.0)
			else:
				_walk(dt, RUSH_SPEED)
		Mode.ATTACK:
			_t -= dt
			if _t <= 0.0:
				_leave()


func _appear(p: Player) -> void:
	var c := cell_of(p.global_position)
	# выходит из темноты: не ближе 9 клеток пути и там, где его не видно
	for k in 40:
		var n := _near(c, 9, 18)
		global_position = at(n)
		if not _seen([p]) and not clear(p):
			break
	_t = 30.0
	_path.clear()
	_calm = 0.0
	_play(Mode.ROAM)
	_go(c)


## Услышал: бросается сразу, не останавливаясь.
func _rush(p: Player) -> void:
	target = p
	_lost = 0.0
	_repath = 0.0
	_calm = 0.0
	_go(cell_of(p.global_position))
	_play(Mode.RUSH)
	Sfx.crack(get_parent(), global_position + Vector3.UP * 0.6, 6.0)


## Увидел тихого: замирает и слушает.
func _listen(p: Player) -> void:
	target = p
	_t = randf_range(LISTEN.x, LISTEN.y)
	_play(Mode.LISTEN)
	if visible:
		Sfx.crack(get_parent(), global_position + Vector3.UP * 0.5, 4.0)


## Ничего не услышал: быстро уползает подальше и исчезает.
func _go_away() -> void:
	target = null
	_play(Mode.ROAM)
	_t = 0.0
	_calm = 9.0
	# уходит не через игроков: пробуем пути, пока не найдём свободный
	var busy := []
	for p in _alive():
		busy.append(cell_of(p.global_position))
	for k in 25:
		_go(_near(cell_of(global_position), 12, 34))
		if not _path.any(func(c): return c in busy):
			break


func _leave() -> void:
	_t = randf_range(PAUSE.x, PAUSE.y)
	_play(Mode.AWAY)


func _seen(list: Array) -> bool:
	return list.any(func(p): return watched_by(p))


## Случайная клетка на расстоянии пути от lo до hi.
func _near(c: Vector2i, lo: int, hi: int) -> Vector2i:
	for k in 60:
		var n: Vector2i = cells.pick_random()
		var d := _map.get_id_path(c, n).size() - 1
		if d >= lo and d <= hi:
			return n
	return cells.pick_random()


func _go(c: Vector2i) -> void:
	_path = _map.get_id_path(cell_of(global_position), c)
	if _path.size() > 1:
		_path.remove_at(0)


## Шаг по пути. true - дошёл.
func _walk(dt: float, speed: float) -> bool:
	var left := speed * dt
	var old := global_position
	while left > 0.0 and not _path.is_empty():
		var n := at(_path[0])
		var d := global_position.distance_to(n)
		if d <= left:
			global_position = n
			_path.remove_at(0)
			left -= d
		else:
			_face(n, minf(1.0, dt * 14.0))
			global_position = global_position.move_toward(n, left)
			left = 0.0
	_steps(old.distance_to(global_position))
	return _path.is_empty()


func _steps(d: float) -> void:
	_walked += d
	if _walked > 1.7 and _crack_t <= 0.0:
		_walked = 0.0
		_crack_t = 0.42
		Sfx.crack(get_parent(), global_position + Vector3.UP * 0.5, 5.0)


func _face(p: Vector3, k: float) -> void:
	var d := p - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), minf(1.0, k))


# ---------- у клиентов ----------
func _on_net(who: int, pos: Vector3, yaw: float, m: int) -> void:
	if who != 1:
		return
	_net_pos = pos
	_net_yaw = yaw
	if m >= 0 and m <= Mode.ATTACK and m != mode:
		if mode == Mode.AWAY:
			global_position = pos
		_play(m as Mode)


func _follow(dt: float) -> void:
	var old := global_position
	global_position = _net_pos if old.distance_to(_net_pos) > 5.0 else old.lerp(_net_pos, 1.0 - exp(-dt * 20.0))
	rotation.y = lerp_angle(rotation.y, _net_yaw, minf(1.0, dt * 14.0))
	if mode != Mode.AWAY:
		_steps(minf(old.distance_to(global_position), 1.0))
