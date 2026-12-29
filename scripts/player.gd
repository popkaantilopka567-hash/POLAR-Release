class_name Player
extends CharacterBody3D
## Передвижение на руках в духе Gorilla Tag для мыши и клавиатуры.
##  WASD  - гребки руками: толчок есть, только если рука достаёт до поверхности
##  Space - толчок двумя руками (от пола, от стены, из захвата)
##  ЛКМ / ПКМ - левая / правая рука тянется к прицелу и цепляется.
##  Ctrl - лечь лицом в пол, пока держишь
##     Рука остаётся на месте, а поворот мыши двигает тело вокруг неё.

const REACH := 1.25          # длина руки для захвата
const STROKE_REACH := 1.0    # до куда достаёт гребок
const HOLD := Vector2(0.21, 0.38)   # сколько рука держит землю: на бегу и на старте
const GRAB := 0.38           # какую часть этого времени она хватается, остальное - толкает
const DIE_TIME := 1.1         # T-поза и провал под карту, секунды
const BOTH_EVERY := 5        # каждый такой гребок - двумя руками
const SLIDE := 14.0          # как быстро тело тормозит об землю без рук
const WALL_STROKES := 4      # гребков по стене подряд, потом нужна земля
const MAX_RUN := 6.8
const MAX_FLY := 8.5
const JUMP := 5.6
const GRAVITY := 9.8
const EYE := 0.56
const WORLD := 1
const BUTTON := 4
const NOTE_TIME := 7.0
const GLOW := 0.36            # сила свечения в темноте

class Hand:
	var pos := Vector3.ZERO
	var goal := Vector3.ZERO
	var plant := 0.0          # сколько ещё стоит после гребка
	var grip := false
	var anchor := Vector3.ZERO
	var normal := Vector3.UP
	var local := Vector3.ZERO # точка захвата в осях камеры
	var armed := true         # нужна новая кнопка мыши после броска
	var held := false
	var loc := Vector3.ZERO   # свободная рука живёт в осях тела
	var vel := Vector3.ZERO   # у руки есть масса: она отстаёт, догоняет и чуть проскакивает
	var busy := false        # только что стояла на поверхности

var id := 1
var is_local := false
var controls := true
var yaw := 0.0
var pitch := 0.0
var sensitivity := 0.0022
var hands: Array[Hand] = [Hand.new(), Hand.new()]
var third_person := false
var stunned := false
var sees_monster := false

var rig: PlayerRig
var cam: Camera3D
var blur: MotionBlur
var name_tag: Label3D
var bubble: Label3D
var talk_icon: Label3D
var glow: OmniLight3D
var noise := 0.0             # сколько ещё слышен последний громкий звук
static var dark := false     # место, где игроки слабо светятся
var _glow := 0.0
var _last_vel := Vector3.ZERO
var _time := randf() * 20.0
var _fall := 0.0
var voice: AudioStreamPlayer3D
var voice_pb: AudioStreamGeneratorPlayback

var _stroke := 0.0
var _push_t := 0.0
var _push_len := 0.1
var _grab_t := 0.0           # рука уже держится, но ещё не толкает
var _strokes := 0
var _steer := 0.0            # скорость гребка, который можно довернуть взглядом
var _prone := false          # лежит лицом в пол
var _lie := 0.0              # насколько уже лёг, 0..1
var _dying := -1.0           # чужой игрок пойман: сколько идёт анимация
var _die_pos := Vector3.ZERO
var _push_from := Vector3.ZERO
var _push_to := Vector3.ZERO
var _wall_n := 0
var _blob: MeshInstance3D
var _side := 0
var _jump_cd := 0.0
var _jump_buf := 0.0
var _last_wall := Vector3.ZERO
var _send := 0.0
var _note := 0.0
var _voice_t := 0.0
var _net_pos := Vector3.ZERO
var _net_hands := [Vector3.ZERO, Vector3.ZERO]
var _net_flags := 0
var _net_vel := Vector3.ZERO
var _got_state := false


