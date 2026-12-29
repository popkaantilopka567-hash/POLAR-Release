class_name HudExtra
extends RefCounted
## Телевизор безопасности и таймер FREEDOM.


## Телевизор висит на проводах сверху. Опускается, качается, улетает обратно.
class Tv extends Control:
	const PICS := ["safe", "default", "danger"]
	const SHOWN := -34.0           # провода уходят за край экрана
	const HIDDEN := -150.0
	var state := -1                # -1 - спрятан, 0 далеко, 1 не так далеко, 2 рядом или услышал
	var _tex := []
	var _y := HIDDEN
	var _v := 0.0
	var _pic := 0
	var _noise := 0.0
	var _t := 0.0

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		for n in PICS:
			_tex.append(load("res://assets/ui/tv_%s.png" % n))

	func show_state(s: int) -> void:
		if s == state:
			return
		if s >= 0 and s != _pic:
			_pic = s
			_noise = 0.28           # помехи при смене картинки
		if state < 0 and s >= 0:
			_v = 0.0
		state = s

	func is_out() -> bool:
		return _y > HIDDEN + 1.0

	func _process(dt: float) -> void:
		_t += dt
		_noise -= dt
		dt = minf(dt, 0.03)
		if state >= 0:
			# падает на проводах и пружинит
			_v += ((SHOWN - _y) * 90.0 - _v * 8.0) * dt
		else:
			_v = -330.0
		_y = maxf(_y + _v * dt, HIDDEN)
		visible = is_out()
		if visible:
			queue_redraw()

	func _draw() -> void:
		var tex: Texture2D = _tex[_pic]
		var s := Vector2(tex.get_size()) * 2.0
		var shake := Vector2.ZERO
		if _pic == 2 and state >= 0:
			shake = Vector2(randi_range(-1, 1), randi_range(-1, 1))
		var tilt := sin(_t * 1.3) * 0.018 + _v * 0.00025
		draw_set_transform(Vector2(size.x / 2, -40).round(), tilt)
		var r := Rect2(Vector2(-s.x / 2, 40 + _y) + shake, s)
		draw_texture_rect(tex, r, false)
		if _noise > 0.0:
			# экран внутри рамки, доли от картинки
			var scr := Rect2(r.position + s * Vector2(0.11, 0.6), s * Vector2(0.76, 0.32))
			for i in 90:
				var at := scr.position + Vector2(randf() * scr.size.x, randf() * scr.size.y)
				draw_rect(Rect2(at.floor(), Vector2(randi_range(2, 9), 2)), Color(1, 1, 1, randf() * 0.7))


## Таймер: с каждым забегом цифры сильнее ломаются и заливаются кровью.
class Clock extends Control:
	var on := false
	var seconds := 0.0
	var ruin := 0.0
	var _t := 0.0
	var _drips := []

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		for i in 26:
			_drips.append([randf(), randf_range(0.3, 1.0), randf_range(0.5, 1.4)])

	func _process(dt: float) -> void:
		visible = on
		if on:
			_t += dt
			queue_redraw()

	func _draw() -> void:
		var f := UiKit.italic
		var px := 34
		var whole := int(ceilf(seconds))
		var s := "%02d:%02d" % [whole / 60, whole % 60]
		var ink := Color(0.96, 0.95, 0.9).lerp(Color(0.72, 0.0, 0.02), minf(ruin * 1.5, 1.0))
		var hot := ruin if seconds > 0.0 else maxf(ruin, 0.35)
		var step := floorf(_t * (6.0 + hot * 14.0))
		var w := 0.0
		for ch in s:
			w += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 3
		var x := (size.x - w) / 2
		var base := 44.0
		# потёки под цифрами
		for d in _drips.slice(0, int(ruin * 26)):
			var dx: float = x + d[0] * w
			var len_: float = (6.0 + 46.0 * ruin * d[1]) * minf(1.0, _t * 0.25 * d[2])
			draw_rect(Rect2(floorf(dx), base - 8, 2, len_), Color(0.5, 0.0, 0.01, 0.95))
			draw_rect(Rect2(floorf(dx) - 1, base - 10 + len_, 4, 3), Color(0.6, 0.0, 0.01, 0.95))
		for i in s.length():
			var r := func(k: float) -> float: return fposmod(sin((i + 1) * 12.9 + k * 78.2 + step * 3.1) * 4375.5, 1.0) - 0.5
			var cw := f.get_string_size(s[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var at := Vector2(x + cw / 2, base) + Vector2(r.call(1.0), r.call(2.0)) * 16.0 * hot
			var rot: float = r.call(3.0) * 0.9 * hot
			var sc := Vector2(1.0 + r.call(4.0) * 1.1 * hot, 1.0 + r.call(5.0) * 1.7 * hot)
			for g in 1 + int(hot * 3.0):              # двоится
				var off := Vector2(r.call(6.0 + g), r.call(9.0 + g)) * 14.0 * hot * minf(g, 1)
				draw_set_transform(at + off, rot, sc)
				var c := ink if g == 0 else Color(0.8, 0.0, 0.0, 0.35)
				draw_string_outline(f, Vector2(-cw / 2, 0), s[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, 12, Color(0, 0, 0, 0.9 if g == 0 else 0.0))
				draw_string(f, Vector2(-cw / 2, 0), s[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)
			x += cw + 3
		draw_set_transform(Vector2.ZERO)
