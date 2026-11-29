class_name NetMatch
extends Node
## Sincroniza una partida en línea (hijo de MatchManager solo si Net.online).
## Ver docs/GDD.md, «Multijugador local».
##
## Anfitrión (autoridad): simula todo como sin conexión. Aplica la intención que llega de
## cada cliente a su Pawtner (NetController), y envía a los clientes una instantánea 30
## veces por segundo y eventos fiables (rondas, daño, muertes, habilidades, siembra...).
## Cliente: no simula la partida. Su Pawtner se mueve y dispara al momento en su teléfono
## (el anfitrión sigue esa posición, con sus colisiones, y decide el daño); los demás se
## dibujan interpolados 100 ms atrás según la hora del anfitrión. Las habilidades se
## repiten en el cliente solo como efecto visual.

static var current: NetMatch
## Mensajes que llegaron antes de que existiera NetMatch (la escena aún cargaba).
static var pending_events: Array = []
static var pending_actions: Array = []

signal spawned

const SNAPSHOT_EVERY := 2  # cuadros de física (60 Hz / 2 = 30 Hz)
const INTERP_DELAY := 0.1
const HEADER := 12
const PER := 21
const LOAD_TIMEOUT := 45.0
const PICK_TIMEOUT := 60.0
## Si el Pawtner propio se separa más que esto de donde lo tiene el anfitrión, se recoloca
## (con Wi‑Fi normal la diferencia es de unos centímetros por la latencia).
const SNAP_ERROR := 2.5
const INTERACT_CODES: Array[String] = ["", MatchManager.ACTION_PLANT, MatchManager.ACTION_UPROOT, MatchManager.ACTION_RESCUE]

var m: MatchManager
## Alineación (igual en todos): [{"slot", "team", "peer", "char", "name"}], en el orden de
## m.pawtners. peer = 0 si es un bot; name = el que escribió el jugador (puede estar vacío).
var table: Array = []
var _peer_index := {}  # peer -> índice en m.pawtners
var _loaded := {}
var _picks := {}  # peer -> índice en Roster.CHARACTERS
var _frame := 0
var _econ_dirty := {}  # índice -> true
var _waiting: NetWaitingView

# --- Cliente ---
var _got_pick := false
var _got_table := false
var _local_index := -1
var _clock := 0.0
## Diferencia entre el reloj de este teléfono y el del anfitrión (estimada).
var _offset := 0.0
var _offset_ready := false
## Por índice: Array de [hora del anfitrión, posición, giro].
var _buffers: Array = []
var _seq := 0
var _shoot_was := false
## Última «época» del Pawtner propio: cambia cuando el anfitrión lo recoloca.
var _local_epoch := -1
## Objetos de habilidades por identificador de red (para quitarlos cuando el anfitrión los quita).
var _fx := {}
## Margen de interpolación actual: sube solo si los paquetes llegan irregulares.
var _interp_delay := INTERP_DELAY
## Mayor hueco reciente entre instantáneas (decae poco a poco).
var _jitter := 0.0
var _last_snap := -1.0

# --- Diagnóstico (se escribe en el registro cada DIAG_EVERY s: adb logcat -s godot) ---
const DIAG_EVERY := 10.0
var _diag_time := 0.0
var _diag := {}
var _intent_last := {}  # peer -> hora de la última intención


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	process_physics_priority = 10  # después de controladores y Pawtners
	m = get_parent() as MatchManager
	for e: Array in pending_actions:
		on_action(e[0], e[1], e[2])
	pending_actions.clear()
	var events := pending_events.duplicate()
	pending_events.clear()
	for e: Array in events:
		on_event(e[0], e[1])


func _idx(p: Pawtner) -> int:
	return m.pawtners.find(p) if p else -1


func _at(i: int) -> Pawtner:
	return m.pawtners[i] if i >= 0 and i < m.pawtners.size() else null


# --- Inicio: carga, selección de Pawtner y alineación ---