func _ready() -> void:
	collision_layer = 2
	collision_mask = WORLD | 8
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.12      # стоя на склоне не скользит; при толчке вверх не мешает
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.2
	cap.height = 0.66
	cs.shape = cap
	cs.position.y = 0.33
	add_child(cs)
	rig = PlayerRig.new()
	rig.probe = true
	add_child(rig)

	name_tag = _label(0.94, 11, Color(0.9, 0.88, 0.8))
	bubble = _label(1.12, 13, Color(1, 0.93, 0.85))
	bubble.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble.width = 190
	bubble.visible = false
	talk_icon = _label(0.94, 12, Color(0.5, 0.85, 1.0))
	talk_icon.text = ")))"
	talk_icon.offset = Vector2(36, 0)
	talk_icon.visible = false
	# вместо настоящих теней - тёмное пятно под игроком
	_blob = MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(0.85, 0.85)
	_blob.mesh = q
	var bm := ShaderMaterial.new()
	bm.shader = preload("res://shaders/shadow.gdshader")
	bm.set_shader_parameter("blob", true)
	_blob.material_override = bm
	_blob.top_level = true
	add_child(_blob)
	glow = OmniLight3D.new()
	glow.position = Vector3(0, 0.5, 0)
	glow.omni_range = 2.4
	glow.omni_attenuation = 1.2
	glow.visible = false
	add_child(glow)

	if is_local:
		cam = Camera3D.new()
		cam.fov = 82
		cam.near = 0.04
		cam.far = 420
		add_child(cam)
		cam.make_current()
		blur = MotionBlur.new()
		cam.add_child(blur)
		rig.first_person(true)
		name_tag.visible = false
	else:
		voice = AudioStreamPlayer3D.new()
		voice.stream = Voice.make_stream()
		voice.bus = "Radio"
		voice.unit_size = 4.0
		voice.max_distance = 32.0
		voice.volume_db = 3.0
		voice.position.y = EYE
		add_child(voice)
		voice.play()
		voice_pb = voice.get_stream_playback()
	reset_hands()


func _label(y: float, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	# мелкий шрифт и крупные точки: ник и чат остаются пиксельными
	l.font = preload("res://materials/font_polar.tres")
	l.font_size = size
	l.pixel_size = 0.0125
	l.outline_size = 4
	l.modulate = col
	l.outline_modulate = Color.BLACK
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.position.y = y
	add_child(l)
	return l


func setup(info: Dictionary) -> void:
	name_tag.text = info["name"]
	rig.set_fur(info["color"])
	# свет чуть подкрашен мехом
	glow.light_color = Color(0.86, 0.93, 1.0).lerp(info["color"], 0.3)


func say(text: String) -> void:
	bubble.text = text
	_note = NOTE_TIME
	bubble.visible = not is_local or third_person


func hear(data: PackedByteArray) -> void:
	_voice_t = 0.25
	if voice_pb:
		Voice.push(voice_pb, data)


func reset_hands() -> void:
	for i in 2:
		hands[i].grip = false
		hands[i].plant = 0.0
		hands[i].loc = _rest_hand(i)
		hands[i].vel = Vector3.ZERO
		hands[i].busy = false
		hands[i].pos = global_transform * hands[i].loc


func teleport(pos: Vector3, new_yaw := 0.0) -> void:
	if absf(pos.x) < 130.0:             # на поле - не под землю
		pos.y = maxf(pos.y, Terrain.height(pos.x, pos.z) + 0.06)
	global_position = pos
	velocity = Vector3.ZERO
	yaw = new_yaw
	pitch = 0.0
	rotation.y = yaw
	rig.torso = yaw
	noise = 0.0
	_prone = false
	_lie = 0.0
	_push_t = 0.0
	_grab_t = 0.0
	_fall = 0.0
	reset_hands()


func look(rel: Vector2) -> void:
	if stunned:
		return
	yaw = wrapf(yaw - rel.x * sensitivity, -PI, PI)
	pitch = clampf(pitch - rel.y * sensitivity, -1.5, 1.5)


func toggle_view() -> void:
	third_person = not third_person
	rig.first_person(not third_person)
	name_tag.visible = third_person
	bubble.visible = third_person and _note > 0.0


func look_basis() -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lerpf(pitch, -1.25, _lie))


