class_name LoadingView
extends Control
## Vista de carga: título, los 4 Pawtners, barra de progreso, qué se está preparando y un
## consejo de juego. La usan la pantalla de carga (menú → partida) y el ensayo de
## precalentamiento de la partida, con la misma apariencia para que el paso no se note.

const BACKGROUND := Color(0.16, 0.12, 0.24)
const ACCENT := Color(0.78, 0.55, 1.0)
const TEXT_SOFT := Color(0.85, 0.82, 0.92)
const BAR_BACK := Color(0.28, 0.22, 0.40)
const BAR_SIZE := Vector2(560, 18)
const PORTRAIT_SIZE := 92.0

const TIPS := [
	"Correr abre tu cono de disparo: frena o camina para acertar.",
	"Caminar no hace ruido: los rivales no ven ondas de tus pasos.",
	"En la etapa de tallo, el polen de la planta revela a quien esté cerca.",
	"Si tu compañero cae, abraza su peluche 3 s para revivirlo (una vez por ronda).",
	"Las coberturas bajas tapan las balas, pero no la vista.",
	"Arrancar la planta entre dos tarda 4 s en vez de 6.",
	"Tocar el botón de disparo apunta solo; arrastrarlo apunta a mano.",
	"Si sobrevives a la ronda, conservas tu arma y tu escudo.",
	"Recoge los tréboles de los pasillos: cargan tu definitiva.",
	"Las nubes de Tofu cortan la vista de jugadores y bots por igual.",
]

var _status: Label
var _tip: Label
var _bar: Control
var _shown := 0.0
var _target := 0.0
var _portraits: Array[Control] = []
var _time := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # tapa toda la pantalla mientras carga
	var back := ColorRect.new()
	back.color = BACKGROUND
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 18)
	add_child(column)

	column.add_child(EndScreen._label("Pawtners", 56, ACCENT))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	column.add_child(row)
	for c in Roster.CHARACTERS:
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE + 12.0)
		row.add_child(holder)
		var img := TextureRect.new()
		img.texture = c.portrait
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
		holder.add_child(img)
		_portraits.append(img)

	var bar_center := CenterContainer.new()
	column.add_child(bar_center)
	_bar = Control.new()
	_bar.custom_minimum_size = BAR_SIZE
	_bar.draw.connect(_draw_bar)
	bar_center.add_child(_bar)

	_status = EndScreen._label("Cargando…", 22, TEXT_SOFT)
	column.add_child(_status)

	_tip = EndScreen._label("Consejo: " + TIPS.pick_random(), 18, Color(TEXT_SOFT, 0.75))
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size = Vector2(760, 0)
	var tip_center := CenterContainer.new()
	tip_center.add_child(_tip)
	column.add_child(tip_center)


## Progreso 0..1 y qué se está haciendo. La barra avanza suave hacia el valor.
func set_progress(ratio: float, status := "") -> void:
	_target = clampf(maxf(ratio, _target), 0.0, 1.0)
	if status != "":
		_status.text = status


func _process(delta: float) -> void:
	_time += delta
	_shown = move_toward(_shown, _target, delta * 1.5)
	_bar.queue_redraw()
	# Los Pawtners saltan uno tras otro, como esperando.
	for i in _portraits.size():
		_portraits[i].position.y = -absf(sin(_time * 3.0 - i * 0.6)) * 10.0 + 10.0


func _draw_bar() -> void:
	var r := Rect2(Vector2.ZERO, BAR_SIZE)
	_bar.draw_rect(r, BAR_BACK, true)
	if _shown > 0.0:
		_bar.draw_rect(Rect2(r.position, Vector2(r.size.x * _shown, r.size.y)), ACCENT, true)
