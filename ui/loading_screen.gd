class_name LoadingScreen
extends Node
## Pantalla de carga entre el menú y la partida: carga la escena del mapa y todo lo que usa
## (modelos, texturas, datos) en hilos en segundo plano, mostrando el progreso, en vez de
## congelar la pantalla. Llena la primera parte de la barra; el resto lo completa el ensayo
## de precalentamiento ya dentro de la partida (MatchManager), con la misma apariencia.

## Parte de la barra que corresponde a cargar la escena.
const SHARE := 0.4

var _view: LoadingView
var _start_ms := 0


func _ready() -> void:
	_start_ms = Time.get_ticks_msec()
	var layer := CanvasLayer.new()
	add_child(layer)
	_view = LoadingView.new()
	layer.add_child(_view)
	_view.set_progress(0.02, "Cargando el Huerto Lunar…")
	var err := ResourceLoader.load_threaded_request(GameMode.MATCH_SCENE, "PackedScene", true)
	if err != OK:
		# Si la carga en hilos no se puede usar, se carga de la forma normal.
		get_tree().change_scene_to_file.call_deferred(GameMode.MATCH_SCENE)


func _process(_delta: float) -> void:
	var progress := []
	var status := ResourceLoader.load_threaded_get_status(GameMode.MATCH_SCENE, progress)
	match status:
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_view.set_progress(SHARE * float(progress[0]) if not progress.is_empty() else 0.0)
		ResourceLoader.THREAD_LOAD_LOADED:
			set_process(false)
			var scene := ResourceLoader.load_threaded_get(GameMode.MATCH_SCENE) as PackedScene
			print("Carga: escena lista en %d ms" % (Time.get_ticks_msec() - _start_ms))
			GameMode.loading_progress = SHARE
			get_tree().change_scene_to_packed(scene)
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			set_process(false)
			get_tree().change_scene_to_file(GameMode.MATCH_SCENE)