func eye() -> Vector3:
	return global_position + Vector3.UP * lerpf(EYE, 0.17, _lie)


func _rest_hand(i: int) -> Vector3:
	var s := -1.0 if i == 0 else 1.0
	return Vector3(s * 0.21, 0.26, -0.4)


func ray(from: Vector3, to: Vector3, mask := WORLD) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_ray(q)


static func surface(col: Object) -> String:
	return col.get_meta("surf", "default") if col else "default"


# ===================== локальный игрок =====================
func _physics_process(dt: float) -> void:
	if not is_local:
		return
	if stunned:
		return
	rotation.y = yaw
	noise -= dt
	_jump_cd -= dt
	_jump_buf -= dt
	var wish := Vector2.ZERO
	if controls:
		wish = Input.get_vector("left", "right", "forward", "back")
		if Input.is_action_just_pressed("jump"):
			_jump_buf = 0.13
		elif Input.is_action_pressed("jump") and is_on_floor():
			_jump_buf = 0.05          # держишь пробел - отбиваешься от земли снова и снова
	var wish3 := (Basis(Vector3.UP, yaw) * Vector3(wish.x, 0, wish.y)).limit_length(1.0)

	_prone = controls and Input.is_action_pressed("prone") and is_on_floor()
	_lie = move_toward(_lie, 1.0 if _prone else 0.0, dt * 7.0)
	var gripped := not _prone and _update_grips(dt, wish)
	if gripped:
		_last_wall = Vector3.ZERO
		_push_t = 0.0
		_grab_t = 0.0
		_wall_n = 0
		if _jump_buf > 0.0:
			_launch()
	else:
		velocity.y -= GRAVITY * dt
		if _prone:
			_lie_still(dt)
		else:
			_move(dt, wish3)
		if not _prone and _jump_buf > 0.0 and _jump_cd <= 0.0:
			_push_off(wish3)
	velocity = velocity.limit_length(18.0)
	_fall = minf(velocity.y, 0.0)
	move_and_slide()
	if is_on_floor() and _fall < -4.5:
		loud()
	if is_on_floor():
		_last_wall = Vector3.ZERO
		_wall_n = 0
	_animate_hands(dt, wish3)

	_send -= dt
	if _send <= 0.0:
		_send = 0.05
		var f := int(_holds(0)) | int(_holds(1)) << 1 | int(prone()) << 2 | int(Voice.talking) << 3 | int(noisy()) << 4
		Net.send_state([global_position, yaw, pitch, hands[0].pos, hands[1].pos, f])


## Рука за что-то держится: захват мышью или гребок.
func _holds(i: int) -> bool:
	return hands[i].grip or hands[i].plant > 0.0


## Лежит лицом в пол: монстры его не замечают.
func prone() -> bool:
	if is_local:
		return _prone and _lie > 0.5
	return bool(_net_flags & 4)


## Лёжа не гребёт и не держится, только скользит до остановки.
func _lie_still(dt: float) -> void:
	_push_t = 0.0
	_grab_t = 0.0
	_stroke = 0.1
	_jump_buf = 0.0
	noise = 0.0
	for h in hands:
		h.grip = false
		h.armed = false
		h.plant = 0.0
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(Vector3.ZERO, dt * 26.0)
	velocity.x = flat.x
	velocity.z = flat.z


func loud() -> void:
	noise = 0.5


## Слышно ли этого игрока: голос или громкое движение.
func noisy() -> bool:
	if prone():
		return false
	if is_local:
		return noise > 0.0 or Voice.talking
	return bool(_net_flags & 16)


