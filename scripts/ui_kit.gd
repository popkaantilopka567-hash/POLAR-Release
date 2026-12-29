class_name UiKit
extends RefCounted
## Детали интерфейса в духе сайтов и программ начала 2000-х:
## металлические панели, глянцевые кнопки, утопленные поля. Всё рисуется кодом.

const INK := Color(0.95, 0.97, 1.0)
const DIM := Color(0.95, 0.97, 1.0, 0.6)
const NAVY := Color(0.04, 0.16, 0.38)
const GREEN := Color(0.13, 0.62, 0.16)
const BLUE := Color(0.16, 0.42, 0.78)
const STEEL := Color(0.55, 0.68, 0.76)
const GREY := Color(0.55, 0.56, 0.6)
const PINK := Color(0.86, 0.26, 0.56)
const ORANGE := Color(0.96, 0.6, 0.1)

## Шрифт автора. Чего в нём нет (русские буквы, часть знаков), берётся из Pangolin.
static var sans: Font = load("res://materials/font_polar.tres")
static var italic: Font = load("res://materials/font_polar_bold.tres")


static func put(parent: Node, c: Control, r: Rect2) -> Control:
	parent.add_child(c)
	c.position = r.position
	c.size = r.size
	return c


static func rect(parent: Node, r: Rect2, c: Color) -> ColorRect:
	var q := ColorRect.new()
	q.color = c
	q.mouse_filter = Control.MOUSE_FILTER_IGNORE
	put(parent, q, r)
	return q


static func text(parent: Node, s: String, pos: Vector2, size := 11, c := INK, w := 0.0, f: Font = null) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", f if f else sans)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if w > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	put(parent, l, Rect2(pos, Vector2(w, 0)))
	return l


static func edit(parent: Node, s: String, r: Rect2, limit: int, hint := "") -> LineEdit:
	var e := LineEdit.new()
	e.text = s
	e.max_length = limit
	e.placeholder_text = hint
	e.add_theme_font_override("font", sans)
	e.add_theme_font_size_override("font_size", 11)
	e.add_theme_color_override("font_color", Color.BLACK)
	e.add_theme_color_override("caret_color", Color.BLACK)
	e.add_theme_color_override("font_placeholder_color", Color(0, 0, 0, 0.42))
	e.add_theme_color_override("selection_color", Color(0.2, 0.42, 0.78, 0.5))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.border_color = Color(0.36, 0.45, 0.56)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	for st in ["normal", "focus"]:
		e.add_theme_stylebox_override(st, sb)
	put(parent, e, r)
	return e


