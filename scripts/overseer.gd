class_name Overseer
extends Node3D
## Overseer: идёт, только пока на него не смотрят. У каждого игрока он свой: чужого не видно и не слышно.
## На поле его сначала нет. Приходит время от времени: то стоит вдалеке, то крадётся, то охотится.

enum Mode { IDLE, HUNT, WALK, FROZEN }
enum Habit { WATCH, STALK, HUNT }
const SPEED := 17.0          # бег к игроку, м/с (игрок бежит до 6.8)
const BACK_SPEED := 6.0      # возвращение домой
const REST := 12.0           # сколько секунд не трогает того, кого только что поймал
const KILL_DIST := 1.25
const FIRST := Vector2(90, 200)     # секунды до первого появления
const PAUSE := Vector2(60, 170)     # между появлениями
const FAR := Vector2(36, 56)        # на каком расстоянии появляется
const LIFE := {Habit.WATCH: 60.0, Habit.STALK: 55.0, Habit.HUNT: 40.0}
const STALK_STOP := 9.0             # крадётся, но ближе не подходит
const STRIDE := 1.9          # метров между хрустами
const CRACK_GAP := 0.4       # но не чаще, чем раз в столько секунд
const ANIM := {Mode.IDLE: "Idle", Mode.HUNT: "Run", Mode.WALK: "Walk"}

@export var visits := false       # приходит и уходит (поле). Выключено - живёт в своей зоне (старый полигон)
@export var zone := AABB(Vector3(-22, -1, -88), Vector3(44, 9, 46))   # охотится только здесь
@export var home := Vector3(0, 0, -83)
@export var see_dist := 42.0      # дальше взгляд не считается: там уже туман

var mode := Mode.IDLE
var main: Node
var anim: AnimationPlayer
var _leaving := false       # после поимки уйдёт домой, как только на него не смотрят
var _crack_t := 0.0
var _path := PackedVector3Array()
var _repath := 0.0
var _walked := 0.0
var _rest := 0.0             # сколько ещё не трогает после поимки
var habit := Habit.WATCH
var _t := randf_range(FIRST.x, FIRST.y)
var _life := 0.0
var _visits := 0
var _was_seen := false


func _ready() -> void:
	var m: Node3D = preload("res://assets/models/overseer.glb").instantiate()
	add_child(m)
	anim = m.find_child("AnimationPlayer", true, false)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 2.0
		# полностью чёрный, свет на него не действует
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.BLACK
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = mat
	home = Terrain.on(home)
	global_position = home
	visible = not visits
	_play(Mode.IDLE)


func _play(m: Mode) -> void:
	mode = m
	if m == Mode.FROZEN:
		anim.speed_scale = 0.0        # замирает прямо посреди шага
		return
	anim.speed_scale = 1.9 if m == Mode.HUNT else (1.8 if m == Mode.WALK else 1.0)
	if anim.current_animation != ANIM[m]:
		anim.play(ANIM[m], 0.12)


## Видит ли эта камера монстра: в кадре и не за стеной.
func seen_by(cam: Camera3D, from: Vector3) -> bool:
	if from.distance_to(global_position) > see_dist:
		return false
	var space := get_world_3d().direct_space_state
	var right := cam.global_basis.x * 0.3
	for y in [0.3, 1.2, 1.9, 2.6, 3.1]:
		for x in [-1.0, 0.0, 1.0]:
			var p: Vector3 = global_position + Vector3.UP * y + right * x
			if cam.is_position_in_frustum(p) and space.intersect_ray(PhysicsRayQueryParameters3D.create(from, p, 1)).is_empty():
				return true
	return false


func _physics_process(dt: float) -> void:
	_crack_t -= dt
	_rest -= dt
	var me: Player = main.local_player
	if not me or not me.cam:
		return
	if visits and not _present(dt, me):
		return
	me.sees_monster = not me.stunned and seen_by(me.cam, me.cam.global_position)
	_think(dt, me)


