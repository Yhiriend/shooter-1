class_name PawtnerAnimator
extends SkeletonModifier3D
## Animaciones de combate hechas por código encima de las del modelo (Idle, Walk, Sprint).
## Corre después del AnimationPlayer y suma desplazamientos y giros a algunos huesos:
##   - Apuntar: las manos suben al frente sujetando el arma (las dos con escopeta o rifle).
##   - Disparo: retroceso de la mano y del arma, y el cuerpo se echa un poco atrás.
##   - Recarga: las manos bajan al centro y sacuden el arma mientras dura.
##   - Lanzar habilidad: la mano libre hace un arco hacia delante y el cuerpo gira.
##   - Recibir daño: la cabeza y el cuerpo se echan atrás un instante.
##   - Aturdido: la cabeza y el cuerpo se tambalean en círculos.
## También pone en la mano derecha un arma de juguete según el arma equipada.
##
## Los desplazamientos se dan en metros y en el espacio del Pawtner (frente -Z, derecha +X,
## arriba +Y) y se convierten al espacio de cada hueso.

const AIM_HOLD_TIME := 1.2      ## Segundos que se mantienen las manos arriba tras disparar.
const BLEND_SPEED := 10.0
const RECOIL_DECAY := 14.0
const HIT_DECAY := 10.0
const CAST_TIME := 0.45

var pawtner: Pawtner

var _skeleton: Skeleton3D
var _bones := {}                ## nombre -> índice
var _aim := 0.0                 ## 0..1, mezcla de la pose de apuntar
var _aim_hold := 0.0
var _reload := 0.0              ## 0..1, mezcla de la pose de recarga
var _recoil := 0.0
var _hit := 0.0
var _cast_t := -1.0             ## progreso del lanzamiento (0..1); < 0 = nada
var _stun := 0.0
var _time := 0.0
var _two_handed := false
var _to_skel := Basis()
var _gun_holder: Node3D
var _gun: Node3D
## Por mano: dirección (en x del Pawtner) hacia el centro del cuerpo. Se mide al empezar,
## porque el hueso «Hand.R» del modelo queda a la izquierda del Pawtner.
var _inward := {}


## Se cuelga del esqueleto del modelo y conecta las señales del Pawtner.
func attach(p: Pawtner, skeleton: Skeleton3D, model: Node) -> void:
	pawtner = p
	name = "PawtnerAnimator"
	_skeleton = skeleton
	for bone_name in ["CORE", "Body_2", "Head", "Hand.L", "Hand.R"]:
		_bones[bone_name] = skeleton.find_bone(bone_name)
	skeleton.add_child(self)
	var to_pawtner := p.global_transform.affine_inverse() * skeleton.global_transform
	for hand in ["Hand.L", "Hand.R"]:
		var bone: int = _bones[hand]
		var x := (to_pawtner * skeleton.get_bone_global_rest(bone).origin).x if bone >= 0 else 1.0
		_inward[bone] = -signf(x) if x != 0.0 else 1.0
	p.weapon.fired.connect(func() -> void:
		_recoil = 1.0
		_aim_hold = AIM_HOLD_TIME)
	p.kit.ability_cast.connect(func(_slot: String, _a: AbilityData) -> void: _cast_t = 0.0)
	p.damaged.connect(func(amount: float, _shield: float, _source: Pawtner) -> void:
		_hit = clampf(0.5 + amount / 60.0, 0.5, 1.0))
	_build_gun_holder(model)
	set_weapon(p.weapon.data)


## Cambia el arma de juguete de la mano (al equipar o comprar).
func set_weapon(data: WeaponData) -> void:
	if _gun_holder == null or data == null:
		return
	if _gun:
		_gun.queue_free()
	_gun = _make_gun(data.sound, data.projectile_color)
	_gun_holder.add_child(_gun)
	_two_handed = data.sound != "pistol"


