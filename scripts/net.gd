extends Node
## Сеть. Хост рассылает состояние игроков, монстра, чат и голос.

signal roster_changed
signal joined
signal left(reason: String)
signal state_received(id: int, s: Array)
signal chat_received(id: int, text: String)
signal voice_received(id: int, data: PackedByteArray)
signal monster_received(who: int, pos: Vector3, yaw: float, mode: int)
signal player_killed(id: int)
signal event_received(kind: String, data: Array)
signal peer_ready(id: int)
signal color_picked
signal upnp_result(text: String)

const PORT := 27666
const VERSION := 9
const MAX_PLAYERS := 8
const CHAT_MAX := 90

var players := {}   # id -> {"name": String, "color": Color}
var my_name := "nobody"
var my_color := Color(0.33, 0.33, 0.33)
var active := false
var _bucket := {}   # защита от спама чатом: id -> время последнего сообщения
var _upnp: UPNP
var _thread: Thread
var _port := PORT


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_disconnected.connect(_on_peer_left)
	multiplayer.connected_to_server.connect(func(): c_register.rpc_id(1, VERSION, my_name, my_color))
	multiplayer.connection_failed.connect(func(): _close("could not connect"))
	multiplayer.server_disconnected.connect(func(): _close("the host is gone"))


func host(port := PORT) -> String:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, MAX_PLAYERS - 1, 3) != OK:
		return "port %d is busy" % port
	_port = port
	_begin(peer)
	return ""


func solo() -> void:
	_begin(OfflineMultiplayerPeer.new())


## Пускает друзей в мир, где ты уже стоишь. Сам мир не перезапускается.
func open_world(port := PORT) -> String:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, MAX_PLAYERS - 1, 3) != OK:
		return "port %d is busy" % port
	_port = port
	multiplayer.multiplayer_peer = peer
	return ""


func close_world() -> void:
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_upnp_close()
	players = {1: players[1]}
	roster_changed.emit()


func is_open() -> bool:
	return is_host() and multiplayer.multiplayer_peer is ENetMultiplayerPeer


## Имя меняется сразу у себя, хост рассылает его остальным.
func set_nick(n: String) -> void:
	n = clean(n, 16)
	my_name = n if n else "nobody"
	if not active:
		return
	if multiplayer.is_server():
		_apply_nick(1, my_name)
	else:
		c_nick.rpc_id(1, my_name)


@rpc("any_peer", "reliable")
func c_nick(n: String) -> void:
	if is_host():
		n = clean(n, 16)
		_apply_nick(multiplayer.get_remote_sender_id(), n if n else "nobody")


func _apply_nick(id: int, n: String) -> void:
	if players.has(id) and players[id]["name"] != n:
		players[id]["name"] = n
		s_roster.rpc(players)
		roster_changed.emit()


func join(ip: String, port := PORT) -> String:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip, port, 3) != OK:
		return "bad address"
	active = false
	players.clear()
	_upnp_close()
	multiplayer.multiplayer_peer = peer
	return ""


func leave(reason := "") -> void:
	_close(reason)


