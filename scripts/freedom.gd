class_name Freedom
extends Node3D
## FREEDOM: сюда попадает тот, кого поймали. Чёрная пустота, пол с надписями, вдалеке свечение зажигалки.
## Таймер на нуле - сущность бежит до конца и обратно, прямо на тебя. Спасает только одно: лежать лицом в пол (CTRL).
## Фазы решает хост. Движение каждый считает сам и сам сообщает, что его поймали: так честно при любой задержке.

enum Phase { SLEEP, WAIT, RUN, BACK }
const HOME_Z := 22.0
const END_Z := -298.0
const REACH := 2.8             # насколько близко она должна пробежать вдоль коридора
const OUT_SPEED := 95.0
const BACK_SPEED := 60.0
const FIRST_WAIT := 16.0       # секунд до первого забега
const WAIT_LESS := 1.2         # каждый следующий раз меньше
const MIN_WAIT := 9.0
const SCALE := 2.9
const SKIN := 0.45            # яркость кожи: меньше - труднее заметить
const SOUND_SPEED := 240.0     # меньше настоящей, чтобы звук «проезжал мимо» заметнее

var main: Node
var phase := Phase.SLEEP
var round_ := 0
var t := 0.0                   # сколько длится фаза
var _entity: Node3D
var _anim: AnimationPlayer
var _sound: AudioStreamPlayer3D
var _looks: Array[ShaderMaterial] = []
var lighter: Lighter
var _hit := 0.0                # только что поймала
var _x := 0.0                  # бежит прямо на своего игрока
var _last_z := HOME_Z


func _ready() -> void:
	_entity = preload("res://assets/models/freedom_entity.glb").instantiate()
	_entity.scale = Vector3.ONE * SCALE
	add_child(_entity)
	_anim = _entity.find_child("AnimationPlayer", true, false)
	for mi in _entity.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 3.0
		var m: BaseMaterial3D = mi.mesh.surface_get_material(0).duplicate()
		m.albedo_color = Color(SKIN, SKIN, SKIN)   # сама не светится, вдали её съедает темнота
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		mi.material_override = m
	_sound = AudioStreamPlayer3D.new()
	var s: AudioStreamWAV = load("res://assets/sounds/freedom_entity_sound.wav").duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)
	_sound.stream = s
	_sound.bus = "World"
	_sound.volume_db = -5.0
	_sound.unit_size = 11.0
	_sound.max_distance = 190.0
	add_child(_sound)
	for mi in find_children("*", "MeshInstance3D", false, false):
		if mi.material_override is ShaderMaterial and not mi.material_override in _looks:
			_looks.append(mi.material_override)
	lighter = Lighter.new()
	lighter.beacon = true
	lighter.position = get_parent().get_node("FreedomExit").position - position
	add_child(lighter)
	Net.event_received.connect(_on_event)
	_set_phase(Phase.SLEEP, 0)


## Где сущность сейчас, в мире.
func beast_at() -> Vector3:
	return _entity.global_position


func inside(p: Vector3) -> bool:
	return absf(p.x - global_position.x) < 30.0


func wait_time() -> float:
	return maxf(FIRST_WAIT - WAIT_LESS * (round_ - 1), MIN_WAIT)


## Насколько испорчен таймер: 0 - обычный, 1 - весь в крови.
func ruin() -> float:
	return clampf((round_ - 1) / 5.0, 0.0, 1.0)


func left() -> float:
	return maxf(wait_time() - t, 0.0) if phase == Phase.WAIT else 0.0


func entity_z() -> float:
	match phase:
		Phase.RUN:
			return maxf(HOME_Z - OUT_SPEED * t, END_Z)
		Phase.BACK:
			return minf(END_Z + BACK_SPEED * t, HOME_Z)
	return HOME_Z


func _on_event(kind: String, data: Array) -> void:
	if kind == "freedom" and not Net.is_host():
		_set_phase(data[0], data[1])
		t = data[2]


func _go(p: Phase, r: int) -> void:
	_set_phase(p, r)
	Net.send_event("freedom", [p, r, 0.0])


func _set_phase(p: Phase, r: int) -> void:
	phase = p
	round_ = r
	t = 0.0
	var run := p == Phase.RUN or p == Phase.BACK
	_anim.play("Run" if run else "Idle", 0.1)
	_anim.speed_scale = 2.0 if run else 1.0
	_entity.rotation.y = PI if p == Phase.RUN else 0.0
	if run and not _sound.playing:
		_sound.play(randf() * 3.0)
	elif not run:
		_sound.stop()


func _physics_process(dt: float) -> void:
	t += dt
	var z := entity_z()
	var me: Player = main.local_player if main else null
	var mine: bool = me != null and main.where == "freedom" and inside(me.global_position)
	if phase == Phase.WAIT or phase == Phase.SLEEP:
		_x = 0.0
	elif mine:
		_x = lerpf(_x, me.global_position.x - global_position.x, minf(1.0, dt * 4.0))
	_entity.position = Vector3(_x, 0, z)
	_sound.position = Vector3(_x, 2.5, z)
	if me and me.cam:
		# эффект проезжающей машины: летит к тебе - звук выше, пронеслась - ниже
		var to := me.cam.global_position - _sound.global_position
		var speed := (z - _last_z) / dt if absf(z - _last_z) < 5.0 else 0.0
		var toward := speed * to.z / maxf(to.length(), 1.0)
		_sound.pitch_scale = clampf(SOUND_SPEED / (SOUND_SPEED - toward), 0.6, 1.7)
		_light_up(me)
	_hit -= dt
	if mine and _hit <= 0.0 and not me.stunned and (phase == Phase.RUN or phase == Phase.BACK):
		var at := me.global_position.z - global_position.z
		if at > minf(z, _last_z) - REACH and at < maxf(z, _last_z) + REACH and not me.prone():
			_hit = 3.0
			Net.caught()
	_last_z = z
	if main and Net.is_host():
		_rule()


## Кто освещает пол: сам игрок и зажигалка.
func _light_up(me: Player) -> void:
	for m in _looks:
		m.set_shader_parameter("me", me.global_position - global_position + Vector3.UP * 0.6)
		m.set_shader_parameter("lighter", lighter.position + Vector3(0, 0.6, 0.1))
		m.set_shader_parameter("flame", lighter.flame)


func _rule() -> void:
	var here: Array = main.players.values().filter(func(p): return inside(p.global_position))
	if here.is_empty():
		if phase != Phase.SLEEP:
			_go(Phase.SLEEP, 0)
		return
	match phase:
		Phase.SLEEP:
			_go(Phase.WAIT, 1)
		Phase.WAIT:
			if left() <= 0.0:
				_go(Phase.RUN, round_)
		Phase.RUN:
			if entity_z() <= END_Z:
				_go(Phase.BACK, round_)
		Phase.BACK:
			if entity_z() >= HOME_Z:
				_go(Phase.WAIT, round_ + 1)