## Приходит и уходит сам. true - сейчас здесь.
func _present(dt: float, me: Player) -> bool:
	if main.where != "flat" or me.stunned:
		if visible:
			_vanish()
		return false
	if visible:
		_life -= dt
		return true
	_t -= dt * main.fast
	if _t <= 0.0:
		_arrive(me)
	return visible


func _vanish() -> void:
	visible = false
	main.local_player.sees_monster = false
	_t = randf_range(PAUSE.x, PAUSE.y)
	_play(Mode.IDLE)


## Встаёт вдалеке, там, куда игрок сейчас не смотрит.
func _arrive(me: Player) -> void:
	_t = 2.0
	var map := get_world_3d().navigation_map
	for k in 24:
		var a := randf() * TAU
		var d := randf_range(FAR.x, FAR.y)
		var at := me.global_position + Vector3(cos(a) * d, 0, sin(a) * d)
		if Vector2(at.x, at.z).length() > Terrain.RADIUS - 6.0:
			continue
		at = Terrain.on(NavigationServer3D.map_get_closest_point(map, Terrain.on(at)))
		global_position = at
		if at.distance_to(me.global_position) < FAR.x * 0.8 or seen_by(me.cam, me.cam.global_position):
			continue
		# в первый раз только стоит вдалеке, потом ведёт себя по-разному
		habit = Habit.WATCH if _visits == 0 else [Habit.WATCH, Habit.STALK, Habit.HUNT, Habit.HUNT].pick_random()
		_visits += 1
		_life = LIFE[habit]
		_was_seen = false
		_path.clear()
		visible = true
		_face(me.global_position, 1.0)
		_play(Mode.IDLE)
		return


func _think(dt: float, me: Player) -> void:
	if me.sees_monster:
		_was_seen = true
		if mode != Mode.FROZEN:
			_play(Mode.FROZEN)
		return
	if visits:
		# стоит, пока на него не посмотрят и не отвернутся; остальные уходят, когда вышло время
		if _life <= 0.0 or (habit == Habit.WATCH and _was_seen):
			_vanish()
			return
		if habit == Habit.WATCH:
			_face(me.global_position, 1.0)
			_play(Mode.IDLE)
			return
		_hunt(dt, me)
		return
	if _leaving:
		_leaving = false
		global_position = home
		_path.clear()
		_play(Mode.IDLE)
		return
	_hunt(dt, me if _rest <= 0.0 and not me.stunned and zone.has_point(me.global_position) else null)


func _hunt(dt: float, target: Player) -> void:
	var goal := target.global_position if target else home
	var flat := Vector2(goal.x - global_position.x, goal.z - global_position.z).length()
	if visits and habit == Habit.STALK and flat < STALK_STOP:
		_face(goal, 1.0)
		_play(Mode.IDLE)
		return
	if target and flat < KILL_DIST and target.global_position.y - global_position.y < 3.0:
		_rest = REST
		_leaving = true
		Net.caught()
		if visits:
			_vanish()
		return
	if not target and flat < 0.4:
		_play(Mode.IDLE)
		return
	_repath -= dt
	if _repath <= 0.0:
		_repath = 0.1
		_path = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, goal, true)
	var next := goal
	while _path.size() > 0:
		next = _path[0]
		if Vector2(next.x - global_position.x, next.z - global_position.z).length() > 0.25:
			break
		_path.remove_at(0)
	if _path.is_empty():
		_play(Mode.IDLE)      # игрок там, куда не дойти: ждёт внизу
		return
	_play(Mode.HUNT if target else Mode.WALK)
	next.y = global_position.y
	var old := global_position
	global_position = old.move_toward(next, dt * (SPEED if target else BACK_SPEED))
	global_position = Terrain.on(global_position)
	_face(next, minf(1.0, dt * 12.0))
	_steps(old.distance_to(global_position))


func _steps(d: float) -> void:
	_walked += d
	if _walked >= STRIDE and _crack_t <= 0.0:
		_walked = 0.0
		_crack_t = CRACK_GAP
		Sfx.crack(get_parent(), global_position + Vector3.UP * 1.5)


func _face(p: Vector3, k: float) -> void:
	var d := p - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), k)