func _prof_process_modification_with_delta(delta: float) -> void:
	if pawtner == null or not is_instance_valid(pawtner) or not pawtner.is_alive:
		return
	_time += delta
	_update_state(delta)
	_to_skel = (_skeleton.global_basis.inverse() * pawtner.global_basis)
	var hand_r: int = _bones["Hand.R"]
	var hand_l: int = _bones["Hand.L"]
	var body: int = _bones["Body_2"]
	var head: int = _bones["Head"]

	# Apuntar: mano derecha al frente y algo arriba; con armas largas, la izquierda sujeta.
	if _aim > 0.001:
		_hand(hand_r, 0.06, 0.12, 0.2, _aim)
		if _two_handed:
			_hand(hand_l, 0.18, 0.1, 0.3, _aim)
	# Retroceso del disparo.
	if _recoil > 0.001:
		_hand(hand_r, 0.0, 0.05, -0.14, _recoil)
		if _two_handed:
			_hand(hand_l, 0.0, 0.03, -0.1, _recoil)
		_rotate(body, Vector3.RIGHT, deg_to_rad(7.0) * _recoil)
	# Recarga: manos juntas abajo al centro, sacudiendo.
	if _reload > 0.001:
		var shake := sin(_time * 18.0) * 0.035
		_hand(hand_r, 0.14, -0.08 + shake, 0.1, _reload)
		_hand(hand_l, 0.16, -0.04 - shake, 0.12, _reload)
		_rotate(head, Vector3.RIGHT, deg_to_rad(-12.0) * _reload)
	# Lanzar: la mano izquierda hace un arco hacia delante; el cuerpo gira con ella.
	if _cast_t >= 0.0:
		var arc := sin(_cast_t * PI)
		_hand(hand_l, 0.05, 0.3, 0.4, arc)
		_rotate(body, Vector3.UP, deg_to_rad(-18.0) * arc)
	# Golpe recibido.
	if _hit > 0.001:
		_rotate(head, Vector3.RIGHT, deg_to_rad(18.0) * _hit)
		_rotate(body, Vector3.RIGHT, deg_to_rad(8.0) * _hit)
	# Aturdido: tambaleo en círculos.
	if _stun > 0.001:
		_rotate(head, Vector3.FORWARD, sin(_time * 7.0) * deg_to_rad(14.0) * _stun)
		_rotate(head, Vector3.RIGHT, cos(_time * 7.0) * deg_to_rad(10.0) * _stun)
		_rotate(body, Vector3.FORWARD, sin(_time * 5.0 + 1.0) * deg_to_rad(7.0) * _stun)


func _update_state(delta: float) -> void:
	var blend := 1.0 - exp(-BLEND_SPEED * delta)
	var w := pawtner.weapon
	_aim_hold = maxf(_aim_hold - delta, 0.0)
	var aiming := (pawtner.wants_shoot or pawtner.is_aiming_fine or _aim_hold > 0.0) and not w.is_reloading
	_aim = lerpf(_aim, 1.0 if aiming and pawtner.can_act() else 0.0, blend)
	_reload = lerpf(_reload, 1.0 if w.is_reloading else 0.0, blend)
	_stun = lerpf(_stun, 1.0 if pawtner.is_stunned() else 0.0, blend)
	_recoil *= exp(-RECOIL_DECAY * delta)
	_hit *= exp(-HIT_DECAY * delta)
	if _cast_t >= 0.0:
		_cast_t += delta / CAST_TIME
		if _cast_t >= 1.0:
			_cast_t = -1.0


# --- Huesos ---

## Mueve una mano: `inward` hacia el centro del cuerpo, `up` arriba y `forward` al frente
## (metros), todo multiplicado por `weight`.
func _hand(bone: int, inward: float, up: float, forward: float, weight: float) -> void:
	_offset(bone, Vector3(inward * _inward.get(bone, 1.0), up, -forward) * weight)


## Suma `offset` (metros, espacio del Pawtner) a la posición del hueso.
func _offset(bone: int, offset: Vector3) -> void:
	if bone < 0:
		return
	var v := _to_skel * offset
	var parent := _skeleton.get_bone_parent(bone)
	if parent >= 0:
		v = _skeleton.get_bone_global_pose(parent).basis.orthonormalized().inverse() * v
	_skeleton.set_bone_pose_position(bone, _skeleton.get_bone_pose_position(bone) + v)


