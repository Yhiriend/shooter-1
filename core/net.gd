extends Node
## Multijugador por Wi‑Fi local (autoload «Net»). Un teléfono crea la sala (anfitrión, que
## también juega y simula toda la partida) y hasta 3 más se unen; los huecos los llenan bots.
## Ver docs/GDD.md, «Multijugador local».
##
## - Descubrimiento: el anfitrión anuncia la sala por difusión UDP cada segundo; quien busca
##   escucha ese puerto y lista las salas. Si la red bloquea la difusión, se puede escribir
##   la IP del anfitrión a mano.
## - Sala (lobby): 4 puestos, 0–1 equipo A y 2–3 equipo B. Cada uno elige puesto; el
##   anfitrión empieza.
## - Partida: todas las llamadas de red pasan por este nodo (existe igual en todos los
##   teléfonos aunque cambie la escena) y se reenvían a NetMatch.current. Instantáneas,
##   intenciones y disparos van cada uno por su canal: un evento fiable que se retrasa no
##   frena a los demás (ENet entrega en orden dentro de cada canal).

const PORT := 47800
const DISCOVERY_PORT := 47801
const MAX_PLAYERS := 4
const SLOTS := 4
const PROTOCOL := 1
const BROADCAST_INTERVAL := 1.0
const ROOM_TIMEOUT := 3.5
const JOIN_TIMEOUT := 8.0
const GAME_TAG := "pawtners"

signal lobby_changed
signal rooms_changed
signal joined
signal join_failed(reason: String)
## Se cerró la conexión (te fuiste, se fue el anfitrión o te rechazó). `reason` vacío si
## fue a propósito.
signal left(reason: String)

## Hay una sala activa (como anfitrión o cliente).
var online := false
var is_host := false
## En línea y no anfitrión: la partida la simula otro (se consulta en cada cuadro).
var client := false
## Nombre del dispositivo (para la sala cuando el jugador no escribió el suyo).
var my_device := ""
## peer id -> {"name": String (puede estar vacío), "device": String, "slot": int}
var players := {}
## IP -> {"name": String, "players": int, "seen": float}
var rooms := {}
## Dificultad de los bots (la del anfitrión).
var difficulty := 1
## La sala ya está jugando (no admite más jugadores).
var in_match := false
## Equipo del jugador de este teléfono en la partida en curso (los colores son relativos a él).
var local_team := 0
## Último motivo de desconexión, para avisar en el menú.
var last_notice := ""

var _peer: ENetMultiplayerPeer
var _udp_send: PacketPeerUDP
var _udp_listen: PacketPeerUDP
var _broadcast_timer := 0.0
var _clock := 0.0
var _join_timer := -1.0
var _ping_timer := 0.0
## Bloqueo de Wi‑Fi de baja latencia de Android (JavaObject), mientras hay una sala.
var _wifi_lock: Object


## Android pone la antena Wi‑Fi en ahorro de energía entre paquetes, lo que mete picos de
## 100–300 ms. Con WIFI_MODE_FULL_LOW_LATENCY (Android 10+) no lo hace mientras el juego está
## en primer plano. Solo mientras hay una sala; sin conexión no gasta batería de más.
func _set_low_latency_wifi(on: bool) -> void:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return
	if on and _wifi_lock == null:
		var activity: Object = Engine.get_singleton("AndroidRuntime").call("getActivity")
		var context: Object = activity.call("getApplicationContext") if activity else null
		var wifi: Object = context.call("getSystemService", "wifi") if context else null
		if wifi:
			_wifi_lock = wifi.call("createWifiLock", 4, "pawtners_multiplayer")
			if _wifi_lock:
				_wifi_lock.call("setReferenceCounted", false)
				_wifi_lock.call("acquire")
		var error: Object = JavaClassWrapper.get_exception()
		print("Net: Wi‑Fi de baja latencia %s" % ("activado" if error == null and _wifi_lock else "no disponible"))
	elif not on and _wifi_lock:
		_wifi_lock.call("release")
		JavaClassWrapper.get_exception()
		_wifi_lock = null


