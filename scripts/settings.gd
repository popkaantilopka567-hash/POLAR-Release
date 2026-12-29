extends Control
## Esc. Настройки поверх живой игры: мир за ними продолжает жить.

signal resume
signal connect_to(address: String)
signal leave_world

const SAVE := "user://settings.cfg"
const W := 640.0
const H := 360.0

var sensitivity := 0.0022
var _ip_saved := ""
var _full := false
var _box: Control
var _name: LineEdit
var _ip: LineEdit
var _status: Label
var _world_btn: UiKit.Gloss
var _upnp_btn: UiKit.Gloss
var _hint: Label
var _online: Label
var _top: Control
var _at: Control                  # куда сейчас добавляются детали
var _pages: Array[Control] = []


func _ready() -> void:
	_load()
	UiKit.rect(self, Rect2(0, 0, 10, 10), Color(0.02, 0.05, 0.12, 0.25)).set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_top = Control.new()
	_top.mouse_filter = MOUSE_FILTER_IGNORE
	_top.draw.connect(_draw_top)
	add_child(_top)
	_box = Control.new()
	_box.mouse_filter = MOUSE_FILTER_IGNORE
	UiKit.put(self, _box, Rect2(0, 0, W, H))
	_at = _box
	resized.connect(_layout)
	_layout()

	# шапка
	UiKit.put(_box, UiKit.Logo.new(), Rect2(12, 4, 85, 43))
	_text("SETTINGS", Vector2(112, 8), 16, Color.WHITE, 0.0, UiKit.italic)
	_hint = _text("", Vector2(112, 30), 11, Color(0.85, 0.93, 1.0))
	_btn("Go back", Rect2(478, 14, 86, 24), UiKit.GREEN, func(): resume.emit(), 14, Vector4(0.5, 0.5, 0.5, 0.5))
	_btn("Quit", Rect2(572, 14, 56, 24), UiKit.PINK, func(): get_tree().quit(), 14, Vector4(1, 0.2, 1, 0.2))

	# вкладки
	var tones := [UiKit.BLUE, UiKit.STEEL, UiKit.ORANGE, UiKit.GREY]
	for i in 4:
		var n: String = ["Player", "Sound", "Friends", "Controls"][i]
		_btn(n, Rect2(12, 70 + i * 30, 84, 25), tones[i], show_page.bind(i), 13, Vector4(0.9, 0.25, 0.25, 0.9))

	_page("Player", Vector2(250, 120))
	_text("Name:", Vector2(14, 34), 11, Color.BLACK)
	_name = UiKit.edit(_at, Net.my_name, Rect2(62, 31, 172, 20), 16)
	_name.text_submitted.connect(func(_x): apply())
	_text("Mouse:", Vector2(14, 62), 11, Color.BLACK)
	_slide(Rect2(62, 58, 172, 20), 0.0006, 0.006, sensitivity, func(v): sensitivity = v)
	_tick("Full screen", Rect2(14, 88, 200, 18), _full, _fullscreen)

	_page("Sound", Vector2(250, 120))
	_text("Volume:", Vector2(14, 34), 11, Color.BLACK)
	_slide(Rect2(62, 30, 172, 20), 0.0, 1.0, db_to_linear(AudioServer.get_bus_volume_db(0)),
		func(v): AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001))))
	_tick("Microphone is always on", Rect2(14, 60, 220, 18), Voice.open_mic, func(v): Voice.open_mic = v)
	_tick("Hear myself (mic test)", Rect2(14, 84, 220, 18), false, func(v): Voice.hear_self = v)

	_page("Friends", Vector2(292, 236))
	_text("Address:", Vector2(14, 34), 11, Color.BLACK)
	_ip = UiKit.edit(_at, _ip_saved, Rect2(66, 31, 134, 20), 64, "192.168.0.5")
	_ip.text_submitted.connect(func(_x): _connect())
	_btn("Connect", Rect2(206, 30, 72, 22), UiKit.BLUE, _connect, 13, Vector4(0.4, 0.4, 0.4, 0.4))
	_world_btn = _btn("", Rect2(14, 62, 264, 24), UiKit.STEEL, _toggle_world, 13, Vector4(0.9, 0.9, 0.3, 0.3))
	_upnp_btn = _btn("Internet too (UPnP)", Rect2(14, 92, 134, 20), UiKit.ORANGE,
		func(): _upnp_btn.visible = false; say("asking the router..."); Net.upnp_open(), 11, Vector4(1, 1, 1, 1))
	_status = _text("", Vector2(14, 118), 11, UiKit.NAVY, 264.0)
	_online = _text("", Vector2(14, 164), 11, Color.BLACK, 264.0)

	_page("Controls", Vector2(292, 236))
	var keys := [["WASD", "run on your hands"], ["SPACE", "push off, hold to bounce"], ["LMB / RMB", "grab, then move the mouse"], ["W / S", "while grabbing: closer, away"], ["W + look up", "climb a tree"],
		["SHIFT", "move without a sound"], ["V", "talk"], ["T", "chat"], ["CTRL", "lie face down, hold"], ["C", "outside view"], ["R", "back to the start"]]
	for i in keys.size():
		var at := Vector2(16, 30 + i * 18)
		_arrow(at + Vector2(0, 7))
		_text(keys[i][0], at + Vector2(9, 0), 12, Color(0.1, 0.3, 0.62), 0.0, UiKit.italic)
		_text(keys[i][1], at + Vector2(98, 0), 11, Color.BLACK)
	show_page(0)
	Net.color_picked.connect(save)
	Net.roster_changed.connect(_refresh)
	Net.upnp_result.connect(func(t): say(t); _refresh())
	if _full:
		_fullscreen(true)


## Последняя фраза задания, чтобы её можно было перечитать.
func hint(s: String) -> void:
	_hint.text = s


