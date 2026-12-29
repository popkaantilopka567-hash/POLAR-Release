extends Node
## Голосовой чат с намеренно плохим звуком: 8000 Гц, 5 бит, полоса телефона, искажение.

const RATE := 8000
const FRAME := 320          # 40 мс
const LEVELS := 15.0        # 5 бит со знаком
const MU := 255.0
const GATE := 0.018         # порог для режима «всегда включён»

var open_mic := false       # true - говорит без кнопки
var hear_self := false      # проверка микрофона
var talking := false
var level := 0.0
var blocked := false        # пока печатаем в чат, V не включает голос

var _capture: AudioEffectCapture
var _mic: AudioStreamPlayer
var _acc := 0.0
var _acc_n := 0
var _phase := 0.0
var _out := PackedFloat32Array()
var _hold := 0.0
var _self_player: AudioStreamPlayer
var _self_pb: AudioStreamGeneratorPlayback


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var i := AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, "World")
	i += 1
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, "Mic")
	AudioServer.set_bus_mute(i, true)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 0.5
	AudioServer.add_bus_effect(i, _capture)

	i = AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, "Radio")
	AudioServer.set_bus_send(i, "World")
	var hp := AudioEffectHighPassFilter.new()
	hp.cutoff_hz = 380.0
	AudioServer.add_bus_effect(i, hp)
	var dist := AudioEffectDistortion.new()
	dist.mode = AudioEffectDistortion.MODE_OVERDRIVE
	dist.drive = 0.35
	dist.pre_gain = 6.0
	dist.post_gain = -4.0
	AudioServer.add_bus_effect(i, dist)
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 2700.0
	AudioServer.add_bus_effect(i, lp)

	_mic = AudioStreamPlayer.new()
	_mic.stream = AudioStreamMicrophone.new()
	_mic.bus = "Mic"
	add_child(_mic)
	_self_player = AudioStreamPlayer.new()
	_self_player.stream = make_stream()
	_self_player.bus = "Radio"
	add_child(_self_player)


func start() -> void:
	_capture.clear_buffer()
	_out.clear()
	_mic.play()
	_self_player.play()
	_self_pb = _self_player.get_stream_playback()


func stop() -> void:
	_mic.stop()
	_self_player.stop()
	_self_pb = null
	talking = false


static func make_stream() -> AudioStreamGenerator:
	var g := AudioStreamGenerator.new()
	g.mix_rate = RATE
	g.buffer_length = 0.5
	return g


func _process(dt: float) -> void:
	if not _mic.playing or not Net.active:
		return
	var n := _capture.get_frames_available()
	if n > 0:
		feed(_capture.get_buffer(n), AudioServer.get_mix_rate(), dt)


## Понижает частоту простым усреднением и режет поток на пакеты.
func feed(buf: PackedVector2Array, rate: float, dt: float) -> void:
	var step := RATE / rate
	var peak := 0.0
	for v in buf:
		_acc += v.x + v.y
		_acc_n += 2
		_phase += step
		if _phase >= 1.0:
			_phase -= 1.0
			var s := _acc / _acc_n
			_acc = 0.0
			_acc_n = 0
			peak = maxf(peak, absf(s))
			_out.append(s)
	level = lerpf(level, peak, 0.4)
	if open_mic:
		_hold = 0.35 if peak > GATE else _hold - dt
		talking = _hold > 0.0
	else:
		talking = not blocked and Input.is_action_pressed("talk")
	while _out.size() >= FRAME:
		var chunk := _out.slice(0, FRAME)
		_out = _out.slice(FRAME)
		if talking:
			var data := encode(chunk)
			Net.send_voice(data)
			if hear_self and _self_pb:
				push(_self_pb, data)


static func encode(s: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(s.size())
	var k := log(1.0 + MU)
	for i in s.size():
		var x := clampf(s[i] * 1.8, -1.0, 1.0)
		var y := signf(x) * log(1.0 + MU * absf(x)) / k
		out[i] = int(roundf(y * LEVELS)) + 16
	return out


static func decode(d: PackedByteArray) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(d.size())
	for i in d.size():
		var y := clampf((d[i] - 16) / LEVELS, -1.0, 1.0)
		var x := signf(y) * (pow(1.0 + MU, absf(y)) - 1.0) / MU
		out[i] = Vector2(x, x)
	return out


static func push(pb: AudioStreamGeneratorPlayback, data: PackedByteArray) -> void:
	var total := int(RATE * 0.5)
	var free := pb.get_frames_available()
	if free >= total - 40:            # буфер пуст: маленький запас от рывков сети
		var pad := PackedVector2Array()
		pad.resize(FRAME * 2)
		pb.push_buffer(pad)
	if pb.can_push_buffer(data.size()):
		pb.push_buffer(decode(data))
