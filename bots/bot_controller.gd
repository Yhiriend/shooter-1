class_name BotController
extends Node
## IA que escribe la misma intención que el PlayerController.
## Solo usa lo que su equipo ve u oye (Perception) y lo que es público en la partida
## (dónde está la semilla caída o la planta). Ver docs/GDD.md, «Bots (IA)».

enum State { ADVANCE, HOLD, COMBAT, INVESTIGATE, OBJECTIVE }

@export_group("Dificultad")
## Tiempo desde que ve a un enemigo hasta que empieza a disparar.
@export var reaction_time := 0.4
## Error de puntería inicial (grados); baja con el tiempo apuntando.
@export var aim_error_deg := 7.0
@export var aim_settle_time := 0.8
@export var burst_time := 0.45
@export var burst_pause := 0.3

@export_group("Comportamiento")
## Zonas a las que va cuando no tiene un objetivo urgente: "A", "B", "M".
@export var goal_zones: PackedStringArray = ["A", "B", "M"]
@export var hold_time_min := 2.0
@export var hold_time_max := 5.0
## Por debajo de esta fracción del alcance deja de acercarse y se planta a disparar.
@export var engage_distance_ratio := 0.75
## Distancia máxima a la que va a rescatar a su compañero.
@export var rescue_max_distance := 18.0

const OBJECTIVE_EVAL_INTERVAL := 0.3
## Antes de sembrar, los defensores no persiguen más allá de esta fila: aguantan su zona.
const DEFENSE_MAX_ROW := 19

var state := State.ADVANCE

var _pawtner: Pawtner
var _map: HuertoLunar
var _path := PackedVector3Array()
var _path_index := 0
var _goal := Vector3.ZERO
var _hold_left := 0.0
## Sala de pruebas: permisos del bot. Sin moverse se queda en su sitio (puede girar y
## disparar); sin atacar no dispara, no usa habilidades ni siembra/arranca. Sin ninguno
## de los dos es un blanco quieto.
var can_move := true
var can_attack := true
var _target: Pawtner
var _target_time := 0.0
var _aim_error_start := 0.0
var _burst_clock := 0.0
var _last_known := Vector3.ZERO
var _repath_left := 0.0
var _stuck_time := 0.0
var _objective_timer := 0.0
## Interacción a mantener al llegar al objetivo ("" = solo ir).
var _objective_action := ""
var _abilities := BotAbilities.new()
## Atacante esperando en el punto de reunión a que el dúo entre junto.
var _staging := false

# --- Movimiento natural (rodear, suavizar, no trabarse) ---
## Otro Pawtner a menos de esto y delante en el trayecto: se le rodea por un costado.
const AVOID_DISTANCE := 1.4
## Mientras rodea, mantiene el mismo lado este tiempo (si no, zigzaguea).
const AVOID_SIDE_TIME := 0.7
## Trabado: sin avanzar este tiempo con intención de moverse.
const STUCK_TIME := 0.6
## Hasta qué distancia mira adelante para saltar puntos del camino en línea recta.
const SMOOTH_LOOKAHEAD := 7.0
## Rapidez con la que la dirección de marcha gira hacia la deseada (curvas en vez de esquinas).
const STEER_SHARPNESS := 10.0
var _dt := 0.0
var _move_dir := Vector2.ZERO
var _avoid_side := 0.0
var _avoid_left := 0.0
## Veces seguidas que se trabó en el mismo trayecto: a la segunda da un paso al costado.
var _stuck_count := 0
## Pawtners que le taparon el paso hace poco (posiciones): los caminos los rodean mientras
## dure la memoria, aunque se recalculen por otro motivo (combate, objetivo).
const BLOCKER_MEMORY := 4.0
var _blockers: Array[Vector3] = []
var _blockers_left := 0.0

