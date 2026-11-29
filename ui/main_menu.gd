class_name MainMenu
extends Node
## Menú principal (estilo de la skill ui-expert): logo con patita, «Shooter táctico 2v2»,
## botón principal «Multijugador», secundarios «Partida vs IA», «Probar Pawtner» y «Ajustes», banda con la
## dificultad, y en las esquinas ajustes e información. Sin Pawtners en 3D: con más
## personajes no cabrían, y así el menú abre al instante.

const VERSION := "v0.6 · multijugador local"
## Ancho del botón principal, la fila de botones y la banda.
const ROW_WIDTH := 840.0

var _ui_root: Control
var _difficulty_label: Label


func _ready() -> void:
	# Sin pantalla (pruebas automáticas) o en la prueba automática se salta el menú.
	if DisplayServer.get_name() == "headless" or GameMode.parse_autoplay_args():
		GameMode.start_match.call_deferred(get_tree(), false)
		return
	Settings.ensure_loaded()
	_build_ui()
	var stats := StatsOverlay.new()
	stats.name = "StatsOverlay"
	add_child(stats)
	# Tras una partida en línea se vuelve a la sala; si se cortó la conexión, se avisa.
	if GameMode.lobby_on_menu or Net.last_notice != "":
		GameMode.lobby_on_menu = false
		_open_lobby()


func _notification(what: int) -> void:
	# «Atrás» de Android: cierra el panel abierto; si no hay ninguno, sale del juego.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		for panel_name in ["SettingsPanel", "InfoPanel", "LobbyPanel"]:
			var panel := _ui_root.get_node_or_null(panel_name) if _ui_root else null
			if panel:
				panel.call("close")
				return
		get_tree().quit()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui_root)
	var root := _ui_root

	var background := MenuBackground.new()
	root.add_child(background)

	# Columna central: logo, subtítulo y botones.
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_bottom = -100.0
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(column)

	column.add_child(_centered(MenuLogo.new()))
	column.add_child(_centered(UiKit.pill("Shooter táctico 2v2", "crosshair", 24)))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	column.add_child(gap)
	# Jerarquía: multijugador (principal), partida contra la IA, probar Pawtner y ajustes.
	var primary := UiKit.primary_button("Multijugador", "wifi", _open_lobby)
	primary.custom_minimum_size = Vector2(ROW_WIDTH, 104)
	column.add_child(_centered(primary))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	var buttons: Array[UiKit.KitButton] = [
		UiKit.secondary_button("Partida vs IA", "people", func() -> void: GameMode.start_match(get_tree(), false)),
		UiKit.secondary_button("Probar Pawtner", "pistols", func() -> void: GameMode.start_match(get_tree(), true)),
		UiKit.secondary_button("Ajustes", "sliders", _open_settings)]
	# Ajustes, el último en importancia, es el más angosto.
	var widths := [298.0, 318.0, ROW_WIDTH - 32.0 - 298.0 - 318.0]
	for i in buttons.size():
		var b := buttons[i]
		b.custom_minimum_size = Vector2(widths[i], 84)
		b.font_size = 24
		b.chevron = false
		row.add_child(b)
	column.add_child(row)

	# Banda inferior: trofeo, dificultad de los rivales y modo 2v2.
	var banner := PanelContainer.new()
	var style := UiKit.box(UiKit.PILL, 40, UiKit.SECONDARY_BORDER, 2, 0, 8)
	style.content_margin_left = 22
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	banner.add_theme_stylebox_override("panel", style)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	banner.custom_minimum_size = Vector2(ROW_WIDTH, 0)
	banner.offset_left = -ROW_WIDTH * 0.5
	banner.offset_right = ROW_WIDTH * 0.5
	banner.offset_top = -98.0
	banner.offset_bottom = -26.0
	root.add_child(banner)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 14)
	banner.add_child(brow)
	brow.add_child(UiKit.icon_rect("trophy", Vector2(46, 46)))
	var divider := ColorRect.new()
	divider.color = Color(1, 1, 1, 0.25)
	divider.custom_minimum_size = Vector2(2, 34)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brow.add_child(divider)
	var phrase := HBoxContainer.new()  # sin separación: es una sola frase con la dificultad resaltada
	phrase.add_theme_constant_override("separation", 0)
	phrase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brow.add_child(phrase)
	phrase.add_child(UiKit.label("¡Rivales en dificultad ", 22, UiKit.TEXT_SOFT))
	_difficulty_label = UiKit.label("", 22, UiKit.ACCENT)
	phrase.add_child(_difficulty_label)
	phrase.add_child(UiKit.label("!", 22, UiKit.TEXT_SOFT))
	var chip := UiKit.pill("2v2", "people", 22)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brow.add_child(chip)

	# Esquinas: ajustes (izquierda) e información (derecha).
	var gear := UiKit.icon_button("gear", _open_settings)
	gear.position = Vector2(22, 22)
	root.add_child(gear)
	var info := UiKit.icon_button("info", _open_info)
	info.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	info.offset_left = -94.0
	info.offset_right = -22.0
	info.offset_top = 22.0
	info.offset_bottom = 94.0
	root.add_child(info)
	# Compartir con un amigo: abre WhatsApp con el APK listo para enviar (ver ShareApk).
	var share := UiKit.secondary_button("Compartir", "share", _share)
	share.font_size = 22
	share.chevron = false
	share.custom_minimum_size = Vector2(208, 72)
	share.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	share.offset_left = -316.0
	share.offset_right = -108.0
	share.offset_top = 22.0
	share.offset_bottom = 94.0
	root.add_child(share)

	var version := UiKit.label(VERSION, 15, Color(UiKit.TEXT_SOFT, 0.55))
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -240.0
	version.offset_top = -24.0
	version.offset_right = -14.0
	version.offset_bottom = -4.0
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(version)
	_refresh_difficulty()


