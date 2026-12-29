class_name PlayerRig
extends Node3D
## Анимация игрока поверх скелета: IK рук, ладони по поверхности,
## разворот плеч за гребком, крен, приземление, дыхание, взгляд.
## Модель смотрит в +Z, поэтому узел модели развёрнут на 180 градусов.

const FUR := preload("res://shaders/fur.gdshader")
const PALM := 0.12
const FP_SHIFT := Vector2(-0.05, 0.15)   # вниз и назад от камеры, только для своего вида

var skel: Skeleton3D
var mat: ShaderMaterial
var b := {}
var rest := {}
var l1 := 0.342
var l2 := 0.357
var _body: MeshInstance3D
var _headless: MeshInstance3D  # тело без головы для вида от первого лица
var lean := Vector3.ZERO     # сглаженная скорость в локальных осях
var _t := randf() * 10.0
var _curl := [0.0, 0.0]
var probe := false            # искать поверхность под ладонями (у манекена не нужно)
var _contact := [0.0, 0.0]
var _normal := [Vector3.UP, Vector3.UP]
var _twist := 0.0
var _roll := 0.0
var _squash := 0.0
var _squash_v := 0.0
var _last_vy := 0.0
var _dip := 0.0
var lie := 0.0                # 1 - лежит лицом в пол
var torso := 0.0              # куда повёрнут корпус (мировой угол); голова обгоняет его
var _turning := false
var _shift := Vector3.ZERO
var _up_down := 0.0


