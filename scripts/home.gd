class_name Home
extends Node3D
## home: последнее место. Монстров нет. Лампы больные, в подвале пола только видимость.

const HOLE := -6.0             # ниже этого игрок уже провалился

var _lamps := []


func _ready() -> void:
	for l in find_children("lamp*", "OmniLight3D", true, false):
		_lamps.append([l, l.light_energy, randf() * 50.0])


func _process(_dt: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	for l in _lamps:
		var s: float = t + l[2]
		var k := 0.93 + 0.07 * sin(s * 31.0)
		if sin(s * 0.7) + sin(s * 1.9) > 1.75:      # иногда почти гаснет
			k *= 0.25 + 0.4 * absf(sin(s * 43.0))
		l[0].light_energy = l[1] * k
