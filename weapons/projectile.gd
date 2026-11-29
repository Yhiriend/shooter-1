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

var _max_range := 0.0

var _range_left := 0.0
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
	if not hit.is_empty():
		# Pawtners, muros de bambú y vigías reciben daño; el resto solo frena el proyectil.
		var target: Object = hit["collider"]
		if target and target.has_method("take_damage"):
			target.call("take_damage", damage * _falloff(_max_range - _range_left), shooter)
		queue_free()
		return

	global_position += step
	_range_left -= step.length()
	if _range_left <= 0.0:
		queue_free()
		return
	_update_visibility()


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
