class_name Tasks
extends Node
## Три странных задания на поле. После третьего все, кто на поле, оказываются в тесном месте.
## Считает только хост, фразы видят все. Маркеров, таймеров и подтверждений нет.

const START := 20.0                    # тишина после появления, секунды
const GAP := 8.0                       # пауза между заданиями
const REPEAT := 40.0                   # фраза повторяется, пока задание не сделано
const STILL := 14.0                    # сколько стоять на пустом месте
const MEMORY_AT := Vector3(-14, 0, 57)
const MEMORY_AWAY := 26.0              # на сколько отойти, чтобы место изменилось

enum Step { WAIT, EMPTY, REMEMBER, LEAVE, RETURN, SHADOW, OPEN }
const PHRASES := {
	Step.EMPTY: "STAND WHERE THERE IS NOTHING.",
	Step.REMEMBER: "REMEMBER THE SMALL TREE AND WHAT IS AROUND IT.",
	Step.LEAVE: "NOW LEAVE IT.",
	Step.RETURN: "GO BACK. TOUCH WHAT IS DIFFERENT.",
	Step.SHADOW: "FIVE TREES IN A ROW. TOUCH THE ONE WITH THE WRONG SHADOW.",
}

var wrong: Wrongness
var step := Step.WAIT
var memory_state := 0
var _after := Step.EMPTY               # что начнётся после паузы
var _t := START
var _say_t := 0.0
var _hold := 0.0
var _still := {}                       # id -> [где, сколько]
var _solid: Array[Vector3] = []


func _ready() -> void:
	for g in ["Trees", "Repetition", "Wrong", "Memory", "Row"]:
		for n in wrong.main.world.get_node(g).get_children():
			_solid.append(n.global_position)
	_solid.append(wrong.main.world.get_node("ColorMachine").global_position)


func _begin(s: Step) -> void:
	step = s
	_hold = 0.0
	_say_t = 0.0
	_still.clear()


func _done(next: Step) -> void:
	step = Step.WAIT
	_after = next
	_t = GAP
	wrong._state.erase("phrase")


func _physics_process(dt: float) -> void:
	if not Net.is_host() or wrong.on_field().is_empty():
		return
	var fast: float = dt * wrong.main.fast
	if PHRASES.has(step):
		_say_t -= dt
		if _say_t <= 0.0:
			_say_t = REPEAT
			wrong.put("phrase", "phrase", [PHRASES[step]])
	match step:
		Step.WAIT:
			_t -= fast
			if _t <= 0.0:
				_begin(_after)
		Step.EMPTY:
			_empty(fast)
		Step.REMEMBER:
			_hold = _hold + dt if wrong.nearest(MEMORY_AT) < 5.0 else 0.0
			if _hold > 5.0:
				_begin(Step.LEAVE)
		Step.LEAVE:
			if wrong.nearest(MEMORY_AT) > MEMORY_AWAY and not wrong.seen(MEMORY_AT, 3.0):
				wrong.put("memory", "memory", [1 + (memory_state + randi() % 3) % 4])
				_begin(Step.RETURN)
		Step.RETURN:
			_hold = _hold + dt if _touched(_changed(), 1.0) else 0.0
			if _hold > 0.8:
				_done(Step.SHADOW)
		Step.SHADOW:
			_hold = _hold + dt if _touched(wrong.row[wrong.odd].global_position, 1.3) else 0.0
			if _hold > 1.5:
				_done(Step.OPEN)
		Step.OPEN:
			Net.send_event("narrow", [])
			_restart()


## На поле всё начинается заново с другими ответами: для тех, кто сюда вернётся.
func _restart() -> void:
	wrong._state.erase("phrase")
	wrong.put("shadow", "shadow", [(wrong.odd + 1 + randi() % (wrong.row.size() - 1)) % wrong.row.size()])
	step = Step.WAIT
	_after = Step.EMPTY
	_t = START * 2.0


## Рука или тело рядом с точкой (без учёта высоты).
func _touched(at: Vector3, r: float) -> bool:
	for p: Player in wrong.on_field():
		for v in [p.global_position, p.hands[0].pos, p.hands[1].pos]:
			if Vector2(v.x - at.x, v.z - at.z).length() < r and v.y < at.y + 3.0:
				return true
	return false


func _empty(dt: float) -> void:
	for p: Player in wrong.on_field():
		var s: Array = _still.get(p.id, [])
		if s.is_empty() or p.global_position.distance_to(s[0]) > 1.2 or not empty(p.global_position):
			_still[p.id] = [p.global_position, 0.0]
			continue
		s[1] += dt
		if s[1] > STILL:
			# мир отвечает мелочью: за спиной меняется цвет клочка травы
			var back := p.look_basis().z
			var at: Vector3 = p.global_position + Vector3(back.x, 0, back.z).normalized() * 11.0
			wrong.put("wait", "wait", [Terrain.on(at), randi()])
			_done(Step.REMEMBER)
			return


func empty(at: Vector3) -> bool:
	for v in _solid:
		if Vector2(v.x - at.x, v.z - at.z).length() < 8.0:
			return false
	return Vector2(at.x, at.z).length() < Terrain.RADIUS - 2.0


# ---------- место, которое меняется ----------
func _items() -> Array:
	return wrong.main.world.get_node("Memory").get_children()   # деревце, деревце, куст, трава, трава


## Где сейчас изменившаяся вещь (для пропавшей травы - где она была).
func _changed() -> Vector3:
	return _items()[{1: 1, 2: 0, 3: 3, 4: 2}.get(memory_state, 0)].global_position


## Состояния: 0 исходное, 1..4 - отличается одна деталь.
func show_memory(k: int) -> void:
	memory_state = k
	var list := _items()
	for n in list:
		if not n.has_meta("home"):
			n.set_meta("home", n.transform)
		n.transform = n.get_meta("home")
		n.visible = true
	match k:
		1:
			list[1].position += Vector3(-1.3, 0, -1.4)
		2:
			list[0].position += Vector3(-1.6, 0, -0.9)
			list[0].rotation.y += 0.9
		3:
			list[3].visible = false
		4:
			list[2].rotation.y += 1.4
			list[2].position += Vector3(1.0, 0, -1.3)