## Ida y vuelta con el anfitrión (en un cliente) o con el jugador más lento (en el
## anfitrión), para el contador de Ajustes → «Mostrar FPS y ping». -1 sin conexión.
func _round_trip_ms() -> int:
	if not online or _peer == null:
		return -1
	var worst := 0
	for id: int in players:
		if id == my_id():
			continue
		var packet_peer := _peer.get_peer(id)
		if packet_peer:
			worst = maxi(worst, int(packet_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)))
	return worst


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	my_device = _default_name()


func my_id() -> int:
	return multiplayer.get_unique_id() if online else 1


## Nombre escrito por el jugador (vacío si no escribió ninguno).
func my_name() -> String:
	Settings.ensure_loaded()
	return Settings.player_name


## Nombre para la sala: el del jugador o, si no hay, el del dispositivo.
func lobby_name(id: int) -> String:
	var info: Dictionary = players.get(id, {})
	var n := str(info.get("name", "")).strip_edges()
	return n if n != "" else str(info.get("device", "Jugador"))


## Cambia tu nombre (también en una sala ya abierta).
func set_my_name(value: String) -> void:
	Settings.ensure_loaded()
	Settings.player_name = value.strip_edges().substr(0, Settings.PLAYER_NAME_MAX)
	Settings.save()
	if not online or players.is_empty():
		return
	if is_host:
		players[1]["name"] = Settings.player_name
		_push_lobby()
	else:
		_rename.rpc_id(1, Settings.player_name)


## Nombre por defecto: el modelo del teléfono (o del PC), corto.
func _default_name() -> String:
	var n := OS.get_model_name()
	if n == "" or n == "GenericDevice":
		n = "Jugador"
	return n.substr(0, 16)


## Direcciones IPv4 de la red local de este dispositivo (para mostrarlas al crear la sala).
func local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			out.append(ip)
	return out


# --- Crear, unirse y salir ---

func host_room() -> Error:
	leave()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		_peer = null
		return err
	multiplayer.multiplayer_peer = _peer
	online = true
	is_host = true
	client = false
	in_match = false
	Settings.ensure_loaded()
	difficulty = Settings.difficulty
	players = {1: {"name": my_name(), "device": my_device, "slot": 0}}
	_udp_send = PacketPeerUDP.new()
	_udp_send.set_broadcast_enabled(true)
	_udp_send.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_broadcast_timer = 0.0
	_set_low_latency_wifi(true)
	lobby_changed.emit()
	return OK


func join(ip: String) -> Error:
	leave()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(ip, PORT)
	if err != OK:
		_peer = null
		return err
	multiplayer.multiplayer_peer = _peer
	online = true
	is_host = false
	client = true
	in_match = false
	players = {}
	_join_timer = JOIN_TIMEOUT
	_set_low_latency_wifi(true)
	return OK


## Cierra la sala o sale de ella. `reason` se avisa en el menú (vacío = salida voluntaria).
func leave(reason := "") -> void:
	var was_online := online
	if _peer:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_udp_send = null
	online = false
	is_host = false
	client = false
	in_match = false
	players = {}
	_join_timer = -1.0
	_set_low_latency_wifi(false)
	if was_online:
		if reason != "":
			last_notice = reason
		left.emit(reason)


# --- Descubrimiento de salas ---

func start_discovery() -> void:
	stop_discovery()
	rooms.clear()
	_udp_listen = PacketPeerUDP.new()
	# Con la difusión activada, Android toma el «multicast lock» y deja pasar los anuncios.
	_udp_listen.set_broadcast_enabled(true)
	if _udp_listen.bind(DISCOVERY_PORT) != OK:
		_udp_listen = null
	rooms_changed.emit()


func stop_discovery() -> void:
	if _udp_listen:
		_udp_listen.close()
	_udp_listen = null


