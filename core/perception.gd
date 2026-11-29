class_name Perception
extends Node3D
## Visión y oído de cada equipo, y niebla de guerra del jugador local.
## Jugadores y bots usan las mismas reglas: nadie ve a través de coberturas altas.
## Ver docs/GDD.md, «Controles, cámara y visión» y «Bots (IA)».

## Un enemigo (`source`) hizo ruido en `position` y lo oyó el equipo `team`.
signal noise_heard(team: int, position: Vector3, source: Pawtner)

static var current: Perception

@export var vision_radius := 12.0
@export var update_hz := 10.0
## Velocidad con la que la niebla se abre y se cierra (por segundo).
@export var fog_fade_speed := 6.0
@export var fog_color := Color(0.1, 0.08, 0.2, 0.6)

var local_team := 0
## Todo visible para el jugador local, a pesar de la niebla: lo usa el ensayo de la
## pantalla de carga para que se dibujen (y compilen) los efectos de ambos equipos.
var reveal_all := false
var pawtners: Array[Pawtner] = []

var _map: HuertoLunar
var _visible_by_team: Array[Dictionary] = [{}, {}]  # equipo -> {Pawtner: true}
## Revelados a la fuerza (polen, habilidades): equipo -> {Pawtner: segundos restantes}.
var _forced_reveal: Array[Dictionary] = [{}, {}]
## Nubes que bloquean la visión: [{"node": Node, "center": Vector3, "radius": float}].
var _smokes: Array[Dictionary] = []
## Vigías (pajarito de Capi): [{"node": Node3D, "team": int, "radius": float, "dir": Vector3, "half_angle": float}].
var _watchers: Array[Dictionary] = []
## Radio de visión estando cegado.
const BLIND_RADIUS := 1.0
var _update_timer := 0.0

# Niebla: un valor por celda del mapa (1 = visible, 0 = en niebla).
var _fog_target := PackedFloat32Array()
var _fog_shown := PackedFloat32Array()
var _fog_bytes := PackedByteArray()
var _fog_image: Image
var _fog_texture: ImageTexture
## true mientras alguna celda de la niebla aún se está abriendo o cerrando.
var _fog_changing := true
## El fundido de la niebla se calcula a esta frecuencia como máximo (el filtro lineal del
## shader lo suaviza): ahorra CPU en pantallas de 90/120 Hz.
const FOG_FADE_HZ := 30.0
var _fog_fade_accum := 0.0

# Rayos de la niebla, precalculados una vez sobre la cuadrícula (ver _build_fog_rays):
# por cada rayo, la lista de celdas (desplazamiento desde la celda del ojo) que atraviesa.
const FOG_RAY_COUNT := 128
var _ray_start := PackedInt32Array()   # inicio de cada rayo en _ray_dx/_ray_dy (+1 final)
var _ray_dir := PackedVector2Array()   # dirección de cada rayo en el plano (x, z)
var _ray_dx := PackedInt32Array()
var _ray_dy := PackedInt32Array()
var _ray_d2 := PackedFloat32Array()    # distancia² (en celdas) de cada celda al ojo
## Nubes que tapan la niebla de tu equipo en esta actualización: Vector3(x, z, radio²) en celdas.
var _fog_smokes: Array[Vector3] = []