# --- Toques humanos ---
## Reacción de este encuentro: la base con variación (nadie reacciona siempre igual).
var _reaction := 0.4
## Paso lateral entre ráfagas en combate: dirección (-1, 0, 1) y tiempo restante.
var _strafe_side := 0.0
var _strafe_left := 0.0
## Esperando en un puesto: hacia dónde mira y cuándo cambia.
var _look_dir := Vector3.ZERO
var _look_left := 0.0
var _last_noise := Vector3.ZERO
var _last_noise_age := INF
## Defensor rotador: cuántos metros hacia su spawn (norte) del punto medio entre macetas.
const ROTATOR_BACK := 3.0
## Atacantes sigilosos: cuántos y desde qué distancia de la maceta caminan.
const SNEAK_CHANCE := 0.6
const SNEAK_DISTANCE := 10.0
var _sneaky := false
## Defensores: distancia a la que se consideran juntos; tiempo de planta por encima del cual
## esperan al compañero para recuperar, y a qué distancia de la planta se reúnen.
const REGROUP_DISTANCE := 7.0
const RETAKE_MIN_TIME := 18.0
const RETAKE_RALLY_DISTANCE := 9.0
## Solo espera al compañero para recuperar si está a menos de esto (si no, entra).
const RETAKE_WAIT_MAX_DISTANCE := 20.0
## Tras una orden de ping («Voy», «Cuidado»), cuánto se queda en el punto al llegar.
const ORDER_HOLD_TIME := 7.0
var _order_hold := 0.0
## Línea de tiro al objetivo (cacheada unas décimas: un rayo por bot y no por cuadro).
const LOF_INTERVAL := 0.15
## Desplazamiento lateral de los rayos de los costados (el ancho del cuerpo del objetivo).
const LOF_SIDE_OFFSET := 0.35
var _lof_left := 0.0
var _lof_clear := true
var _lof_target: Pawtner


## Aplica una dificultad (ver Settings.BOT_PRESETS).
func apply_preset(preset: Dictionary) -> void:
	reaction_time = preset["reaction"]
	aim_error_deg = preset["aim_error"]
	aim_settle_time = preset["settle"]
	burst_time = preset["burst"]
	burst_pause = preset["pause"]
	_abilities.slot_cooldown = preset["ability_cooldown"]


func setup(map: HuertoLunar) -> void:
	_map = map


func _ready() -> void:
	process_physics_priority = -1
	_pawtner = get_parent() as Pawtner
	assert(_pawtner != null, "BotController debe ser hijo de un Pawtner")
	if Perception.current:
		Perception.current.noise_heard.connect(_on_noise_heard)
	_pawtner.revived.connect(_choose_new_goal)


## Lo llama MatchManager al empezar cada ronda.
func reset_for_round(zones: PackedStringArray) -> void:
	goal_zones = zones
	_abilities.reset_round()
	_target = null
	_objective_action = ""
	_burst_clock = 0.0
	# Algunos atacantes se acercan a la maceta caminando (en silencio) y otros corriendo.
	_sneaky = randf() < SNEAK_CHANCE
	_choose_new_goal()


func _prof_physics_process(delta: float) -> void:
	_clear_intent()
	if not _pawtner.is_alive or _map == null or _pawtner.frozen:
		return
	if not can_move and not can_attack:
		return
	_dt = delta
	_last_noise_age += delta
	_avoid_left = maxf(_avoid_left - delta, 0.0)
	_blockers_left = maxf(_blockers_left - delta, 0.0)
	_think(delta)
	_apply_limits()


## Aplica los permisos de la sala de pruebas a la intención ya decidida.
func _apply_limits() -> void:
	if not can_move:
		_pawtner.move_input = Vector2.ZERO
		_pawtner.wants_walk = false
	if not can_attack:
		_pawtner.wants_shoot = false
		_pawtner.wants_interact = false
		_pawtner.wants_ability = ""


