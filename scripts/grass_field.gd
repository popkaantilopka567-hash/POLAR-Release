class_name GrassField
extends Node3D
## Рассыпает траву из grass.png. Чисто визуальная, без коллизий. У всех игроков одинаковая (seed).

@export var area := Vector2(180, 180)
@export var chunk := 20.0
@export var per_chunk := 260
@export var height := Vector2(0.16, 0.42)
@export var field_seed := 11
@export var view_dist := 58.0
## Круги без травы: x, z, радиус
@export var holes: Array[Vector3] = []
var _mat: ShaderMaterial


func _ready() -> void:
	var mesh := cross_mesh(Vector2(1, 1))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/cutout.gdshader")
	mat.set_shader_parameter("tex", preload("res://assets/sprites/grass.png"))
	mat.set_shader_parameter("sway", 0.05)
	mat.set_shader_parameter("pixels", 40.0)
	_mat = mat
	add_to_group("wind")
	mesh.surface_set_material(0, mat)
	var rng := RandomNumberGenerator.new()
	rng.seed = field_seed
	var nx := int(area.x / chunk)
	var nz := int(area.y / chunk)
	for cx in nx:
		for cz in nz:
			var c := Vector3((cx + 0.5) * chunk - area.x / 2, 0, (cz + 0.5) * chunk - area.y / 2)
			var list: Array[Transform3D] = []
			for k in per_chunk:
				var p := Vector3(rng.randf_range(-0.5, 0.5) * chunk, 0, rng.randf_range(-0.5, 0.5) * chunk)
				var h := rng.randf_range(height.x, height.y)
				var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(h * 1.25, h, h * 1.25))
				var w := c + p
				p.y = Terrain.height(w.x, w.z) - 0.02
				var ok := true
				for o in holes:
					ok = ok and Vector2(w.x - o.x, w.z - o.y).length() > o.z
				if ok:
					list.append(Transform3D(b, p))
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = list.size()
			for k in list.size():
				mm.set_instance_transform(k, list[k])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.position = c
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = view_dist
			add_child(mi)


func set_wind(k: float) -> void:
	_mat.set_shader_parameter("sway", 0.05 * k)


## Маленький участок другой травы. skin - чужая текстура, tint - сдвиг цвета.
static func patch(center: Vector3, radius: float, seed_: int, skin: Texture2D, tint: Color) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var mesh := cross_mesh(Vector2(1, 1))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/cutout.gdshader")
	mat.set_shader_parameter("tex", preload("res://assets/sprites/grass.png"))
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("pixels", 40.0)
	if skin:
		mat.set_shader_parameter("skin", skin)
		mat.set_shader_parameter("skin_on", 1.0)
	mesh.surface_set_material(0, mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = int(radius * radius * 5.0)
	for i in mm.instance_count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radius
		var h := rng.randf_range(0.24, 0.46)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(h * 1.25, h, h * 1.25)), Vector3(cos(a) * r, Terrain.height(center.x + cos(a) * r, center.z + sin(a) * r) - center.y, sin(a) * r)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Две плоскости крест-накрест, низ в нуле.
static func cross_mesh(size: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in 2:
		var d := (Vector3.RIGHT if q == 0 else Vector3.BACK) * size.x / 2
		var up := Vector3.UP * size.y
		for v in [[-d, 0, 1], [d, 1, 1], [d + up, 1, 0], [-d, 0, 1], [d + up, 1, 0], [-d + up, 0, 0]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v[1], v[2]))
			st.add_vertex(v[0])
	return st.commit()