func _process(delta: float) -> void:
	_clock += delta
	_ping_timer -= delta
	if _ping_timer <= 0.0:
		_ping_timer = 0.5
		StatsOverlay.ping_ms = _round_trip_ms()
	if is_host and _udp_send and not in_match:
		_broadcast_timer -= delta
		if _broadcast_timer <= 0.0:
			_broadcast_timer = BROADCAST_INTERVAL
			var msg := {"g": GAME_TAG, "v": PROTOCOL, "name": lobby_name(1), "n": players.size()}
			_udp_send.put_packet(JSON.stringify(msg).to_utf8_buffer())
	if _udp_listen:
		var changed := false
		while _udp_listen.get_available_packet_count() > 0:
			var data := _udp_listen.get_packet()
			var ip := _udp_listen.get_packet_ip()
			var msg: Variant = JSON.parse_string(data.get_string_from_utf8())
			if msg is Dictionary and msg.get("g") == GAME_TAG and int(msg.get("v", 0)) == PROTOCOL:
				changed = changed or not rooms.has(ip) or rooms[ip]["players"] != int(msg.get("n", 1))
				rooms[ip] = {"name": str(msg.get("name", "Sala")), "players": int(msg.get("n", 1)), "seen": _clock}
		for ip: String in rooms.keys():
			if _clock - float(rooms[ip]["seen"]) > ROOM_TIMEOUT:
				rooms.erase(ip)
				changed = true
		if changed:
			rooms_changed.emit()
	if _join_timer >= 0.0:
		_join_timer -= delta
		if _join_timer < 0.0 and client and players.is_empty():
			leave()
			join_failed.emit("No se encontró la sala. Revisa que estén en la misma red Wi‑Fi.")


# --- Conexión ---

func _on_connected() -> void:
	_hello.rpc_id(1, my_name(), my_device, PROTOCOL)


func _on_connection_failed() -> void:
	leave()
	join_failed.emit("No se pudo conectar con la sala.")


func _on_server_disconnected() -> void:
	var was_match := in_match
	leave("Se perdió la conexión con el anfitrión.")
	if was_match:
		GameMode.go_to_menu(get_tree())


func _on_peer_connected(_id: int) -> void:
	pass  # el cliente se presenta con _hello


func _on_peer_disconnected(id: int) -> void:
	if not is_host:
		return
	var had := players.has(id)
	players.erase(id)
	if in_match:
		if NetMatch.current:
			NetMatch.current.peer_left(id)
	elif had:
		_push_lobby()


# --- Sala ---

func _free_slot() -> int:
	# Primero el equipo con menos jugadores, para que queden parejos.
	var taken := {}
	for info: Dictionary in players.values():
		taken[int(info["slot"])] = true
	for s: int in [2, 1, 3, 0]:
		if not taken.has(s):
			return s
	return -1


func slot_owner(slot: int) -> int:
	for id: int in players:
		if int(players[id]["slot"]) == slot:
			return id
	return 0


func request_slot(slot: int) -> void:
	if is_host:
		_move_to_slot(1, slot)
	elif online:
		_request_slot.rpc_id(1, slot)


func _move_to_slot(id: int, slot: int) -> void:
	if slot < 0 or slot >= SLOTS or slot_owner(slot) != 0 or not players.has(id):
		return
	players[id]["slot"] = slot
	_push_lobby()


func _push_lobby() -> void:
	if not is_host:
		return
	_lobby.rpc(players, difficulty)
	lobby_changed.emit()


func set_difficulty(value: int) -> void:
	if is_host:
		difficulty = value
		_push_lobby()


## El anfitrión empieza la partida para todos.
func start_match() -> void:
	if not is_host:
		return
	in_match = true
	_start.rpc(players, difficulty)