## Espera a que todos carguen, cada uno elige su Pawtner y se crea la alineación. Mientras
## tanto se ve la pantalla de espera (quién ya eligió y con qué Pawtner).
func handshake(hud: CanvasLayer) -> void:
	_waiting = NetWaitingView.new()
	_waiting.name = "NetWaiting"
	hud.add_child(_waiting)
	_waiting.set_title("Esperando a que todos carguen…")
	_refresh_waiting()
	if Net.is_host:
		var t := 0.0
		while not _everyone(_loaded) and t < LOAD_TIMEOUT:
			await get_tree().process_frame
			t += get_process_delta_time()
		Net.send_event("pick", [])
		await _pick(hud)
		_picks[1] = _my_pick
		_broadcast_picks()
		t = 0.0
		while not _everyone(_picks) and t < PICK_TIMEOUT:
			await get_tree().process_frame
			t += get_process_delta_time()
		_build_table()
		Net.send_event("spawn", [table])
	else:
		Net.send_action("loaded", [])
		while not _got_pick:
			await get_tree().process_frame
		await _pick(hud)
		Net.send_action("pick", [_my_pick])
		while not _got_table:
			await get_tree().process_frame
	_waiting.queue_free()
	_waiting = null
	_spawn()


var _my_pick := -1


## Selección de Pawtner (la pantalla de espera se oculta mientras eliges).
func _pick(hud: CanvasLayer) -> void:
	_waiting.visible = false
	var mine: CharacterData = await m._pick_character(hud)
	_my_pick = Roster.CHARACTERS.find(mine)
	_waiting.visible = true
	_waiting.set_title("¡Listo! Esperando a los demás…")
	_waiting.set_mine(mine, Settings.label_for(Net.my_name(), mine))
	_refresh_waiting()


## Anfitrión: avisa a todos quién ya eligió (y con qué Pawtner).
func _broadcast_picks() -> void:
	Net.send_event("picks", [_picks])
	_refresh_waiting()


func _refresh_waiting() -> void:
	if _waiting == null:
		return
	var rows: Array = []
	for slot in Net.SLOTS:
		var id := Net.slot_owner(slot)
		if id == 0:
			continue
		var c := int(_picks.get(id, -1))
		if id == Net.my_id() and _my_pick >= 0:
			c = _my_pick
		rows.append({"name": Net.lobby_name(id), "team": slot / 2, "char": c, "you": id == Net.my_id()})
	_waiting.set_players(rows)


func _everyone(marks: Dictionary) -> bool:
	for id: int in Net.players:
		if id != 1 and not marks.has(id):
			return false
	return true


## Humanos en sus puestos con el Pawtner elegido; los bots, con los que no use su equipo.
func _build_table() -> void:
	table = []
	var used := [[], []]
	for slot in Net.SLOTS:
		var peer := Net.slot_owner(slot)
		var team := slot / 2
		var c := -1
		var label := ""
		if peer != 0:
			c = int(_picks.get(peer, -1))
			if c < 0:
				c = randi() % Roster.CHARACTERS.size()
			label = str(Net.players[peer].get("name", ""))
			used[team].append(c)
		table.append({"slot": slot, "team": team, "peer": peer, "char": c, "name": label})
	for e: Dictionary in table:
		if int(e["char"]) >= 0:
			continue
		var options: Array = []
		for i in Roster.CHARACTERS.size():
			if not used[e["team"]].has(i):
				options.append(i)
		if options.is_empty():
			options = range(Roster.CHARACTERS.size())
		e["char"] = options.pick_random()
		used[e["team"]].append(e["char"])