func _begin(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	players = {1: {"name": my_name, "color": my_color}}
	active = true
	joined.emit()
	roster_changed.emit()


func _close(reason: String) -> void:
	active = false
	players.clear()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_upnp_close()
	left.emit(reason)


func me() -> int:
	return multiplayer.get_unique_id()


func is_host() -> bool:
	return active and multiplayer.is_server()


func _on_peer_left(id: int) -> void:
	if multiplayer.is_server() and players.erase(id):
		s_roster.rpc(players)
		roster_changed.emit()


static func clean(s: String, limit: int) -> String:
	var out := ""
	for ch in s.strip_edges():
		out += ch if ch.unicode_at(0) >= 32 else " "
	return out.left(limit)


# ---------- регистрация ----------
@rpc("any_peer", "reliable")
func c_register(ver: int, nick: String, col: Color) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if ver != VERSION:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	nick = clean(nick, 16)
	players[id] = {"name": nick if nick else "nobody", "color": _safe(col)}
	s_roster.rpc(players)
	roster_changed.emit()
	peer_ready.emit(id)


@rpc("authority", "reliable")
func s_roster(list: Dictionary) -> void:
	players = list
	if not active:
		active = true
		joined.emit()
	roster_changed.emit()


func _safe(c: Color) -> Color:
	return Color(clampf(c.r, 0, 1), clampf(c.g, 0, 1), clampf(c.b, 0, 1))


# ---------- цвет ----------
func set_color(c: Color) -> void:
	my_color = _safe(c)
	if multiplayer.is_server():
		_apply_color(1, my_color)
	else:
		c_color.rpc_id(1, my_color)


@rpc("any_peer", "reliable")
func c_color(c: Color) -> void:
	if is_host():
		_apply_color(multiplayer.get_remote_sender_id(), _safe(c))


func _apply_color(id: int, c: Color) -> void:
	if players.has(id):
		players[id]["color"] = c
		s_roster.rpc(players)
		roster_changed.emit()


# ---------- движение ----------
func send_state(s: Array) -> void:
	if multiplayer.is_server():
		state_received.emit(1, s)
		s_state.rpc(1, s)
	else:
		c_state.rpc_id(1, s)


@rpc("any_peer", "unreliable_ordered")
func c_state(s: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host() or not players.has(id) or not _state_ok(s):
		return
	state_received.emit(id, s)
	for p in multiplayer.get_peers():
		if p != id:
			s_state.rpc_id(p, id, s)


func _state_ok(s: Array) -> bool:
	return s.size() == 6 and s[0] is Vector3 and s[1] is float and s[2] is float \
		and s[3] is Vector3 and s[4] is Vector3 and s[5] is int and s[0].is_finite() \
		and s[3].is_finite() and s[4].is_finite()


@rpc("authority", "unreliable_ordered")
func s_state(id: int, s: Array) -> void:
	state_received.emit(id, s)


# ---------- чат ----------
func send_chat(text: String) -> void:
	text = clean(text, CHAT_MAX)
	if text == "":
		return
	if multiplayer.is_server():
		s_chat.rpc(1, text)
		chat_received.emit(1, text)
	else:
		c_chat.rpc_id(1, text)


@rpc("any_peer", "reliable")
func c_chat(text: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	var now := Time.get_ticks_msec()
	if not is_host() or not players.has(id) or now - int(_bucket.get(id, -9999)) < 400:
		return
	_bucket[id] = now
	text = clean(text, CHAT_MAX)
	if text:
		s_chat.rpc(id, text)
		chat_received.emit(id, text)


@rpc("authority", "reliable")
func s_chat(id: int, text: String) -> void:
	chat_received.emit(id, text)


# ---------- события мира: решает только хост ----------
func send_event(kind: String, data: Array, to := 0) -> void:
	if to == 0:
		s_event.rpc(kind, data)
		event_received.emit(kind, data)
	else:
		s_event.rpc_id(to, kind, data)


@rpc("authority", "reliable")
func s_event(kind: String, data: Array) -> void:
	event_received.emit(kind, data)


# ---------- голос ----------
func send_voice(data: PackedByteArray) -> void:
	if multiplayer.is_server():
		if multiplayer.get_peers().size() > 0:
			s_voice.rpc(1, data)
	else:
		c_voice.rpc_id(1, data)


@rpc("any_peer", "unreliable_ordered", "call_remote", 2)
func c_voice(data: PackedByteArray) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host() or not players.has(id) or data.size() > 1000:
		return
	voice_received.emit(id, data)
	for p in multiplayer.get_peers():
		if p != id:
			s_voice.rpc_id(p, id, data)


@rpc("authority", "unreliable_ordered", "call_remote", 2)
func s_voice(id: int, data: PackedByteArray) -> void:
	voice_received.emit(id, data)


# ---------- монстр ----------
func send_monster(who: int, pos: Vector3, yaw: float, mode: int) -> void:
	s_monster.rpc(who, pos, yaw, mode)


@rpc("authority", "unreliable_ordered")
func s_monster(who: int, pos: Vector3, yaw: float, mode: int) -> void:
	monster_received.emit(who, pos, yaw, mode)


func kill(id: int) -> void:
	s_kill.rpc(id)
	player_killed.emit(id)


## Монстры, которых видит только один игрок: он сам сообщает, что его поймали.
func caught() -> void:
	if multiplayer.is_server():
		kill(1)
	else:
		c_caught.rpc_id(1)


@rpc("any_peer", "reliable")
func c_caught() -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host() and players.has(id):
		kill(id)


@rpc("authority", "reliable")
func s_kill(id: int) -> void:
	player_killed.emit(id)


# ---------- адреса и UPnP ----------
func local_ips() -> Array[String]:
	var out: Array[String] = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out


## Просит роутер открыть порт. Включается только галочкой в меню.
func upnp_open() -> void:
	if _thread:
		return
	_thread = Thread.new()
	var port := _port
	_thread.start(func():
		var u := UPNP.new()
		var msg := "UPnP: the router did not answer"
		if u.discover(2500) == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() and u.get_gateway().is_valid_gateway():
			if u.add_port_mapping(port, port, "POLAR", "UDP", 0) == UPNP.UPNP_RESULT_SUCCESS:
				msg = "address for friends: %s:%d" % [u.query_external_address(), port]
				_upnp = u
			else:
				msg = "UPnP: the router refused"
		_upnp_done.call_deferred(msg))


func _upnp_done(msg: String) -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	if active:
		upnp_result.emit(msg)
	else:
		_upnp_close()


func _upnp_close() -> void:
	if _upnp:
		_upnp.delete_port_mapping(_port, "UDP")
		_upnp = null


func _exit_tree() -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	_upnp_close()