## Gira el hueso `angle` radianes alrededor de `axis` (espacio del Pawtner).
func _rotate(bone: int, axis: Vector3, angle: float) -> void:
	if bone < 0 or absf(angle) < 0.0001:
		return
	var a := (_to_skel * axis).normalized()
	var parent := _skeleton.get_bone_parent(bone)
	if parent >= 0:
		a = (_skeleton.get_bone_global_pose(parent).basis.orthonormalized().inverse() * a).normalized()
	var rot := _skeleton.get_bone_pose_rotation(bone)
	_skeleton.set_bone_pose_rotation(bone, (Quaternion(a, angle) * rot).normalized())


# --- Arma de juguete ---

## Soporte del arma pegado al hueso de la mano derecha. Las medidas del arma se dan en el
## espacio de los vértices del modelo; la pose de enlace del hueso las lleva al del hueso.
func _build_gun_holder(model: Node) -> void:
	var hand: int = _bones["Hand.R"]
	var body := model.find_child("Body", true, false) as MeshInstance3D
	if hand < 0 or body == null or body.skin == null:
		return
	var bind := -1
	for i in body.skin.get_bind_count():
		if body.skin.get_bind_name(i) == "Hand.R":
			bind = i
	if bind < 0:
		return
	var center := _bone_centroid(body, bind)
	var attachment := BoneAttachment3D.new()
	attachment.name = "GunAttachment"
	attachment.bone_name = "Hand.R"
	_skeleton.add_child(attachment)
	_gun_holder = Node3D.new()
	_gun_holder.name = "Gun"
	# El frente del modelo, en el espacio de sus vértices, es -Z (ahí están los ojos).
	_gun_holder.transform = body.skin.get_bind_pose(bind) * Transform3D(Basis(), center + Vector3(0.0, 0.02, -0.08))
	attachment.add_child(_gun_holder)


## Centro de los vértices con peso fuerte del hueso `bind` (la mano), en espacio de la malla.
static func _bone_centroid(body: MeshInstance3D, bind: int) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for s in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		if bones == null or weights == null or verts.is_empty():
			continue
		var per: int = weights.size() / verts.size()
		for i in verts.size():
			for j in per:
				if bones[i * per + j] == bind and weights[i * per + j] > 0.6:
					sum += verts[i]
					count += 1
					break
	return sum / count if count > 0 else Vector3.ZERO


## Arma de juguete según su tipo (el sonido del arma lo identifica): pistola de burbujas,
## escopeta de confeti o rifle de semillas. Apunta hacia -Z.
static func _make_gun(kind: String, accent: Color) -> Node3D:
	var gun := Node3D.new()
	var body_color := Color(0.98, 0.95, 0.9)
	match kind:
		"shotgun":
			_part(gun, Vector3(0.12, 0.12, 0.34), Vector3(0, 0, -0.1), Color(1.0, 0.75, 0.85))
			_part(gun, Vector3(0.16, 0.16, 0.1), Vector3(0, 0, -0.3), accent)
			_part(gun, Vector3(0.07, 0.14, 0.08), Vector3(0, -0.1, 0.02), body_color)
		"rifle":
			_part(gun, Vector3(0.08, 0.1, 0.5), Vector3(0, 0, -0.14), Color(0.62, 0.45, 0.3))
			_part(gun, Vector3(0.05, 0.05, 0.22), Vector3(0, 0.02, -0.46), accent)
			_part(gun, Vector3(0.06, 0.06, 0.12), Vector3(0, 0.08, -0.1), Color(0.3, 0.3, 0.32))
			_part(gun, Vector3(0.06, 0.12, 0.07), Vector3(0, -0.09, 0.0), Color(0.62, 0.45, 0.3))
		_:
			_part(gun, Vector3(0.09, 0.1, 0.2), Vector3(0, 0, -0.06), accent)
			_part(gun, Vector3(0.05, 0.05, 0.06), Vector3(0, 0.01, -0.19), body_color)
			_part(gun, Vector3(0.06, 0.12, 0.07), Vector3(0, -0.09, 0.02), body_color)
	return gun


static func _part(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.5
	mi.material_override = mat
	parent.add_child(mi)

## Medido por Prof (perfilador de la prueba automática).
func _process_modification_with_delta(delta: float) -> void:
	Prof.begin(&"animator")
	_prof_process_modification_with_delta(delta)
	Prof.end(&"animator")
