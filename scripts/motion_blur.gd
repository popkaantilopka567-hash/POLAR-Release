class_name MotionBlur
extends MeshInstance3D
## Motion Blur. Живёт на камере и включён только во FREEDOM.

const SHUTTER := 0.032         # длина следа в секундах, больше - сильнее размытие

var freedom: Freedom
var _old := Projection.IDENTITY
var _old_at := Vector3.ZERO
var _old_beast := Vector3.ZERO
var _fresh := true


func _init() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	mesh = q
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/motion_blur.gdshader")
	m.render_priority = -100       # раньше прозрачных вещей: ореол и ник ложатся поверх
	material_override = m
	extra_cull_margin = 16000.0
	process_priority = 100         # после того, как камера встала на место
	visible = false


func enable(on: bool) -> void:
	if on != visible:
		visible = on
		_fresh = true


func _process(dt: float) -> void:
	if not visible or not freedom:
		return
	var cam: Camera3D = get_parent()
	var vp := cam.get_camera_projection() * Projection(cam.global_transform.affine_inverse())
	var beast := freedom.beast_at()
	if _fresh or cam.global_position.distance_to(_old_at) > 3.0:    # перенос - это не движение
		_old = vp
		_old_beast = beast
	_fresh = false
	var m: ShaderMaterial = material_override
	m.set_shader_parameter("now_vp", vp)
	m.set_shader_parameter("old_vp", _old)
	m.set_shader_parameter("beast", beast)
	var step := beast - _old_beast
	m.set_shader_parameter("beast_step", step if step.length() < 5.0 else Vector3.ZERO)
	m.set_shader_parameter("shutter", clampf(SHUTTER / maxf(dt, 0.001), 0.3, 6.0))
	_old = vp
	_old_at = cam.global_position
	_old_beast = beast