## Захват: рука прибита к точке, тело едет вокруг неё за взглядом.
func _update_grips(dt: float, wish: Vector2) -> bool:
	var lb := look_basis()
	var fwd := -lb.z
	var sum := Vector3.ZERO
	var count := 0
	for i in 2:
		var h := hands[i]
		var down := controls and Input.is_action_pressed("hand_left" if i == 0 else "hand_right")
		if not down:
			if h.grip:
				h.grip = false
				velocity = (velocity * 1.12).limit_length(MAX_FLY)
			h.armed = true
			h.held = false
			continue
		var first := not h.held
		h.held = true
		if not h.armed:
			continue
		if not h.grip:
			var hit := ray(eye(), eye() + fwd * REACH, WORLD | BUTTON)
			if hit:
				h.goal = hit.position
				if hit.collider.collision_layer & BUTTON:
					if first:
						hit.collider.get_meta("machine").press(hit.collider.name)
				elif surface(hit.collider) != "ice":
					h.grip = true
					h.plant = 0.0
					h.anchor = hit.position
					h.normal = hit.normal
					h.local = lb.inverse() * (hit.position - eye())
					h.pos = hit.position
					Sfx.footstep(get_parent(), hit.position, -6.0)
					if not Input.is_action_pressed("slow"):
						loud()
			else:
				h.goal = eye() + fwd * REACH * 0.85
		if h.grip:
			if absf(wish.y) > 0.1:      # W подтягивает, S отталкивает
				var len := clampf(h.local.length() + wish.y * 1.8 * dt, 0.35, REACH)
				h.local = h.local.normalized() * len
			if h.anchor.distance_to(eye()) > REACH + 0.65:
				h.grip = false
				h.armed = false
				continue
			sum += h.anchor - lb * h.local - eye()
			count += 1
	if count == 0:
		return false
	var want := (sum / count * 15.0).limit_length(MAX_FLY)
	velocity = velocity.lerp(want, minf(1.0, dt * 26.0))
	return true