# ---------- детали ----------
func _text(s: String, at: Vector2, px: int, c: Color, w := 0.0, f: Font = null) -> Label:
	return UiKit.text(_at, s, at, px, c, w, f)


func _page(s: String, sz: Vector2) -> void:
	var b := UiKit.Board.new()
	b.title = s
	b.visible = false
	UiKit.put(_box, b, Rect2(Vector2(106, 66), sz))
	_pages.append(b)
	_at = b


func show_page(i: int) -> void:
	for k in _pages.size():
		_pages[k].visible = k == i


func _btn(s: String, r: Rect2, tone: Color, f: Callable, px: int, shape: Vector4) -> UiKit.Gloss:
	var b := UiKit.Gloss.new()
	b.text = s
	b.tone = tone
	b.px = px
	b.shape = shape
	b.pressed.connect(f)
	UiKit.put(_at, b, r)
	return b


func _slide(r: Rect2, lo: float, hi: float, v: float, f: Callable) -> void:
	var s := UiKit.Slide.new()
	s.lo = lo
	s.hi = hi
	s.value = v
	s.changed.connect(f)
	UiKit.put(_at, s, r)


func _tick(s: String, r: Rect2, on: bool, f: Callable) -> void:
	var t := UiKit.Tick.new(on)
	t.text = s
	t.toggled.connect(f)
	UiKit.put(_at, t, r)


func _arrow(at: Vector2) -> void:
	var p := Polygon2D.new()
	p.polygon = PackedVector2Array([Vector2(0, -3), Vector2(5, 0), Vector2(0, 3)])
	p.color = Color(0.35, 0.5, 0.68)
	p.position = at
	_at.add_child(p)


## Металлическая шапка во всю ширину экрана.
func _draw_top() -> void:
	var w := size.x
	var band := func(y0: float, y1: float) -> PackedVector2Array: return PackedVector2Array([Vector2(0, y0), Vector2(w, y0), Vector2(w, y1), Vector2(0, y1)])
	UiKit.grad(_top, band.call(0, 56), Color(0.95, 0.97, 0.98), Color(0.5, 0.57, 0.64))
	UiKit.grad(_top, band.call(3, 50), Color(0.06, 0.14, 0.28), Color(0.4, 0.58, 0.76))
	UiKit.grad(_top, PackedVector2Array([Vector2(0, 4), Vector2(w, 4), Vector2(w, 18), Vector2(w * 0.55, 23), Vector2(0, 14)]), Color(1, 1, 1, 0.34), Color(1, 1, 1, 0.03))
	for y in [3.5, 50.5, 56.5]:
		_top.draw_line(Vector2(0, y), Vector2(w, y), Color(0.05, 0.1, 0.18), 1.0)


func _layout() -> void:
	_top.size = Vector2(size.x, 58)
	_top.position.y = ((size.y - H) / 2)
	_top.queue_redraw()
	_box.position = ((size - Vector2(W, H)) / 2).floor()


func open(on: bool) -> void:
	if visible and not on:
		apply()
	visible = on
	if on:
		_name.text = Net.my_name
		_refresh()


func say(s: String) -> void:
	_status.text = s


func _refresh() -> void:
	var guest := Net.active and not Net.is_host()
	_world_btn.text = ("Leave this world" if guest else ("Close my world" if Net.is_open() else "Let friends in"))
	_upnp_btn.visible = Net.is_open()
	var names := []
	for p in Net.players.values():
		names.append(p["name"])
	_online.text = "%d online:  %s" % [names.size(), ", ".join(names)]


func apply() -> void:
	if Net.clean(_name.text, 16) != Net.my_name:
		Net.set_nick(_name.text)
		_name.text = Net.my_name
	_name.release_focus()
	_ip.release_focus()
	save()


func _connect() -> void:
	apply()
	if _ip.text.strip_edges() == "":
		say("type the address first")
	else:
		connect_to.emit(_ip.text.strip_edges())


func _toggle_world() -> void:
	if not Net.is_host():
		leave_world.emit()
		return
	if Net.is_open():
		Net.close_world()
		say("")
	else:
		var err: String = Net.open_world()
		var ips: Array[String] = Net.local_ips()
		say(err if err else "Your world is open: " + ",  ".join(ips.slice(0, 2)))
	_refresh()


func _fullscreen(on: bool) -> void:
	_full = on
	get_window().mode = Window.MODE_FULLSCREEN if on else Window.MODE_WINDOWED


func _load() -> void:
	var c := ConfigFile.new()
	if c.load(SAVE) != OK:
		return
	var n: String = Net.clean(str(c.get_value("me", "name", "")), 16)
	if n and n != "аноним":        # имя по умолчанию из старых версий
		Net.my_name = n
	var col = c.get_value("me", "color", Net.my_color)
	if col is Color:
		Net.my_color = col
	_ip_saved = str(c.get_value("me", "ip", ""))
	sensitivity = float(c.get_value("me", "mouse", sensitivity))
	Voice.open_mic = bool(c.get_value("me", "open_mic", false))
	_full = bool(c.get_value("me", "fullscreen", false))
	AudioServer.set_bus_volume_db(0, float(c.get_value("me", "volume", 0.0)))


func save() -> void:
	var c := ConfigFile.new()
	c.set_value("me", "name", Net.my_name)
	c.set_value("me", "color", Net.my_color)
	c.set_value("me", "ip", _ip.text)
	c.set_value("me", "mouse", sensitivity)
	c.set_value("me", "open_mic", Voice.open_mic)
	c.set_value("me", "fullscreen", _full)
	c.set_value("me", "volume", AudioServer.get_bus_volume_db(0))
	c.save(SAVE)


func _exit_tree() -> void:
	save()
