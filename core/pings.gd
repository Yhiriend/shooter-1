class_name Pings
extends Node3D
## Marcas de comunicación del dúo (GDD, «Controles»): «Enemigo», «Voy» y «Cuidado».
## Cada marca aparece unos segundos en el mundo (anillo + texto, del color de su tipo) y en
## el minimapa, suena, y el compañero bot del que marcó reacciona (BotController.on_ping).
## Solo las ve el equipo que las pone: son comunicación interna.

static var current: Pings

enum Kind { ENEMY, GOING, CAREFUL }
const NAMES := {Kind.ENEMY: "¡Enemigo!", Kind.GOING: "Voy", Kind.CAREFUL: "¡Cuidado!"}
const COLORS := {Kind.ENEMY: Color(1.0, 0.42, 0.4), Kind.GOING: Color(0.5, 0.9, 0.65), Kind.CAREFUL: Color(1.0, 0.85, 0.35)}
## Respuesta del compañero bot, para el aviso del HUD.
const ACKS := {Kind.ENEMY: "¡Lo veo!", Kind.GOING: "¡Voy contigo!", Kind.CAREFUL: "¡Voy para allá!"}
const LIFETIME := 4.0
## Entre dos marcas del mismo autor (que no se llene de marcas).
const COOLDOWN := 0.6
const MAX_ACTIVE := 6

## Marcas activas: [{kind, pos, team, author, age, node}]. Las lee el minimapa.
var active: Array[Dictionary] = []
## Último aviso de respuesta del compañero: {text, color, age}.
var ack := {}
var _last_by_author := {}


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Pone una marca. Devuelve false si el autor marcó hace muy poco.
func add(kind: Kind, pos: Vector3, author: Pawtner) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	var id := author.get_instance_id()
	if now - float(_last_by_author.get(id, -10.0)) < COOLDOWN:
		return false
	_last_by_author[id] = now
	pos.y = 0.0
	while active.size() >= MAX_ACTIVE:
		_remove(0)
	var entry := {"kind": kind, "pos": pos, "team": author.team, "author": author, "age": 0.0,
		"node": _marker(kind, pos) if _is_local(author.team) else null}
	active.append(entry)
	if _is_local(author.team):
		Sfx.ui("ping", -4.0)
	# El compañero bot reacciona.
	var m := MatchManager.current
	if m:
		for mate in m.team_members(author.team):
			if mate == author or not mate.is_alive:
				continue
			var bot := mate.get_node_or_null("BotController") as BotController
			if bot and bot.on_ping(kind, pos, author) and _is_local(author.team):
				ack = {"text": "%s: %s" % [mate.character.display_name, ACKS[kind]], "color": COLORS[kind], "age": 0.0}
	return true


func _is_local(team: int) -> bool:
	return Perception.current == null or team == Perception.current.local_team


func clear() -> void:
	while not active.is_empty():
		_remove(0)
	ack = {}


func _process(delta: float) -> void:
	var i := 0
	while i < active.size():
		var e := active[i]
		e["age"] += delta
		if e["age"] >= LIFETIME:
			_remove(i)
			continue
		var node := e["node"] as Node3D
		if node:
			# Late al aparecer y se desvanece al final.
			var t: float = e["age"]
			var pulse := 1.0 + 0.35 * maxf(0.0, 1.0 - t * 2.5) * sin(t * 18.0)
			node.scale = Vector3.ONE * pulse
			var fade := clampf((LIFETIME - t) / 0.6, 0.0, 1.0)
			for child in node.get_children():
				if child is Label3D:
					(child as Label3D).modulate.a = fade
				elif child is MeshInstance3D:
					((child as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.a = 0.85 * fade
		i += 1
	if not ack.is_empty():
		ack["age"] += delta
		if ack["age"] > 2.2:
			ack = {}


func _remove(i: int) -> void:
	var node := active[i]["node"] as Node3D
	if node and is_instance_valid(node):
		node.queue_free()
	active.remove_at(i)


## Marca en el mundo: anillo en el suelo, columna fina y el nombre encima.
func _marker(kind: Kind, pos: Vector3) -> Node3D:
	var color: Color = COLORS[kind]
	var root := Node3D.new()
	add_child(root)
	root.global_position = pos
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = Color(color, 0.85)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.55
	torus.outer_radius = 0.75
	ring.mesh = torus
	ring.material_override = mat
	ring.position.y = 0.06
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.05
	cyl.height = 2.2
	beam.mesh = cyl
	beam.material_override = mat
	beam.position.y = 1.1
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	var label := Label3D.new()
	label.text = NAMES[kind]
	label.font_size = 64
	label.outline_size = 14
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = 2.6
	root.add_child(label)
	return root