func _think(delta: float) -> void:
	if _pawtner.setup_lock:
		_setup_phase(delta)
		return

	# Sin permiso para atacar (sala de pruebas) ignora a los rivales: no se frena a apuntar
	# y sigue su recorrido, como un blanco en movimiento.
	var enemy := _closest_visible_enemy() if can_attack else null
	if _should_plant_now(enemy):
		# Ya en la maceta: sembrar mientras el compañero cubre (o si no hay nadie a la vista).
		_pawtner.wants_interact = true
		if enemy:
			_pawtner.aim_point = enemy.global_position
		return
	if enemy:
		if enemy != _target:
			_target = enemy
			_target_time = 0.0
			_aim_error_start = randf_range(-aim_error_deg, aim_error_deg)
			_reaction = reaction_time * randf_range(0.75, 1.35)
		_last_known = enemy.global_position
		state = State.COMBAT
	elif state == State.COMBAT:
		# Lo perdimos de vista: ir a donde lo vimos por última vez, con cuidado.
		_target = null
		_investigate(_last_known)

	if state != State.COMBAT:
		# Sin nadie a la vista: llenar el cargador antes del próximo duelo.
		_pawtner.wants_reload = enemy == null
		_objective_timer -= delta
		if _objective_timer <= 0.0:
			_objective_timer = OBJECTIVE_EVAL_INTERVAL
			_evaluate_objective()

	match state:
		State.ADVANCE, State.INVESTIGATE:
			_follow_path(delta)
		State.HOLD:
			_hold(delta)
		State.COMBAT:
			_combat(delta)
		State.OBJECTIVE:
			_pursue_objective(delta)
	# Las habilidades se deciden al final: pueden ajustar el movimiento (impulsos).
	if can_attack:
		_abilities.think(self, _pawtner, delta)


## Fase de compra: solo va a su puesto si está dentro de su zona (los defensores, a su maceta)
## y prepara trampas o vigías. No combate ni investiga ruidos.
func _setup_phase(delta: float) -> void:
	var m := MatchManager.current
	if m and m.in_setup_zone(_pawtner, _goal):
		match state:
			State.ADVANCE:
				_follow_path(delta)
			State.HOLD:
				_hold_left = maxf(_hold_left, 1.0)  # quedarse en el puesto hasta que empiece la acción
	if can_attack:
		_abilities.think(self, _pawtner, delta)


func _should_plant_now(enemy: Pawtner) -> bool:
	var m := MatchManager.current
	if m == null or not _pawtner.carrying_seed or not m.attack_go \
			or _pawtner.available_interaction != MatchManager.ACTION_PLANT:
		return false
	if enemy == null:
		return true
	for mate in m.team_members(_pawtner.team):
		if mate != _pawtner and mate.is_alive:
			return true
	return false


# --- Consultas para BotAbilities ---

## Enemigo con el que está combatiendo (o null).
func current_target() -> Pawtner:
	return _target if state == State.COMBAT else null


## Interacción del objetivo actual ("Sembrar", "Arrancar", "Rescatar" o "").
func objective_action() -> String:
	return _objective_action if state == State.OBJECTIVE else ""


## Punto al que se dirige.
func goal() -> Vector3:
	return _goal


func _clear_intent() -> void:
	_pawtner.move_input = Vector2.ZERO
	_pawtner.wants_walk = false
	_pawtner.wants_shoot = false
	_pawtner.wants_aim_fine = false
	_pawtner.wants_interact = false
	_pawtner.wants_reload = false


