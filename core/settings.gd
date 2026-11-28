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

const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"

static var difficulty := Difficulty.NORMAL
## Contador de FPS, tiempo de cuadro y ping en pantalla.
static var show_stats := false
## Volúmenes 0..1.
static var music_volume := 0.8
static var sfx_volume := 1.0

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
	apply_audio()


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "difficulty", difficulty)
	cfg.set_value("game", "show_stats", show_stats)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.save(PATH)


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
