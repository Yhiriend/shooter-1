class_name Prof
extends RefCounted
## Perfilador liviano: suma el tiempo de secciones del código por nombre. Solo se activa en
## la prueba automática (AutoplayMonitor lo enciende y escribe el reparto en el log);
## apagado, begin()/end() solo comprueban un bool.

static var enabled := false
static var _acc := {}    # nombre -> microsegundos acumulados
static var _count := {}  # nombre -> veces
static var _open := {}   # nombre -> inicio (us)
static var _frame := {}  # nombre -> microsegundos en el cuadro actual (rastreador de tirones)


static func begin(key: StringName) -> void:
	if enabled:
		_open[key] = Time.get_ticks_usec()


static func end(key: StringName) -> void:
	if not enabled or not _open.has(key):
		return
	var dt: int = Time.get_ticks_usec() - _open[key]
	_acc[key] = _acc.get(key, 0) + dt
	_count[key] = _count.get(key, 0) + 1
	_frame[key] = _frame.get(key, 0) + dt


## Suma un contador sin tiempo (p. ej. caminos A* calculados).
static func count(key: StringName, amount := 1) -> void:
	if enabled:
		_count[key] = _count.get(key, 0) + amount


## Tiempo por sección (us) desde la última llamada; el monitor lo pide en cada cuadro para
## saber qué pesó en un tirón.
static func take_frame() -> Dictionary:
	var out := _frame
	_frame = {}
	return out


## Devuelve el reparto acumulado desde la última llamada y lo reinicia:
## {nombre: {"ms": total en ms, "n": veces}}.
static func take() -> Dictionary:
	var out := {}
	for key in _count:
		out[key] = {"ms": _acc.get(key, 0) / 1000.0, "n": _count[key]}
	_acc.clear()
	_count.clear()
	return out
