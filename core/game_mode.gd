class_name GameMode
extends RefCounted
## Modo elegido en el menú principal y configuración de la sala de pruebas. Se guarda en
## variables estáticas porque sobrevive al cambio de escena (menú → mapa) sin autoload.

const MENU_SCENE := "res://ui/main_menu.tscn"
const MATCH_SCENE := "res://maps/huerto_lunar.tscn"
const LOADING_SCENE := "res://ui/loading_screen.tscn"

## Progreso ya mostrado por la pantalla de carga (el ensayo de la partida sigue desde ahí).
static var loading_progress := 0.0
## El ensayo de precalentamiento ya se hizo en esta sesión (Revancha y Cambiar Pawtner no
## lo repiten: lo compilado sigue listo).
static var warmed_up := false
const SETTINGS_PATH := "user://practice.cfg"

## Sala de pruebas: reaparición a los 2 s, recursos infinitos y bots configurables.
static var practice := false

## Al volver al menú tras una partida en línea, abre la sala directamente (sigue conectada).
static var lobby_on_menu := false
## Prueba de red: en línea, tu Pawtner también lo juega la IA (para probar con dos
## instancias sin tocar nada).
static var net_bot_test := false

## Sala de pruebas: qué pueden hacer los demás Pawtners. Por defecto, blancos quietos.
static var enemies_move := false
static var enemies_attack := false
static var ally_move := false
static var ally_attack := false


## Prueba automática: partidas seguidas en las que tu Pawtner también lo juega la IA, para
## medir FPS y estabilidad en el teléfono sin tocar la pantalla (0 = desactivada).
## Se activa de dos formas (N partidas; por defecto 3):
## - En PC, con el parámetro de inicio: `godot --path . -- autoplay=3`
## - En Android (el lanzador de Godot no pasa parámetros), con un archivo de un solo uso
##   que el juego lee al arrancar y borra (ver docs/compilar.md):
##   adb shell "run-as org.pawtners.shooter1 sh -c 'echo 3 > files/autoplay.txt'"
static var autoplay_matches := 0
const AUTOPLAY_DEFAULT_MATCHES := 3
const AUTOPLAY_TRIGGER := "user://autoplay.txt"


## Lee «autoplay[=N]» de los parámetros de inicio o del archivo de activación.
## true si hay que empezar la prueba.
static func parse_autoplay_args() -> bool:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var a := arg.trim_prefix("--")
		if a == "autoplay":
			autoplay_matches = AUTOPLAY_DEFAULT_MATCHES
		elif a.begins_with("autoplay="):
			autoplay_matches = maxi(a.get_slice("=", 1).to_int(), 1)
	if FileAccess.file_exists(AUTOPLAY_TRIGGER):
		var n := FileAccess.get_file_as_string(AUTOPLAY_TRIGGER).strip_edges().to_int()
		autoplay_matches = n if n > 0 else AUTOPLAY_DEFAULT_MATCHES
		# De un solo uso: la próxima vez que abras el juego vuelve el menú normal.
		DirAccess.remove_absolute(ProjectSettings.globalize_path(AUTOPLAY_TRIGGER))
	return autoplay_matches > 0


## Pasa por la pantalla de carga (carga en hilos + ensayo de precalentamiento en la partida).
static func start_match(tree: SceneTree, is_practice: bool) -> void:
	practice = is_practice
	if is_practice:
		load_practice_settings()
	tree.paused = false
	loading_progress = 0.0
	tree.change_scene_to_file(LOADING_SCENE)


static func go_to_menu(tree: SceneTree) -> void:
	practice = false
	tree.paused = false
	tree.change_scene_to_file(MENU_SCENE)


## Permisos de un bot del equipo `team` en la sala de pruebas (`local_team` = el tuyo).
static func bot_can_move(team: int, local_team: int) -> bool:
	return ally_move if team == local_team else enemies_move


static func bot_can_attack(team: int, local_team: int) -> bool:
	return ally_attack if team == local_team else enemies_attack


## Lee una opción de la sala por nombre (lo usa la pantalla de configuración).
static func get_setting(key: String) -> bool:
	match key:
		"enemies_move": return enemies_move
		"enemies_attack": return enemies_attack
		"ally_move": return ally_move
		"ally_attack": return ally_attack
	return false


static func set_setting(key: String, value: bool) -> void:
	match key:
		"enemies_move": enemies_move = value
		"enemies_attack": enemies_attack = value
		"ally_move": ally_move = value
		"ally_attack": ally_attack = value


static func load_practice_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	enemies_move = cfg.get_value("practice", "enemies_move", enemies_move)
	enemies_attack = cfg.get_value("practice", "enemies_attack", enemies_attack)
	ally_move = cfg.get_value("practice", "ally_move", ally_move)
	ally_attack = cfg.get_value("practice", "ally_attack", ally_attack)


static func save_practice_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("practice", "enemies_move", enemies_move)
	cfg.set_value("practice", "enemies_attack", enemies_attack)
	cfg.set_value("practice", "ally_move", ally_move)
	cfg.set_value("practice", "ally_attack", ally_attack)
	cfg.save(SETTINGS_PATH)
