extends Control
## Почти пустой экран: точка прицела, чат, метка голоса, чёрный экран и экран смерти.

signal chat_closed

var main: Node
var _log: VBoxContainer
var _edit: LineEdit
var _mic: ColorRect
var _dot: ColorRect
var _black: ColorRect
var _black_text: Label
var _death: TextureRect
var _phrase: Label
var _phrase_t := 0.0
var tv: HudExtra.Tv
var clock: HudExtra.Clock


func _ready() -> void:
	_dot = UiKit.rect(self, Rect2(0, 0, 2, 2), Color(1, 1, 1, 0.7))
	_log = VBoxContainer.new()
	_log.alignment = BoxContainer.ALIGNMENT_END
	_log.mouse_filter = MOUSE_FILTER_IGNORE
	_log.add_theme_constant_override("separation", 0)
	add_child(_log)
	_edit = UiKit.edit(self, "", Rect2(0, 0, 250, 20), Net.CHAT_MAX, "say something")
	_edit.visible = false
	_edit.keep_editing_on_text_submit = false
	_edit.text_submitted.connect(func(t): Net.send_chat(t); close_chat())
	_mic = UiKit.rect(self, Rect2(0, 0, 5, 5), Color(0.85, 0.12, 0.1))
	_phrase = UiKit.text(self, "", Vector2.ZERO, 13, Color(1, 1, 1), 0.0, UiKit.italic)
	_phrase.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_phrase.add_theme_constant_override("outline_size", 4)
	_phrase.visible = false
	tv = HudExtra.Tv.new()
	UiKit.put(self, tv, Rect2(0, 0, 640, 200))
	clock = HudExtra.Clock.new()
	UiKit.put(self, clock, Rect2(0, 0, 640, 120))
	_black = UiKit.rect(self, Rect2(0, 0, 10, 10), Color.BLACK)
	_black.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_death = TextureRect.new()
	_death.texture = load("res://assets/ui/death_screen.png")
	_death.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_death.stretch_mode = TextureRect.STRETCH_SCALE
	_death.mouse_filter = MOUSE_FILTER_IGNORE
	_death.visible = false
	_black.add_child(_death)
	_death.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_black_text = UiKit.text(_black, "", Vector2.ZERO, 11, UiKit.DIM)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	_dot.position = (size / 2).floor() - Vector2(1, 1)
	_log.position = Vector2(8, size.y - 156)
	_log.size = Vector2(270, 126)
	_edit.position = Vector2(8, size.y - 26)
	_mic.position = Vector2(size.x - 13, size.y - 13)
	tv.size.x = size.x
	clock.size.x = size.x
	_black_text.position = Vector2(12, size.y - 24)


## Чёрный экран включается и выключается мгновенно. Пока он на экране, мир полностью молчит.
func black(on: bool, s := "", death := false) -> void:
	_black.visible = on
	_death.visible = death
	_black_text.text = s
	AudioServer.set_bus_mute(AudioServer.get_bus_index("World"), on)


func is_black() -> bool:
	return _black.visible


## Короткая фраза без объяснений. Появляется и исчезает сразу, без рамки.
func phrase(s: String, time := 6.0) -> void:
	_phrase.text = s
	_phrase.reset_size()
	_phrase.position = Vector2((size.x - _phrase.get_minimum_size().x) / 2, size.y * 0.7).floor()
	_phrase_t = time


## Пока открыты настройки, свои надписи прячем, а мир остаётся виден.
func quiet(on: bool) -> void:
	_log.visible = not on
	_dot.visible = not on
	_phrase.modulate.a = 0.0 if on else 1.0


func begin() -> void:
	for c in _log.get_children():
		c.queue_free()
	_edit.visible = false
	_phrase_t = 0.0


func log_line(s: String, c: Color, time := 12.0) -> void:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", UiKit.sans)
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 3)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 270
	_log.add_child(l)
	if _log.get_child_count() > 8:
		_log.get_child(0).queue_free()
	var tw := l.create_tween()
	tw.tween_interval(time)
	tw.tween_property(l, "modulate:a", 0.0, 1.5)
	tw.tween_callback(l.queue_free)


func typing() -> bool:
	return _edit.visible


func open_chat() -> void:
	_edit.visible = true
	_edit.text = ""
	_edit.grab_focus.call_deferred()


func close_chat() -> void:
	_edit.release_focus()
	_edit.visible = false
	chat_closed.emit()


func _process(dt: float) -> void:
	_phrase_t -= dt
	_phrase.visible = _phrase_t > 0.0 and not _black.visible
	_mic.visible = Voice.talking
	if main.local_player:
		var p: Player = main.local_player
		_dot.color.a = 1.0 if p.hands[0].grip or p.hands[1].grip else 0.6