func _centered(c: Control) -> CenterContainer:
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(c)
	return cc


func _open_settings() -> void:
	var panel := SettingsPanel.new()
	panel.name = "SettingsPanel"
	panel.closed.connect(_refresh_difficulty)
	_ui_root.add_child(panel)


func _open_lobby() -> void:
	if _ui_root.get_node_or_null("LobbyPanel"):
		return
	var panel := LobbyPanel.new()
	panel.name = "LobbyPanel"
	panel.initial_notice = Net.last_notice
	Net.last_notice = ""
	_ui_root.add_child(panel)


func _share() -> void:
	var error := ShareApk.share()
	if error != "":
		_toast(error)


## Aviso breve abajo, que se desvanece solo.
func _toast(text: String) -> void:
	var pill := UiKit.pill(text, "info", 22)
	pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pill.offset_top = -170.0
	pill.offset_bottom = -110.0
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(pill)
	var tween := pill.create_tween()
	tween.tween_interval(2.5)
	tween.tween_property(pill, "modulate:a", 0.0, 0.4)
	tween.tween_callback(pill.queue_free)


func _open_info() -> void:
	var panel := InfoPanel.new()
	panel.name = "InfoPanel"
	_ui_root.add_child(panel)


func _refresh_difficulty() -> void:
	_difficulty_label.text = Settings.DIFFICULTY_NAMES[Settings.difficulty]


