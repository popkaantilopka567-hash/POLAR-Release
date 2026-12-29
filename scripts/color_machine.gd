class_name ColorMachine
extends Node3D
## Компьютер цвета. R, G, B выбирают канал, цифры 0-9 ставят значение.
## Клавиши нажимаются рукой: навести и щёлкнуть ЛКМ или ПКМ.

const NAMES := ["RED", "GREEN", "BLUE"]
var values := [3, 3, 3]
var channel := 0


func _ready() -> void:
	for b in find_children("btn_*", "StaticBody3D", true, false):
		b.set_meta("machine", self)
	var c := Net.my_color
	values = [roundi(c.r * 9), roundi(c.g * 9), roundi(c.b * 9)]
	_show()


func press(btn: String) -> void:
	var key := btn.trim_prefix("btn_")
	if key.is_valid_int():
		values[channel] = int(key)
	elif key in ["R", "G", "B"]:
		channel = "RGB".find(key)
	elif key == "RND":
		values = [randi() % 10, randi() % 10, randi() % 10]
	else:
		values[channel] = clampi(values[channel] + (1 if key == "PLUS" else -1), 0, 9)
	_show()
	if color() != Net.my_color:
		Net.set_color(color())
		Net.color_picked.emit()
	var node := $Keys.get_node(btn) as Node3D
	Sfx.at(self, node.global_position, Sfx.click, -4.0, 14.0)
	var mesh := node.get_node("mesh") as Node3D
	var tw := create_tween()
	mesh.position.z = -0.03
	tw.tween_property(mesh, "position:z", 0.0, 0.15)


func color() -> Color:
	return Color(values[0] / 9.0, values[1] / 9.0, values[2] / 9.0)


func _show() -> void:
	var s := "COLOR\n\n"
	for i in 3:
		s += ("> " if i == channel else "   ") + "%s:  %d\n" % [NAMES[i], values[i]]
	$Screen.text = s
	($Swatch.material_override as StandardMaterial3D).albedo_color = color()
