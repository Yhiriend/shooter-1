extends SceneTree
## Simulador de balance: partidas completas de 4 bots (el jugador también lo lleva un bot) y
## registro de cada ronda y cada baja en un archivo JSON Lines, para analizar con
## tools/balance_report.py.
##
## Uso (headless):
##   Godot --headless --path . -s "$(pwd)/tools/balance_sim.gd" -- <salida.jsonl> <partidas> [dif0] [dif1] [semilla]
## dif0 / dif1: dificultad de cada equipo (easy, normal, hard); por defecto normal.
## Cada partida cambia de Pawtners al azar (igual que la selección sin pantalla).

const PRESET_BY_NAME := {"easy": Settings.Difficulty.EASY, "normal": Settings.Difficulty.NORMAL,
	"hard": Settings.Difficulty.HARD}

var _out: FileAccess
var _matches_left := 1
var _match_id := 0
var _difficulty := ["normal", "normal"]
var _m: MatchManager
var _round: Dictionary = {}
var _action_start := 0.0
var _clock := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if args.size() > 0 else "user://balance.jsonl"
	_matches_left = int(args[1]) if args.size() > 1 else 1
	if args.size() > 2:
		_difficulty[0] = args[2]
	if args.size() > 3:
		_difficulty[1] = args[3]
	if args.size() > 4:
		seed(int(args[4]))
	_out = FileAccess.open(path, FileAccess.WRITE)
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 16
	change_scene_to_file("res://maps/huerto_lunar.tscn")
	_run.call_deferred()


func _process(delta: float) -> bool:
	_clock += delta
	return false


func _run() -> void:
	while MatchManager.current == null or MatchManager.current.player == null:
		await process_frame
	_m = MatchManager.current
	_m.round_started.connect(_on_round_started)
	_m.buy_phase_started.connect(_on_buy_started)
	_m.round_ended.connect(_on_round_ended)
	_m.pawtner_killed.connect(_on_killed)
	_m.match_finished.connect(_on_match_finished)
	_setup_lineup()
	if _m.phase == MatchManager.Phase.BUY:
		_on_buy_started()  # la primera compra empezó antes de conectar las señales


## Todos bots, con la dificultad de su equipo.
func _setup_lineup() -> void:
	var pc := _m.player.get_node_or_null("PlayerController")
	if pc:
		pc.queue_free()
		var bot := BotController.new()
		bot.name = "BotController"
		bot.setup(_m._map)
		_m.player.add_child(bot)
	for p in _m.pawtners:
		var b := p.get_node_or_null("BotController") as BotController
		if b:
			b.apply_preset(Settings.BOT_PRESETS[PRESET_BY_NAME[_difficulty[p.team]]])
		p.kit.ability_cast.connect(_on_ability.bind(p))


func _on_round_started(_n: int) -> void:
	pass


func _on_buy_started() -> void:
	# El jugador también es un bot aquí: compra con la misma regla que los demás.
	if _m.player.weapon.data == Economy.PISTOL and _m.economy.spent_this_round(_m.player) == 0:
		_m._bot_buy(_m.player)
	_round = {"type": "round", "match": _match_id, "round": _m.round_number, "attacker": _m.attacker_team,
		"difficulty": _difficulty, "players": {}, "abilities": {}}
	for p in _m.pawtners:
		# Los bots ya compraron al empezar la compra: lo de antes = lo que queda + lo gastado.
		_round["players"][p.character.id] = {"team": p.team, "role": "atk" if p.team == _m.attacker_team else "def",
			"credits_start": _m.economy.credits(p) + _m.economy.spent_this_round(p), "kills": 0, "deaths": 0}
	# El arma y el escudo se leen al empezar la acción (los bots compran al inicio de la compra).
	await process_frame
	await process_frame
	for p in _m.pawtners:
		var rec: Dictionary = _round["players"][p.character.id]
		rec["weapon"] = p.weapon.data.sound
		rec["shield"] = p.armor_index
		rec["credits_after_buy"] = _m.economy.credits(p)
	while _m.phase == MatchManager.Phase.BUY:
		await process_frame
	_action_start = _clock


func _on_ability(slot: String, _a: AbilityData, p: Pawtner) -> void:
	if _round.is_empty():
		return
	var key := "%s_%s" % [p.character.id, slot]
	_round["abilities"][key] = _round["abilities"].get(key, 0) + 1


func _on_killed(killer: Pawtner, victim: Pawtner) -> void:
	if _round.is_empty():
		return
	var rec: Dictionary = _round["players"].get(victim.character.id, {})
	rec["deaths"] = rec.get("deaths", 0) + 1
	var line := {"type": "kill", "match": _match_id, "round": _m.round_number, "victim": victim.character.id,
		"victim_weapon": victim.weapon.data.sound, "victim_team": victim.team}
	if killer and killer != victim:
		_round["players"][killer.character.id]["kills"] += 1
		line["killer"] = killer.character.id
		line["killer_weapon"] = killer.weapon.data.sound
		line["killer_team"] = killer.team
		line["distance"] = snappedf(Vector2(killer.global_position.x - victim.global_position.x,
			killer.global_position.z - victim.global_position.z).length(), 0.1)
		line["killer_health"] = killer.health
	_out.store_line(JSON.stringify(line))


func _on_round_ended(winner: int, reason: String) -> void:
	if _round.is_empty():
		return
	_round["winner"] = winner
	_round["reason"] = reason
	_round["duration"] = snappedf(_clock - _action_start, 0.1)
	_round["planted"] = _m.plant != null
	_out.store_line(JSON.stringify(_round))
	_out.flush()
	_round = {}


func _on_match_finished(winner: int) -> void:
	_out.store_line(JSON.stringify({"type": "match", "match": _match_id, "winner": winner,
		"score": _m.score, "difficulty": _difficulty}))
	_out.flush()
	_match_id += 1
	_matches_left -= 1
	print("partida %d terminada: %s" % [_match_id, str(_m.score)])
	if _matches_left <= 0:
		_out.close()
		quit()
		return
	# Partida nueva con otros Pawtners al azar.
	await create_timer(0.5).timeout
	_m.change_pawtner()
	while _m.player == null or _m.phase != MatchManager.Phase.BUY:
		await process_frame
	_setup_lineup()