# ---------- рисование ----------
static func corners(r: Rect2, tl: float, top_r: float, br: float, bl: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var list := [[r.position + Vector2(tl, tl), tl, PI], [Vector2(r.end.x - top_r, r.position.y + top_r), top_r, PI * 1.5],
		[r.end - Vector2(br, br), br, 0.0], [Vector2(r.position.x + bl, r.end.y - bl), bl, PI * 0.5]]
	for c in list:
		var n := 8 if c[1] > 0.5 else 0
		for i in n + 1:
			var a: float = c[2] + (PI * 0.5 * i / n if n else 0.0)
			out.append(c[0] + Vector2(cos(a), sin(a)) * c[1])
	return out


## Скруглённая фигура с вертикальным переходом цвета.
static func grad(ci: CanvasItem, pts: PackedVector2Array, top: Color, bottom: Color) -> void:
	var y0 := INF
	var y1 := -INF
	for p in pts:
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(top.lerp(bottom, (p.y - y0) / maxf(y1 - y0, 0.01)))
	ci.draw_polygon(pts, cols)


static func line(ci: CanvasItem, pts: PackedVector2Array, c: Color, w := 1.0) -> void:
	var p := pts.duplicate()
	p.append(pts[0])
	ci.draw_polyline(p, c, w, true)


## Глянцевая кнопка. shape: углы tl, tr, br, bl в долях половины высоты.
class Gloss extends BaseButton:
	var text := "":
		set(v):
			text = v
			queue_redraw()
	var tone := UiKit.GREEN
	var shape := Vector4(0.5, 0.5, 0.5, 0.5)
	var px := 13
	var font: Font = UiKit.italic
	var _hot := false

	func _init() -> void:
		focus_mode = FOCUS_NONE
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		mouse_entered.connect(func(): _hot = true; queue_redraw())
		mouse_exited.connect(func(): _hot = false; queue_redraw())
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)

	func _ready() -> void:
		pressed.connect(Sfx.ui_click)

	func _pts(r: Rect2) -> PackedVector2Array:
		var k := r.size.y / 2.0
		return UiKit.corners(r, shape.x * k, shape.y * k, shape.z * k, shape.w * k)

	func _draw() -> void:
		var down := button_pressed
		var c := tone.lightened(0.16) if _hot else tone
		var r := Rect2(Vector2.ZERO, size)
		UiKit.grad(self, _pts(Rect2(Vector2(1, 2), size)), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.15))
		UiKit.grad(self, _pts(r), c.darkened(0.6), c.darkened(0.4))
		UiKit.grad(self, _pts(r.grow(-1.0)), c.lightened(0.55), c.darkened(0.25))
		var body := _pts(r.grow(-2.0))
		if down:
			UiKit.grad(self, body, c.darkened(0.45), c)
		else:
			UiKit.grad(self, body, c.darkened(0.22), c.lightened(0.38))
			var g := Rect2(4, 2.5, size.x - 8, size.y * 0.4)
			UiKit.grad(self, _pts(g), Color(1, 1, 1, 0.72), Color(1, 1, 1, 0.12))
		var dark := tone.get_luminance() > 0.55
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at := Vector2((size.x - w) / 2, (size.y + font.get_ascent(px) - font.get_descent(px)) / 2) + (Vector2(1, 1) if down else Vector2.ZERO)
		draw_string(font, at + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(1, 1, 1, 0.6) if dark else Color(0, 0, 0, 0.55))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiKit.NAVY if dark else Color.WHITE)


## Металлическая панель с синей шапкой.
class Board extends Control:
	var title := ""
	const HEAD := 20.0

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var edge := Color(0.2, 0.27, 0.35)
		UiKit.grad(self, UiKit.corners(Rect2(Vector2(2, 3), size), 9, 9, 4, 4), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.35))
		UiKit.grad(self, UiKit.corners(r, 9, 9, 4, 4), Color(0.94, 0.96, 0.98), Color(0.58, 0.64, 0.7))
		UiKit.line(self, UiKit.corners(r, 9, 9, 4, 4), edge, 1.0)
		var inner := Rect2(5, HEAD + 3, size.x - 10, size.y - HEAD - 8)
		UiKit.grad(self, UiKit.corners(inner, 0, 0, 4, 4), Color(0.99, 1.0, 1.0), Color(0.8, 0.86, 0.92))
		UiKit.line(self, UiKit.corners(inner, 0, 0, 4, 4), Color(0.45, 0.53, 0.62))
		# шапка: дуга с бликом
		var h := UiKit.corners(Rect2(2, 2, size.x - 4, HEAD), 8, 8, 0, 0)
		UiKit.grad(self, h, Color(0.12, 0.24, 0.42), Color(0.42, 0.62, 0.8))
		UiKit.grad(self, UiKit.corners(Rect2(6, 3, size.x - 12, HEAD * 0.42), 5, 5, 2, 2), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.08))
		UiKit.line(self, h, Color(0.07, 0.14, 0.26))
		for i in 3:
			draw_circle(Vector2(size.x - 11 - i * 8, 2 + HEAD / 2), 2.6, Color(0.05, 0.1, 0.2))
			draw_circle(Vector2(size.x - 11 - i * 8, 1.6 + HEAD / 2), 1.8, Color(0.75, 0.86, 0.95))
		var f := UiKit.italic
		draw_string(f, Vector2(12, 18), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0, 0, 0, 0.6))
		draw_string(f, Vector2(11, 17), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)