func _spawn() -> void:
	var me := Net.my_id()
	for e: Dictionary in table:
		if int(e["peer"]) == me:
			Net.local_team = int(e["team"])
	if Perception.current:
		Perception.current.local_team = Net.local_team
	for i in table.size():
		var e: Dictionary = table[i]
		var peer := int(e["peer"])
		var kind := "puppet"
		if peer == me:
			kind = "player"
			_local_index = i
		elif Net.is_host:
			kind = "remote" if peer != 0 else "bot"
		var c: CharacterData = Roster.CHARACTERS[int(e["char"])]
		# Sobre la cabeza: el nombre del jugador; si no escribió uno, el del personaje.
		var label := Settings.label_for(str(e["name"]), c, peer == me) if peer != 0 else c.display_name
		m.spawn_net(c, int(e["team"]), kind, label)
		if peer != 0:
			_peer_index[peer] = i
	_buffers.resize(m.pawtners.size())
	for i in _buffers.size():
		_buffers[i] = []
	if Net.is_host:
		_connect_host_signals()
	spawned.emit()


func _connect_host_signals() -> void:
	for i in m.pawtners.size():
		var p := m.pawtners[i]
		p.damaged.connect(func(amount: float, to_shield: float, source: Pawtner) -> void:
			Net.send_event("dmg", [i, amount, to_shield, _idx(source)]))
		p.died.connect(func(_v: Pawtner, killer: Pawtner) -> void: Net.send_event("die", [i, _idx(killer)]))
		p.revived.connect(func() -> void: Net.send_event("revive", [i, p.health, p.global_position]))
		p.kit.ability_cast.connect(func(slot: String, _a: AbilityData) -> void:
			Net.send_event("cast", [i, slot, p.kit.last_target, p.kit.cast_count]))
	m.round_started.connect(func(n: int) -> void:
		var spots := PackedVector3Array()
		for p in m.pawtners:
			spots.append(p.global_position)
		Net.send_event("round", [n, m.attacker_team, _idx(m.seed.carrier), spots]))
	m.phase_changed.connect(func(ph: int, t: float) -> void: Net.send_event("phase", [ph, t]))
	m.round_ended.connect(func(w: int, r: String) -> void: Net.send_event("round_end", [w, r, m.score[0], m.score[1]]))
	m.match_finished.connect(func(w: int) -> void:
		var all_stats: Array = []
		for p in m.pawtners:
			all_stats.append(m.stats.get(p, {}))
		Net.send_event("match_end", [w, all_stats]))
	m.planted.connect(func() -> void: Net.send_event("planted", [m.plant.site, m.plant.global_position]))
	m.economy.credits_changed.connect(func(p: Pawtner, _c: int) -> void: _mark_econ(p))
	m.economy.purchases_changed.connect(_mark_econ)


func _mark_econ(p: Pawtner) -> void:
	var i := _idx(p)
	if i >= 0 and int(table[i]["peer"]) > 1:
		_econ_dirty[i] = true


## Un jugador se fue a mitad de partida: su Pawtner pasa a ser un bot.
func peer_left(peer: int) -> void:
	_loaded.erase(peer)
	_picks.erase(peer)
	if _waiting:
		_broadcast_picks()
	if not _peer_index.has(peer):
		return
	var i: int = _peer_index[peer]
	_peer_index.erase(peer)
	table[i]["peer"] = 0
	var p := _at(i)
	if p == null:
		return
	var nc := p.get_node_or_null("NetController")
	if nc:
		nc.queue_free()
	p.net_follow = false
	m.make_bot(p)
	Net.send_event("bot", [i])


# --- Objetos de habilidades ---

## Objetos de habilidades que existen ahora (antes de lanzar una).
static func fx_before(tree: SceneTree) -> Dictionary:
	var ids := {}
	for n in tree.get_nodes_in_group(AbilityEffects.GROUP):
		ids[n.get_instance_id()] = true
	return ids


## Pone el mismo identificador a los objetos que creó un lanzamiento en el anfitrión y en
## cada cliente (se crean en el mismo orden). Cuando el anfitrión quita uno antes de tiempo
## (muro roto, vigía recogido, trampa que saltó), los clientes quitan el suyo.
static func tag_fx(tree: SceneTree, before: Dictionary, prefix: String) -> void:
	var fresh: Array[Node] = []
	for n in tree.get_nodes_in_group(AbilityEffects.GROUP):
		if not before.has(n.get_instance_id()):
			fresh.append(n)
	# Todos cuelgan del mapa: el orden de hijos es el de creación.
	fresh.sort_custom(func(a: Node, b: Node) -> bool: return a.get_index() < b.get_index())
	for k in fresh.size():
		var id := "%s:%d" % [prefix, k]
		var node := fresh[k]
		if Net.is_host:
			node.tree_exiting.connect(func() -> void:
				if current and current.is_inside_tree() and Net.online:
					Net.send_event("fx_gone", [id]))
		elif current:
			current._fx[id] = node


