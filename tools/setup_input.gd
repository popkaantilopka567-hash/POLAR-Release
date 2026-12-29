extends SceneTree
func _init() -> void:
	var keys := {"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D, "jump": KEY_SPACE, "slow": KEY_SHIFT,
		"talk": KEY_V, "chat": KEY_T, "view": KEY_C, "respawn": KEY_R}
	for a in keys:
		var e := InputEventKey.new()
		e.physical_keycode = keys[a]      # физическая клавиша: работает и в русской раскладке
		ProjectSettings.set_setting("input/" + a, {"deadzone": 0.2, "events": [e]})
	for a in {"hand_left": 1, "hand_right": 2}:
		var m := InputEventMouseButton.new()
		m.button_index = {"hand_left": 1, "hand_right": 2}[a]
		ProjectSettings.set_setting("input/" + a, {"deadzone": 0.2, "events": [m]})
	print(ProjectSettings.save())
	quit()
