extends Control
## Игрок сразу появляется в мире. Esc - настройки, меню перед игрой нет.

const JOIN_TIMEOUT := 10.0
const GO_HOLD := 0.8          # чёрный экран между местами
const SONG_DB := -26.0        # громкость песни в тесном месте
const RARE_FIRST := Vector2(60, 160)   # секунды до первого далёкого звука
const RARE_NEXT := Vector2(110, 300)   # и между следующими

var map := "res://scenes/world.tscn"
var world: Node3D
var monster: Overseer
var wraith: Wraith
var players := {}            # id -> Player
var local_player: Player
var paused := false
var _dead_t := 0.0
var wrong: Wrongness
var fast := 1.0              # --fast: события и задания в 10 раз чаще, для проверки
# Место у каждого игрока своё: "flat" - поле, "narrow" - тесное место, "freedom", "home".
var where := "flat"
var _from := "flat"          # откуда попал во FREEDOM
var _travelled := false      # сейчас появится в новом месте, а не просто заново
var _tip_t := 0.0            # подсказка тесного места
var way_out: Lighter         # зажигалка в тесном месте, ведёт в home
var _go_t := 0.0
var _song: AudioStreamPlayer
var _joining := 0.0
var _rare_t := 0.0
var _hinted := false

var _alarm := 0.0            # телевизор ещё немного держит тревогу
var freedom: Freedom

@onready var hud: Control = $UI/Screen/HUD
@onready var settings: Control = $UI/Screen/Settings


func _ready() -> void:
	Net.joined.connect(_enter)
	Net.left.connect(_leave)
	Net.roster_changed.connect(_sync_players)
	Net.state_received.connect(func(id, s): if players.has(id): players[id].apply_state(s))
	Net.chat_received.connect(_on_chat)
	Net.voice_received.connect(func(id, d): if players.has(id): players[id].hear(d))
	Net.player_killed.connect(_on_killed)
	_song = AudioStreamPlayer.new()
	_song.stream = load("res://assets/sounds/narrow_song.ogg")
	(_song.stream as AudioStreamOggVorbis).loop = true
	_song.volume_db = SONG_DB
	_song.bus = "World"
	get_window().min_size = Vector2i(640, 360)
	get_window().size_changed.connect(_fit)
	_fit()
	add_child(_song)
	hud.main = self
	hud.black(true)
	settings.visible = false
	hud.chat_closed.connect(_grab)
	settings.resume.connect(func(): set_paused(false))
	settings.connect_to.connect(join)
	settings.leave_world.connect(func(): Net.leave())
	_args.call_deferred()


## Мир рисуется в полном разрешении окна, интерфейс - крупными пикселями поверх.
func _fit() -> void:
	var s := Vector2(get_window().size)
	$UI.stretch_shrink = maxi(1, int(minf(s.x / 640.0, s.y / 360.0)))


## Быстрый запуск: POLAR.exe -- --host   или   POLAR.exe -- --join=192.168.0.5 --name=Вася
## Старый полигон: POLAR.exe -- --polygon (только без сети)
func _args() -> void:
	var target := ""
	var open_it := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--name="):
			Net.my_name = Net.clean(a.trim_prefix("--name="), 16)
		elif a == "--host":
			open_it = true
		elif a == "--fast":
			fast = 10.0
		elif a == "--polygon":
			map = "res://scenes/test_polygon.tscn"
		elif a.begins_with("--join="):
			target = a.trim_prefix("--join=")
	if target:
		join(target)
		return
	Net.solo()
	if open_it:
		Net.open_world()


func join(a: String) -> void:
	var port: int = Net.PORT
	if a.count(":") == 1:
		port = int(a.get_slice(":", 1))
		a = a.get_slice(":", 0)
	var err: String = Net.join(a, port)
	if err:
		settings.say(err)
		if not world:
			Net.solo()
		return
	_drop_world()
	_joining = JOIN_TIMEOUT
	hud.black(true, "connecting")