const FOG_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform vec4 fog_color : source_color;
void fragment() {
	float v = texture(fog_tex, UV).r;
	ALBEDO = fog_color.rgb;
	ALPHA = fog_color.a * (1.0 - v);
}
"""


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func setup(map: HuertoLunar, player_team: int) -> void:
	_map = map
	local_team = player_team
	var cells := _map.cols * _map.rows
	_fog_target.resize(cells)
	_fog_shown.resize(cells)
	_fog_bytes.resize(cells)
	_fog_target.fill(0.0)
	_fog_shown.fill(0.0)
	_fog_image = Image.create_empty(_map.cols, _map.rows, false, Image.FORMAT_L8)
	_fog_texture = ImageTexture.create_from_image(_fog_image)
	_build_fog_rays(vision_radius / HuertoLunar.CELL + 1.0)
	_create_fog_overlay()


## Precalcula FOG_RAY_COUNT rayos desde el centro de una celda, como la lista de celdas que
## cruza cada uno (recorrido DDA de cuadrícula) hasta `max_r` celdas. En cada actualización
## basta con recorrer esas listas sobre HuertoLunar.vision_grid: sin raycasts de física.
func _build_fog_rays(max_r: float) -> void:
	_ray_start.clear()
	_ray_dir.clear()
	_ray_dx.clear()
	_ray_dy.clear()
	_ray_d2.clear()
	var max_r2 := max_r * max_r
	for i in FOG_RAY_COUNT:
		var a := TAU * i / FOG_RAY_COUNT
		var d := Vector2(cos(a), sin(a))
		_ray_dir.append(d)
		_ray_start.append(_ray_dx.size())
		var step_x := 1 if d.x > 0.0 else -1
		var step_y := 1 if d.y > 0.0 else -1
		var delta_x := 1.0 / absf(d.x) if absf(d.x) > 1e-6 else INF
		var delta_y := 1.0 / absf(d.y) if absf(d.y) > 1e-6 else INF
		var next_x := 0.5 * delta_x
		var next_y := 0.5 * delta_y
		var cx := 0
		var cy := 0
		while true:
			var d2 := float(cx * cx + cy * cy)
			if d2 > max_r2:
				break
			_ray_dx.append(cx)
			_ray_dy.append(cy)
			_ray_d2.append(d2)
			if next_x < next_y:
				cx += step_x
				next_x += delta_x
			else:
				cy += step_y
				next_y += delta_y
	_ray_start.append(_ray_dx.size())


func register(p: Pawtner) -> void:
	if not pawtners.has(p):
		pawtners.append(p)
		p.tree_exiting.connect(func() -> void: _forget(p))


## Un Pawtner sale de la partida (cambio de Pawtner, vuelta al menú): se borra de todas las
## listas, también de las revelaciones en curso, para no quedarse con una referencia liberada.
func _forget(p: Pawtner) -> void:
	pawtners.erase(p)
	for forced in _forced_reveal:
		forced.erase(p)
	for seen in _visible_by_team:
		seen.erase(p)


func team_rids(team: int) -> Array[RID]:
	var rids: Array[RID] = []
	for p in pawtners:
		if p.team == team:
			rids.append(p.get_rid())
	return rids


## Niebla de tu equipo: una celda por píxel (L8), 255 = se ve, 0 = oculto. La usa el minimapa.
func fog_texture() -> Texture2D:
	return _fog_texture


## ¿El equipo `team` ve ahora mismo a `target`?
func can_team_see(team: int, target: Pawtner) -> bool:
	if target.team == team:
		return true
	return _visible_by_team[team].has(target)


## Enemigos vivos que el equipo `team` ve ahora mismo.
func visible_enemies(team: int) -> Array[Pawtner]:
	var result: Array[Pawtner] = []
	for p: Pawtner in _visible_by_team[team]:
		if is_instance_valid(p) and p.is_alive:
			result.append(p)
	return result


## Revela `target` al equipo `team` durante `seconds`, aunque no esté en su línea de vista.
func reveal_to_team(team: int, target: Pawtner, seconds: float) -> void:
	var forced := _forced_reveal[team]
	forced[target] = maxf(forced.get(target, 0.0), seconds)


## `see_through_team`: equipo que ve a través de la nube (-1 = nadie; la de la X de Tofu, su equipo).
func add_smoke(node: Node, center: Vector3, radius: float, see_through_team := -1) -> void:
	_smokes.append({"node": node, "center": center, "radius": radius, "team": see_through_team})


func remove_smoke(node: Node) -> void:
	_smokes = _smokes.filter(func(s: Dictionary) -> bool: return s["node"] != node)


func add_watcher(node: Node3D, team: int, radius: float, dir: Vector3, half_angle: float) -> void:
	_watchers.append({"node": node, "team": team, "radius": radius, "dir": dir, "half_angle": half_angle})


func remove_watcher(node: Node3D) -> void:
	_watchers = _watchers.filter(func(w: Dictionary) -> bool: return w["node"] != node)


## Ruido sin dueño visible (zanahoria señuelo): lo oyen los enemigos de `owner_team` en radio.
func emit_fake_noise(owner_team: int, pos: Vector3, radius: float) -> void:
	for team in 2:
		if team == owner_team or not _team_has_member_within(team, pos, radius):
			continue
		noise_heard.emit(team, pos, null)
		if team == local_team:
			_spawn_noise_ring(pos)


## ¿Hay línea de vista entre dos puntos? (coberturas altas, muros y nubes la cortan)
## `team`: quien mira (las nubes de su propia definitiva no le tapan); -1 = cualquiera.
func line_clear(from: Vector3, to: Vector3, team := -1) -> bool:
	return _line_clear(from, to, team)


## ¿Ve `viewer` el punto con su visión real? Visión en 360° hasta su radio (1 m si
## está cegado) y con línea de vista libre (coberturas altas, muros y nubes la cortan).
func can_pawtner_see_point(viewer: Pawtner, point: Vector3) -> bool:
	if not viewer.is_alive:
		return false
	var flat := Vector2(point.x - viewer.global_position.x, point.z - viewer.global_position.z)
	if flat.length() > _member_vision_radius(viewer):
		return false
	return _line_clear(viewer.eye_position(), point, viewer.team)


func is_point_visible_to_local(point: Vector3) -> bool:
	if _map == null or reveal_all:
		return true
	var cell := _map.world_to_cell(point)
	if not _map.is_cell_inside(cell):
		return false
	return _fog_target[cell.y * _map.cols + cell.x] > 0.5


## Un Pawtner hace ruido (pasos o disparos). Lo oyen los enemigos en radio que no lo ven.
func emit_noise(source: Pawtner, pos: Vector3, radius: float) -> void:
	for team in 2:
		if team == source.team or can_team_see(team, source):
			continue
		if not _team_has_member_within(team, pos, radius):
			continue
		noise_heard.emit(team, pos, source)
		if team == local_team:
			_spawn_noise_ring(pos)


func _prof_physics_process(delta: float) -> void:
	if _map == null:
		return
	for forced in _forced_reveal:
		for p: Variant in forced.keys():
			if not is_instance_valid(p):
				forced.erase(p)
				continue
			forced[p] -= delta
			if forced[p] <= 0.0:
				forced.erase(p)
	_update_timer -= delta
	if _update_timer <= 0.0:
		_update_timer = 1.0 / update_hz
		_update_team_vision()
		_update_fog_target()
		for p in pawtners:
			p.set_revealed(p.team == local_team or _visible_by_team[local_team].has(p))


func _prof_process(delta: float) -> void:
	if _map == null or not _fog_changing:
		return
	_fog_fade_accum += delta
	if _fog_fade_accum < 1.0 / FOG_FADE_HZ:
		return
	var step := fog_fade_speed * _fog_fade_accum
	_fog_fade_accum = 0.0
	var changing := false
	for i in _fog_shown.size():
		var target := _fog_target[i]
		var shown := _fog_shown[i]
		if shown != target:
			shown = move_toward(shown, target, step)
			_fog_shown[i] = shown
			_fog_bytes[i] = int(shown * 255.0)
			changing = changing or shown != target
	_fog_changing = changing
	_fog_image.set_data(_map.cols, _map.rows, false, Image.FORMAT_L8, _fog_bytes)
	_fog_texture.update(_fog_image)


func _member_vision_radius(member: Pawtner) -> float:
	return BLIND_RADIUS if member.is_blinded() else vision_radius


func _prof_update_team_vision() -> void:
	for team in 2:
		var seen := {}
		for enemy in pawtners:
			if enemy.team == team or not enemy.is_alive or enemy.is_burrowing():
				continue
			for member in pawtners:
				if member.team != team or not member.is_alive:
					continue
				if member.global_position.distance_to(enemy.global_position) > _member_vision_radius(member):
					continue
				if _line_clear(member.eye_position(), enemy.eye_position(), team):
					seen[enemy] = true
					break
			if not seen.has(enemy) and _watchers_see(team, enemy.eye_position()):
				seen[enemy] = true
		for p: Pawtner in _forced_reveal[team]:
			if p.is_alive and p.team != team:
				seen[p] = true
		_visible_by_team[team] = seen


func _prof_update_fog_target() -> void:
	_fog_target.fill(0.0)
	_fog_changing = true
	# Nubes que tapan la vista de tu equipo (no las propias que se ven a través).
	_fog_smokes.clear()
	for sm in _smokes:
		if sm["team"] == local_team:
			continue
		var c: Vector3 = sm["center"]
		var r: float = sm["radius"] / HuertoLunar.CELL
		_fog_smokes.append(Vector3(c.x / HuertoLunar.CELL + _map.cols * 0.5,
			c.z / HuertoLunar.CELL + _map.rows * 0.5, r * r))
	for member in pawtners:
		if member.team == local_team and member.is_alive:
			_reveal_fog_from(member.eye_position(), _member_vision_radius(member), Vector3.ZERO, PI)
	for w in _watchers:
		if w["team"] == local_team and is_instance_valid(w["node"]):
			var node: Node3D = w["node"]
			_reveal_fog_from(node.global_position, w["radius"], w["dir"], w["half_angle"])


## Abre la niebla desde `eye` hasta `radius`, en un cono de medio ángulo `half_angle` hacia
## `dir`, recorriendo los rayos precalculados: cada rayo marca visibles sus celdas hasta la
## primera que tapa la visión (que también se ve) o hasta entrar en una nube.
func _reveal_fog_from(eye: Vector3, radius: float, dir: Vector3, half_angle: float) -> void:
	var cols := _map.cols
	var rows := _map.rows
	var origin := _map.world_to_cell(eye)
	if not _map.is_cell_inside(origin):
		return
	var grid := _map.vision_grid
	var r_cells := radius / HuertoLunar.CELL
	var r2 := r_cells * r_cells
	var blind := BLIND_RADIUS / HuertoLunar.CELL
	var blind2 := blind * blind
	var cone := half_angle < PI and dir != Vector3.ZERO
	var dir2 := Vector2(dir.x, dir.z).normalized()
	var check_smoke := not _fog_smokes.is_empty()
	# La celda del ojo siempre se ve (el vigía está sobre una cobertura que tapa la visión).
	_fog_target[origin.y * cols + origin.x] = 1.0
	for i in FOG_RAY_COUNT:
		if cone and absf(_ray_dir[i].angle_to(dir2)) > half_angle:
			continue
		for k in range(_ray_start[i] + 1, _ray_start[i + 1]):
			var d2 := _ray_d2[k]
			if d2 > r2:
				break
			var x := origin.x + _ray_dx[k]
			var y := origin.y + _ray_dy[k]
			if x < 0 or y < 0 or x >= cols or y >= rows:
				break
			if check_smoke and d2 > blind2 and _cell_in_fog_smoke(x, y):
				break
			var idx := y * cols + x
			_fog_target[idx] = 1.0
			if grid[idx] > 0:
				break


func _cell_in_fog_smoke(x: int, y: int) -> bool:
	var p := Vector2(x + 0.5, y + 0.5)
	for sm in _fog_smokes:
		if p.distance_squared_to(Vector2(sm.x, sm.y)) < sm.z:
			return true
	return false


func _in_cone(from: Vector3, to: Vector3, dir: Vector3, half_angle: float) -> bool:
	if half_angle >= PI or dir == Vector3.ZERO:
		return true
	var v := to - from
	v.y = 0.0
	return v.length_squared() < 0.01 or v.normalized().angle_to(dir) <= half_angle


func _watchers_see(team: int, point: Vector3) -> bool:
	for w in _watchers:
		if w["team"] != team or not is_instance_valid(w["node"]):
			continue
		var node: Node3D = w["node"]
		var from := node.global_position
		if from.distance_to(point) <= w["radius"] and _in_cone(from, point, w["dir"], w["half_angle"]) \
				and _line_clear(from, point, team):
			return true
	return false


func _line_clear(from: Vector3, to: Vector3, team := -1) -> bool:
	if _blocked_by_smoke(from, to, team):
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to, Layers.VISION_BLOCKER)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Una nube corta la línea si el segmento (en el suelo) pasa por su círculo.
## Dentro de una nube solo se ve lo que está a menos de 1 m.
func _blocked_by_smoke(from: Vector3, to: Vector3, team := -1) -> bool:
	if _smokes.is_empty():
		return false
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	if a.distance_to(b) <= BLIND_RADIUS:
		return false
	for s in _smokes:
		if team >= 0 and s["team"] == team:
			continue
		var c3: Vector3 = s["center"]
		var c := Vector2(c3.x, c3.z)
		var r: float = s["radius"]
		var closest := Geometry2D.get_closest_point_to_segment(c, a, b)
		if closest.distance_to(c) < r:
			return true
	return false


func _team_has_member_within(team: int, pos: Vector3, radius: float) -> bool:
	for p in pawtners:
		if p.team == team and p.is_alive and p.global_position.distance_to(pos) <= radius:
			return true
	return false


func _create_fog_overlay() -> void:
	var shader := Shader.new()
	shader.code = FOG_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("fog_tex", _fog_texture)
	mat.set_shader_parameter("fog_color", fog_color)
	var plane := PlaneMesh.new()
	plane.size = Vector2(_map.cols * HuertoLunar.CELL, _map.rows * HuertoLunar.CELL)
	var mi := MeshInstance3D.new()
	mi.name = "FogOverlay"
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.04
	add_child(mi)


func _spawn_noise_ring(pos: Vector3) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 1, 1, 0.8)
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(pos.x, 0.08, pos.z)
	ring.scale = Vector3.ONE * 0.3
	add_child(ring)
	var tween := ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3.ONE * 1.4, 0.8)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.8)
	tween.chain().tween_callback(ring.queue_free)

## Medido por Prof (perfilador de la prueba automática).
func _physics_process(delta: float) -> void:
	Prof.begin(&"perception.physics")
	_prof_physics_process(delta)
	Prof.end(&"perception.physics")

## Medido por Prof (perfilador de la prueba automática).
func _process(delta: float) -> void:
	Prof.begin(&"perception.fog_fade")
	_prof_process(delta)
	Prof.end(&"perception.fog_fade")

## Medido por Prof (perfilador de la prueba automática).
func _update_team_vision() -> void:
	Prof.begin(&"perception.vision")
	_prof_update_team_vision()
	Prof.end(&"perception.vision")

## Medido por Prof (perfilador de la prueba automática).
func _update_fog_target() -> void:
	Prof.begin(&"perception.fog_rays")
	_prof_update_fog_target()
	Prof.end(&"perception.fog_rays")