# --- Diagnóstico ---

func _diag_add(key: String, value: float, mode := "max") -> void:
	match mode:
		"max":
			_diag[key] = maxf(float(_diag.get(key, 0.0)), value)
		"sum":
			_diag[key] = float(_diag.get(key, 0.0)) + value


## Tirones de cuadro de este teléfono (cuadros dibujados de más de 25 ms).
func _process(delta: float) -> void:
	if m == null or m.pawtners.is_empty():
		return
	_diag_add("frames", 1.0, "sum")
	_diag_add("frame_max_ms", delta * 1000.0)
	if delta > 0.025:
		_diag_add("hitches", 1.0, "sum")
	_diag_time += delta
	if _diag_time >= DIAG_EVERY:
		_diag_time = 0.0
		_report_diag()


func _report_diag() -> void:
	var fps := float(_diag.get("frames", 0.0)) / DIAG_EVERY
	var line := "NET_DIAG %s r=%d fps=%.0f tirones=%d peor_cuadro=%dms ping=%dms" % [
		"anfitrion" if Net.is_host else "cliente", m.round_number, fps, int(_diag.get("hitches", 0.0)),
		int(_diag.get("frame_max_ms", 0.0)), StatsOverlay.ping_ms]
	if Net.is_host:
		line += " hueco_intencion_max=%dms huecos>100ms=%d" % [int(_diag.get("intent_gap_ms", 0.0)),
			int(_diag.get("intent_gaps", 0.0))]
	else:
		line += " hueco_instantanea_max=%dms huecos>100ms=%d sin_datos=%d retardo=%dms recolocado=%d" % [
			int(_diag.get("snap_gap_ms", 0.0)), int(_diag.get("snap_gaps", 0.0)),
			int(_diag.get("starved", 0.0)), int(_interp_delay * 1000.0), int(_diag.get("relocated", 0.0))]
	print(line)
	_diag.clear()


# --- Anfitrión: cada cuadro ---

func _physics_process(delta: float) -> void:
	if m.pawtners.is_empty():
		return
	if Net.is_host:
		_frame += 1
		if _frame % SNAPSHOT_EVERY == 0:
			Net.send_snapshot(_build_snapshot())
		for i: int in _econ_dirty:
			var p := _at(i)
			if p:
				Net.send_event("econ", [i] + m.economy.export_record(p), int(table[i]["peer"]))
		_econ_dirty.clear()
	else:
		_clock += delta
		_interpolate_others()
		_send_intent()


func _build_snapshot() -> Array:
	var s: Array = [m.phase, m.time_left, m.round_number, m.score[0], m.score[1], m.attacker_team,
		m.seed.state, _idx(m.seed.carrier), m.seed.global_position,
		m.plant.elapsed if m.plant else -1.0, m.plant.uproot_progress if m.plant else 0.0,
		_frame / float(Engine.physics_ticks_per_second)]
	for p in m.pawtners:
		var w := p.weapon
		var flags := (1 if p.is_alive else 0) | (4 if p.frozen else 0) | (8 if p.setup_lock else 0) \
			| (16 if p.is_interacting else 0) | (32 if p.is_aiming_fine else 0) | (64 if p.is_burrowing() else 0) \
			| (128 if w.is_reloading else 0)
		s.append_array([p.global_position, p.rotation.y, p.aim_point, p.move_state, p.health, p.shield, flags,
			p.interaction_progress, maxi(INTERACT_CODES.find(p.available_interaction), 0),
			maxi(Economy.WEAPONS.find(w.data), 0), w.ammo, w.reload_left(), p.armor_index,
			p.kit.charges.get("C", 0), p.kit.charges.get("Q", 0), p.kit.charges.get("E", 0), p.kit.ult_points,
			p.visual_height(), p.blind_time_left(), p.stun_time_left(), p.net_epoch])
	return s