## Гребки по очереди. Рука упёрлась - тело плавно, но быстро уходит от неё - рука отпустила.
## Между толчками ничего не тянет: скорость сохраняется, повернуть можно только новым гребком.
func _move(dt: float, wish: Vector3) -> void:
	_stroke -= dt
	if _grab_t > 0.0:
		# сначала хватается: тело катится по инерции к руке и чуть проседает
		# пока рука держит землю, она гасит занос: повернул - и толкаешься уже в новую сторону
		_grab_t -= dt
		if _steer > 0.0 and wish.length() > 0.1:
			var on := wish * maxf(Vector3(velocity.x, 0, velocity.z).dot(wish), 0.0)
			velocity.x = lerpf(velocity.x, on.x, minf(1.0, dt * 22.0))
			velocity.z = lerpf(velocity.z, on.z, minf(1.0, dt * 22.0))
		_push_from = velocity
		return
	if _push_t > 0.0:
		_push_t -= dt
		if _steer > 0.0 and wish.length() > 0.1:
			_push_to.x = wish.x * _steer
			_push_to.z = wish.z * _steer
		var k := smoothstep(0.0, 1.0, 1.0 - maxf(_push_t, 0.0) / _push_len)
		velocity = _push_from.lerp(_push_to, k)
		return
	var slow := Input.is_action_pressed("slow") and controls
	var flat := Vector3(velocity.x, 0, velocity.z)
	if wish.length() < 0.1:
		if is_on_floor():
			var ice := false
			for c in get_slide_collision_count():
				ice = ice or surface(get_slide_collision(c).get_collider()) == "ice"
			flat = flat.move_toward(Vector3.ZERO, dt * (1.2 if ice else SLIDE))
			velocity.x = flat.x
			velocity.z = flat.z
		return
	if flat.length() < 1.5:
		velocity += wish * 1.5 * dt
	if _stroke > 0.0 or velocity.y > 2.2:
		return
	var right := Vector3.UP.cross(-wish).normalized()
	var s := -1.0 if _side == 0 else 1.0
	if _climb(wish, right * s, slow):
		return
	var from := global_position + Vector3.UP * 0.4
	var aim := (Vector3.DOWN * 0.62 + wish * 0.6 + right * s * 0.28).normalized()
	var hit := ray(from, from + aim * STROKE_REACH)
	if not hit:
		hit = ray(from, from + Vector3.DOWN * 0.75)
	if not hit:
		_wall_run(wish, right, slow)
		return
	var n: Vector3 = hit.normal
	if n.y < 0.35:
		return
	_wall_n = 0
	var top := 2.3 if slow else MAX_RUN
	var along := maxf(flat.dot(wish), 0.0)
	var speed := minf(maxf(along + 1.8, 2.0 if slow else 3.6), maxf(top, along if not slow else 0.0))
	flat = flat.lerp(wish * speed, 0.22 if surface(hit.collider) == "ice" else 0.88)
	# На склоне толкаем вдоль поверхности.
	var climb := -(flat.x * n.x + flat.z * n.z) / n.y
	var hop := 0.9 if slow else lerpf(1.25, 1.65, speed / MAX_RUN)
	# с места и время от времени на бегу - двумя руками сразу
	_strokes += 1
	var both := not slow and (along < 1.0 or _strokes % BOTH_EVERY == 0)
	# чем быстрее бежишь, тем короче рука держит землю
	var hold := 0.42 if slow else clampf(1.2 / maxf(speed, 0.1), HOLD.x, HOLD.y)
	_shove(Vector3(flat.x, hop + clampf(climb, -1.5, 4.0), flat.z), hit.position, slow, hold)
	_steer = Vector2(flat.x, flat.z).length() if surface(hit.collider) != "ice" else 0.0
	if both:
		var other := ray(from, from + (Vector3.DOWN * 0.62 + wish * 0.6 - right * s * 0.28).normalized() * STROKE_REACH)
		if other:
			hands[_side].goal = other.position
			hands[_side].plant = hold + 0.05
	_stroke = hold + (0.1 if slow else 0.08)


## Рука берётся за точку at, держится и разгоняет тело до скорости to.
func _shove(to: Vector3, at: Vector3, slow: bool, hold := 0.17) -> void:
	_push_from = velocity
	_push_to = to
	_steer = 0.0
	_grab_t = hold * GRAB
	_push_len = hold * (1.0 - GRAB)
	_push_t = _push_len
	if not slow:
		loud()
	_plant(_side, at, hold + 0.05, -14.0 if slow else -5.0)
	_side = 1 - _side


## Лезет по дереву: W и взгляд вверх, руки перехватывают ствол.
func _climb(wish: Vector3, side: Vector3, slow: bool) -> bool:
	var fwd := -Basis(Vector3.UP, yaw).z
	if pitch < 0.25 or wish.dot(fwd) < 0.6:
		return false
	for k in [0.0, 0.14, -0.14]:
		var from: Vector3 = eye() + side * k
		var hit := ray(from, from + fwd * 0.8)
		if hit and absf(hit.normal.y) < 0.4 and surface(hit.collider) == "wood":
			_shove(Vector3.UP * (1.9 if slow else 3.1) - hit.normal * 0.9, hit.position + Vector3.UP * 0.32 + side * 0.1, slow)
			_stroke = 0.26
			return true
	return false


