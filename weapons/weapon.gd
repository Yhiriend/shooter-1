class_name Weapon
extends Node3D
## Arma equipada por un Pawtner. Lee `wants_shoot` del dueño y dispara proyectiles
## dentro del cono de precisión. Ver docs/GDD.md, «Precisión».

signal fired
signal ammo_changed(ammo: int, magazine: int)
signal reload_started
signal reload_finished

## Altura de las manos del modelo: por debajo de las coberturas bajas (0,6 m), que así
## tapan las balas como dice el GDD.
const MUZZLE_HEIGHT := 0.45
## Dónde suena el disparo (delante del Pawtner). La bala nace en el centro del cuerpo:
## si naciera delante, pegado a un muro quedaría dentro del bloque y lo atravesaría.
const MUZZLE_FORWARD := 0.55

var data: WeaponData
var ammo := 0
var bloom_deg := 0.0
var is_reloading := false

var _owner_pawtner: Pawtner
var _cooldown := 0.0
var _reload_left := 0.0
var _since_last_shot := 99.0


func setup(owner_pawtner: Pawtner, weapon_data: WeaponData) -> void:
	_owner_pawtner = owner_pawtner
	data = weapon_data
	refill()


func refill() -> void:
	ammo = data.magazine
	is_reloading = false
	bloom_deg = 0.0
	_cooldown = 0.0
	_since_last_shot = 99.0
	ammo_changed.emit(ammo, data.magazine)


## Medio ángulo actual del cono, en grados.
func current_half_spread_deg() -> float:
	var mult := 1.0
	match _owner_pawtner.move_state:
		Pawtner.MoveState.WALK:
			mult = data.walk_spread_mult
		Pawtner.MoveState.RUN:
			mult = data.run_spread_mult
	if _owner_pawtner.is_aiming_fine:
		mult *= data.aim_fine_spread_mult
	return (data.base_spread_deg * mult + bloom_deg) * _owner_pawtner.spread_multiplier()


## El próximo disparo será un tiro certero (+daño).
func is_precise_shot_ready() -> bool:
	return data.first_shot_bonus > 0.0 \
		and _owner_pawtner.move_state == Pawtner.MoveState.STILL \
		and _since_last_shot >= data.first_shot_recovery_time


## Progreso 0..1 de la recarga en curso (0 si no recarga).
func reload_progress() -> float:
	if not is_reloading or data.reload_time <= 0.0:
		return 0.0
	return clampf(1.0 - _reload_left / data.reload_time, 0.0, 1.0)


## Se puede recargar a mano ahora: falta munición y el dueño puede actuar.
func can_manual_reload() -> bool:
	var o := _owner_pawtner
	return not is_reloading and ammo < data.magazine and o.can_act() and not o.frozen and not o.is_interacting


## Segundos que le quedan a la recarga (para la instantánea de red).
func reload_left() -> float:
	return _reload_left if is_reloading else 0.0


## En un cliente: munición y recarga según el anfitrión.
func set_remote_state(new_ammo: int, reloading: bool, left: float) -> void:
	if reloading and not is_reloading:
		Sfx.at("reload", _owner_pawtner.global_position, -6.0)
		reload_started.emit()
	elif is_reloading and not reloading:
		reload_finished.emit()
	is_reloading = reloading
	_reload_left = left
	if new_ammo != ammo:
		ammo = new_ammo
		ammo_changed.emit(ammo, data.magazine)


func start_reload() -> void:
	if is_reloading or ammo == data.magazine:
		return
	is_reloading = true
	_reload_left = data.reload_time
	Sfx.at("reload", _owner_pawtner.global_position, -6.0)
	reload_started.emit()


func _prof_physics_process(delta: float) -> void:
	# En un cliente, tu arma dispara al momento (solo se ve: el daño lo hace el anfitrión);
	# las de los demás las dispara el anfitrión y llegan por NetMatch.
	if data == null or _owner_pawtner == null or (Net.client and not _owner_pawtner.net_local):
		return
	_since_last_shot += delta
	_cooldown = maxf(_cooldown - delta, 0.0)
	bloom_deg = maxf(bloom_deg - data.bloom_recovery_deg_per_s * delta, 0.0)

	if is_reloading:
		_reload_left -= delta
		if _reload_left <= 0.0:
			is_reloading = false
			ammo = data.magazine
			ammo_changed.emit(ammo, data.magazine)
			reload_finished.emit()
		return

	var o := _owner_pawtner
	if o.wants_reload and can_manual_reload():
		start_reload()
		return
	if not o.can_act() or not o.wants_shoot or o.frozen or o.setup_lock or o.is_interacting or _cooldown > 0.0:
		return
	if ammo <= 0:
		start_reload()
		return
	_fire()


func _fire() -> void:
	var precise := is_precise_shot_ready()
	var half_spread := deg_to_rad(current_half_spread_deg())
	# Sale hacia el punto de mira (no hacia el frente actual, que gira con suavidad):
	# así el apuntado asistido acierta aunque el Pawtner todavía no haya terminado de girar.
	var forward := _owner_pawtner.aim_direction()
	_owner_pawtner.face_now(forward)
	var origin := _owner_pawtner.global_position + Vector3.UP * MUZZLE_HEIGHT
	var muzzle := origin + forward * MUZZLE_FORWARD

	var damage := data.damage * (1.0 + data.first_shot_bonus if precise else 1.0)
	# Sin fuego amigo: los proyectiles atraviesan a los aliados.
	var exclude: Array = [_owner_pawtner.get_rid()]
	if Perception.current:
		exclude = Perception.current.team_rids(_owner_pawtner.team)
	var velocities := PackedVector3Array()
	for i in data.pellets:
		# Suma de dos uniformes: los disparos se concentran en el centro del cono.
		var angle := (randf() + randf() - 1.0) * half_spread
		var dir := forward.rotated(Vector3.UP, angle)
		var p := Projectile.new()
		# Nace en el centro (nunca dentro de un muro); el alcance suma ese tramo extra.
		p.setup(_owner_pawtner, origin, dir * data.projectile_speed, damage, data.max_range + MUZZLE_FORWARD,
			data.projectile_color, data.projectile_radius, exclude)
		p.falloff_start = data.falloff_start
		p.falloff_min = data.falloff_min
		p.visual_only = Net.client
		get_tree().current_scene.add_child(p)
		velocities.append(dir * data.projectile_speed)
	if Net.is_host and NetMatch.current:
		NetMatch.current.on_local_shot(_owner_pawtner, origin, velocities, data)

	ammo -= 1
	_cooldown = data.fire_interval
	_since_last_shot = 0.0
	bloom_deg = minf(bloom_deg + data.bloom_per_shot_deg, data.max_bloom_deg)
	ammo_changed.emit(ammo, data.magazine)
	fired.emit()
	Sfx.at(data.sound, muzzle, -2.0)
	if Perception.current:
		Perception.current.emit_noise(_owner_pawtner, _owner_pawtner.global_position, data.noise_radius)
	if ammo <= 0:
		start_reload()

## Medido por Prof (perfilador de la prueba automática).
func _physics_process(delta: float) -> void:
	Prof.begin(&"weapons")
	_prof_physics_process(delta)
	Prof.end(&"weapons")