func _closest_visible_enemy() -> Pawtner:
	if Perception.current == null:
		return null
	var best: Pawtner = null
	var best_d := INF
	for e in Perception.current.visible_enemies(_pawtner.team):
		var d := e.global_position.distance_squared_to(_pawtner.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


# --- Objetivo de la ronda ---

## Devuelve {"pos": Vector3, "action": String} o {} si no hay nada urgente.
func _current_objective() -> Dictionary:
	var m := MatchManager.current
	if m == null or not (m.phase in [MatchManager.Phase.ACTION, MatchManager.Phase.PLANTED]):
		return {}
	var me := _pawtner

	# 1. Rescatar al compañero si no hay enemigos a la vista.
	if not m.rescue_used[me.team]:
		for plush in m.plushes:
			if plush.pawtner.team == me.team and plush.pawtner != me \
					and me.global_position.distance_to(plush.global_position) <= rescue_max_distance:
				return {"pos": plush.global_position, "action": MatchManager.ACTION_RESCUE}

	if m.is_attacker(me):
		# 2. Sembrar si lleva la semilla (cuando el dúo ya entra a la maceta).
		if me.carrying_seed and m.phase == MatchManager.Phase.ACTION and m.attack_go:
			return {"pos": m.site_point(m.target_site), "action": MatchManager.ACTION_PLANT}
		# 3. Recoger la semilla caída si es el atacante vivo más cercano.
		if m.seed.state == MoonSeed.State.DROPPED and _is_closest_teammate_to(m.seed.global_position):
			return {"pos": m.seed.global_position, "action": ""}
	elif m.phase == MatchManager.Phase.PLANTED and m.plant:
		# 4. Defensores: arrancar la planta, pero entrando juntos si hay tiempo (no de a uno).
		var mate := _alive_mate()
		var plant_pos := m.plant.global_position
		var mate_d := mate.global_position.distance_to(me.global_position) if mate else INF
		var waiting := mate != null and m.plant.time_left() > RETAKE_MIN_TIME \
			and mate_d > REGROUP_DISTANCE and mate_d < RETAKE_WAIT_MAX_DISTANCE \
			and mate.global_position.distance_to(plant_pos) > MatchManager.INTERACT_RANGE * 2.0
		if waiting:
			var away := me.global_position - plant_pos
			away.y = 0.0
			var rally := plant_pos + (away.normalized() if away.length_squared() > 0.01 else Vector3.BACK) * RETAKE_RALLY_DISTANCE
			return {"pos": _map.nearest_free_point(rally), "action": ""}
		return {"pos": plant_pos, "action": MatchManager.ACTION_UPROOT}
	return {}


func _evaluate_objective() -> void:
	var m := MatchManager.current
	if _staging and m and m.attack_go:
		# Orden de entrar: dejar el punto de reunión e ir a la maceta.
		_choose_new_goal()
	var obj := _current_objective()
	if obj.is_empty():
		if state == State.OBJECTIVE:
			_choose_new_goal()
		return
	var pos: Vector3 = obj["pos"]
	if state != State.OBJECTIVE or _goal.distance_to(pos) > 1.0:
		state = State.OBJECTIVE
		_goal = pos
		_set_path_to(pos)
	_objective_action = obj["action"]


func _pursue_objective(_delta: float) -> void:
	var to_goal := _goal - _pawtner.global_position
	to_goal.y = 0.0
	var arrive := MatchManager.INTERACT_RANGE * 0.6 if _objective_action != "" else 0.4
	var can_act := _objective_action != "" and _pawtner.available_interaction == _objective_action
	if to_goal.length() <= arrive or can_act:
		# Quieto y manteniendo la interacción (sembrar exige estar dentro de la maceta).
		if can_act:
			_pawtner.wants_interact = true
			return
		if _objective_action == "":
			return
	if _path_index >= _path.size():
		_set_path_to(_goal)
	var moving := _move_along_path(false)
	if not moving:
		# Último tramo directo, por si el camino termina antes del punto exacto.
		var dir := to_goal.normalized()
		_pawtner.move_input = _avoid_pawtners(Vector2(dir.x, dir.z))
		_pawtner.aim_point = _pawtner.global_position + dir * 3.0
		_update_stuck(true)


func _is_closest_teammate_to(pos: Vector3) -> bool:
	var m := MatchManager.current
	var my_d := _pawtner.global_position.distance_to(pos)
	for p in m.team_members(_pawtner.team):
		if p != _pawtner and p.is_alive and p.get_node_or_null("BotController") \
				and p.global_position.distance_to(pos) < my_d:
			return false
	return true


# --- Combate ---

func _combat(delta: float) -> void:
	_target_time += delta
	var to_target := _target.global_position - _pawtner.global_position
	to_target.y = 0.0
	var dist := to_target.length()
	var engage := _pawtner.weapon.data.max_range * engage_distance_ratio

	# El error de puntería se reduce mientras sigue al objetivo.
	var settle := clampf(_target_time / aim_settle_time, 0.0, 1.0)
	var err := lerpf(_aim_error_start, _aim_error_start * 0.25, settle)
	var aim_dir := to_target.normalized().rotated(Vector3.UP, deg_to_rad(err))
	_pawtner.aim_point = _pawtner.global_position + aim_dir * dist

	if dist > engage and _should_hold_ground(_target.global_position):
		# Defensor: no sale a buscar al rival; aguanta el ángulo y espera a que entre.
		if dist > _pawtner.weapon.data.max_range:
			# Fuera de su alcance (p. ej. un rifle contra su escopeta): no se queda de blanco;
			# retrocede hacia su maceta para romper la línea de vista y esperarlo de cerca.
			_repath_left -= delta
			if _repath_left <= 0.0 or _path_index >= _path.size():
				_set_path_to(_fallback_point(_target.global_position))
				_repath_left = 0.6
			_move_along_path(false)
			return
		if not _line_of_fire_clear():
			# Lo ve por encima de una cobertura baja que para las balas: busca ángulo de lado.
			_strafe_between_bursts(to_target)
			return
		if _target_time >= _reaction:
			_burst_clock += delta
			if fmod(_burst_clock, burst_time + burst_pause) < burst_time:
				_pawtner.wants_shoot = true
		return

	if dist > engage:
		# Lejos: acercarse corriendo sin disparar (correr abre el cono).
		_repath_left -= delta
		if _repath_left <= 0.0 or _path_index >= _path.size():
			_set_path_to(_target.global_position)
			_repath_left = 0.5
		_move_along_path(false)
		return

	# Cerca: plantarse (quieto = más preciso) y disparar en ráfagas cortas.
	if not _line_of_fire_clear():
		# Lo ve, pero una cobertura baja frena las balas: no corre hacia él (correr abre el
		# cono y lo deja expuesto); se queda apuntando y asoma con pasitos laterales.
		_strafe_between_bursts(to_target)
		return
	if _target_time < _reaction:
		return
	_burst_clock += delta
	if fmod(_burst_clock, burst_time + burst_pause) < burst_time:
		_pawtner.wants_shoot = true
		_strafe_left = 0.0
	else:
		_strafe_between_bursts(to_target)


## ¿Las balas llegan al objetivo? Un rayo a la altura del cañón contra el mundo: las
## coberturas bajas tapan las balas pero no la vista (se recalcula cada LOF_INTERVAL s).
func _line_of_fire_clear() -> bool:
	_lof_left -= _dt
	if _lof_left > 0.0 and _lof_target == _target:
		return _lof_clear
	_lof_left = LOF_INTERVAL
	_lof_target = _target
	var h := Vector3.UP * Weapon.MUZZLE_HEIGHT
	var from := _pawtner.global_position + h
	var center := _target.global_position + h
	# Tres rayos: al centro del objetivo y a sus costados (las balas salen en cono: si una
	# esquina tapa justo el centro, parte de la ráfaga igual pasa por el lado).
	var side := (center - from).cross(Vector3.UP).normalized() * LOF_SIDE_OFFSET
	_lof_clear = false
	for to: Vector3 in [center, center + side, center - side]:
		if _ray_clear(from, to):
			_lof_clear = true
			break
	return _lof_clear


## Rayo de bala de `from` a `to`: libre si no choca con el mundo. Misma regla que las balas:
## la cobertura baja pegada al tirador no tapa su disparo.
func _ray_clear(from: Vector3, to: Vector3) -> bool:
	var space := _pawtner.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
	var hit := space.intersect_ray(query)
	if not hit.is_empty() and from.distance_to(hit["position"]) < Projectile.OWN_COVER_GRACE \
			and Projectile.is_low_cover(hit["collider"]):
		query.from = (hit["position"] as Vector3) + (to - from).normalized() * 0.02
		hit = space.intersect_ray(query)
	return hit.is_empty()


## Entre ráfagas da pasitos laterales caminando (como quien asoma y se cubre): es más
## difícil de acertar, pero caminar abre su cono, así que para de nuevo para disparar.
func _strafe_between_bursts(to_target: Vector3) -> void:
	_strafe_left -= _dt
	if _strafe_left <= 0.0:
		_strafe_left = randf_range(0.25, 0.6)
		_strafe_side = [-1.0, 0.0, 1.0].pick_random()
	if _strafe_side == 0.0:
		return
	var side := to_target.normalized().cross(Vector3.UP) * _strafe_side
	if not _map.is_walk_clear(_pawtner.global_position, _pawtner.global_position + side * 1.0):
		_strafe_side = -_strafe_side
		return
	_pawtner.move_input = Vector2(side.x, side.z)
	_pawtner.wants_walk = true


# --- Patrulla e investigación ---

## Esperando en un puesto: no se queda congelado; mira hacia distintos lados (y hacia el
## último ruido que oyó) cada poco, como quien vigila.
func _hold(delta: float) -> void:
	_hold_left -= delta
	if _hold_left <= 0.0:
		_choose_new_goal()
		return
	_look_left -= delta
	if _look_left <= 0.0 or _look_dir == Vector3.ZERO:
		_look_left = randf_range(0.9, 2.2)
		if _last_noise_age < 6.0 and randf() < 0.6:
			_look_dir = (_last_noise - _pawtner.global_position)
			_look_dir.y = 0.0
		else:
			_look_dir = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		_look_dir = _look_dir.normalized() if _look_dir.length_squared() > 0.01 else Vector3.FORWARD
	_pawtner.aim_point = _pawtner.global_position + _look_dir * 4.0


func _follow_path(_delta: float) -> void:
	if _path_index >= _path.size():
		if state == State.INVESTIGATE:
			_choose_new_goal()
		else:
			state = State.HOLD
			# Si llegó por una orden de su compañero (ping), se queda ahí un rato.
			_hold_left = maxf(randf_range(hold_time_min, hold_time_max), _order_hold)
			_order_hold = 0.0
			_look_dir = Vector3.ZERO
		return
	_move_along_path(state == State.INVESTIGATE or _should_sneak())


## Atacante sigiloso acercándose a la maceta antes de sembrar: camina (no hace ruido).
func _should_sneak() -> bool:
	if not _sneaky or state != State.ADVANCE or _staging:
		return false
	var m := MatchManager.current
	if m == null or m.phase != MatchManager.Phase.ACTION or not m.is_attacker(_pawtner):
		return false
	return _pawtner.global_position.distance_to(_goal) < SNEAK_DISTANCE


func _alive_mate() -> Pawtner:
	var m := MatchManager.current
	if m == null:
		return null
	for p in m.team_members(_pawtner.team):
		if p != _pawtner and p.is_alive:
			return p
	return null


## Mueve hacia el siguiente punto del camino. Devuelve false si ya no quedan puntos.
## Suaviza el trayecto (salta puntos con paso libre en línea recta y gira en curva),
## rodea a otros Pawtners que tapan el paso y, si aun así se traba, busca otra vía.
func _move_along_path(walk: bool) -> bool:
	_skip_reachable_waypoints()
	while _path_index < _path.size():
		var to_next := _path[_path_index] - _pawtner.global_position
		to_next.y = 0.0
		if to_next.length() > 0.35:
			var desired := Vector2(to_next.x, to_next.z).normalized()
			desired = _avoid_pawtners(desired)
			_steer(desired)
			_pawtner.move_input = _move_dir
			_pawtner.wants_walk = walk
			if state != State.COMBAT:
				_pawtner.aim_point = _pawtner.global_position + Vector3(_move_dir.x, 0.0, _move_dir.y) * 3.0
			_update_stuck(true)
			return true
		_path_index += 1
	_update_stuck(false)
	return false


## Salta los puntos intermedios a los que ya puede ir en línea recta: así no camina de centro
## de celda en centro de celda (en escalera), sino directo como una persona.
func _skip_reachable_waypoints() -> void:
	var pos := _pawtner.global_position
	var checks := 0
	while _path_index + 1 < _path.size() and checks < 3:
		var next := _path[_path_index + 1]
		if pos.distance_to(next) > SMOOTH_LOOKAHEAD or not _map.is_walk_clear(pos, next):
			return
		_path_index += 1
		checks += 1


## Gira la dirección de marcha hacia la deseada poco a poco (curvas, no esquinas en seco).
func _steer(desired: Vector2) -> void:
	if _move_dir == Vector2.ZERO or _move_dir.dot(desired) < -0.5:
		_move_dir = desired
		return
	_move_dir = _move_dir.lerp(desired, 1.0 - exp(-STEER_SHARPNESS * _dt)).normalized()


## Si otro Pawtner está delante en el trayecto, se desvía hacia un costado para rodearlo
## (mantiene el mismo lado un rato para no zigzaguear).
func _avoid_pawtners(desired: Vector2) -> Vector2:
	if Perception.current == null:
		return desired
	var pos := Vector2(_pawtner.global_position.x, _pawtner.global_position.z)
	var blocker := Vector2.ZERO
	var best := AVOID_DISTANCE
	for p in Perception.current.pawtners:
		if p == _pawtner or not p.is_alive:
			continue
		var to_other := Vector2(p.global_position.x, p.global_position.z) - pos
		var d := to_other.length()
		# Delante (dentro de unos 60° del rumbo) y cerca.
		if d < best and d > 0.01 and desired.dot(to_other / d) > 0.5:
			best = d
			blocker = to_other
	if blocker == Vector2.ZERO:
		return desired
	if _avoid_left <= 0.0:
		# Rodea por el lado hacia el que ya estaba algo desplazado (el más corto).
		_avoid_side = 1.0 if desired.cross(blocker) < 0.0 else -1.0
		_avoid_left = AVOID_SIDE_TIME
	var side := Vector2(-desired.y, desired.x) * _avoid_side
	# Cuanto más cerca, más se abre hacia el costado.
	var push := clampf(1.0 - best / AVOID_DISTANCE, 0.0, 1.0) * 1.6 + 0.4
	return (desired + side * push).normalized()


## Trabado (intenta moverse pero no avanza): primero recalcula el camino rodeando a los
## Pawtners cercanos; si vuelve a trabarse, da un paso al costado antes de seguir.
func _update_stuck(moving: bool) -> void:
	if not moving or _pawtner.get_real_velocity().length() >= 0.3 or _pawtner.is_in_motion():
		_stuck_time = 0.0
		return
	_stuck_time += _dt
	if _stuck_time < STUCK_TIME:
		return
	_stuck_time = 0.0
	_stuck_count += 1
	var target := _path[_path.size() - 1] if not _path.is_empty() else _goal
	# Recuerda quién le tapa el paso: los caminos de los próximos segundos lo rodean.
	_blockers.clear()
	if Perception.current:
		for p in Perception.current.pawtners:
			if p != _pawtner and p.is_alive and p.global_position.distance_to(_pawtner.global_position) < 2.5:
				_blockers.append(p.global_position)
	_blockers_left = BLOCKER_MEMORY
	if _stuck_count % 2 == 1:
		_path = _map.find_path_avoiding(_pawtner.global_position, target, _blockers)
		_path_index = 0
		Prof.count(&"bots.repath_avoid")
	else:
		# Paso al costado: a un punto libre cercano y desde ahí retoma el destino (rodeando).
		var detour := _map.random_free_point_near(_pawtner.global_position, 2)
		var rest := _map.find_path_avoiding(detour, target, _blockers)
		_path = PackedVector3Array([detour])
		_path.append_array(rest)
		_path_index = 0
		Prof.count(&"bots.detour")
	_move_dir = Vector2.ZERO


func _choose_new_goal() -> void:
	if _map == null:
		return
	var m := MatchManager.current
	_staging = false
	if m and m.plant and m.is_attacker(_pawtner):
		# Con la semilla sembrada, los atacantes la protegen desde cerca.
		_goal = _map.random_free_point_near(m.plant.global_position, 3)
	elif m and m.is_attacker(_pawtner) and not m.attack_go:
		# Primero reunirse con el compañero antes de entrar.
		_staging = true
		_goal = _map.random_free_point_near(m.attack_stage, 1)
	elif goal_zones.is_empty():
		return
	else:
		var zone := goal_zones[randi() % goal_zones.size()]
		var center := _map.zone_center(zone)
		if zone == "R":
			# Rotador: en la banda superior, a medio camino entre las dos macetas.
			var mid := (_map.zone_center("A") + _map.zone_center("B")) * 0.5
			center = _map.nearest_free_point(mid + Vector3(0.0, 0.0, -ROTATOR_BACK))
		_goal = _map.random_free_point_near(center, 3)
	state = State.ADVANCE
	_set_path_to(_goal)


## Defensor antes de la siembra con el rival (o el ruido) fuera de su zona: no ir.
func _should_hold_ground(pos: Vector3) -> bool:
	var m := MatchManager.current
	if m == null or m.is_attacker(_pawtner) or m.phase != MatchManager.Phase.ACTION:
		return false
	return _map.world_to_cell(pos).y > DEFENSE_MAX_ROW


## Punto al que retroceder lejos de `threat`: hacia la maceta más cercana (la que está
## guardando; no usa información oculta como el objetivo rival) o, si ya está en ella,
## unos metros más atrás en dirección contraria a la amenaza.
func _fallback_point(threat: Vector3) -> Vector3:
	var a := _map.zone_center("A")
	var b := _map.zone_center("B")
	var pos := _pawtner.global_position
	var home := a if pos.distance_to(a) <= pos.distance_to(b) else b
	var away := _pawtner.global_position - threat
	away.y = 0.0
	if pos.distance_to(home) < 3.0 and away.length_squared() > 0.01:
		return _map.nearest_free_point(pos + away.normalized() * 4.0)
	return home


func _investigate(pos: Vector3) -> void:
	if _should_hold_ground(pos):
		_choose_new_goal()
		return
	state = State.INVESTIGATE
	_goal = pos
	_set_path_to(pos)


func _prof_set_path_to(pos: Vector3) -> void:
	if _blockers_left > 0.0 and not _blockers.is_empty():
		# Hace poco alguien le tapó el paso: el camino nuevo también lo rodea.
		_path = _map.find_path_avoiding(_pawtner.global_position, pos, _blockers)
	else:
		_path = _map.find_path(_pawtner.global_position, pos)
		_stuck_count = 0
	_path_index = 0


## Orden de un compañero con un ping (Pings). Devuelve true si la acepta (para el aviso del
## HUD): «Voy» = ir hacia ahí (si atacan y es una maceta, el dúo entra ya); «Enemigo» = ir a
## revisar con cuidado (o, si aguanta su zona, mirar hacia ahí); «Cuidado» = reagruparse.
func on_ping(kind: Pings.Kind, pos: Vector3, author: Pawtner) -> bool:
	if not can_move or not _pawtner.is_alive or _map == null:
		return false
	# Sembrando, arrancando o rescatando: termina lo suyo primero.
	if state == State.OBJECTIVE and _objective_action != "":
		return false
	match kind:
		Pings.Kind.GOING:
			var m := MatchManager.current
			if m and m.is_attacker(_pawtner):
				m.ping_attack(_map.site_at(pos))
			_order(pos)
		Pings.Kind.ENEMY:
			_last_known = pos
			_last_noise = pos
			_last_noise_age = 0.0
			if state != State.COMBAT:
				if _should_hold_ground(pos):
					_look_dir = (pos - _pawtner.global_position).normalized()
					_look_left = 3.0
				else:
					_investigate(pos)
		Pings.Kind.CAREFUL:
			_order(author.global_position)
	return true


func _order(pos: Vector3) -> void:
	_order_hold = ORDER_HOLD_TIME
	_staging = false
	_goal = _map.random_free_point_near(pos, 2)
	state = State.ADVANCE
	_set_path_to(_goal)


func _on_noise_heard(team: int, pos: Vector3, _source: Pawtner) -> void:
	if team != _pawtner.team or not _pawtner.is_alive or _pawtner.setup_lock:
		return
	_last_noise = pos
	_last_noise_age = 0.0
	# Combate y objetivo urgente (sembrar, arrancar, rescatar) van antes que un ruido.
	if state in [State.COMBAT, State.OBJECTIVE]:
		return
	if state == State.INVESTIGATE and _goal.distance_to(pos) < 3.0:
		return
	_investigate(pos)

## Medido por Prof (perfilador de la prueba automática).
func _physics_process(delta: float) -> void:
	Prof.begin(&"bots")
	_prof_physics_process(delta)
	Prof.end(&"bots")

## Medido por Prof (perfilador de la prueba automática).
func _set_path_to(pos: Vector3) -> void:
	Prof.begin(&"bots.path")
	_prof_set_path_to(pos)
	Prof.end(&"bots.path")
