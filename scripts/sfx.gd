extends Node
## Только звуки из архива. Один и тот же вариант не играет два раза подряд.

## Хлопки ладоней. Второе число - поправка громкости: clap1 записан намного громче остальных.
var claps := [
	[load("res://assets/sounds/clap1.wav"), -7.0],
	[load("res://assets/sounds/clap2.wav"), 3.0],
	[load("res://assets/sounds/clap3.wav"), 3.0],
]
var _last_clap := -1
var cracks := [
	load("res://assets/sounds/bone_crack1.wav"),
	load("res://assets/sounds/bone_crack2.wav"),
	load("res://assets/sounds/bone_crack3.wav"),
]
var click: AudioStream = load("res://assets/sounds/click.wav")
var spawned: AudioStream = load("res://assets/sounds/player_spawned.wav")
## Редкие далёкие звуки и их громкость.
var rares := [
	[load("res://assets/sounds/rare_world_sound.wav"), -7.0],
	[load("res://assets/sounds/random_creepy.wav"), -14.0],
]
var moved: AudioStream = load("res://assets/sounds/new_location.wav")
var death: AudioStream = load("res://assets/sounds/death_screen_new.wav")
var _last_rare := -1
var _moved: AudioStreamPlayer
var _last_crack := -1
var _ui: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ui = AudioStreamPlayer.new()
	add_child(_ui)


func ui_click() -> void:
	_ui.stream = click
	_ui.volume_db = -6.0
	_ui.play()


## Звучит вместе с картинкой смерти, когда всё остальное молчит.
func play_death() -> void:
	var p := AudioStreamPlayer.new()
	p.stream = death
	p.volume_db = -17.0
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## Попал в другое место.
func play_moved() -> void:
	stop_moved()
	_moved = AudioStreamPlayer.new()
	_moved.bus = "World"
	_moved.stream = moved
	_moved.volume_db = -15.0
	add_child(_moved)
	_moved.play()


func stop_moved() -> void:
	if is_instance_valid(_moved):
		_moved.queue_free()
	_moved = null


func play_spawn() -> void:
	var p := AudioStreamPlayer.new()
	p.bus = "World"
	p.stream = spawned
	p.volume_db = -14.0
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func at(parent: Node3D, pos: Vector3, stream: AudioStream, db := 0.0, dist := 30.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.bus = "World"
	p.stream = stream
	p.volume_db = db
	p.unit_size = 5.0
	p.max_distance = dist
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


## Очень далёкий одиночный звук: направление случайное, источника нет.
func far_sound(parent: Node3D, around: Vector3) -> void:
	var i := randi() % rares.size()
	if i == _last_rare:
		i = (i + 1) % rares.size()
	_last_rare = i
	var a := randf() * TAU
	var p := AudioStreamPlayer3D.new()
	p.bus = "World"
	p.stream = rares[i][0]
	p.volume_db = rares[i][1]
	p.unit_size = 22.0
	p.max_distance = 200.0
	p.attenuation_filter_cutoff_hz = 3500.0
	parent.add_child(p)
	p.global_position = around + Vector3(cos(a) * 60.0, 6.0, sin(a) * 60.0)
	p.finished.connect(p.queue_free)
	p.play()


func footstep(parent: Node3D, pos: Vector3, db := -4.0) -> void:
	var i := randi() % claps.size()
	if i == _last_clap:
		i = (i + 1) % claps.size()
	_last_clap = i
	at(parent, pos, claps[i][0], db + claps[i][1], 26.0)


func crack(parent: Node3D, pos: Vector3, db := 4.0) -> void:
	var i := randi() % cracks.size()
	if i == _last_crack:
		i = (i + 1) % cracks.size()
	_last_crack = i
	at(parent, pos, cracks[i], db - 10.0, 45.0)
