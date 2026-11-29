class_name Plush
extends Node3D
## Peluche que deja un Pawtner al morir. Su compañero puede abrazarlo para revivirlo.
## Ver docs/GDD.md, «Rescate de dúo».

var pawtner: Pawtner
var time_left := 8.0
## Segundos de abrazo acumulados (se reinicia si nadie lo abraza).
var hug_progress := 0.0
## Quien lo está abrazando (para las estadísticas).
var rescuer: Pawtner

var _base_scale := Vector3.ONE

const PLUSH_SCALE := 0.5

## Escala de la animación de aparición (0,2 → 1).
var _pop := 1.0


func setup(owner_pawtner: Pawtner, duration: float) -> void:
	pawtner = owner_pawtner
	time_left = duration


func _ready() -> void:
	if pawtner.character and pawtner.character.model:
		_add_model_plush()
	else:
		var body := SphereMesh.new()
		body.radius = 0.4
		body.height = 0.8
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Pawtner.TEAM_COLORS[Pawtner.color_index(pawtner.team)].lerp(Color.WHITE, 0.35)
		body.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = body
		mi.scale = Vector3(1.0, 0.55, 1.0)
		mi.position.y = 0.22
		add_child(mi)
	# Aro del color del equipo, para reconocerlo de lejos.
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.48
	torus.outer_radius = 0.56
	ring.mesh = torus
	ring.material_override = Fx.flat_material(Pawtner.TEAM_COLORS[Pawtner.color_index(pawtner.team)])
	ring.scale = Vector3(1.0, 0.3, 1.0)
	ring.position.y = 0.03
	add_child(ring)
	_base_scale = scale
	# Aparece con un rebote.
	_pop = 0.2
	create_tween().tween_property(self, "_pop", 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Peluche: el mismo modelo del Pawtner en pequeño, tumbado boca arriba y quieto.
func _add_model_plush() -> void:
	var model := pawtner.character.model.instantiate() as Node3D
	var anim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim:
		anim.stop()
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * PLUSH_SCALE
	# Boca arriba: el frente (-Z) pasa a mirar al cielo; los pies quedan hacia la cámara.
	holder.rotation.x = PI * 0.5
	holder.position = Vector3(0.0, 0.18, -0.35)
	holder.add_child(model)
	add_child(holder)


func _process(_delta: float) -> void:
	var perception := Perception.current
	if perception:
		visible = pawtner.team == perception.local_team \
			or perception.is_point_visible_to_local(global_position)
	# Se encoge a medida que se acaba su tiempo.
	scale = _base_scale * _pop * clampf(0.5 + time_left / 16.0, 0.5, 1.0)