func _ready() -> void:
	var model: Node3D = preload("res://assets/models/player.glb").instantiate()
	model.rotation.y = PI
	add_child(model)
	skel = model.find_child("Skeleton3D", true, false)
	for i in skel.get_bone_count():
		b[skel.get_bone_name(i)] = i
		rest[i] = skel.get_bone_global_rest(i)
	var mesh: MeshInstance3D = model.find_child("Player", true, false)
	mesh.extra_cull_margin = 2.0
	mat = ShaderMaterial.new()
	mat.shader = FUR
	mat.set_shader_parameter("tex", (mesh.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture)
	mesh.material_override = mat
	_body = mesh


## От первого лица: тело без головы, шея закрыта. Полное тело с головой остаётся только в тени.
func first_person(on: bool) -> void:
	if on and not _headless:
		_headless = MeshInstance3D.new()
		_headless.mesh = _without_head()
		_headless.skin = _body.skin
		_headless.material_override = mat
		_headless.extra_cull_margin = 2.0
		_headless.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.get_parent().add_child(_headless)
		_headless.transform = _body.transform
		_headless.skeleton = _headless.get_path_to(skel)
	if _headless:
		_headless.visible = on
	_shift = Vector3(0, FP_SHIFT.x, FP_SHIFT.y) if on else Vector3.ZERO
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Стягивает вершины головы в точку у основания шеи: дыры нет, изнанка не видна.
func _without_head() -> ArrayMesh:
	var arr := _body.mesh.surface_get_arrays(0)
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var per := bones.size() / verts.size()
	var neck := 0
	var names := []
	for i in _body.skin.get_bind_count():
		var n := String(_body.skin.get_bind_name(i))
		names.append(n if n else skel.get_bone_name(_body.skin.get_bind_bone(i)))
		if names[i] == "Neck":
			neck = i
	var top := _body.skin.get_bind_pose(neck).affine_inverse().origin + Vector3(0, 0.015, 0)
	for v in verts.size():
		var head := 0.0
		for k in per:
			if names[bones[v * per + k]] in ["Head", "Neck"]:
				head += weights[v * per + k]
		if head < 0.5:
			continue
		verts[v] = top
		for k in per:
			bones[v * per + k] = neck
			weights[v * per + k] = 1.0 if k == 0 else 0.0
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func set_fur(c: Color) -> void:
	mat.set_shader_parameter("fur", c)


func shoulder(side: int) -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(b["LeftUpperArm" if side == 0 else "RightUpperArm"]).origin


## hands - мировые точки ладоней, grips - держится ли рука, vel - скорость в мире.
## view - куда смотрит игрок. Без него (манекен) корпус всегда стоит прямо.
func pose(dt: float, hands: Array, grips: Array, pitch: float, vel: Vector3, view := NAN) -> void:
	_t += dt
	var ahead := 0.0
	if not is_nan(view):
		ahead = _follow(dt, view, vel)
		transform = Transform3D(Basis(Vector3.UP, -ahead), Basis(Vector3.UP, -ahead) * _shift)
	pitch *= 1.0 - lie
	if lie > 0.0:
		# валится вперёд на живот, голова впереди
		transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2 * lie), Vector3(0, 0.13 * lie, 0.4 * lie)) * transform
	_up_down = lerpf(_up_down, pitch, minf(1.0, dt * 10.0))
	var inv := global_transform.affine_inverse()
	var v := inv.basis * vel
	lean = lean.lerp(v, minf(1.0, dt * 9.0))
	# приземление: корпус проседает и пружинит обратно
	if _last_vy < -2.5 and vel.y > _last_vy + 2.0:
		_squash_v -= clampf(-_last_vy * 0.22, 0.0, 1.6)
	_last_vy = vel.y
	_squash_v += (-_squash * 190.0 - _squash_v * 17.0) * minf(dt, 0.03)
	_squash = clampf(_squash + _squash_v * minf(dt, 0.03), -0.09, 0.05)

	# схватился за землю на ходу - тело подаётся вниз, к руке
	var held := maxf(_contact[0] if grips[0] else 0.0, _contact[1] if grips[1] else 0.0)
	_dip = lerpf(_dip, 0.055 * held if Vector2(vel.x, vel.z).length() > 0.8 else 0.0, minf(1.0, dt * 16.0))
	var l: Vector3 = inv * hands[0]
	var r: Vector3 = inv * hands[1]
	var still := clampf(1.0 - lean.length() * 0.6, 0.0, 1.0)
	# плечи доворачиваются за рукой, которая ушла вперёд, корпус кренится к опорной
	_twist = lerpf(_twist, clampf((l.z - r.z) * 0.5, -0.5, 0.5), minf(1.0, dt * 14.0))
	_roll = lerpf(_roll, clampf((l.y - r.y) * 0.4, -0.22, 0.22) + clampf(lean.x * 0.04, -0.25, 0.25), minf(1.0, dt * 10.0))
	var sway := sin(_t * 0.9) * 0.025 * still
	var breathe := sin(_t * 2.1) * 0.012

	var hips := skel.get_bone_rest(b["Hips"])
	# В пространстве модели вперёд = +Z, вправо = -X.
	var tilt := Basis(Vector3.RIGHT, clampf(-lean.z * 0.05, -0.3, 0.42) + clampf(-pitch * 0.2, -0.25, 0.3)) \
		* Basis(Vector3.BACK, _roll + sway)
	skel.set_bone_pose_rotation(b["Hips"], (tilt * hips.basis).get_rotation_quaternion())
	skel.set_bone_pose_position(b["Hips"], hips.origin + Vector3(0, _squash - _dip, 0))
	var chest := Basis(Vector3.UP, _twist) * Basis(Vector3.RIGHT, -_squash * 2.5)
	skel.set_bone_pose_rotation(b["Chest"], chest.get_rotation_quaternion())
	skel.set_bone_pose_scale(b["Chest"], Vector3(1.0 + breathe, 1.0 + breathe, 1.0 + breathe * 2.5))
	# голова смотрит туда же, куда игрок, даже когда плечи повёрнуты
	var glance := Basis(Vector3.UP, ahead + (sin(_t * 0.37) * sin(_t * 0.23) * 0.35 * still if is_nan(view) else 0.0))
	var want := glance * Basis(Vector3.RIGHT, -pitch * 0.8) * Basis(Vector3.BACK, sin(_t * 0.7) * 0.03 - _roll * 0.35)
	var parent := skel.get_bone_global_pose(b["Neck"]).basis.orthonormalized()
	skel.set_bone_pose_rotation(b["Head"], (parent.inverse() * want).get_rotation_quaternion())
	skel.set_bone_pose_scale(b["Head"], Vector3.ONE)
	for i in 2:
		_touch(i, hands[i], dt)
		_arm(i, hands[i])
		_curl[i] = move_toward(_curl[i], 0.75 if grips[i] else 0.35 * (1.0 - _contact[i]), dt * 6.0)
		var pre := "Left" if i == 0 else "Right"
		var s := 1.0 if i == 0 else -1.0
		for bone in ["MiddleProximal", "ThumbProximal"]:
			var id: int = b[pre + bone]
			var q := skel.get_bone_rest(id).basis.get_rotation_quaternion()
			var ax := Vector3.RIGHT if bone == "MiddleProximal" else Vector3.BACK * s
			skel.set_bone_pose_rotation(id, q * Quaternion(ax, _curl[i] * (0.9 if bone == "MiddleProximal" else 0.5)))


## Все кости в исходном положении: руки в стороны.
func t_pose() -> void:
	lie = 0.0
	skel.reset_bone_poses()
	transform = Transform3D.IDENTITY


## Человек в шлеме сначала поворачивает голову, а плечи доворачивает, когда уже неудобно.
## Возвращает, на сколько голова обогнала корпус.
func _follow(dt: float, view: float, vel: Vector3) -> float:
	var off := wrapf(view - torso, -PI, PI)
	var speed := Vector2(vel.x, vel.z).length()
	if absf(off) > 0.62 or speed > 1.2:
		_turning = true
	elif absf(off) < 0.06:
		_turning = false
	if _turning:
		torso += off * (1.0 - exp(-dt * (9.0 if speed > 1.2 else 5.5)))
	off = clampf(wrapf(view - torso, -PI, PI), -1.05, 1.05)
	torso = wrapf(view - off, -PI, PI)
	return off