## Ползунок: утопленная дорожка и синяя глянцевая ручка.
class Slide extends Control:
	signal changed(v: float)
	var lo := 0.0
	var hi := 1.0
	var value := 0.5
	var _drag := false

	func _init() -> void:
		mouse_default_cursor_shape = CURSOR_POINTING_HAND

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
			if e.pressed:
				_pull(e.position.x)
			else:
				Sfx.ui_click()
		elif e is InputEventMouseMotion and _drag:
			_pull(e.position.x)

	func _pull(x: float) -> void:
		value = lerpf(lo, hi, clampf((x - 8) / (size.x - 16), 0.0, 1.0))
		changed.emit(value)
		queue_redraw()

	func _draw() -> void:
		var y := size.y / 2
		var k := clampf((value - lo) / (hi - lo), 0.0, 1.0)
		var x := 8 + (size.x - 16) * k
		UiKit.grad(self, UiKit.corners(Rect2(0, y - 3, size.x, 6), 3, 3, 3, 3), Color(0.42, 0.5, 0.58), Color(0.93, 0.96, 0.98))
		if k > 0.02:
			UiKit.grad(self, UiKit.corners(Rect2(1, y - 2, x - 1, 4), 2, 2, 2, 2), Color(0.55, 0.8, 1.0), Color(0.12, 0.38, 0.75))
		for i in 11:
			var tx := 8 + (size.x - 16) * i / 10.0
			draw_line(Vector2(tx, y + 6), Vector2(tx, y + 8), Color(0.4, 0.48, 0.58), 1.0)
		var r := Rect2(x - 5, y - 7, 10, 14)
		UiKit.grad(self, UiKit.corners(r, 3, 3, 3, 3), Color(0.08, 0.2, 0.42), Color(0.08, 0.2, 0.42))
		UiKit.grad(self, UiKit.corners(r.grow(-1.0), 3, 3, 3, 3), Color(0.2, 0.45, 0.8), Color(0.62, 0.84, 1.0))
		UiKit.grad(self, UiKit.corners(Rect2(x - 3, y - 5, 6, 5), 2, 2, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.2))


## Галочка в утопленном квадрате.
class Tick extends BaseButton:
	var text := ""

	func _init(on := false) -> void:
		toggle_mode = true
		button_pressed = on
		focus_mode = FOCUS_NONE
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _ready() -> void:
		toggled.connect(func(_v): Sfx.ui_click(); queue_redraw())

	func _draw() -> void:
		var y := size.y / 2
		var q := Rect2(1, y - 6, 12, 12)
		UiKit.grad(self, UiKit.corners(q, 2, 2, 2, 2), Color(0.8, 0.86, 0.9), Color.WHITE)
		UiKit.line(self, UiKit.corners(q, 2, 2, 2, 2), Color(0.2, 0.34, 0.52), 1.0)
		if button_pressed:
			draw_polyline(PackedVector2Array([Vector2(4, y), Vector2(6, y + 3), Vector2(11, y - 4)]), Color(0.1, 0.55, 0.12), 2.0, true)
		draw_string(UiKit.sans, Vector2(19, y + 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.1, 0.35, 0.75) if is_hovered() else Color.BLACK)


## Логотип из GIF: 74 кадра в листе 10 на 8.
class Logo extends TextureRect:
	var _t := 0.0
	var _a := AtlasTexture.new()

	func _init() -> void:
		_a.atlas = load("res://assets/ui/title_sheet.png")
		_a.region = Rect2(0, 0, 85, 43)
		texture = _a
		expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mouse_filter = MOUSE_FILTER_IGNORE

	func _process(dt: float) -> void:
		_t = fmod(_t + dt * 50.0, 74.0)
		var i := int(_t)
		_a.region.position = Vector2(i % 10 * 85, i / 10 * 43)