## Disparo hecho en el anfitrión (de cualquiera): los clientes lo dibujan.
func on_local_shot(p: Pawtner, origin: Vector3, velocities: PackedVector3Array, data: WeaponData) -> void:
	Net.send_shot([_idx(p), origin, velocities, maxi(Economy.WEAPONS.find(data), 0)])


func on_intent(peer: int, data: Array) -> void:
	var now := Time.get_ticks_msec()
	if _intent_last.has(peer):
		var gap := float(now - int(_intent_last[peer]))
		_diag_add("intent_gap_ms", gap)
		if gap > 100.0:
			_diag_add("intent_gaps", 1.0, "sum")
	_intent_last[peer] = now
	var p := _at(int(_peer_index.get(peer, -1)))
	var nc := p.get_node_or_null("NetController") as NetController if p else null
	if nc:
		nc.apply(data)


func on_action(peer: int, kind: String, args: Array) -> void:
	match kind:
		"loaded":
			_loaded[peer] = true
			return
		"pick":
			_picks[peer] = int(args[0])
			_broadcast_picks()
			return
	var p := m.player if peer == 1 else _at(int(_peer_index.get(peer, -1)))
	if p == null:
		return
	match kind:
		"ability":
			p.ability_target = args[1]
			p.has_ability_target = args[2]
			p.wants_ability = args[0]
		"shoot":
			var nc := p.get_node_or_null("NetController") as NetController
			if nc:
				nc.pending_shot = true
		"shop":
			Shop.apply_purchase(m, p, args[0], int(args[1]))


# --- Cliente ---

func _send_intent() -> void:
	var p := m.player
	if p == null:
		return
	_seq += 1
	Net.send_intent([_seq, p.move_input, p.wants_walk, p.wants_aim_fine, p.wants_shoot, p.wants_reload,
		p.wants_interact, p.aim_point, p.global_position, p.rotation.y, _local_epoch, _clock])
	# Armas que disparan al soltar: el tiro de un solo cuadro va también por el canal fiable.
	var once := p.weapon != null and (p.weapon.data.fire_on_release or p.weapon.data.touch_fire_on_release)
	if once and p.wants_shoot and not _shoot_was:
		Net.send_action("shoot", [])
	_shoot_was = p.wants_shoot


