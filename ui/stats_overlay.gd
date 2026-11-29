class_name StatsOverlay
extends CanvasLayer
## Contador de rendimiento (Ajustes → «Mostrar FPS y ping»): FPS, tiempo de cuadro,
## llamadas de dibujo y ping. Arriba a la izquierda, junto al botón de pausa, encima de todo.
## El ping lo pone Net (ida y vuelta con el anfitrión); sin conexión muestra «sin conexión».

const UPDATE_INTERVAL := 0.25
const COLOR_GOOD := Color(0.6, 1.0, 0.65)
const COLOR_OK := Color(1.0, 0.9, 0.45)
const COLOR_BAD := Color(1.0, 0.5, 0.5)

## Ping al servidor en milisegundos; -1 = partida sin conexión (contra bots).
static var ping_ms := -1

var _label: Label
var _timer := 0.0


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.15))
	_label.add_theme_constant_override("outline_size", 5)
	_label.offset_left = 108.0
	_label.offset_top = 8.0
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_refresh()


func _process(delta: float) -> void:
	Settings.ensure_loaded()
	visible = Settings.show_stats
	if not visible:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_INTERVAL
		_refresh()


func _refresh() -> void:
	var fps := Engine.get_frames_per_second()
	var frame_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var ping := "sin conexión" if ping_ms < 0 else "%d ms" % ping_ms
	_label.text = "%d FPS   ·   %.1f ms   ·   %d dibujos   ·   ping %s" % [fps, frame_ms, draws, ping]
	_label.add_theme_color_override("font_color", COLOR_GOOD if fps >= 55 else (COLOR_OK if fps >= 30 else COLOR_BAD))
