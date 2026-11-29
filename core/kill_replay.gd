class_name KillReplay
extends Node3D
## Repetición de la última eliminación durante el fin de ronda (GDD, «Reglas de partida»).
##
## Graba sin parar, a RATE veces por segundo, la posición, la orientación y el movimiento de
## cada Pawtner, más los disparos. Cuando alguien cae se queda con los BEFORE s previos y
## AFTER s posteriores. Al terminar la ronda la reproduce en cámara lenta con «fantasmas»
## (los mismos modelos, creados una vez y reutilizados) mientras los Pawtners reales se
## ocultan; la cámara sigue a quien eliminó. No toca el estado de la partida.

## Mientras se reproduce: el HUD muestra el cartel y las etiquetas sobre la cabeza se ocultan.
static var active := false
static var caption := ""

const RATE := 20.0
const BEFORE := 2.6
const AFTER := 0.6
## Velocidad de reproducción (más lenta que la real) y espera antes de empezar.
const SPEED := 0.8
const START_DELAY := 0.4
const TRACER_TIME := 0.18

var _m: MatchManager
var _camera: TopDownCamera
var _time := 0.0
var _acc := 0.0
## [{t, poses: {id: [pos, yaw, alive, speed]}}]
var _frames: Array = []
## [{t, from, dir, color, range}]
var _shots: Array = []
var _pending := {}   # baja que todavía está grabando sus AFTER s
var _clip := {}      # última repetición completa de esta ronda
var _ghosts := {}    # id del Pawtner -> {node, anim, names}
var _hidden: Array[Node3D] = []
var _playing := false
var _play_t := 0.0
var _shot_index := 0
var _killer_id := 0


func setup(m: MatchManager, camera: TopDownCamera) -> void:
	_m = m
	_camera = camera
	m.pawtner_killed.connect(_on_killed)
	m.round_ended.connect(func(_w: int, _r: String) -> void: _schedule_play())
	m.round_started.connect(func(_n: int) -> void:
		_stop()
		_clip = {}
		_pending = {}
		_frames.clear()
		_shots.clear()
		_ensure_ghosts())


func _physics_process(delta: float) -> void:
	if _m == null:
		return
	_time += delta
	if _playing:
		_advance(delta)
		return
	var recording := _m.phase in [MatchManager.Phase.ACTION, MatchManager.Phase.PLANTED] \
		or (not _pending.is_empty() and _m.phase == MatchManager.Phase.ROUND_END)
	if not recording:
		return
	_acc += delta
	if _acc >= 1.0 / RATE:
		_acc = 0.0
		_record()
	if not _pending.is_empty() and _time >= _pending["t"] + AFTER:
		_finish_clip()


func _record() -> void:
	var poses := {}
	for p in _m.pawtners:
		poses[p.get_instance_id()] = [p.global_position, p.rotation.y, p.is_alive, p.velocity.length()]
	_frames.append({"t": _time, "poses": poses})
	var keep_from := _time - BEFORE - AFTER - 0.5
	while not _frames.is_empty() and _frames[0]["t"] < keep_from:
		_frames.pop_front()
	while not _shots.is_empty() and _shots[0]["t"] < keep_from:
		_shots.pop_front()


func _on_shot(p: Pawtner) -> void:
	if _playing or not p.is_alive:
		return
	_shots.append({"t": _time, "from": p.global_position + Vector3.UP * Weapon.MUZZLE_HEIGHT,
		"dir": p.aim_direction(), "color": p.weapon.data.projectile_color, "range": p.weapon.data.max_range})


func _on_killed(killer: Pawtner, victim: Pawtner) -> void:
	if not (_m.phase in [MatchManager.Phase.ACTION, MatchManager.Phase.PLANTED]):
		return
	_pending = {"t": _time, "killer": killer.get_instance_id() if killer else 0,
		"caption": "%s eliminó a %s" % [killer.display_name, victim.display_name] if killer \
			else "%s cayó" % victim.display_name}


func _finish_clip() -> void:
	var t0: float = _pending["t"] - BEFORE
	var t1: float = _pending["t"] + AFTER
	_clip = {
		"frames": _frames.filter(func(f: Dictionary) -> bool: return f["t"] >= t0 and f["t"] <= t1),
		"shots": _shots.filter(func(s: Dictionary) -> bool: return s["t"] >= t0 and s["t"] <= t1),
		"killer": _pending["killer"], "caption": _pending["caption"],
	}
	_pending = {}


func _schedule_play() -> void:
	if _clip.is_empty() and _pending.is_empty():
		return
	await get_tree().create_timer(START_DELAY + (AFTER if not _pending.is_empty() else 0.0)).timeout
	if not _pending.is_empty():
		_finish_clip()
	if _m.phase == MatchManager.Phase.ROUND_END and not _clip.is_empty() and _clip["frames"].size() > 2:
		_play()


