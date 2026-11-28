class_name ThrownObject
extends Node3D
## Objeto lanzado: el ovillo de Mochi (rebota y revela al detenerse) o su cascabel
## (vuela hasta el punto y estalla dejando casi sin visión a quien ve el estallido).

enum Kind { YARN, BELL }

const YARN_SPEED := 14.0
const YARN_MAX_BOUNCES := 3
const YARN_LIFETIME := 1.4
const BELL_FLIGHT_TIME := 0.5
## Destello del estallido del cascabel.
const FLASH_COLOR := Color(1.0, 1.0, 0.94)
const FLASH_TIME := 0.45
const FLASH_SPHERE_RADIUS := 1.8
const FLASH_LIGHT_ENERGY := 3.0
## Volumen del estallido del cascabel: −6 dB = la mitad de amplitud.
const BELL_VOLUME_DB := -6.0

var kind := Kind.YARN
var owner_pawtner: Pawtner
var team := 0
var radius := 5.0
var duration := 2.0

var _velocity := Vector3.ZERO
var _target := Vector3.ZERO
var _time := 0.0
var _bounces := 0
var _done := false


func setup(object_kind: Kind, from: Pawtner, target: Vector3, effect_radius: float, effect_duration: float) -> void:
	kind = object_kind
	owner_pawtner = from
	team = from.team
	radius = effect_radius
	duration = effect_duration
	position = from.global_position + Vector3.UP * 0.6
	_target = Vector3(target.x, 0.6, target.z)
	var dir := _target - position
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.01 else from.facing()
	_velocity = dir * (YARN_SPEED if kind == Kind.YARN else position.distance_to(_target) / BELL_FLIGHT_TIME)


const YARN_COLOR := Color(1.0, 0.6, 0.75)
const BELL_COLOR := Color(1.0, 0.82, 0.25)

var _model: Node3D


func _ready() -> void:
	_model = Node3D.new()
	add_child(_model)
	if kind == Kind.YARN:
		# Ovillo: bola rosa con dos vueltas de hilo más oscuro.
		_model.add_child(Fx.mesh_instance(Fx.sphere(0.2), YARN_COLOR))
		for k in 2:
			var band := TorusMesh.new()
			band.inner_radius = 0.18
			band.outer_radius = 0.22
			var mi := Fx.mesh_instance(band, YARN_COLOR.darkened(0.2))
			mi.rotation = Vector3(PI * 0.5, 0.0, k * PI * 0.5 + 0.4)
			_model.add_child(mi)
		Fx.follow(self, YARN_COLOR, YARN_LIFETIME + 0.2, {"amount": 16, "lifetime": 0.4,
			"speed": Vector2(0.0, 0.3), "size": Vector2(0.12, 0.2), "gravity": Vector3.ZERO, "team": team})
	else:
		# Cascabel dorado con su ranura y un brillo que lo sigue.
		var bell := Fx.mesh_instance(Fx.sphere(0.17), BELL_COLOR)
		(bell.material_override as StandardMaterial3D).metallic = 0.6
		(bell.material_override as StandardMaterial3D).roughness = 0.3
		_model.add_child(bell)
		var slot := BoxMesh.new()
		slot.size = Vector3(0.24, 0.035, 0.06)
		_model.add_child(Fx.mesh_instance(slot, Color(0.35, 0.25, 0.1), Vector3(0, -0.05, 0.14)))
		Fx.follow(self, Color(1.0, 0.95, 0.7), BELL_FLIGHT_TIME + 0.1, {"amount": 12, "lifetime": 0.3,
			"glow": true, "speed": Vector2(0.0, 0.3), "size": Vector2(0.05, 0.1), "gravity": Vector3.ZERO, "team": team})


func _process(delta: float) -> void:
	# Gira mientras vuela (el ovillo rueda, el cascabel bambolea).
	if _model and not _done:
		var axis := Vector3(_velocity.z, 0.0, -_velocity.x)
		if axis.length_squared() > 0.001:
			_model.rotate(axis.normalized(), _velocity.length() * delta / 0.2 * (1.0 if kind == Kind.YARN else 0.3))