## Coloca a los demás en la hora del anfitrión de hace 100 ms, entre las dos instantáneas
## que la rodean (así el ritmo irregular con que llegan los paquetes no se nota).
func _interpolate_others() -> void:
	if not _offset_ready:
		return
	# El margen se adapta al peor hueco reciente entre paquetes (entre 100 y 250 ms).
	_jitter = maxf(_jitter - 0.02 * get_physics_process_delta_time(), 0.0)
	_interp_delay = lerpf(_interp_delay, clampf(_jitter + 0.03, INTERP_DELAY, 0.25), 0.05)
	var t := _clock - _offset - _interp_delay
	var starved := false
	for i in m.pawtners.size():
		if i == _local_index:
			continue
		var buf: Array = _buffers[i]
		if buf.is_empty():
			continue
		var p := m.pawtners[i]
		while buf.size() > 2 and float(buf[1][0]) <= t:
			buf.pop_front()
		var a: Array = buf[0]
		if t <= float(a[0]):
			p.global_position = a[1]
			p.rotation.y = a[2]
			continue
		if buf.size() == 1:
			starved = true
			p.global_position = a[1]
			p.rotation.y = a[2]
			continue
		var b: Array = buf[1]
		if t > float(b[0]):
			# Se acabaron los datos (paquetes atrasados): sigue en la misma dirección hasta
			# 200 ms en vez de congelarse y saltar.
			starved = true
			var span := maxf(float(b[0]) - float(a[0]), 0.001)
			var vel := ((b[1] as Vector3) - (a[1] as Vector3)) / span
			p.global_position = (b[1] as Vector3) + vel * minf(t - float(b[0]), 0.2)
			p.rotation.y = b[2]
			continue
		var k := clampf((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
		p.global_position = (a[1] as Vector3).lerp(b[1], k)
		p.rotation.y = lerp_angle(a[2], b[2], k)
	if starved:
		_diag_add("starved", 1.0, "sum")


func apply_snapshot(s: Array) -> void:
	if m == null or m.pawtners.size() * PER + HEADER != s.size():
		return
	# Reloj del anfitrión: la diferencia baja enseguida si un paquete llega antes de lo
	# esperado y sube despacio, para no saltar con cada paquete atrasado.
	if _last_snap >= 0.0:
		var gap := _clock - _last_snap
		_jitter = maxf(_jitter, gap)
		_diag_add("snap_gap_ms", gap * 1000.0)
		if gap > 0.1:
			_diag_add("snap_gaps", 1.0, "sum")
	_last_snap = _clock
	var measured := _clock - float(s[11])
	if not _offset_ready or measured < _offset:
		_offset = measured
		_offset_ready = true
	else:
		_offset = lerpf(_offset, measured, 0.02)
	if m.phase != MatchManager.Phase.PLANTED:
		m.time_left = s[1]
	m.round_number = s[2]
	m.score[0] = s[3]
	m.score[1] = s[4]
	m.attacker_team = s[5]
	_apply_seed(s[6], s[7], s[8])
	if m.plant and float(s[9]) >= 0.0:
		m.plant.elapsed = s[9]
		m.plant.uproot_progress = s[10]
	for i in m.pawtners.size():
		_apply_pawtner(i, s.slice(HEADER + i * PER, HEADER + (i + 1) * PER), float(s[11]))


func _apply_seed(state: int, carrier: int, pos: Vector3) -> void:
	var seed := m.seed
	match state:
		MoonSeed.State.CARRIED:
			var c := _at(carrier)
			if c and (seed.state != MoonSeed.State.CARRIED or seed.carrier != c):
				seed.give_to(c)
		MoonSeed.State.DROPPED:
			if seed.state != MoonSeed.State.DROPPED:
				seed.drop(pos)
		_:
			if seed.state != MoonSeed.State.NONE:
				seed.clear()


func _apply_pawtner(i: int, d: Array, server_time: float) -> void:
	var p := m.pawtners[i]
	var local := i == _local_index
	var flags := int(d[6])
	var alive := flags & 1 != 0
	if alive != p.is_alive:
		# Respaldo: lo normal es que llegue antes el evento de muerte o rescate.
		if alive:
			p.revive(d[4])
		else:
			p.net_die(null)
	if p.health != float(d[4]) or p.shield != float(d[5]):
		p.health = d[4]
		p.shield = d[5]
		p.health_changed.emit(p.health, p.shield)
	p.frozen = flags & 4 != 0
	p.setup_lock = flags & 8 != 0
	p.is_interacting = flags & 16 != 0
	p.net_burrowing = flags & 64 != 0
	p.interaction_progress = d[7]
	p.available_interaction = INTERACT_CODES[clampi(int(d[8]), 0, INTERACT_CODES.size() - 1)]
	var data: WeaponData = Economy.WEAPONS[clampi(int(d[9]), 0, Economy.WEAPONS.size() - 1)]
	if p.weapon.data != data:
		p.equip(data)
	if not local:
		# Tu arma la lleva tu teléfono (dispara al momento); la de los demás, el anfitrión.
		p.weapon.set_remote_state(int(d[10]), flags & 128 != 0, d[11])
	p.armor_index = d[12]
	var kit := p.kit
	var changed := false
	for k in 3:
		var slot: String = ["C", "Q", "E"][k]
		if int(kit.charges.get(slot, 0)) != int(d[13 + k]):
			kit.charges[slot] = int(d[13 + k])
			changed = true
	if kit.ult_points != int(d[16]):
		kit.ult_points = d[16]
		changed = true
	if changed:
		kit.changed.emit()
	p.set_net_status(d[17], d[18], d[19])
	if local:
		_check_local_position(p, d[0], int(d[20]))
	else:
		p.move_state = d[3]
		p.aim_point = d[2]
		p.is_aiming_fine = flags & 32 != 0
		(_buffers[i] as Array).append([server_time, d[0], d[1]])


## Tu Pawtner lo mueve tu teléfono; solo se recoloca donde dice el anfitrión cuando él lo
## movió (aparecer, rescate, carrera o salto de una habilidad: cambia la «época»), mientras
## está muerto o en un movimiento especial, o si se separó demasiado.
func _check_local_position(p: Pawtner, server_pos: Vector3, epoch: int) -> void:
	var snap := epoch != _local_epoch or not p.is_alive or p.is_in_motion() \
		or p.global_position.distance_to(server_pos) > SNAP_ERROR
	_local_epoch = epoch
	if snap and p.global_position.distance_to(server_pos) > 0.05:
		_diag_add("relocated", 1.0, "sum")
		p.global_position = server_pos
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()


func on_shot_event(args: Array) -> void:
	var p := _at(int(args[0]))
	# Tus propios disparos ya se dibujaron en tu teléfono al momento.
	if p == null or p == m.player:
		return
	var data: WeaponData = Economy.WEAPONS[clampi(int(args[3]), 0, Economy.WEAPONS.size() - 1)]
	var origin: Vector3 = args[1]
	var vels: PackedVector3Array = args[2]
	if vels.size() > 0:
		p.face_now(vels[0].normalized())
	for v in vels:
		var proj := Projectile.new()
		proj.visual_only = true
		proj.setup(p, origin, v, 0.0, data.max_range + Weapon.MUZZLE_FORWARD, data.projectile_color,
			data.projectile_radius, Perception.current.team_rids(p.team) if Perception.current else [])
		get_tree().current_scene.add_child(proj)
	var muzzle := origin + (vels[0].normalized() if vels.size() > 0 else p.facing()) * Weapon.MUZZLE_FORWARD
	Sfx.at(data.sound, muzzle, -2.0)
	if Perception.current:
		Perception.current.emit_noise(p, p.global_position, data.noise_radius)
	p.weapon.fired.emit()


func on_event(kind: String, args: Array) -> void:
	match kind:
		"pick":
			_got_pick = true
		"picks":
			_picks = args[0]
			_refresh_waiting()
		"spawn":
			table = args[0]
			_got_table = true
		"round":
			for i in _buffers.size():
				_buffers[i] = []
			_fx.clear()
			m.client_start_round(args[0], args[1], _at(args[2]), args[3])
		"phase":
			m.client_set_phase(args[0], args[1])
		"round_end":
			m.client_end_round(args[0], args[1], args[2], args[3])
		"match_end":
			var all_stats: Array = args[1]
			for i in mini(all_stats.size(), m.pawtners.size()):
				m.stats[m.pawtners[i]] = all_stats[i]
			m.client_finish_match(args[0])
		"planted":
			m.client_planted(args[0], args[1])
		"dmg":
			var p := _at(args[0])
			if p:
				p.net_damaged(args[1], args[2], _at(args[3]))
		"die":
			var p := _at(args[0])
			if p and p.is_alive:
				p.net_die(_at(args[1]))
		"revive":
			var p := _at(args[0])
			if p:
				m.client_revive(p, args[1], args[2])
		"cast":
			var p := _at(args[0])
			if p:
				p.kit.cast_mirror(args[1], args[2], int(args[3]))
		"fx_gone":
			var node: Variant = _fx.get(args[0])
			_fx.erase(args[0])
			if node != null and is_instance_valid(node):
				(node as Node).queue_free()
		"econ":
			var p := _at(args[0])
			if p:
				m.economy.import_record(p, args[1], args[2])
		"bot":
			pass
