class_name InfoPanel
extends Control
## Información (botón «i» del menú): cómo se juega, créditos y versión. Se cierra con el
## botón, tocando fuera del cuadro o con «Atrás».

signal closed

const HOW_TO := [
	["crosshair", "Joystick izquierdo para moverte; el derecho apunta y dispara."],
	["people", "2 contra 2: los atacantes plantan la Semilla Lunar y los defensores la desactivan."],
	["paw", "Cada Pawtner tiene habilidades C, Q y E y una definitiva X que se carga en la ronda."],
	["trophy", "Gana croquetas y compra armas y escudos en la tienda antes de cada ronda."],
]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.02, 0.09, 0.7)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventScreenTouch and e.pressed or e is InputEventMouseButton and e.pressed:
			close())
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box := PanelContainer.new()
	var style := UiKit.panel()
	style.content_margin_left = 36
	style.content_margin_right = 36
	style.content_margin_top = 26
	style.content_margin_bottom = 26
	box.add_theme_stylebox_override("panel", style)
	box.custom_minimum_size = Vector2(760, 0)
	center.add_child(box)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	box.add_child(column)
	var title := UiKit.label("Cómo se juega", 38, UiKit.TEXT, 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	for item: Array in HOW_TO:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		row.add_child(UiKit.icon_rect(item[0], Vector2(40, 40), UiKit.ACCENT))
		var text := UiKit.label(item[1], 21, UiKit.TEXT_SOFT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		column.add_child(row)

	var credits := UiKit.label("Créditos: modelo base «Generic Male» de J-Toastie. Hecho con Godot.",
		17, Color(UiKit.TEXT_SOFT, 0.7))
	credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(credits)
	var version := UiKit.label(MainMenu.VERSION, 17, Color(UiKit.TEXT_SOFT, 0.55))
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(version)
	var ok := UiKit.secondary_button("Entendido", "", close)
	var cc := CenterContainer.new()
	cc.add_child(ok)
	column.add_child(cc)


func close() -> void:
	closed.emit()
	queue_free()