@rpc("any_peer", "reliable")
func _hello(player_name: String, device: String, protocol: int) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	var reason := ""
	if protocol != PROTOCOL:
		reason = "La sala usa otra versión del juego."
	elif in_match:
		reason = "La sala ya está jugando."
	elif players.size() >= MAX_PLAYERS:
		reason = "La sala está llena."
	if reason != "":
		_rejected.rpc_id(id, reason)
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			if _peer:
				_peer.disconnect_peer(id))
		return
	players[id] = {"name": player_name.strip_edges().substr(0, Settings.PLAYER_NAME_MAX),
		"device": device.substr(0, 16), "slot": _free_slot()}
	_push_lobby()


@rpc("any_peer", "reliable")
func _rename(player_name: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host and players.has(id) and not in_match:
		players[id]["name"] = player_name.strip_edges().substr(0, Settings.PLAYER_NAME_MAX)
		_push_lobby()


@rpc("authority", "reliable")
func _rejected(reason: String) -> void:
	leave()
	join_failed.emit(reason)


@rpc("authority", "reliable")
func _lobby(state: Dictionary, diff: int) -> void:
	var first := players.is_empty()
	players = state
	difficulty = diff
	_join_timer = -1.0
	if first:
		joined.emit()
	lobby_changed.emit()


@rpc("any_peer", "reliable")
func _request_slot(slot: int) -> void:
	if is_host:
		_move_to_slot(multiplayer.get_remote_sender_id(), slot)


@rpc("authority", "reliable", "call_local")
func _start(state: Dictionary, diff: int) -> void:
	players = state
	difficulty = diff
	in_match = true
	stop_discovery()
	GameMode.start_match(get_tree(), false)


## Vuelve todos a la sala tras la partida (lo pide el anfitrión).
func back_to_lobby() -> void:
	if is_host:
		in_match = false
		_to_lobby.rpc()


@rpc("authority", "reliable", "call_local")
func _to_lobby() -> void:
	in_match = false
	GameMode.lobby_on_menu = true
	GameMode.go_to_menu(get_tree())


# --- Partida: relevos hacia NetMatch ---

## Anfitrión → clientes: estado de la partida 30 veces por segundo.
func send_snapshot(data: Array) -> void:
	_snap.rpc(data)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _snap(data: Array) -> void:
	if NetMatch.current:
		NetMatch.current.apply_snapshot(data)


## Anfitrión → clientes (o uno solo con `to`): evento fiable de la partida.
func send_event(kind: String, args: Array, to := 0) -> void:
	if to == 0:
		_event.rpc(kind, args)
	else:
		_event.rpc_id(to, kind, args)


@rpc("authority", "reliable")
func _event(kind: String, args: Array) -> void:
	if NetMatch.current:
		NetMatch.current.on_event(kind, args)
	else:
		NetMatch.pending_events.append([kind, args])


## Anfitrión → clientes: disparo (solo visual en los clientes; puede perderse).
func send_shot(args: Array) -> void:
	_shot.rpc(args)


@rpc("authority", "call_remote", "unreliable", 3)
func _shot(args: Array) -> void:
	if NetMatch.current:
		NetMatch.current.on_shot_event(args)


## Cliente → anfitrión: intención continua (mover, apuntar, disparar...).
func send_intent(data: Array) -> void:
	_intent.rpc_id(1, data)


@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _intent(data: Array) -> void:
	if is_host and NetMatch.current:
		NetMatch.current.on_intent(multiplayer.get_remote_sender_id(), data)


## Cliente → anfitrión: acción fiable (habilidad, disparo al soltar, compra, selección).
func send_action(kind: String, args: Array) -> void:
	if is_host:
		if NetMatch.current:
			NetMatch.current.on_action(1, kind, args)
	else:
		_action.rpc_id(1, kind, args)


@rpc("any_peer", "reliable")
func _action(kind: String, args: Array) -> void:
	if is_host and NetMatch.current:
		NetMatch.current.on_action(multiplayer.get_remote_sender_id(), kind, args)
	elif is_host:
		NetMatch.pending_actions.append([multiplayer.get_remote_sender_id(), kind, args])
