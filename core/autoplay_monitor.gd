class_name AutoplayMonitor
extends Node
## Prueba automática (GameMode.autoplay_matches): mide FPS, tirones y carga mientras los
## 4 Pawtners juegan solos. Escribe con el prefijo «AUTOPLAY» en el log (en Android:
## `adb logcat -s godot`) y también en user://autoplay_log.txt, que sobrevive aunque adb se
## desconecte durante una prueba larga. Cuenta los errores del motor y vigila nodos y objetos
## vivos (fugas). Al terminar las partidas pedidas, resume y cierra el juego.

const SAMPLE_INTERVAL := 1.0
const REPORT_INTERVAL := 10.0
## Los primeros segundos (carga de la escena y shaders) no cuentan para las cifras de FPS.
const WARMUP := 5.0
## Un cuadro más largo que esto es un tirón (por debajo de 30 FPS).
const HITCH_MS := 33.3
const LOG_PATH := "user://autoplay_log.txt"
## Tirones que se detallan en el log por partida (para no llenarlo).
const HITCH_DETAILS_PER_MATCH := 25

var _samples := PackedFloat32Array()  # FPS, uno por segundo, de toda la prueba
var _match_samples := PackedFloat32Array()
var _sample_timer := 0.0
var _report_timer := 0.0
var _elapsed := 0.0
var _matches_done := 0
var _rounds := 0
var _connected: MatchManager
## Tirones: del período (se reinicia en cada reporte), de la partida y de toda la prueba.
var _hitches := 0
var _worst_ms := 0.0
var _match_hitches := 0
var _total_hitches := 0
var _total_worst_ms := 0.0
var _errors := ErrorCounter.new()
var _hitch_details := 0

static var _file: FileAccess


## Cuenta los errores y avisos del motor (y guarda una muestra) durante la prueba.
class ErrorCounter extends Logger:
	var errors := 0
	var warnings := 0
	var samples := PackedStringArray()
	var _mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_mutex.lock()
		if error_type == ERROR_TYPE_WARNING:
			warnings += 1
		else:
			errors += 1
		var text := "%s (%s:%d %s) %s" % [code, file.get_file(), line, function, rationale]
		if samples.size() < 30 and not samples.has(text):
			samples.append(text)
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# El último en procesarse: así el rastreador ve todo lo que pasó en el cuadro.
	process_priority = 1000
	Prof.enabled = true
	_file = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	OS.add_logger(_errors)
	_log("inicio · %d partidas · %s · %s · %s · pantalla %s a %d Hz · física %d Hz" % [
		GameMode.autoplay_matches, OS.get_name(), OS.get_model_name(),
		RenderingServer.get_video_adapter_name(), DisplayServer.screen_get_size(),
		roundi(DisplayServer.screen_get_refresh_rate()), Engine.physics_ticks_per_second])


func _exit_tree() -> void:
	OS.remove_logger(_errors)


