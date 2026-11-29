class_name NetWaitingView
extends Control
## En línea, mientras los demás cargan o eligen Pawtner: tu Pawtner elegido (retrato y
## nombre) y la lista de jugadores por equipo, con quién ya está listo y con qué Pawtner.

var _title: Label
var _mine_box: VBoxContainer
var _portrait: TextureRect
var _mine_name: Label
var _list: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(MainMenu.MenuBackground.new())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := UiKit.panel_container(40, 28)
	box.custom_minimum_size = Vector2(820, 0)
	center.add_child(box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	box.add_child(column)
	_title = UiKit.title("", 38)
	column.add_child(_title)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 36)
	column.add_child(row)

	# Tu Pawtner: retrato en un círculo lila y tu nombre debajo.
	_mine_box = VBoxContainer.new()
	_mine_box.add_theme_constant_override("separation", 8)
	_mine_box.visible = false
	row.add_child(_mine_box)
	var frame := PanelContainer.new()
	var style := UiKit.box(UiKit.SECONDARY, 90, UiKit.PRIMARY, 5, 0, 10)
	frame.add_theme_stylebox_override("panel", style)
	frame.custom_minimum_size = Vector2(180, 180)
	_mine_box.add_child(frame)
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.custom_minimum_size = Vector2(170, 170)
	frame.add_child(_portrait)
	_mine_name = UiKit.label("", 26, UiKit.TEXT, 6)
	_mine_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mine_box.add_child(_mine_name)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_list)


func set_title(text: String) -> void:
	_title.text = text


func set_mine(c: CharacterData, label: String) -> void:
	_mine_box.visible = true
	_portrait.texture = c.portrait
	_mine_name.text = label


## rows: [{"name", "team", "char" (-1 = aún elige), "you"}]
func set_players(rows: Array) -> void:
	for child in _list.get_children():
		child.queue_free()
	for team in 2:
		var header := UiKit.section("Equipo %s" % ["A", "B"][team], 22)
		_list.add_child(header)
		var any := false
		for r: Dictionary in rows:
			if int(r["team"]) != team:
				continue
			any = true
			_list.add_child(_row(r))
		if not any:
			_list.add_child(UiKit.label("   Bots", 19, Color(UiKit.TEXT_SOFT, 0.6)))


func _row(r: Dictionary) -> Control:
	var ready := int(r["char"]) >= 0
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	line.add_child(UiKit.icon_rect("check" if ready else "people", Vector2(30, 30),
		Color(0.55, 0.9, 0.62) if ready else UiKit.TEXT_SOFT))
	var who := str(r["name"]) + ("  (tú)" if r["you"] else "")
	var label := UiKit.label(who, 22, UiKit.TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	var status := "Listo · %s" % Roster.CHARACTERS[int(r["char"])].display_name if ready else "Eligiendo…"
	line.add_child(UiKit.label(status, 20, UiKit.ACCENT if ready else UiKit.TEXT_SOFT))
	return line