func _enter() -> void:
	_drop_world()
	_joining = 0.0
	world = load(map).instantiate()
	monster = world.get_node("Overseer")
	monster.main = self
	Player.dark = false
	Terrain.active = world.has_node("Narrow")
	add_child(world)          # прямо в окно: полное разрешение экрана
	move_child(world, 0)
	where = "flat"
	if world.has_node("Narrow"):
		wraith = world.get_node("Wraith")
		wraith.main = self
		freedom = world.get_node("Freedom")
		freedom.main = self
		way_out = Lighter.new()
		way_out.name = "WayOut"
		world.add_child(way_out)
		way_out.global_position = world.get_node("NarrowExit").global_position
		wrong = Wrongness.new()
		wrong.main = self
		world.add_child(wrong)
	hud.begin()
	hud.black(false)
	_rare_t = randf_range(RARE_FIRST.x, RARE_FIRST.y)
	Voice.start()
	set_paused(false)
	if not _hinted:
		_hinted = true
		hud.log_line("Esc  controls and settings", Color(1, 1, 1, 0.8), 7.0)


func _drop_world() -> void:
	Voice.stop()
	players.clear()
	local_player = null
	monster = null
	wraith = null
	freedom = null
	way_out = null
	where = "flat"
	Sfx.stop_moved()
	Player.dark = false
	wrong = null
	_go_t = 0.0
	_song.stop()
	_dead_t = 0.0
	if world:
		world.queue_free()
		world = null


## Связь закончилась: возвращаемся в свой мир.
func _leave(reason: String) -> void:
	_drop_world()
	hud.black(true)
	Net.solo.call_deferred()
	if reason:
		hud.log_line.call_deferred(reason, Color(1, 0.85, 0.8))


func _sync_players() -> void:
	if not world:
		return
	for id in players.keys():
		if not Net.players.has(id):
			hud.log_line("%s left" % players[id].name_tag.text, Color(0.85, 0.85, 0.82))
			players[id].queue_free()
			players.erase(id)
	for id in Net.players:
		if not players.has(id):
			var p := Player.new()
			p.id = id
			p.name = "P%d" % id
			p.is_local = id == Net.me()
			world.add_child(p)
			players[id] = p
			if p.is_local:
				local_player = p
				p.sensitivity = settings.sensitivity
				_respawn()
			else:
				hud.log_line("%s is here" % Net.players[id]["name"], Color(0.85, 0.85, 0.82))
		players[id].setup(Net.players[id])


func _respawn() -> void:
	var a := randf() * TAU
	var s: Node3D = world.get_node({"flat": "Spawn", "narrow": "NarrowSpawn", "freedom": "FreedomSpawn", "home": "HomeSpawn"}[where])
	local_player.stunned = false
	local_player.sees_monster = false
	local_player.teleport(s.global_position + Vector3(cos(a), 0, sin(a)) * (1.5 if where == "flat" else 0.2), s.rotation.y)
	if _travelled:
		_travelled = false
		Sfx.play_moved()
	else:
		Sfx.play_spawn()


## Задания на поле сделаны: в тесное место уходят все, кто сейчас на поле.
func go(to: String) -> void:
	if where == "flat" and _dead_t <= 0.0:
		travel(to)


## Переход этого игрока в другое место: резко, через чёрный экран.
func travel(to: String) -> void:
	where = to
	_travelled = true
	hud.phrase("", 0.0)
	_scene()
	if local_player and _dead_t <= 0.0:
		local_player.stunned = true
		_go_t = GO_HOLD
		hud.black(true)


## Свет, туман и песня под то место, где игрок сейчас.
func _scene() -> void:
	settings.hint("")
	_tip_t = 3.0 if where == "narrow" else 0.0
	if wrong:
		wrong._look(where)
	if local_player:
		local_player.blur.freedom = freedom
		local_player.blur.enable(where == "freedom")
	if where == "narrow":
		if not _song.playing:
			_song.play()
	else:
		_song.stop()


func _on_chat(id: int, text: String) -> void:
	if players.has(id):
		players[id].say(text)
		hud.log_line("%s: %s" % [Net.players[id]["name"], text], Color(0.97, 0.97, 0.94))


