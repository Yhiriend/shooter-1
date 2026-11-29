class_name Projectile
extends Node3D
## Proyectil visible (burbuja, semilla, confeti). Avanza con un raycast por frame
## para no atravesar nada aunque vaya rápido.

var shooter: Pawtner
var velocity := Vector3.ZERO
var damage := 0.0
## Caída de daño (ver WeaponData.falloff_start / falloff_min).
var falloff_start := 0.0
var falloff_min := 1.0
## En un cliente: solo se ve (el daño lo hace el proyectil del anfitrión).
var visual_only := false

var _max_range := 0.0

var _range_left := 0.0
## Primeros metros de vuelo en los que una cobertura baja no frena la bala: es la del propio
## tirador, pegada a él (nace en su centro; radio 0,4 + media celda + margen).
const OWN_COVER_GRACE := 1.4
var _exclude: Array[RID] = []
var _color := Color.WHITE
var _radius := 0.08


func setup(from: Pawtner, origin: Vector3, vel: Vector3, dmg: float, max_range: float,
		color: Color, radius: float, exclude: Array) -> void:
	shooter = from
	position = origin
	velocity = vel
	damage = dmg
	_range_left = max_range
	_max_range = max_range
	_color = color
	_radius = radius
	_exclude.assign(exclude)


## Mallas compartidas por tamaño y color (cada perdigón creaba su malla y su material:
## varios ms por disparo de escopeta en el móvil).
static var _mesh_cache := {}


static func _shared_mesh(radius: float, color: Color) -> SphereMesh:
	var key := "%.3f|%s" % [radius, color.to_html()]
	if not _mesh_cache.has(key):
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mesh.radial_segments = 8
		mesh.rings = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		mesh.material = mat
		_mesh_cache[key] = mesh
	return _mesh_cache[key]


func _ready() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _shared_mesh(_radius, _color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_update_visibility()


func _prof_physics_process(delta: float) -> void:
	var step := velocity * delta
	var query := PhysicsRayQueryParameters3D.create(global_position, global_position + step,
		Layers.WORLD | Layers.PAWTNER, _exclude)
	# Si el tramo empieza dentro de un obstáculo, también cuenta como choque.
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	# Cobertura baja pegada al tirador (primer tramo): dispara por encima de ella. Más lejos
	# sí para la bala, así protege a quien se cubre detrás frente a disparos de lejos.
	# (Todas las coberturas bajas son un mismo cuerpo con muchas formas: no se excluye el
	# cuerpo, se repite el rayo desde dentro de esa sin contar el choque desde dentro.)
	if not hit.is_empty() and _max_range - _range_left < OWN_COVER_GRACE and is_low_cover(hit["collider"]):
		query.from = (hit["position"] as Vector3) + step.normalized() * 0.02
		query.hit_from_inside = false
		hit = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		# Pawtners, muros de bambú y vigías reciben daño; el resto solo frena el proyectil.
		var target: Object = hit["collider"]
		if target and target.has_method("take_damage") and not visual_only:
			target.call("take_damage", damage * _falloff(_max_range - _range_left), shooter)
		queue_free()
		return

	global_position += step
	_range_left -= step.length()
	if _range_left <= 0.0:
		queue_free()
		return
	_update_visibility()


## ¿Es una cobertura baja? (tapa balas pero no la vista: capa del mundo sin VISION_BLOCKER).
static func is_low_cover(collider: Object) -> bool:
	var body := collider as StaticBody3D
	return body != null and body.collision_layer & Layers.WORLD != 0 \
		and body.collision_layer & Layers.VISION_BLOCKER == 0


## Fracción del daño según la distancia recorrida.
func _falloff(traveled: float) -> float:
	if falloff_start <= 0.0 or traveled <= falloff_start:
		return 1.0
	var t := clampf((traveled - falloff_start) / maxf(_max_range - falloff_start, 0.01), 0.0, 1.0)
	return lerpf(1.0, falloff_min, t)


func _update_visibility() -> void:
	# Fuera de la visión de tu equipo no se ven proyectiles.
	if Perception.current:
		visible = Perception.current.is_point_visible_to_local(global_position)

## Medido por Prof (perfilador de la prueba automática).
func _physics_process(delta: float) -> void:
	Prof.begin(&"projectiles")
	_prof_physics_process(delta)
	Prof.end(&"projectiles")