func _process(delta: float) -> void:
	var m := MatchManager.current
	if m and _connected != m:
		_connected = m
		m.round_ended.connect(func(_w: int, _r: String) -> void: _rounds += 1)
		m.match_finished.connect(_on_match_finished)
	_elapsed += delta
	var frame_prof := Prof.take_frame()
	if _elapsed >= WARMUP:
		var ms := delta * 1000.0
		if ms > HITCH_MS and _hitch_details < HITCH_DETAILS_PER_MATCH:
			_hitch_details += 1
			_log_hitch(ms, frame_prof, m)
		_worst_ms = maxf(_worst_ms, ms)
		_total_worst_ms = maxf(_total_worst_ms, ms)
		if ms > HITCH_MS:
			_hitches += 1
			_match_hitches += 1
			_total_hitches += 1
	_sample_timer += delta
	if _sample_timer >= SAMPLE_INTERVAL:
		_sample_timer -= SAMPLE_INTERVAL
		if _elapsed >= WARMUP:
			var fps := Engine.get_frames_per_second()
			_samples.append(fps)
			_match_samples.append(fps)
	_report_timer += delta
	if _report_timer >= REPORT_INTERVAL:
		_report_timer -= REPORT_INTERVAL
		_log("t=%ds · fps=%d · tirones=%d · peor cuadro=%.0f ms · draw calls=%d · primitivas=%dk · física=%.1f ms · memoria=%d MB · nodos=%d · objetos=%d · huérfanos=%d · errores=%d · ronda %d" % [
			roundi(_elapsed), Engine.get_frames_per_second(), _hitches, _worst_ms,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			roundi(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			roundi(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
			_errors.errors, m.round_number if m else 0])
		_log("cpu por sistema (ms por segundo de juego): " + _prof_text(Prof.take()))
		_hitches = 0
		_worst_ms = 0.0


func _on_match_finished(winner: int) -> void:
	_matches_done += 1
	var m := MatchManager.current
	_log("partida %d/%d terminada · ganó el equipo %d · marcador %s · tirones %d · %s · memoria %d MB · nodos %d · errores %d" % [
		_matches_done, GameMode.autoplay_matches, winner, m.score if m else [], _match_hitches,
		_fps_summary(_match_samples), roundi(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), _errors.errors])
	_match_samples = PackedFloat32Array()
	_match_hitches = 0
	_hitch_details = 0
	if _matches_done >= GameMode.autoplay_matches:
		_log("FIN · %d partidas · %d rondas · %d s · %s · tirones %d · peor cuadro %.0f ms · errores %d · avisos %d" % [
			_matches_done, _rounds, roundi(_elapsed), _fps_summary(_samples), _total_hitches,
			_total_worst_ms, _errors.errors, _errors.warnings])
		for s in _errors.samples:
			_log("error: " + s)
		GameMode.autoplay_matches = 0
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()


## Un tirón: cuánto duró y qué secciones medidas pesaron en ese cuadro. Si lo medido es poco
## comparado con la duración, el tiempo se fue en el motor (render, compilación, física).
func _log_hitch(ms: float, frame_prof: Dictionary, m: MatchManager) -> void:
	var keys := frame_prof.keys()
	keys.sort_custom(func(a: StringName, b: StringName) -> bool: return frame_prof[a] > frame_prof[b])
	var parts := PackedStringArray()
	var measured := 0.0
	for k in keys:
		measured += frame_prof[k] / 1000.0
		if parts.size() < 4:
			parts.append("%s %.1f" % [k, frame_prof[k] / 1000.0])
	_log("tirón %.0f ms en t=%.1fs (fase %s, ronda %d): medido %.1f ms [%s]" % [ms, _elapsed,
		MatchManager.Phase.keys()[m.phase] if m else "-", m.round_number if m else 0, measured, ", ".join(parts)])


## Reparto del perfilador, de mayor a menor: «bots 42.1 (2400)» = 42,1 ms de CPU por
## segundo de juego en 2400 llamadas durante el período.
static func _prof_text(data: Dictionary) -> String:
	var keys := data.keys()
	keys.sort_custom(func(a: StringName, b: StringName) -> bool: return data[a]["ms"] > data[b]["ms"])
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s %.1f (%d)" % [k, data[k]["ms"] / REPORT_INTERVAL, data[k]["n"]])
	return " · ".join(parts)


## FPS medio, mínimo y el 5 % más bajo.
static func _fps_summary(samples: PackedFloat32Array) -> String:
	if samples.is_empty():
		return "sin muestras"
	var sorted := samples.duplicate()
	sorted.sort()
	var total := 0.0
	for s in sorted:
		total += s
	var p5 := sorted[floori((sorted.size() - 1) * 0.05)]
	return "fps medio %.1f · mínimo %d · 5 %% más bajo %d · %d muestras" % [
		total / sorted.size(), roundi(sorted[0]), roundi(p5), sorted.size()]


static func _log(text: String) -> void:
	print("AUTOPLAY ", text)
	if _file:
		_file.store_line("%s %s" % [Time.get_time_string_from_system(), text])
		_file.flush()