func _on_killed(id: int) -> void:
	if not players.has(id):
		return
	if players[id] != local_player:
		players[id].die()         # остальные видят T-позу и провал под карту
		return
	if _dead_t > 0.0:
		return
	local_player.stunned = true
	_dead_t = Sfx.death.get_length()      # картинка держится столько, сколько длится звук
	_go_t = 0.0
	hud.black(true, "", true)
	Sfx.play_death()
	if not freedom:
		return
	if where == "freedom":
		where = "flat"            # проиграл и здесь: в самое начало
	else:
		_from = where
		where = "freedom"
		hud.phrase("WHEN THE TIME IS UP, HOLD CTRL. FACE DOWN.", _dead_t + 7.0)
	_travelled = true
	_scene()


# ---------- кадр ----------
func _process(dt: float) -> void:
	if _joining > 0.0:
		_joining -= dt
		if _joining <= 0.0:
			Net.leave("your friend is not answering")
	if not world or not local_player:
		return
	if _dead_t > 0.0:
		_dead_t -= dt
		if _dead_t <= 0.0:
			hud.black(false)
			_respawn()
	elif _go_t > 0.0:
		_go_t -= dt
		if _go_t <= 0.0:
			hud.black(false)
			_respawn()
	elif where == "home" and local_player.global_position.y < Home.HOLE:
		travel("flat")            # провалился в подвале
	elif local_player.global_position.y < -12.0:
		_respawn()
	_screen()
	if _tip_t > 0.0 and not hud.is_black():
		_tip_t -= dt
		if _tip_t <= 0.0:
			hud.phrase("FIND THE LIGHTER. IF IT IS NEAR, HOLD CTRL.")
	_rare_t -= dt
	if _rare_t <= 0.0:
		_rare_t = randf_range(RARE_NEXT.x, RARE_NEXT.y)
		Sfx.far_sound(world, local_player.global_position)


## Телевизор в тесном месте и таймер во FREEDOM.
func _screen() -> void:
	var live: bool = not hud.is_black() and not paused
	var tv := -1
	_alarm -= get_process_delta_time()
	if where == "narrow" and live and wraith:
		var d := wraith.global_position.distance_to(local_player.global_position)
		tv = 0
		if wraith.mode != Wraith.Mode.AWAY:
			var hunts := wraith.mode in [Wraith.Mode.LISTEN, Wraith.Mode.RUSH, Wraith.Mode.ATTACK]
			if d < 4.5 or (hunts and d < 14.0) or (local_player.noisy() and d < Wraith.HEAR):
				_alarm = 1.2
			if _alarm > 0.0:
				tv = 2
			elif d < 11.0:
				tv = 1
	hud.tv.show_state(tv)
	hud.clock.on = where == "freedom" and live and freedom.phase != Freedom.Phase.SLEEP
	if hud.clock.on:
		hud.clock.seconds = freedom.left()
		hud.clock.ruin = freedom.ruin()
	if local_player.stunned:
		return
	if where == "freedom" and freedom.lighter.touched_by(local_player):
		travel(_from)
	elif where == "narrow" and way_out.touched_by(local_player):
		travel("home")


# ---------- ввод ----------
func _grab() -> void:
	if world and not paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_controls(true)


func _controls(on: bool) -> void:
	Voice.blocked = not on
	if local_player:
		local_player.controls = on


func set_paused(on: bool) -> void:
	paused = on
	settings.open(on)
	hud.quiet(on)
	if local_player:
		local_player.sensitivity = settings.sensitivity
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_controls(false)
	else:
		_grab()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and world and not paused and not hud.typing():
		set_paused(true)


func _input(e: InputEvent) -> void:
	if _joining > 0.0 and e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
		_joining = 0.0
		Net.leave()
		return
	if not world or not local_player:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not hud.typing():
		local_player.look(e.screen_relative)
		return
	if e.is_echo() or not e.is_pressed():
		return
	if hud.typing():
		if e is InputEventKey and e.physical_keycode == KEY_ESCAPE:
			hud.close_chat()
			get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.physical_keycode == KEY_ESCAPE:
		set_paused(not paused)
	elif paused:
		return
	elif e.is_action("chat") or (e is InputEventKey and e.physical_keycode == KEY_ENTER):
		_controls(false)
		hud.open_chat()
		get_viewport().set_input_as_handled()
	elif e.is_action("view"):
		local_player.toggle_view()
	elif e.is_action("respawn") and not local_player.stunned:
		_respawn()
