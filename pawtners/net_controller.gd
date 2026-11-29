class_name NetController
extends Node
## En el anfitrión: escribe la intención del Pawtner de un jugador remoto con lo último que
## mandó su teléfono (ver NetMatch). Es el equivalente en red de PlayerController.

## Última intención aplicada (el cliente la usa para corregir su predicción).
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


func _ready() -> void:
	process_physics_priority = -1  # antes que el Pawtner, como PlayerController
	_pawtner = get_parent() as Pawtner
	_aim = _pawtner.aim_point


## [secuencia, mover, caminar, apuntado fino, disparar, recargar, interactuar, punto de mira]
func apply(data: Array) -> void:
	if data.size() < 8 or int(data[0]) <= seq:
		return
	seq = data[0]
	_move = (data[1] as Vector2).limit_length(1.0)
	_walk = data[2]
	_aim_fine = data[3]
	_shoot = data[4]
	_reload = data[5]
	_interact = data[6]
	_aim = data[7]


func _physics_process(_delta: float) -> void:
	var p := _pawtner
	p.move_input = _move
	p.wants_walk = _walk
	p.wants_aim_fine = _aim_fine
	p.wants_shoot = _shoot or pending_shot
	pending_shot = false
	p.wants_reload = _reload
	p.wants_interact = _interact
	p.aim_point = _aim
