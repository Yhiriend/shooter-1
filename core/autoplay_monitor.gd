class_name AutoplayMonitor
extends Node
## Prueba automática (GameMode.autoplay_matches): mide FPS y carga de render mientras los
## 4 Pawtners juegan solos, y lo escribe en el log con el prefijo «AUTOPLAY» (en Android se
## lee con `adb logcat -s godot`). Al terminar las partidas pedidas, resume y cierra el juego.

const SAMPLE_INTERVAL := 1.0
const REPORT_INTERVAL := 10.0
## Los primeros segundos (carga de la escena y shaders) no cuentan para las cifras de FPS.
const WARMUP := 5.0

var _samples := PackedFloat32Array()  # FPS, uno por segundo, de toda la prueba
var _match_samples := PackedFloat32Array()
var _sample_timer := 0.0
var _report_timer := 0.0
var _elapsed := 0.0
var _matches_done := 0
var _rounds := 0
var _connected: MatchManager


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Prof.enabled = true
	_log("inicio · %d partidas · %s · %s · %s · pantalla %s a %d Hz · física %d Hz" % [
		GameMode.autoplay_matches, OS.get_name(), OS.get_model_name(),
		RenderingServer.get_video_adapter_name(), DisplayServer.screen_get_size(),
		roundi(DisplayServer.screen_get_refresh_rate()), Engine.physics_ticks_per_second])


func _process(delta: float) -> void:
	var m := MatchManager.current
	if m and _connected != m:
		_connected = m
		m.round_ended.connect(func(_w: int, _r: String) -> void: _rounds += 1)
		m.match_finished.connect(_on_match_finished)
	_elapsed += delta
	_sample_timer += delta
	if _sample_timer >= SAMPLE_INTERVAL:
		_sample_timer -= SAMPLE_INTERVAL
		if _elapsed < WARMUP:
			return
		var fps := Engine.get_frames_per_second()
		_samples.append(fps)
		_match_samples.append(fps)
	_report_timer += delta
	if _report_timer >= REPORT_INTERVAL:
		_report_timer -= REPORT_INTERVAL
		_log("t=%ds · fps=%d · draw calls=%d · primitivas=%dk · cpu proceso=%.1f ms · física=%.1f ms · memoria=%d MB · ronda %d" % [
			roundi(_elapsed), Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			roundi(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			roundi(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
			m.round_number if m else 0])
		_log("cpu por sistema (ms por segundo de juego): " + _prof_text(Prof.take()))


func _on_match_finished(winner: int) -> void:
	_matches_done += 1
	var m := MatchManager.current
	_log("partida %d/%d terminada · ganó el equipo %d · marcador %s · %s" % [
		_matches_done, GameMode.autoplay_matches, winner, m.score if m else [], _fps_summary(_match_samples)])
	_match_samples = PackedFloat32Array()
	if _matches_done >= GameMode.autoplay_matches:
		_log("FIN · %d partidas · %d rondas · %d s · %s" % [
			_matches_done, _rounds, roundi(_elapsed), _fps_summary(_samples)])
		GameMode.autoplay_matches = 0
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()


## Reparto del perfilador, de mayor a menor: «bots 42.1 (2400)» = 42,1 ms de CPU por
## segundo de juego en 2400 llamadas durante el período.
static func _prof_text(data: Dictionary) -> String:
	var keys := data.keys()
	keys.sort_custom(func(a: StringName, b: StringName) -> bool: return data[a]["ms"] > data[b]["ms"])
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s %.1f (%d)" % [k, data[k]["ms"] / REPORT_INTERVAL, data[k]["n"]])
	return " · ".join(parts)


## FPS medio, mínimo y el «1 % / 5 % más bajo» (lo que se nota como tirones).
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
