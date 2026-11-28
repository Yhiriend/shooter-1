class_name Fx
extends RefCounted
## Efectos visuales comunes de habilidades y combate. Solo es visual.
##
## Criterio de partículas contra shaders:
##   - Lo que dura en pantalla (nubes, charcos, auras) va con shader sobre una sola malla:
##     una llamada de dibujo, casi sin CPU (ver abilities/shaders/).
##   - Las partículas (CPUParticles3D) quedan solo para ráfagas cortas, de menos de 1 s
##     (terrones, zumo, pelusa, polvo de un impacto) y estelas breves.
##
## Niebla: un efecto ligado a un equipo (`team` >= 0) solo se crea si es de tu equipo
## o si tu equipo ve ese punto; así un efecto en la niebla no delata al rival.

const DIRT := Color(0.62, 0.45, 0.3)
const DUST := Color(0.9, 0.82, 0.68)
const GLOW_RING_SHADER := preload("res://abilities/shaders/glow_ring.gdshader")

static var _puff_mesh: SphereMesh
static var _shrink_curve: Curve


## ¿Se puede mostrar un efecto de `team` en `pos` al jugador local?
static func can_show(pos: Vector3, team := -1) -> bool:
	var perception := Perception.current
	if team < 0 or perception == null or team == perception.local_team:
		return true
	return perception.is_point_visible_to_local(pos)


## Ráfaga de bolitas que salen de `pos` y se desvanecen. Opciones (todas opcionales):
##   amount (int), lifetime, speed (Vector2 min/max), size (Vector2 min/max),
##   spread (grados; 180 = en todas direcciones), direction (Vector3), gravity (Vector3),
##   radius (zona de emisión), color2 (variación de color), glow (sin sombreado),
##   team (para la niebla), damping.
static func burst(pos: Vector3, color: Color, opts := {}) -> CPUParticles3D:
	var map := HuertoLunar.current
	if map == null or not can_show(pos, opts.get("team", -1)):
		return null
	var p := _emitter(color, opts)
	p.one_shot = true
	p.explosiveness = 0.95
	map.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## Emisor continuo que sigue a `target` durante `seconds` (estelas, auras).
## Se oculta si el jugador local no ve a `target` (cuando `team` es rival).
static func follow(target: Node3D, color: Color, seconds: float, opts := {}) -> CPUParticles3D:
	var map := HuertoLunar.current
	if map == null or not is_instance_valid(target):
		return null
	var p := FollowEmitter.new()
	_configure(p, color, opts)
	p.target = target
	p.team = opts.get("team", -1)
	p.offset = opts.get("offset", Vector3.ZERO)
	p.time_left = seconds
	map.add_child(p)
	p.global_position = target.global_position + p.offset
	p.emitting = true
	return p


## Anillo que late en el suelo bajo `target` durante `seconds` (shader, sin partículas).
## Va colgado de su nodo «Visual», así que se oculta junto con el Pawtner en la niebla.
static func ground_aura(target: Pawtner, color: Color, seconds: float, radius: float) -> void:
	var visual := target.get_node_or_null("Visual") as Node3D
	if visual == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_RING_SHADER
	mat.set_shader_parameter("color", color)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(radius, 1.0, radius)
	mi.position.y = 0.05
	visual.add_child(mi)
	var tween := mi.create_tween()
	tween.tween_interval(maxf(seconds - 0.5, 0.0))
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.5)
	tween.tween_callback(mi.queue_free)


## Anillo plano que se expande y se desvanece.
static func ring(pos: Vector3, radius: float, color: Color, seconds := 0.5, team := -1) -> void:
	var map := HuertoLunar.current
	if map == null or not can_show(pos, team):
		return
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 4
	var mat := flat_material(Color(color, 0.9))
	var mi := MeshInstance3D.new()
	mi.mesh = torus
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map.add_child(mi)
	mi.global_position = Vector3(pos.x, 0.1, pos.z)
	mi.scale = Vector3(1.0, 0.4, 1.0) * maxf(radius * 0.2, 0.1)
	var tween := mi.create_tween().set_parallel(true)
	tween.tween_property(mi, "scale", Vector3(1.0, 0.4, 1.0) * maxf(radius, 0.3), seconds) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, seconds)
	tween.chain().tween_callback(mi.queue_free)


