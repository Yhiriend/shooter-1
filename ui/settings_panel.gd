class_name SettingsPanel
extends Control
## Ajustes del jugador: dificultad de los rivales, calidad gráfica, límite de FPS, contador
## de FPS y ping, y volúmenes de música y efectos. Se abre desde el menú principal y desde la pausa; guarda al cambiar.

signal closed

const PANEL_COLOR := Color(0.12, 0.09, 0.18, 0.97)
const ACCENT := Color(0.78, 0.55, 1.0)
const ON_COLOR := Color(0.45, 0.8, 0.55)
const OFF_COLOR := Color(0.38, 0.29, 0.54)
const TEXT_DIM := Color(0.75, 0.71, 0.85)

## Abierto durante una partida: la dificultad se aplicará en la siguiente.
var in_match := false

var _difficulty_buttons: Array[Button] = []
var _quality_buttons: Array[Button] = []
var _stats_button: Button
var _fps_button: Button


func _ready() -> void:
	Settings.ensure_loaded()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = PANEL_COLOR
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(column)
	column.add_child(EndScreen._label("Ajustes", 44))

	# Dificultad de los bots rivales.
	column.add_child(EndScreen._label("Dificultad de los rivales", 24, ACCENT))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	for i in Settings.DIFFICULTY_NAMES.size():
		var b := EndScreen._button(Settings.DIFFICULTY_NAMES[i], _set_difficulty.bind(i))
		b.custom_minimum_size = Vector2(190, 62)
		b.add_theme_font_size_override("font_size", 24)
		row.add_child(b)
		_difficulty_buttons.append(b)
	var note := "Tu compañero bot juega siempre en Normal."
	if in_match:
		note += " El cambio se aplica en la próxima partida."
	column.add_child(EndScreen._label(note, 17, TEXT_DIM))

	# Calidad gráfica (Auto la mide el dispositivo en la pantalla de carga).
	column.add_child(EndScreen._label("Calidad gráfica", 24, ACCENT))
	var qrow := HBoxContainer.new()
	qrow.alignment = BoxContainer.ALIGNMENT_CENTER
	qrow.add_theme_constant_override("separation", 12)
	column.add_child(qrow)
	for i in Settings.QUALITY_NAMES.size():
		var b := EndScreen._button(Settings.QUALITY_NAMES[i], _set_quality.bind(i))
		b.custom_minimum_size = Vector2(170 if i > 0 else 210, 56)
		b.add_theme_font_size_override("font_size", 22)
		qrow.add_child(b)
		_quality_buttons.append(b)

	# Límite de FPS y contador de rendimiento, lado a lado.
	var toggles := HBoxContainer.new()
	toggles.alignment = BoxContainer.ALIGNMENT_CENTER
	toggles.add_theme_constant_override("separation", 16)
	column.add_child(toggles)
	_fps_button = EndScreen._button("", _toggle_fps_limit)
	_stats_button = EndScreen._button("", _toggle_stats)
	for b: Button in [_fps_button, _stats_button]:
		b.custom_minimum_size = Vector2(340, 56)
		b.add_theme_font_size_override("font_size", 21)
		toggles.add_child(b)

	# Volúmenes.
	column.add_child(_slider_row("Música", Settings.music_volume, func(v: float) -> void:
		Settings.music_volume = v
		Settings.apply_audio()))
	column.add_child(_slider_row("Efectos", Settings.sfx_volume, func(v: float) -> void:
		Settings.sfx_volume = v
		Settings.apply_audio()
		Sfx.ui("click", -6.0)))

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	column.add_child(gap)
	var done := CenterContainer.new()
	done.add_child(EndScreen._button("Listo", close))
	column.add_child(done)
	_refresh()


func _slider_row(label: String, value: float, on_change: Callable) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	var name_label := EndScreen._label(label, 22)
	name_label.custom_minimum_size = Vector2(120, 0)
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.custom_minimum_size = Vector2(340, 40)
	slider.focus_mode = Control.FOCUS_NONE
	var percent := EndScreen._label("%d %%" % roundi(value * 100.0), 20, TEXT_DIM)
	percent.custom_minimum_size = Vector2(70, 0)
	slider.value_changed.connect(func(v: float) -> void:
		percent.text = "%d %%" % roundi(v * 100.0)
		on_change.call(v))
	slider.drag_ended.connect(func(_changed: bool) -> void: Settings.save())
	row.add_child(slider)
	row.add_child(percent)
	return row


func _set_difficulty(index: int) -> void:
	Settings.difficulty = index as Settings.Difficulty
	Settings.save()
	_refresh()


func _set_quality(index: int) -> void:
	Settings.quality = index as Settings.Quality
	Settings.save()
	if in_match:
		# En plena partida se aplica al momento (la medición de Auto es la última guardada).
		var vp := get_viewport()
		var sun := get_tree().current_scene.get_node_or_null("Sun") as DirectionalLight3D
		Settings.apply_quality(vp, sun)
	_refresh()


func _toggle_fps_limit() -> void:
	Settings.limit_fps = not Settings.limit_fps
	Settings.apply_fps_limit()
	Settings.save()
	_refresh()


func _toggle_stats() -> void:
	Settings.show_stats = not Settings.show_stats
	Settings.save()
	_refresh()


func _refresh() -> void:
	for i in _difficulty_buttons.size():
		_paint(_difficulty_buttons[i], i == Settings.difficulty)
	for i in _quality_buttons.size():
		_paint(_quality_buttons[i], i == Settings.quality)
	_quality_buttons[0].text = "Auto (%s)" % Settings.QUALITY_NAMES[Settings.auto_quality]
	_fps_button.text = "Máximo 60 FPS:  %s" % ("Sí" if Settings.limit_fps else "No")
	_paint(_fps_button, Settings.limit_fps)
	_stats_button.text = "Mostrar FPS y ping:  %s" % ("Sí" if Settings.show_stats else "No")
	_paint(_stats_button, Settings.show_stats)


## Botón encendido (verde) o apagado (lila oscuro).
func _paint(b: Button, on: bool) -> void:
	var style := (b.get_theme_stylebox("normal") as StyleBoxFlat).duplicate() as StyleBoxFlat
	style.bg_color = ON_COLOR.darkened(0.35) if on else OFF_COLOR.darkened(0.2)
	style.border_color = ON_COLOR if on else ACCENT
	for state in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, style)


func close() -> void:
	Settings.save()
	closed.emit()
	queue_free()
