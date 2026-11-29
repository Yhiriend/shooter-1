class_name AbilityZone
extends Node3D
## Zona circular temporal creada por una habilidad.
## SMOKE bloquea la visión; HONEY frena y hace ruido; HEAL cura aliados; BIG_SMOKE bloquea y ciega.

enum Kind { SMOKE, HONEY, HEAL, BIG_SMOKE }

const TICK := 0.2

var kind := Kind.SMOKE
var team := 0
var radius := 3.0
var duration := 10.0
## HONEY: multiplicador de velocidad. HEAL: curación total máxima por aliado.
var amount := 0.0
## HEAL: vida por segundo.
var heal_per_second := 8.0

var _time_left := 0.0
var _tick_left := 0.0
var _healed := {}  # Pawtner -> vida ya curada


func setup(zone_kind: Kind, owner_team: int, zone_radius: float, seconds: float, value := 0.0) -> void:
	kind = zone_kind
	team = owner_team
	radius = zone_radius
	duration = seconds
	amount = value


const SMOKE_COLOR := Color(0.85, 0.95, 0.85)
const BIG_SMOKE_COLOR := Color(0.82, 0.78, 0.95)
const HONEY_COLOR := Color(1.0, 0.7, 0.18)
const HEAL_COLOR := Color(0.55, 0.85, 1.0)
const SMOKE_SHADER := preload("res://abilities/shaders/smoke.gdshader")
const POOL_SHADER := preload("res://abilities/shaders/pool.gdshader")

## Material de la zona (shader): una sola malla por zona, sin partículas.
var _shader_mat: ShaderMaterial


func _ready() -> void:
	_time_left = duration
	match kind:
		Kind.SMOKE, Kind.BIG_SMOKE:
			_build_cloud(SMOKE_COLOR if kind == Kind.SMOKE else BIG_SMOKE_COLOR)
			if Perception.current:
				# La Siesta del bosque solo tapa a los rivales: el equipo de Tofu ve a través.
				var own := team if kind == Kind.BIG_SMOKE else -1
				Perception.current.add_smoke(self, global_position, radius, own)
				if own >= 0 and own == Perception.current.local_team:
					_shader_mat.set_shader_parameter("alpha", 0.35)
		Kind.HONEY:
			_build_pool({"liquid": HONEY_COLOR, "rim_color": HONEY_COLOR.darkened(0.3), "alpha": 0.85,
				"bubbles": 1.0, "ripples": 0.0, "stones": 0.0, "roughness_value": 0.12})
		Kind.HEAL:
			_build_pool({"liquid": HEAL_COLOR, "rim_color": Color(0.62, 0.6, 0.66), "alpha": 0.6,
				"bubbles": 0.0, "ripples": 1.0, "stones": 1.0, "roughness_value": 0.1})


## Nube: una esfera achatada con el shader de humo (se abulta y se mueve sola).
func _build_cloud(color: Color) -> void:
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = SMOKE_SHADER
	_shader_mat.set_shader_parameter("tint", color)
	_shader_mat.set_shader_parameter("puff", radius * 0.09)
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 1.2
	sphere.radial_segments = 32
	sphere.rings = 16
	var mi := MeshInstance3D.new()
	mi.mesh = sphere
	mi.material_override = _shader_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = radius * 0.3
	add_child(mi)
	# Aparece hinchándose.
	scale = Vector3.ONE * 0.3
	create_tween().tween_property(self, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Charco o poza: un plano con el shader de líquido (el borde también lo dibuja el shader).
func _build_pool(params: Dictionary) -> void:
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = POOL_SHADER
	for key: String in params:
		_shader_mat.set_shader_parameter(key, params[key])
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = _shader_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(radius, 1.0, radius)
	mi.position.y = 0.04
	add_child(mi)
	# Se extiende desde el centro.
	scale = Vector3(0.2, 1.0, 0.2)
	create_tween().tween_property(self, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _exit_tree() -> void:
	if Perception.current and kind in [Kind.SMOKE, Kind.BIG_SMOKE]:
		Perception.current.remove_smoke(self)


func _prof_physics_process(delta: float) -> void:
	_time_left -= delta
	if _time_left <= 0.0:
		queue_free()
		return
	# Se desvanece en el último segundo.
	if _time_left < 1.0:
		_shader_mat.set_shader_parameter("fade", maxf(_time_left, 0.0))
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = TICK
	if Perception.current == null or kind == Kind.SMOKE:
		return
	for p in Perception.current.pawtners:
		if not p.is_alive or _flat_distance(p.global_position) > radius:
			continue
		match kind:
			Kind.HONEY:
				if p.team != team:
					p.apply_slow(amount, TICK + 0.05)
					p.apply_noisy(TICK + 0.05)
			Kind.BIG_SMOKE:
				if p.team != team:
					p.apply_blind(TICK + 0.05)
			Kind.HEAL:
				if p.team == team:
					var done: float = _healed.get(p, 0.0)
					var step := minf(heal_per_second * TICK, amount - done)
					if step > 0.0 and p.health < p.max_health:
						p.heal(step)
						_healed[p] = done + step


func _flat_distance(pos: Vector3) -> float:
	return Vector2(pos.x - global_position.x, pos.z - global_position.z).length()

## Medido por Prof (perfilador de la prueba automática).
func _physics_process(delta: float) -> void:
	Prof.begin(&"ability_zones")
	_prof_physics_process(delta)
	Prof.end(&"ability_zones")