# --- Reproducción ---

## Un fantasma por Pawtner (su modelo y un anillo del color del equipo), creado una vez.
func _ensure_ghosts() -> void:
	for p in _m.pawtners:
		var id := p.get_instance_id()
		if _ghosts.has(id) and is_instance_valid(_ghosts[id]["node"]):
			continue
		if not p.weapon.fired.is_connected(_on_shot):
			p.weapon.fired.connect(_on_shot.bind(p))
		var root := Node3D.new()
		root.name = "Ghost_%s" % p.character.display_name
		var model: Node3D = p.character.model.instantiate() if p.character.model else Node3D.new()
		root.add_child(model)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.5
		torus.outer_radius = 0.6
		ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Pawtner.TEAM_COLORS[Pawtner.color_index(p.team)]
		ring.material_override = mat
		ring.position.y = 0.03
		root.add_child(ring)
		root.visible = false
		add_child(root)
		var anim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var names := {}
		if anim:
			for anim_name in anim.get_animation_list():
				for key: String in ["Idle", "Walk", "Sprint"]:
					if anim_name.ends_with(key):
						names[key] = anim_name
						anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
		_ghosts[id] = {"node": root, "anim": anim, "names": names}


func _play() -> void:
	_playing = true
	active = true
	caption = _clip["caption"]
	_play_t = _clip["frames"][0]["t"]
	_shot_index = 0
	_killer_id = _clip["killer"]
	_hidden.clear()
	for p in _m.pawtners:
		var visual := p.get_node_or_null("Visual") as Node3D
		if visual and visual.visible:
			visual.visible = false
			_hidden.append(visual)
	var fog := Perception.current.get_node_or_null("FogOverlay") as Node3D if Perception.current else null
	if fog:
		fog.visible = false
	for id in _ghosts:
		_ghosts[id]["node"].visible = true
	if _ghosts.has(_killer_id):
		_camera.set_target(_ghosts[_killer_id]["node"])
	_advance(0.0)


func _advance(delta: float) -> void:
	_play_t += delta * SPEED
	var frames: Array = _clip["frames"]
	var last: Dictionary = frames[frames.size() - 1]
	if _play_t >= last["t"]:
		_stop()
		return
	# Cuadros vecinos e interpolación entre ellos.
	var i := 0
	while i < frames.size() - 2 and frames[i + 1]["t"] < _play_t:
		i += 1
	var a: Dictionary = frames[i]
	var b: Dictionary = frames[i + 1]
	var k := clampf((_play_t - a["t"]) / maxf(b["t"] - a["t"], 0.001), 0.0, 1.0)
	for id in _ghosts:
		var g: Dictionary = _ghosts[id]
		var node: Node3D = g["node"]
		if not a["poses"].has(id) or not b["poses"].has(id):
			node.visible = false
			continue
		var pa: Array = a["poses"][id]
		var pb: Array = b["poses"][id]
		node.visible = pa[2]
		node.global_position = (pa[0] as Vector3).lerp(pb[0], k)
		node.rotation.y = lerp_angle(pa[1], pb[1], k)
		var anim := g["anim"] as AnimationPlayer
		if anim:
			var speed: float = lerpf(pa[3], pb[3], k)
			var key := "Sprint" if speed > 3.5 else ("Walk" if speed > 0.3 else "Idle")
			var anim_name: String = g["names"].get(key, "")
			if anim_name != "" and anim.current_animation != anim_name:
				anim.play(anim_name, 0.12)
			anim.speed_scale = SPEED
	# Disparos que «suceden» en este momento de la repetición.
	var shots: Array = _clip["shots"]
	while _shot_index < shots.size() and shots[_shot_index]["t"] <= _play_t:
		_tracer(shots[_shot_index])
		_shot_index += 1


## Trazo breve del disparo (no hay balas reales en la repetición).
func _tracer(shot: Dictionary) -> void:
	var from: Vector3 = shot["from"]
	var dir: Vector3 = shot["dir"]
	var length: float = shot["range"]
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.06, 0.06, length)
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(shot["color"], 0.8)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = from + dir * length * 0.5
	mi.look_at(from + dir * length, Vector3.UP)
	var tween := create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, TRACER_TIME / SPEED)
	tween.tween_callback(mi.queue_free)


func _stop() -> void:
	if not _playing:
		return
	_playing = false
	active = false
	for id in _ghosts:
		if is_instance_valid(_ghosts[id]["node"]):
			_ghosts[id]["node"].visible = false
	for visual in _hidden:
		if is_instance_valid(visual):
			visual.visible = true
	_hidden.clear()
	var fog := Perception.current.get_node_or_null("FogOverlay") as Node3D if Perception.current else null
	if fog:
		fog.visible = true
	if _m.player:
		_camera.set_target(_m.player)