func _physics_process(delta: float) -> void:
	if _done:
		return
	_time += delta
	var step := _velocity * delta
	var query := PhysicsRayQueryParameters3D.create(global_position, global_position + step, Layers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var normal: Vector3 = hit["normal"]
		normal.y = 0.0
		if normal.length_squared() < 0.0001:
			# Golpe por arriba (tapa de una cobertura): rebota hacia atrás.
			normal = -Vector3(_velocity.x, 0.0, _velocity.z)
			if normal.length_squared() < 0.0001:
				normal = Vector3.BACK
		global_position = (hit["position"] as Vector3) + normal.normalized() * 0.2
		if kind == Kind.BELL:
			_finish()
			return
		_bounces += 1
		_velocity = _velocity.bounce(normal.normalized()) * 0.8
		if _bounces > YARN_MAX_BOUNCES:
			_finish()
		return
	global_position += step
	if Perception.current:
		visible = team == Perception.current.local_team or Perception.current.is_point_visible_to_local(global_position)
	if kind == Kind.YARN and _time >= YARN_LIFETIME:
		_finish()
	elif kind == Kind.BELL and _time >= BELL_FLIGHT_TIME:
		_finish()


func _finish() -> void:
	_done = true
	var perception := Perception.current
	if perception:
		match kind:
			Kind.YARN:
				for p in perception.pawtners:
					if p.is_alive and p.team != team and p.global_position.distance_to(global_position) <= radius:
						perception.reveal_to_team(team, p, duration)
			Kind.BELL:
				for p in perception.pawtners:
					# Solo ciega a enemigos (decisión de diseño: más legible en móvil), dentro del
					# área y que vean el estallido con su visión real (sin importar hacia dónde miren).
					if p.is_alive and p.team != team and _flat_distance(p.global_position) <= radius \
							and perception.can_pawtner_see_point(p, global_position):
						p.apply_blind(duration)
	if kind == Kind.BELL:
		_spawn_flash()
	else:
		AbilityEffects.spawn_pulse(global_position, radius, YARN_COLOR)
		Fx.burst(global_position, YARN_COLOR, {"amount": 18, "speed": Vector2(2.0, 4.0), "glow": true,
			"size": Vector2(0.08, 0.16), "gravity": Vector3(0, -3, 0), "color2": Color.WHITE, "team": team})
	if kind == Kind.BELL:
		Sfx.at("bell", global_position, BELL_VOLUME_DB)
	else:
		Sfx.at("chime", global_position)
	queue_free()


func _flat_distance(pos: Vector3) -> float:
	return Vector2(pos.x - global_position.x, pos.z - global_position.z).length()


## Estallido del cascabel: una esfera blanca que se expande y se desvanece, una luz que
## ilumina el entorno y un anillo blanco en el suelo hasta el borde del área.
func _spawn_flash() -> void:
	var map := HuertoLunar.current
	if map == null:
		return
	var flash := Node3D.new()
	map.add_child(flash)
	flash.global_position = global_position

	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = FLASH_COLOR
	var ball := MeshInstance3D.new()
	ball.mesh = sphere
	ball.material_override = mat
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.scale = Vector3.ONE * 0.15
	flash.add_child(ball)

	var light := OmniLight3D.new()
	light.light_color = FLASH_COLOR
	light.light_energy = FLASH_LIGHT_ENERGY
	light.omni_range = radius * 0.7
	light.position.y = 0.6
	flash.add_child(light)

	var tween := flash.create_tween().set_parallel(true)
	tween.tween_property(ball, "scale", Vector3.ONE * FLASH_SPHERE_RADIUS, FLASH_TIME) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, FLASH_TIME).set_ease(Tween.EASE_IN)
	tween.tween_property(light, "light_energy", 0.0, FLASH_TIME).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(flash.queue_free)
	AbilityEffects.spawn_pulse(global_position, radius, Color.WHITE)