## Бежит вдоль стены: каждый следующий гребок слабее.
func _wall_run(wish: Vector3, right: Vector3, slow: bool) -> void:
	var flat := Vector3(velocity.x, 0, velocity.z)
	if slow or _wall_n >= WALL_STROKES or flat.length() < 3.0:
		return
	var from := global_position + Vector3.UP * 0.4
	for s in [-1.0, 1.0]:
		var hit := ray(from, from + (right * s + wish * 0.25).normalized() * 0.85)
		if hit and absf(hit.normal.y) < 0.4 and surface(hit.collider) != "ice":
			var along := wish.slide(hit.normal)
			if along.length() < 0.5:
				continue
			_side = 0 if s < 0.0 else 1
			var go: Vector3 = along.normalized() * maxf(flat.length(), 4.5) + hit.normal * 0.3
			_shove(Vector3(go.x, 2.7 - 0.55 * _wall_n, go.z), hit.position, false)
			_wall_n += 1
			_stroke = 0.3
			return


func _plant(i: int, pos: Vector3, time: float, db: float) -> void:
	hands[i].goal = pos
	hands[i].plant = time
	Sfx.footstep(get_parent(), pos, db)


## Толчок двумя руками: от пола или от стены. От одной стены дважды нельзя.
func _push_off(wish: Vector3) -> void:
	var c := global_position + Vector3.UP * 0.35
	var hit := ray(c, c + Vector3.DOWN * 0.72)
	if hit and hit.normal.y > 0.5:
		# двумя руками сильнее, чем одной: разгон остаётся и растёт
		var flat := (Vector3(velocity.x, 0, velocity.z) * 1.12 + wish * 0.8).limit_length(MAX_FLY)
		velocity = Vector3(flat.x, JUMP, flat.z)
		_after_push(hit)
		return
	var best := {}
	var near := 9.0
	for k in 12:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 12.0)
		hit = ray(c, c + d * 1.0)
		if hit and absf(hit.normal.y) < 0.4 and surface(hit.collider) != "ice" \
				and hit.normal.dot(_last_wall) < 0.6 and c.distance_to(hit.position) < near:
			near = c.distance_to(hit.position)
			best = hit
	if best.is_empty():
		return
	_last_wall = best.normal
	var fwd := -(Basis(Vector3.UP, yaw).z)
	velocity = best.normal * 4.0 + Vector3.UP * 5.2 + fwd * 1.2
	_after_push(best)


func _after_push(hit: Dictionary) -> void:
	loud()
	_push_t = 0.0
	_grab_t = 0.0
	_jump_buf = 0.0
	_jump_cd = 0.2
	_stroke = 0.2
	var side: Vector3 = hit.normal.cross(-(Basis(Vector3.UP, yaw).z))
	if side.length() < 0.2:
		side = Basis(Vector3.UP, yaw).x
	side = side.normalized() * 0.28
	var right := Basis(Vector3.UP, yaw).x
	if side.dot(right) < 0.0:
		side = -side
	_plant(0, hit.position - side, 0.14, -2.0)
	hands[1].goal = hit.position + side
	hands[1].plant = 0.14


## Бросок из захвата.
func _launch() -> void:
	var n := Vector3.ZERO
	for h in hands:
		if h.grip:
			n += h.normal
			h.grip = false
			h.armed = false
			h.goal = h.anchor
			h.plant = 0.1
	n = n.normalized()
	var fwd := -look_basis().z
	if fwd.dot(-n) > 0.3:
		velocity = n * 1.4 + Vector3.UP * 5.6
	else:
		velocity = fwd * 6.8 + Vector3.UP * 2.0
	loud()
	velocity = velocity.limit_length(MAX_FLY)
	_jump_buf = 0.0
	_jump_cd = 0.25


