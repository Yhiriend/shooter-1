class_name MainMenu
extends Node
## Menú principal: Partida (2v2 contra bots), Probar Pawtner (modo de práctica con
## rivales quietos para probar habilidades y mecánicas) y Ajustes (dificultad, FPS y ping,
## volúmenes). De fondo, los 4 Pawtners girando sobre un escenario.

const ACCENT := Color(0.78, 0.55, 1.0)
const BACKGROUND := Color(0.16, 0.12, 0.24)
const TEXT_SOFT := Color(0.85, 0.82, 0.92)
## Separación entre Pawtners en la vitrina y velocidad de giro (rad/s).
const SHOWCASE_SPACING := 1.5
const SHOWCASE_SPIN := 0.5
const VERSION := "v0.4 · MVP sin conexión"

var _models: Array[Node3D] = []
var _ui_root: Control
var _difficulty_label: Label


func _ready() -> void:
	# Sin pantalla (pruebas automáticas) se salta el menú y empieza una partida normal.
	# Prueba automática (parámetro «autoplay»): también se salta el menú.
	if DisplayServer.get_name() == "headless" or GameMode.parse_autoplay_args():
		GameMode.start_match.call_deferred(get_tree(), false)
		return
	Settings.ensure_loaded()
	_build_showcase()
	_build_ui()
	var stats := StatsOverlay.new()
	stats.name = "StatsOverlay"
	add_child(stats)


func _process(delta: float) -> void:
	for m in _models:
		m.rotate_y(SHOWCASE_SPIN * delta)


func _notification(what: int) -> void:
	# Botón «atrás» de Android en el menú: salir del juego.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Con los Ajustes abiertos, «atrás» los cierra; si no, sale del juego.
		var panel := _ui_root.get_node_or_null("SettingsPanel") as SettingsPanel if _ui_root else null
		if panel:
			panel.close()
		else:
			get_tree().quit()


func _build_showcase() -> void:
	var world := Node3D.new()
	world.name = "Showcase"
	add_child(world)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BACKGROUND
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.8, 0.95)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.light_energy = 1.1
	world.add_child(sun)

	var cam := Camera3D.new()
	cam.fov = 35.0
	cam.position = Vector3(0.0, 2.6, 7.5)
	world.add_child(cam)
	cam.look_at(Vector3(0.0, 0.2, 0.0))

	# Escenario: una tarima redonda de césped bajo los Pawtners.
	var stage := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 3.6
	disc.bottom_radius = 3.8
	disc.height = 0.3
	disc.radial_segments = 48
	stage.mesh = disc
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.4, 0.58, 0.36)
	grass.roughness = 0.9
	stage.material_override = grass
	stage.position = Vector3(0.0, -0.9, 0.0)
	world.add_child(stage)

	var count := Roster.CHARACTERS.size()
	for i in count:
		var c := Roster.CHARACTERS[i]
		if c.model == null:
			continue
		var model := c.model.instantiate() as Node3D
		model.position = Vector3((i - (count - 1) * 0.5) * SHOWCASE_SPACING, -0.75, 0.0)
		# Cada uno empieza mirando un poco distinto.
		model.rotation.y = PI + i * 0.7
		world.add_child(model)
		_models.append(model)
		var anim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim:
			for anim_name in anim.get_animation_list():
				if anim_name.ends_with("Idle"):
					anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
					anim.play(anim_name)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui_root)
	var root := _ui_root

	# Título arriba, con dos patitas a los lados.
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 30.0
	top.add_theme_constant_override("separation", 2)
	root.add_child(top)
	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 18)
	top.add_child(title_row)
	title_row.add_child(_paw_mark())
	title_row.add_child(EndScreen._label("Pawtners", 68, ACCENT))
	title_row.add_child(_paw_mark())
	top.add_child(EndScreen._label("Shooter táctico 2v2", 24, TEXT_SOFT))

	# Botones abajo, debajo de los Pawtners.
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -200.0
	bottom.offset_bottom = -26.0
	bottom.add_theme_constant_override("separation", 10)
	root.add_child(bottom)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	bottom.add_child(row)
	var play := EndScreen._button("Partida", func() -> void: GameMode.start_match(get_tree(), false))
	play.custom_minimum_size = Vector2(340, 96)
	play.add_theme_font_size_override("font_size", 34)
	var practice := EndScreen._button("Probar Pawtner", func() -> void: GameMode.start_match(get_tree(), true))
	practice.custom_minimum_size = Vector2(300, 84)
	practice.add_theme_font_size_override("font_size", 28)
	var settings := EndScreen._button("Ajustes", _open_settings)
	settings.custom_minimum_size = Vector2(200, 84)
	settings.add_theme_font_size_override("font_size", 28)
	for b: Button in [practice, play, settings]:
		row.add_child(b)

	_difficulty_label = EndScreen._label("", 20, ACCENT)
	bottom.add_child(_difficulty_label)
	var hint := EndScreen._label(
		"Partida: tú y un bot contra 2 bots, al mejor de 9 rondas.   ·   "
		+ "Probar Pawtner: rivales quietos, reaparición en 2 s y recursos infinitos.", 17, TEXT_SOFT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_outline_color", BACKGROUND)
	hint.add_theme_constant_override("outline_size", 6)
	bottom.add_child(hint)

	var version := EndScreen._label(VERSION, 15, Color(TEXT_SOFT, 0.6))
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -260.0
	version.offset_top = -28.0
	version.offset_right = -14.0
	version.offset_bottom = -6.0
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(version)
	_refresh_difficulty()


func _open_settings() -> void:
	var panel := SettingsPanel.new()
	panel.name = "SettingsPanel"
	panel.closed.connect(_refresh_difficulty)
	_ui_root.add_child(panel)


func _refresh_difficulty() -> void:
	_difficulty_label.text = "Rivales en dificultad %s" % Settings.DIFFICULTY_NAMES[Settings.difficulty]


## Patita decorativa junto al título.
func _paw_mark() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(56, 56)
	c.draw.connect(func() -> void: AbilityIcons.paw(c, Vector2(28, 30), 24.0, ACCENT))
	return c
