class_name Settings
extends RefCounted
## Ajustes del jugador, guardados en el dispositivo (user://settings.cfg): dificultad de los
## bots rivales, contador de rendimiento y volúmenes. Variables estáticas: sobreviven al
## cambio de escena sin autoload. Se cargan solos la primera vez que se leen.

const PATH := "user://settings.cfg"

enum Difficulty { EASY, NORMAL, HARD }
const DIFFICULTY_NAMES := ["Fácil", "Normal", "Difícil"]

## Parámetros de los bots por dificultad (ver BotController y BotAbilities).
## reaction: segundos hasta disparar; aim_error: grados de error inicial; settle: segundos
## hasta afinar; burst/pause: ráfagas; ability_cooldown: segundos entre habilidades.
const BOT_PRESETS := {
	Difficulty.EASY: {"reaction": 0.75, "aim_error": 13.0, "settle": 1.3, "burst": 0.35, "pause": 0.55,
		"ability_cooldown": 11.0},
	Difficulty.NORMAL: {"reaction": 0.4, "aim_error": 7.0, "settle": 0.8, "burst": 0.45, "pause": 0.3,
		"ability_cooldown": 6.0},
	Difficulty.HARD: {"reaction": 0.22, "aim_error": 4.0, "settle": 0.5, "burst": 0.55, "pause": 0.2,
		"ability_cooldown": 4.0},
}

## Calidad gráfica. AUTO mide el dispositivo en la pantalla de carga (con todos los efectos
## en pantalla, el peor caso) y elige el nivel; los demás lo fijan a mano.
enum Quality { AUTO, HIGH, MEDIUM, LOW }
const QUALITY_NAMES := ["Auto", "Alta", "Media", "Baja"]
## scale_3d: resolución del 3D (la interfaz siempre nítida); shadows y shadow_distance: sombra
## del sol (una sola pasada, hasta esa distancia de la cámara).
const QUALITY_PRESETS := {
	Quality.HIGH: {"scale_3d": 1.0, "shadows": true, "shadow_distance": 32.0},
	Quality.MEDIUM: {"scale_3d": 0.85, "shadows": true, "shadow_distance": 20.0},
	Quality.LOW: {"scale_3d": 0.7, "shadows": false, "shadow_distance": 0.0},
}
## Modo Auto: tiempo de cuadro (mediana, en ms) a partir del cual se baja de nivel.
## Alta hasta ~55 FPS en el peor caso; Media hasta ~36 FPS; por debajo, Baja.
const AUTO_HIGH_MAX_MS := 18.0
const AUTO_MEDIUM_MAX_MS := 28.0

const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"

static var difficulty := Difficulty.NORMAL
## Contador de FPS, tiempo de cuadro y ping en pantalla.
static var show_stats := false
## Volúmenes 0..1.
static var music_volume := 0.8
static var sfx_volume := 1.0
static var quality := Quality.AUTO
## Limita el juego a 60 FPS: la física ya va a 60 Hz y la interpolación da la fluidez; dibujar
## más cuadros no mejora el juego pero calienta el teléfono, gasta batería y acaba bajando la
## CPU por temperatura. Activado por defecto en el móvil.
static var limit_fps := OS.has_feature("mobile")
const FPS_LIMIT := 60
## Lo que eligió el modo Auto en la última medición (se guarda y se vuelve a medir en cada carga).
static var auto_quality := Quality.HIGH

## Nombre que ven los demás sobre tu Pawtner (vacío = el nombre del personaje).
static var player_name := ""
const PLAYER_NAME_MAX := 14
static var _loaded := false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		difficulty = clampi(cfg.get_value("game", "difficulty", difficulty), 0, 2) as Difficulty
		show_stats = cfg.get_value("game", "show_stats", show_stats)
		music_volume = clampf(cfg.get_value("audio", "music", music_volume), 0.0, 1.0)
		sfx_volume = clampf(cfg.get_value("audio", "sfx", sfx_volume), 0.0, 1.0)
		quality = clampi(cfg.get_value("video", "quality", quality), 0, 3) as Quality
		auto_quality = clampi(cfg.get_value("video", "auto_quality", auto_quality), 1, 3) as Quality
		limit_fps = cfg.get_value("video", "limit_fps", limit_fps)
		player_name = str(cfg.get_value("game", "player_name", "")).strip_edges().substr(0, PLAYER_NAME_MAX)
	apply_audio()
	apply_fps_limit()


## Solo en pantallas de más de 60 Hz: en una de 60 Hz la sincronía vertical ya limita, y el
## limitador encima hace que algún cuadro se salte un refresco (tirones de 34 ms).
static func apply_fps_limit() -> void:
	var fast_screen := DisplayServer.screen_get_refresh_rate() > FPS_LIMIT + 1.0
	Engine.max_fps = FPS_LIMIT if limit_fps and fast_screen else 0


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "difficulty", difficulty)
	cfg.set_value("game", "show_stats", show_stats)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "auto_quality", auto_quality)
	cfg.set_value("video", "limit_fps", limit_fps)
	cfg.set_value("game", "player_name", player_name)
	cfg.save(PATH)


## Nivel que se usa de verdad (el elegido, o el que midió el modo Auto).
static func effective_quality() -> Quality:
	ensure_loaded()
	return auto_quality if quality == Quality.AUTO else quality


## Modo Auto: elige el nivel según la mediana del tiempo de cuadro medida en la carga.
static func choose_auto_quality(frame_ms: float) -> Quality:
	if frame_ms <= AUTO_HIGH_MAX_MS:
		auto_quality = Quality.HIGH
	elif frame_ms <= AUTO_MEDIUM_MAX_MS:
		auto_quality = Quality.MEDIUM
	else:
		auto_quality = Quality.LOW
	save()
	return auto_quality


## Aplica la calidad efectiva a la vista 3D y a la luz del sol de la partida.
static func apply_quality(viewport: Viewport, sun: DirectionalLight3D) -> void:
	var preset: Dictionary = QUALITY_PRESETS[effective_quality()]
	viewport.scaling_3d_scale = preset["scale_3d"]
	if sun:
		sun.shadow_enabled = preset["shadows"]
		sun.directional_shadow_max_distance = maxf(preset["shadow_distance"], 1.0)


static func bot_preset() -> Dictionary:
	ensure_loaded()
	return BOT_PRESETS[difficulty]


## Crea los buses de música y efectos (si faltan) y les aplica el volumen.
static func apply_audio() -> void:
	for bus_name in [MUSIC_BUS, SFX_BUS]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	_set_bus_volume(MUSIC_BUS, music_volume)
	_set_bus_volume(SFX_BUS, sfx_volume)


static func _set_bus_volume(bus_name: String, volume: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(idx, volume <= 0.001)


## Nombre que se muestra sobre un Pawtner: el del jugador si lo escribió; si no, el del personaje.
static func label_for(player: String, character: CharacterData, is_you := false) -> String:
	var n := player.strip_edges()
	if n != "":
		return n
	return "%s (tú)" % character.display_name if is_you else character.display_name
