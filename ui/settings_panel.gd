class_name SettingsPanel
extends Control
## Ajustes del jugador: dificultad de los rivales, calidad gráfica, límite de FPS, contador
## de FPS y ping, y volúmenes de música y efectos. Se abre desde el menú principal y desde la pausa; guarda al cambiar.

signal closed

## Abierto durante una partida: la dificultad se aplicará en la siguiente.
var in_match := false

var _difficulty_buttons: Array[UiKit.KitButton] = []
var _quality_buttons: Array[UiKit.KitButton] = []
var _stats_button: UiKit.KitButton
var _fps_button: UiKit.KitButton


## Estilo de la skill ui-expert: velo, cuadro lila y dos columnas (dificultad y calidad a la
## izquierda; interruptores y volúmenes a la derecha) para que quepa en 1280 × 720.
func _ready() -> void:
	Settings.ensure_loaded()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.shade())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := UiKit.panel_container(36, 24)
	center.add_child(box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	box.add_child(column)
	column.add_child(UiKit.title("Ajustes", 40))

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 40)
	column.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	cols.add_child(right)

	# Dificultad de los bots rivales.
	left.add_child(UiKit.section("Dificultad de los rivales"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	left.add_child(row)
	for i in Settings.DIFFICULTY_NAMES.size():
		var b := UiKit.choice_button(Settings.DIFFICULTY_NAMES[i], _set_difficulty.bind(i), Vector2(150, 62))
		row.add_child(b)
		_difficulty_buttons.append(b)
	left.add_child(UiKit.label("Tu compañero bot juega siempre en Normal.", 17, UiKit.TEXT_SOFT))
	if in_match:
		left.add_child(UiKit.label("El cambio se aplica en la próxima partida.", 17, UiKit.TEXT_SOFT))

	# Calidad gráfica (Auto la mide el dispositivo en la pantalla de carga).
	left.add_child(UiKit.section("Calidad gráfica"))
	var qgrid := GridContainer.new()
	qgrid.columns = 2
	qgrid.add_theme_constant_override("h_separation", 12)
	qgrid.add_theme_constant_override("v_separation", 12)
	left.add_child(qgrid)
	for i in Settings.QUALITY_NAMES.size():
		var b := UiKit.choice_button(Settings.QUALITY_NAMES[i], _set_quality.bind(i), Vector2(231, 58))
		qgrid.add_child(b)
		_quality_buttons.append(b)

	# Límite de FPS y contador de rendimiento.
	right.add_child(UiKit.section("Pantalla"))
	_fps_button = UiKit.choice_button("", _toggle_fps_limit, Vector2(420, 58))
	_stats_button = UiKit.choice_button("", _toggle_stats, Vector2(420, 58))
	right.add_child(_fps_button)
	right.add_child(_stats_button)

	# Volúmenes.
	right.add_child(UiKit.section("Sonido"))
	right.add_child(_slider_row("Música", Settings.music_volume, func(v: float) -> void:
		Settings.music_volume = v
		Settings.apply_audio()))
	right.add_child(_slider_row("Efectos", Settings.sfx_volume, func(v: float) -> void:
		Settings.sfx_volume = v
		Settings.apply_audio()
		Sfx.ui("click", -6.0)))

	var done := CenterContainer.new()
	var done_button := UiKit.secondary_button("Listo", "check", close)
	done_button.chevron = false
	done.add_child(done_button)
	column.add_child(done)
	_refresh()


func _slider_row(label: String, value: float, on_change: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var name_label := UiKit.label(label, 21)
	name_label.custom_minimum_size = Vector2(96, 0)
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.custom_minimum_size = Vector2(240, 44)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	UiKit.style_slider(slider)
	var percent := UiKit.label("%d %%" % roundi(value * 100.0), 19, UiKit.TEXT_SOFT)
	percent.custom_minimum_size = Vector2(66, 0)
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
		_difficulty_buttons[i].set_selected(i == Settings.difficulty)
	for i in _quality_buttons.size():
		_quality_buttons[i].set_selected(i == Settings.quality)
	_quality_buttons[0].set_label("Auto (%s)" % Settings.QUALITY_NAMES[Settings.auto_quality])
	_fps_button.set_label("Máximo 60 FPS:  %s" % ("Sí" if Settings.limit_fps else "No"))
	_fps_button.set_selected(Settings.limit_fps)
	_stats_button.set_label("Mostrar FPS y ping:  %s" % ("Sí" if Settings.show_stats else "No"))
	_stats_button.set_selected(Settings.show_stats)


func close() -> void:
	Settings.save()
	closed.emit()
	queue_free()
