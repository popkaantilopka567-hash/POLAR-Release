class_name Terrain
extends RefCounted
## Рельеф поля. Одна и та же функция высоты у карты, травы, монстра, событий и теней.

static var active := true            # на тестовом полигоне земля плоская
const STEP := 2.5
## Ровные площадки: x, z, радиус (старт, компьютер, место для запоминания)
const FLAT := [Vector3(0, 46, 5), Vector3(-8, 39, 4.5), Vector3(-14, 57, 4.5)]
const RADIUS := 72.0                 # дальше игрок не пройдёт
const SUN := Vector3(-52, 38, 0)     # поворот солнца, по нему ложатся тени


static func _raw(x: float, z: float) -> float:
	var h := 1.9 * sin(x * 0.085 + 0.6) * cos(z * 0.07 - 0.4) + 1.2 * sin((x + z) * 0.105 + 2.0) + 0.3 * sin(x * 0.31) * sin(z * 0.27 + 1.0)
	for f: Vector3 in FLAT:
		h *= smoothstep(f.z, f.z + 10.0, Vector2(x - f.x, z - f.y).length())
	return h


## Высота земли в точке. Совпадает с треугольниками меша, поэтому ничего не висит и не тонет.
static func height(x: float, z: float) -> float:
	if not active:
		return 0.0
	var i := floorf(x / STEP)
	var j := floorf(z / STEP)
	var u := x / STEP - i
	var v := z / STEP - j
	var b := _raw((i + 1) * STEP, j * STEP)
	var c := _raw(i * STEP, (j + 1) * STEP)
	if u + v < 1.0:
		var a := _raw(i * STEP, j * STEP)
		return a + (b - a) * u + (c - a) * v
	var d := _raw((i + 1) * STEP, (j + 1) * STEP)
	return d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)


static func on(p: Vector3, lift := 0.0) -> Vector3:
	return Vector3(p.x, height(p.x, p.z) + lift, p.z)


static func normal(x: float, z: float) -> Vector3:
	return Vector3(height(x - 1, z) - height(x + 1, z), 2.0, height(x, z - 1) - height(x, z + 1)).normalized()


## Кусок земли по сетке: от клетки (i0, j0) размером ni на nj клеток.
static func chunk(i0: int, j0: int, ni: int, nj: int, lift := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nj + 1:
		for i in ni + 1:
			var x := (i0 + i) * STEP
			var z := (j0 + j) * STEP
			st.set_normal(normal(x, z))
			st.set_uv(Vector2(x, z))
			st.add_vertex(Vector3(x, height(x, z) + lift, z))
	for j in nj:
		for i in ni:
			var a := j * (ni + 1) + i
			var c := a + ni + 1
			for k in [a, a + 1, c, a + 1, c + 1, c]:
				st.add_index(k)
	return st.commit()


## Лоскут, который облегает землю: center в мире, вершины относительно него.
static func sheet(center: Vector3, along: Vector3, across: Vector3, seg: int, lift: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in seg + 1:
		for i in seg + 1:
			var u := float(i) / seg
			var v := float(j) / seg
			var p := along * v + across * (u - 0.5)
			var w := center + p
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u, 1.0 - v))
			st.add_vertex(Vector3(p.x, height(w.x, w.z) - center.y + lift, p.z))
	for j in seg:
		for i in seg:
			var a := j * (seg + 1) + i
			var c := a + seg + 1
			for k in [a, a + 1, c, a + 1, c + 1, c]:
				st.add_index(k)
	return st.commit()


## Тень дерева, заранее уложенная на землю. wrong - падает не в ту сторону.
static func tree_shadow(base: Vector3, tree: Vector2, wrong := false) -> ArrayMesh:
	var sun := Basis.from_euler(SUN * PI / 180.0).z
	var away := -Vector3(sun.x, 0, sun.z)
	var long := tree.y * away.length() / sun.y
	away = away.normalized()
	if wrong:
		away = -away
	var ground := on(base)
	ground.y = base.y
	return sheet(ground, away * long, away.cross(Vector3.UP) * tree.x, clampi(int(tree.x * 1.6), 2, 24), 0.045)