## Ищет поверхность под ладонью, чтобы положить её плашмя. Работает и у чужих игроков.
func _touch(i: int, hand: Vector3, dt: float) -> void:
	var on := 0.0
	if probe:
		var from := global_position + global_basis.y * 0.42
		var dir := hand - from
		var q := PhysicsRayQueryParameters3D.create(from, hand + dir.normalized() * 0.09, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit.normal != Vector3.ZERO:
			on = 1.0
			var n: Vector3 = skel.global_basis.inverse() * hit.normal
			_normal[i] = (_normal[i] as Vector3).lerp(n, 1.0 if _contact[i] < 0.05 else minf(1.0, dt * 20.0)).normalized()
	_contact[i] = move_toward(_contact[i], on, dt * 9.0)


func _arm(i: int, world_target: Vector3) -> void:
	var pre := "Left" if i == 0 else "Right"
	var up: int = b[pre + "UpperArm"]
	var lo: int = b[pre + "LowerArm"]
	var ha: int = b[pre + "Hand"]
	var side := 1.0 if i == 0 else -1.0
	var a := skel.get_bone_global_pose(up).origin
	var t := skel.global_transform.affine_inverse() * world_target
	var to := t - a
	if to.length() < 0.05:
		to = Vector3(side * 0.05, -0.05, 0.05)
	var dist := maxf(to.length() - PALM, 0.12)
	var dir := to.normalized()
	var k := maxf(1.0, dist / ((l1 + l2) * 0.985))   # длинные руки: чуть растягиваются
	var u := l1 * k
	var f := l2 * k
	dist = maxf(dist, absf(u - f) + 0.02)
	# свободные локти висят вниз, опорные смотрят наружу и назад
	var pole := Vector3(side * 0.45, -0.75, -0.5).lerp(Vector3(side * 0.9, 0.25, -0.8), _contact[i])
	pole = (pole - dir * pole.dot(dir)).normalized()
	var ca := clampf((u * u + dist * dist - f * f) / (2.0 * u * dist), -1.0, 1.0)
	var elbow := a + (dir * ca + pole * sqrt(1.0 - ca * ca)) * u
	var wrist := a + dir * dist
	var c: float = smoothstep(0.0, 1.0, _contact[i])
	var n: Vector3 = _normal[i]
	var fingers := Vector3(0, 0, 1) + Vector3.UP * 0.6 + dir * 0.4
	fingers = fingers - n * fingers.dot(n)
	if fingers.length() < 0.1:
		c = 0.0
	else:
		# ладонь лежит на поверхности: запястье чуть выше и позади точки касания
		fingers = fingers.normalized()
		wrist = wrist.lerp(t + n * 0.045 - fingers * 0.07, c)
		var w := wrist - a
		var wd := clampf(w.length(), absf(u - f) + 0.02, (u + f) * 0.999)
		var wn := w.normalized()
		pole = (pole - wn * pole.dot(wn)).normalized()
		ca = clampf((u * u + wd * wd - f * f) / (2.0 * u * wd), -1.0, 1.0)
		elbow = a + (wn * ca + pole * sqrt(1.0 - ca * ca)) * u
	_aim(up, a, elbow - a, pole)
	_aim(lo, elbow, wrist - elbow, pole)
	# свободная кисть держится как на контроллере: пальцы вперёд, большой палец вверх, ладонь внутрь
	var r: Transform3D = rest[ha]
	var look := Vector3(0, sin(_up_down * 0.8), cos(_up_down * 0.8))
	var ahead := (dir * 0.75 + look * 0.8).normalized()
	var back := Vector3(side * 0.85, 0.5, -0.1)
	back = (back - ahead * back.dot(ahead)).normalized()
	var free := _hand(r, ahead, back)
	if c > 0.0:
		free = free.slerp(_hand(r, fingers, n), c)
	skel.set_bone_global_pose(ha, Transform3D(free, wrist))


func _hand(r: Transform3D, fingers: Vector3, back: Vector3) -> Basis:
	return (_frame(fingers, back) * _frame(r.basis.y.normalized(), Vector3(0, 0, -1)).inverse() * r.basis.orthonormalized()).orthonormalized()


func _aim(id: int, origin: Vector3, dir: Vector3, pole: Vector3) -> void:
	var r: Transform3D = rest[id]
	var from := _frame(r.basis.y.normalized(), Vector3(0, 0, -1))
	var to := _frame(dir.normalized(), pole)
	skel.set_bone_global_pose(id, Transform3D(to * from.inverse() * r.basis.orthonormalized(), origin))


func _frame(y: Vector3, hint: Vector3) -> Basis:
	var x := y.cross(hint).normalized()
	return Basis(x, y, x.cross(y))