## Fondo del menú: degradado lila, siluetas suaves del huerto (muros, cajas, estandarte con
## patita), una patita grande en el suelo y destellos que flotan despacio.
class MenuBackground extends Control:
	var _time := 0.0
	var _sparkles: Array[Vector3] = []  # x, y (0..1) y fase

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in 14:
			_sparkles.append(Vector3(rng.randf(), rng.randf_range(0.05, 0.75), rng.randf() * TAU))

	var _since_draw := 0.0
	var _boxes := {}  # color → StyleBoxFlat (se crean una sola vez)

	func _process(delta: float) -> void:
		_time += delta
		_since_draw += delta
		if _since_draw >= 1.0 / 30.0:  # los destellos van lentos: 30 Hz sobran
			_since_draw = 0.0
			queue_redraw()

	func _draw() -> void:
		var s := size
		# Degradado vertical (bandas finas).
		var bands := 24
		for i in bands:
			var t := float(i) / bands
			draw_rect(Rect2(0, s.y * t, s.x, s.y / bands + 1.0), UiKit.BG_TOP.lerp(UiKit.BG, t))
		var far := Color(0.3, 0.21, 0.5, 0.55)
		var near := Color(0.22, 0.15, 0.38, 0.85)
		# Muros y torres al fondo, a los lados.
		for r: Rect2 in [Rect2(0, 0.30, 0.16, 0.5), Rect2(0.1, 0.22, 0.08, 0.2), Rect2(0.84, 0.28, 0.16, 0.5),
				Rect2(0.86, 0.18, 0.07, 0.2), Rect2(0.3, 0.42, 0.12, 0.12), Rect2(0.58, 0.4, 0.1, 0.14)]:
			_rounded(Rect2(r.position * s, r.size * s), far, 10)
		# Cajas cerca, a los lados (con su cruz).
		for r: Rect2 in [Rect2(0.0, 0.52, 0.09, 0.16), Rect2(0.02, 0.66, 0.11, 0.2), Rect2(0.9, 0.5, 0.1, 0.17),
				Rect2(0.87, 0.66, 0.13, 0.22)]:
			var rect := Rect2(r.position * s, r.size * s)
			_rounded(rect, Color(0.62, 0.42, 0.42, 0.35), 8)
			draw_line(rect.position + Vector2(8, 8), rect.end - Vector2(8, 8), Color(0.3, 0.18, 0.25, 0.35), 4.0)
			draw_line(Vector2(rect.end.x - 8, rect.position.y + 8), Vector2(rect.position.x + 8, rect.end.y - 8), Color(0.3, 0.18, 0.25, 0.35), 4.0)
		# Estandarte con patita a la derecha.
		var flag := Rect2(Vector2(0.86, 0.3) * s, Vector2(0.07, 0.24) * s)
		draw_colored_polygon(PackedVector2Array([flag.position, Vector2(flag.end.x, flag.position.y),
			flag.end, Vector2(flag.get_center().x, flag.end.y - flag.size.y * 0.15), Vector2(flag.position.x, flag.end.y)]), near)
		AbilityIcons.paw(self, flag.get_center() - Vector2(0, flag.size.y * 0.08), flag.size.x * 0.28, Color(0.55, 0.4, 0.85, 0.7))
		# Suelo con una patita grande.
		var floor_c := Vector2(s.x * 0.5, s.y * 0.88)
		_ellipse(floor_c, Vector2(s.x * 0.22, s.y * 0.07), Color(0.34, 0.25, 0.55, 0.5))
		AbilityIcons.paw(self, floor_c + Vector2(0, -6), s.y * 0.05, Color(0.45, 0.34, 0.7, 0.45))
		# Destellos que flotan.
		for sp in _sparkles:
			var p := Vector2(sp.x * s.x, sp.y * s.y + sin(_time * 0.6 + sp.z) * 8.0)
			var a := 0.25 + 0.25 * sin(_time * 1.3 + sp.z)
			UiIcons.draw(self, "sparkle", p, 6.0 + 3.0 * sin(sp.z), Color(0.85, 0.75, 1.0, a))
		# Viñeta suave en los bordes.
		for i in 6:
			var inset := i * 14.0
			draw_rect(Rect2(Vector2(inset, inset), s - Vector2(inset, inset) * 2.0), Color(0.06, 0.03, 0.12, 0.07), false, 16.0)

	func _rounded(r: Rect2, color: Color, radius: float) -> void:
		var sb: StyleBoxFlat = _boxes.get(color)
		if sb == null:
			sb = StyleBoxFlat.new()
			sb.bg_color = color
			sb.set_corner_radius_all(int(radius))
			_boxes[color] = sb
		draw_style_box(sb, r)

	func _ellipse(c: Vector2, radii: Vector2, color: Color) -> void:
		var pts := PackedVector2Array()
		for i in 32:
			var a := i * TAU / 32.0
			pts.append(c + Vector2(cos(a) * radii.x, sin(a) * radii.y))
		draw_colored_polygon(pts, color)


## Logo: «Pawtners» grande en negrita con contorno y sombra, patita con rayitas encima y una
## órbita que lo rodea.
class MenuLogo extends Control:
	const FONT_SIZE := 104

	func _ready() -> void:
		custom_minimum_size = Vector2(620, 224)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var font := UiKit.bold_font()
		var text := "Pawtners"
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		var base := Vector2((size.x - w) * 0.5, size.y - 28.0)
		var center := Vector2(size.x * 0.5, size.y - 62.0)
		# Órbita detrás del texto.
		_orbit(center, Vector2(w * 0.62, 46.0), -0.12, Color(0.72, 0.5, 1.0, 0.55), 5.0)
		# Sombra, contorno y relleno.
		draw_string_outline(font, base + Vector2(0, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 26, Color(0.35, 0.2, 0.6))
		draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 22, UiKit.OUTLINE)
		draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(0.97, 0.94, 1.0))
		# Patita con rayitas encima.
		var paw_c := Vector2(size.x * 0.5, 66.0)  # deja sitio a las rayitas (hasta 66 px arriba)
		draw_circle(paw_c + Vector2(0, 4), 40.0, UiKit.OUTLINE)
		draw_circle(paw_c + Vector2(0, 4), 36.0, UiKit.PRIMARY)
		AbilityIcons.paw(self, paw_c + Vector2(0, 6), 22.0, Color(0.95, 0.88, 1.0))
		for k: float in [-1.0, 1.0]:
			for j in 2:
				var a := -PI * 0.5 + k * (0.75 + j * 0.42)
				var d := Vector2(cos(a), sin(a))
				draw_line(paw_c + d * 50.0, paw_c + d * 66.0, Color(0.8, 0.65, 1.0), 6.0, true)

	func _orbit(c: Vector2, radii: Vector2, tilt: float, color: Color, width: float) -> void:
		var pts := PackedVector2Array()
		for i in 49:
			var a := PI * 0.15 + i * (PI * 1.7 / 48.0)
			pts.append(c + Vector2(cos(a) * radii.x, sin(a) * radii.y).rotated(tilt))
		draw_polyline(pts, color, width, true)