## Руки как у игрока в шлеме: каждая живёт сама, у неё есть вес, она не приклеена к телу.
## На поверхности рука стоит жёстко, в воздухе тянется к цели пружиной.
func _animate_hands(dt: float, wish: Vector3) -> void:
	var frame := Transform3D(Basis(Vector3.UP, rig.torso), global_position)
	var inv := frame.affine_inverse()
	var push := inv.basis * ((velocity - _last_vel) / dt).limit_length(70.0)   # рывок тела
	_last_vel = velocity
	for i in 2:
		var h := hands[i]
		h.plant -= dt
		if _prone:                # ладони на полу по бокам от головы
			h.loc = h.loc.lerp(Vector3(-0.3 if i == 0 else 0.3, 0.03, -0.42), minf(1.0, dt * 18.0))
			h.pos = frame * h.loc
			h.vel = Vector3.ZERO
			h.busy = false
			continue
		# опорная рука отрывается от земли, как только тело ушло дальше длины руки
		if h.plant > 0.0 and h.goal.distance_to(global_position + Vector3.UP * 0.37) > 0.92:
			h.plant = 0.0
		if h.grip or (h.held and h.armed) or h.plant > 0.0:
			if h.grip:
				h.pos = h.anchor
			else:
				h.pos = h.pos.lerp(h.goal, minf(1.0, dt * (24.0 if h.held else 60.0)))
			h.loc = inv * h.pos
			h.busy = true
			continue
		if h.busy:
			# отрыв: рука по инерции уходит назад и вверх, как после настоящего толчка
			h.busy = false
			h.vel = inv.basis * (-velocity * 0.45) + Vector3((-0.7 if i == 0 else 0.7), 1.5, 0)
		var goal := _free_goal(i, inv.basis * wish) + _tremor(i)
		var pull := 150.0 if wish.length() > 0.1 else 95.0
		h.vel += ((goal - h.loc) * pull - h.vel * sqrt(pull) * 1.45 - push * 0.3) * dt
		h.loc += h.vel * dt
		# рука не длиннее себя самой и не проходит сквозь пол
		var root := Vector3(-0.16 if i == 0 else 0.16, 0.37, 0)
		h.loc = root + (h.loc - root).limit_length(0.8)
		if is_on_floor():
			h.loc.y = maxf(h.loc.y, 0.03)
		h.pos = frame * h.loc


## Живое дрожание: контроллеры никогда не висят в воздухе неподвижно.
func _tremor(i: int) -> Vector3:
	var t := _time + i * 37.0
	var slow := Vector3(sin(t * 0.83), sin(t * 1.27 + 1.0), sin(t * 0.61 + 2.0)) * 0.016
	var fast := Vector3(sin(t * 9.1), sin(t * 11.3), sin(t * 7.7)) * 0.0022
	return slow + fast


## Куда тянется свободная рука (в осях корпуса). wish - тоже в осях корпуса.
func _free_goal(i: int, wish: Vector3) -> Vector3:
	var s := -1.0 if i == 0 else 1.0
	if wish.length() > 0.1 and velocity.y > -4.0:
		if i == _side:      # следующая: занесена вперёд, а на снижении уже тянется к земле
			if velocity.y < 0.6 and not is_on_floor():
				return Vector3(0.24 * s, 0.1, -0.05) + wish * 0.6
			return Vector3(0.24 * s, 0.43, -0.05) + wish * 0.52
		return Vector3(0.36 * s, 0.3, 0.02) + wish * 0.12      # отработала: идёт по дуге сбоку
	if not is_on_floor() and absf(velocity.y) > 1.0:
		# в полёте: на взлёте руки внизу, на падении раскинуты и ищут опору
		var fall := clampf(-velocity.y * 0.12, -0.7, 1.0)
		return Vector3((0.36 + 0.26 * maxf(fall, 0.0)) * s, 0.24 + 0.26 * fall, -0.3)
	# стоит: локти согнуты, контроллеры перед животом, выше, если смотрит вверх
	var g := _rest_hand(i) + Vector3(0, clampf(pitch * 0.16, -0.08, 0.2), 0)
	if Voice.talking and i == 1:       # говорит и жестикулирует
		g += Vector3(sin(_time * 3.1) * 0.05, 0.13 + sin(_time * 4.3) * 0.05, -0.04)
	return g


