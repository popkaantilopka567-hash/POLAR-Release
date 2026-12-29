class_name Lighter
extends Node3D
## Зажигалка. Во FREEDOM возвращает обратно, в тесном месте ведёт в home. Нужно коснуться рукой.

const TOUCH := 0.42            # на каком расстоянии от неё считается касание

var flame := 1.0
var beacon := false            # далёкое свечение над ней
var _light: OmniLight3D
var _fire: ShaderMaterial


func _ready() -> void:
	var steel := Color(0.62, 0.6, 0.57)
	_box(Vector3(0.2, 0.26, 0.09), Vector3(0, 0.13, 0), steel)
	_box(Vector3(0.206, 0.012, 0.096), Vector3(0, 0.255, 0), Color(0.3, 0.28, 0.26))
	_box(Vector3(0.13, 0.075, 0.06), Vector3(0.015, 0.297, 0), Color(0.42, 0.4, 0.37))   # сетка вокруг фитиля
	for i in 3:
		_box(Vector3(0.016, 0.02, 0.064), Vector3(-0.02 + i * 0.035, 0.305, 0), Color(0.05, 0.04, 0.04))
	var lid := _box(Vector3(0.2, 0.11, 0.09), Vector3(-0.185, 0.29, 0), steel)            # откинутая крышка
	lid.rotation.z = 1.9
	var wheel := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.026
	c.bottom_radius = 0.026
	c.height = 0.04
	c.radial_segments = 8
	wheel.mesh = c
	wheel.rotation.x = PI / 2
	wheel.position = Vector3(-0.065, 0.31, 0)
	wheel.material_override = _paint(Color(0.35, 0.33, 0.3))
	add_child(wheel)
	var f := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.17, 0.27)
	f.mesh = q
	f.position = Vector3(0.015, 0.45, 0)
	_fire = ShaderMaterial.new()
	_fire.shader = preload("res://shaders/flame.gdshader")
	f.material_override = _fire
	add_child(f)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.62, 0.3)
	_light.omni_range = 3.5
	_light.position = Vector3(0.1, 0.55, 0.35)
	add_child(_light)
	if beacon:
		var g := MeshInstance3D.new()
		var gq := QuadMesh.new()
		gq.size = Vector2(64, 64)
		g.mesh = gq
		g.position = Vector3(0, 3.0, 0)
		var gm := ShaderMaterial.new()
		gm.shader = preload("res://shaders/glow.gdshader")
		g.material_override = gm
		add_child(g)


func _process(_dt: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	flame = 0.85 + 0.1 * sin(t * 11.0) + 0.07 * sin(t * 27.0 + 1.0)
	_light.light_energy = flame * 1.3
	_fire.set_shader_parameter("power", flame * 1.5)


func touched_by(p: Player) -> bool:
	var at := global_position + Vector3.UP * 0.2
	for h in p.hands:
		if h.pos.distance_to(at) < TOUCH:
			return true
	# или просто налетел на неё
	return p.global_position.distance_to(global_position) < 0.4


func _box(size: Vector3, at: Vector3, c: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = at
	m.material_override = _paint(c)
	add_child(m)
	return m


func _paint(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	return m