## Esfera que crece y se desvanece (burbuja de escudo, onda).
static func bubble(pos: Vector3, radius: float, color: Color, seconds := 0.5, team := -1) -> void:
	var map := HuertoLunar.current
	if map == null or not can_show(pos, team):
		return
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	var mat := flat_material(Color(color, 0.55))
	var mi := MeshInstance3D.new()
	mi.mesh = sphere
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * radius * 0.4
	var tween := mi.create_tween().set_parallel(true)
	tween.tween_property(mi, "scale", Vector3.ONE * radius, seconds).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, seconds).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(mi.queue_free)


## Marca en el suelo que se queda `seconds` y se desvanece (grietas del Gran salto).
## `mat` es el material de la marca (se le baja el alfa al final).
static func decal(node: Node3D, mat: StandardMaterial3D, seconds: float) -> void:
	var map := HuertoLunar.current
	if map == null:
		node.queue_free()
		return
	map.add_child(node)
	var tween := node.create_tween()
	tween.tween_interval(seconds * 0.6)
	tween.tween_property(mat, "albedo_color:a", 0.0, seconds * 0.4)
	tween.tween_callback(node.queue_free)


## Material sin sombreado (opcionalmente transparente).
static func flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	return mat


## Material sombreado simple (piezas de modelos de habilidades).
static func solid_material(color: Color, roughness := 0.8) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


static func mesh_instance(mesh: Mesh, color: Color, pos := Vector3.ZERO, scale := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = solid_material(color)
	mi.position = pos
	mi.scale = scale
	return mi


static func sphere(radius: float, segments := 12) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = segments
	s.rings = maxi(segments / 2, 3)
	return s


static func cylinder(radius: float, height: float, segments := 10, top := -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius if top < 0.0 else top
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = segments
	c.rings = 1
	return c


# --- Interno ---

static func _emitter(color: Color, opts: Dictionary) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	_configure(p, color, opts)
	return p


static func _configure(p: CPUParticles3D, color: Color, opts: Dictionary) -> void:
	if _puff_mesh == null:
		_puff_mesh = SphereMesh.new()
		_puff_mesh.radius = 0.5
		_puff_mesh.height = 1.0
		_puff_mesh.radial_segments = 6
		_puff_mesh.rings = 3
		_shrink_curve = Curve.new()
		_shrink_curve.add_point(Vector2(0.0, 1.0))
		_shrink_curve.add_point(Vector2(0.6, 0.8))
		_shrink_curve.add_point(Vector2(1.0, 0.0))
	p.mesh = _puff_mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	if opts.get("glow", false):
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.material_override = mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = opts.get("amount", 16)
	p.lifetime = opts.get("lifetime", 0.6)
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = opts.get("radius", 0.2)
	p.direction = opts.get("direction", Vector3.UP)
	p.spread = opts.get("spread", 180.0)
	var speed: Vector2 = opts.get("speed", Vector2(1.5, 3.0))
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = opts.get("gravity", Vector3(0, -6.0, 0))
	p.damping_min = opts.get("damping", 1.0)
	p.damping_max = opts.get("damping", 1.0)
	var size: Vector2 = opts.get("size", Vector2(0.12, 0.22))
	p.scale_amount_min = size.x
	p.scale_amount_max = size.y
	p.scale_amount_curve = _shrink_curve
	p.color = Color.WHITE
	var variation := Gradient.new()
	variation.set_color(0, color)
	variation.set_color(1, opts.get("color2", color))
	p.color_initial_ramp = variation
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.7, Color(1, 1, 1, 0.85))
	p.color_ramp = fade


## Emisor que sigue a un nodo y se apaga solo al acabar su tiempo.
class FollowEmitter extends CPUParticles3D:
	var target: Node3D
	var team := -1
	var offset := Vector3.ZERO
	var time_left := 1.0
	var _stopping := false

	func _process(delta: float) -> void:
		if _stopping:
			return
		time_left -= delta
		if time_left <= 0.0 or not is_instance_valid(target):
			_stopping = true
			emitting = false
			get_tree().create_timer(lifetime + 0.1).timeout.connect(queue_free)
			return
		global_position = target.global_position + offset
		visible = Fx.can_show(global_position, team)