# ===================== картинка =====================
func _process(dt: float) -> void:
	_note -= dt
	if _note <= 0.0:
		bubble.visible = false
	else:
		bubble.modulate.a = minf(1.0, _note)
		bubble.outline_modulate.a = bubble.modulate.a
	_voice_t -= dt
	# слабое свечение разгорается, когда вокруг темно
	_glow = move_toward(_glow, 1.0 if dark else 0.0, dt * 0.45)
	glow.light_energy = _glow * GLOW * (0.94 + 0.06 * sin(_time * 1.7))
	glow.visible = _glow > 0.0
	rig.mat.set_shader_parameter("glow", _glow * 0.03)
	_time += dt
	_shade()
	if not is_local:
		_lie = move_toward(_lie, 1.0 if prone() else 0.0, dt * 7.0)
	rig.lie = _lie
	if is_local:
		talk_icon.visible = third_person and Voice.talking
		if not stunned:
			_place_camera()
		rig.pose(dt, [hands[0].pos, hands[1].pos], [_holds(0), _holds(1)], pitch, velocity, yaw)
	elif _dying >= 0.0:
		_fall_under(dt)
	elif _got_state:
		var k := 1.0 - exp(-dt * 16.0)
		var old := global_position
		if old.distance_to(_net_pos) > 6.0:
			global_position = _net_pos
			for i in 2:
				hands[i].pos = _net_hands[i]
		else:
			global_position = old.lerp(_net_pos, k)
		_net_vel = _net_vel.lerp((global_position - old) / maxf(dt, 0.001), 0.2)
		rotation.y = lerp_angle(rotation.y, yaw, k)
		for i in 2:
			hands[i].pos = hands[i].pos.lerp(_net_hands[i], k)
		talk_icon.visible = _voice_t > 0.0
		rig.pose(dt, [hands[0].pos, hands[1].pos], [_net_flags & 1, _net_flags & 2], pitch, _net_vel, rotation.y)


## Чужого игрока поймали: замирает в T-позе и резко проваливается сквозь землю.
func die() -> void:
	_dying = 0.0
	stunned = true
	_die_pos = global_position
	bubble.visible = false


func _fall_under(dt: float) -> void:
	_dying += dt
	rig.t_pose()
	var k := maxf(_dying - 0.45, 0.0)
	global_position = _die_pos + Vector3.DOWN * 45.0 * k * k
	if _dying > DIE_TIME:
		rig.visible = false
		name_tag.visible = false


func _shade() -> void:
	var from := global_position + Vector3.UP * 0.3
	var hit := ray(from, from + Vector3.DOWN * 5.0)
	_blob.visible = not hit.is_empty()
	if hit:
		var n: Vector3 = hit.normal
		var x := n.cross(Vector3.BACK).normalized()
		_blob.global_transform = Transform3D(Basis(x, n, x.cross(n)), hit.position + n * 0.05)
		var h := clampf(global_position.y - hit.position.y, 0.0, 4.0)
		(_blob.material_override as ShaderMaterial).set_shader_parameter("dark", 0.62 - h * 0.14)


func _place_camera() -> void:
	var bas := look_basis()
	if third_person:
		var from := eye() + Vector3.UP * 0.25
		var to := from + bas.z * 2.6
		var hit := ray(from, to)
		cam.global_transform = Transform3D(bas, hit.position - bas.z * 0.15 if hit else to)
	else:
		# камера сидит на голове: чуть проседает при приземлении 
		cam.global_transform = Transform3D(bas, eye() + Vector3.UP * rig._squash * 0.55)


func apply_state(s: Array) -> void:
	if is_local:
		return
	if _dying >= 0.0:
		if _dying < DIE_TIME:         # последние пакеты с прежнего места
			return
		_dying = -1.0
		stunned = false
		rig.visible = true
		name_tag.visible = true
		_got_state = false
		_lie = 0.0
	_net_pos = s[0]
	yaw = s[1]
	pitch = s[2]
	_net_hands = [s[3], s[4]]
	_net_flags = s[5]
	if not _got_state:
		_got_state = true
		global_position = _net_pos
		hands[0].pos = s[3]
		hands[1].pos = s[4]
