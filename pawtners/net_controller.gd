class_name NetController
extends Node
## En el anfitrión: escribe la intención del Pawtner de un jugador remoto con lo último que
## mandó su teléfono (ver NetMatch). Es el equivalente en red de PlayerController.
##
## La posición que manda el teléfono llega a ráfagas (Wi‑Fi): se guarda con la hora del
## teléfono y el Pawtner sigue una posición interpolada un poco atrás (100–250 ms, según lo
## irregular que vaya la red), así en el anfitrión se mueve suave en vez de parar y arrancar.

const INTERP_MIN := 0.1
const INTERP_MAX := 0.25
const EXTRAPOLATE_MAX := 0.2

## Última intención aplicada.
var seq := 0
## Tiro de las armas que disparan al soltar: llega por el canal fiable y se aplica un cuadro.
var pending_shot := false

var _pawtner: Pawtner
var _move := Vector2.ZERO
var _walk := false
var _aim_fine := false
var _shoot := false
var _reload := false
var _interact := false
var _aim := Vector3.ZERO
var _epoch := -1

## [hora del teléfono, posición, giro]
var _samples: Array = []
var _offset := 0.0
var _offset_ready := false
var _jitter := 0.0
var _delay := INTERP_MIN
var _last_arrival := -1.0


func _ready() -> void:
	process_physics_priority = -1  # antes que el Pawtner, como PlayerController
	_pawtner = get_parent() as Pawtner
	_aim = _pawtner.aim_point


static func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


## [secuencia, mover, caminar, apuntado fino, disparar, recargar, interactuar, punto de mira,
##  posición, giro, época, hora del teléfono]
func apply(data: Array) -> void:
	if data.size() < 12 or int(data[0]) <= seq:
		return
	seq = data[0]
	_move = (data[1] as Vector2).limit_length(1.0)
	_walk = data[2]
	_aim_fine = data[3]
	_shoot = data[4]
	_reload = data[5]
	_interact = data[6]
	_aim = data[7]
	var epoch := int(data[10])
	if epoch != _epoch:
		_samples.clear()  # el teléfono tomó la posición del anfitrión: lo viejo ya no sirve
	_epoch = epoch
	var now := _now()
	var client_time := float(data[11])
	if _last_arrival >= 0.0:
		_jitter = maxf(_jitter, now - _last_arrival)
	_last_arrival = now
	var measured := now - client_time
	if not _offset_ready or measured < _offset:
		_offset = measured
		_offset_ready = true
	else:
		_offset = lerpf(_offset, measured, 0.02)
	_samples.append([client_time, data[8], data[9]])
	if _samples.size() > 90:
		_samples.pop_front()


func _physics_process(delta: float) -> void:
	var p := _pawtner
	p.move_input = _move
	p.wants_walk = _walk
	p.wants_aim_fine = _aim_fine
	p.wants_shoot = _shoot or pending_shot
	pending_shot = false
	p.wants_reload = _reload
	p.wants_interact = _interact
	p.aim_point = _aim
	# El teléfono del jugador mueve a su Pawtner; aquí se lo sigue con colisiones. Si el
	# anfitrión lo recolocó (nueva época), se ignora la posición vieja hasta que el teléfono
	# se entere.
	p.net_follow = not _samples.is_empty() and _epoch == p.net_epoch
	if not p.net_follow:
		return
	_jitter = maxf(_jitter - 0.02 * delta, 0.0)
	_delay = lerpf(_delay, clampf(_jitter + 0.03, INTERP_MIN, INTERP_MAX), 0.05)
	var t := _now() - _offset - _delay
	while _samples.size() > 2 and float(_samples[1][0]) <= t:
		_samples.pop_front()
	var a: Array = _samples[0]
	if _samples.size() == 1 or t <= float(a[0]):
		p.net_follow_pos = a[1]
		p.net_follow_rot = a[2]
		return
	var b: Array = _samples[1]
	var span := maxf(float(b[0]) - float(a[0]), 0.001)
	if t > float(b[0]):
		# Sin datos nuevos (paquetes atrasados): sigue en la misma dirección un momento.
		var vel := ((b[1] as Vector3) - (a[1] as Vector3)) / span
		p.net_follow_pos = (b[1] as Vector3) + vel * minf(t - float(b[0]), EXTRAPOLATE_MAX)
		p.net_follow_rot = b[2]
		return
	var k := clampf((t - float(a[0])) / span, 0.0, 1.0)
	p.net_follow_pos = (a[1] as Vector3).lerp(b[1], k)
	p.net_follow_rot = lerp_angle(a[2], b[2], k)
