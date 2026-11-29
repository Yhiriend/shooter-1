class_name LobbyPanel
extends Control
## Multijugador por Wi‑Fi local (ver Net): buscar salas de la red o crear una, y dentro de
## la sala elegir puesto en el equipo A o B. Los puestos vacíos los juega un bot. El
## anfitrión elige la dificultad de los bots y empieza la partida.

signal closed

## Aviso al abrir (por ejemplo, que se cortó la conexión con el anfitrión).
var initial_notice := ""

var _search: Control
var _room: Control
var _rooms_box: VBoxContainer
var _status: Label
var _ip_edit: LineEdit
var _room_title: Label
var _room_info: Label
var _slot_buttons: Array[UiKit.KitButton] = []
var _difficulty_row: HBoxContainer
var _difficulty_buttons: Array[UiKit.KitButton] = []
var _start_button: UiKit.KitButton
var _wait_label: Label
var _connecting := false
var _name_edits: Array[LineEdit] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.shade())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := UiKit.panel_container(36, 24)
	box.custom_minimum_size = Vector2(900, 0)
	center.add_child(box)
	_search = _build_search()
	_room = _build_room()
	var views := VBoxContainer.new()
	box.add_child(views)
	views.add_child(_search)
	views.add_child(_room)

	Net.rooms_changed.connect(_refresh_rooms)
	Net.lobby_changed.connect(_refresh_room)
	Net.joined.connect(_show_room)
	Net.join_failed.connect(_on_join_failed)
	Net.left.connect(_on_left)
	if Net.online:
		_show_room()
	else:
		_show_search(initial_notice)


func _on_join_failed(reason: String) -> void:
	_connecting = false
	_show_search(reason)


func _on_left(reason: String) -> void:
	if reason != "":
		_show_search(reason)


# --- Buscar o crear ---

func _build_search() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.add_child(UiKit.title("Multijugador", 40))
	var sub := UiKit.label("Juega con amigos en la misma red Wi‑Fi. Los puestos libres los juegan bots.", 19, UiKit.TEXT_SOFT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(sub)

	column.add_child(_name_row())

	var create := UiKit.primary_button("Crear sala", "wifi", _create_room)
	var cc := CenterContainer.new()
	cc.add_child(create)
	column.add_child(cc)

	column.add_child(UiKit.section("Salas en tu red"))
	_rooms_box = VBoxContainer.new()
	_rooms_box.add_theme_constant_override("separation", 10)
	column.add_child(_rooms_box)
	_status = UiKit.label("", 18, UiKit.TEXT_SOFT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)

	# Unirse escribiendo la IP (si la red no deja pasar los anuncios de sala).
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	row.add_child(UiKit.label("IP del anfitrión:", 19, UiKit.TEXT_SOFT))
	_ip_edit = _line_edit("192.168.1.20", 260)
	row.add_child(_ip_edit)
	var join := UiKit.choice_button("Unirse", func() -> void: _join(_ip_edit.text.strip_edges()), Vector2(150, 56))
	row.add_child(join)

	var back := UiKit.secondary_button("Volver", "home", close)
	back.chevron = false
	var bc := CenterContainer.new()
	bc.add_child(back)
	column.add_child(bc)
	return column


## Campo «Tu nombre»: lo ven los demás sobre tu Pawtner (vacío = el nombre del personaje).
func _name_row() -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(UiKit.label("Tu nombre:", 19, UiKit.TEXT_SOFT))
	var edit := _line_edit("Opcional", 300)
	Settings.ensure_loaded()
	edit.text = Settings.player_name
	edit.max_length = Settings.PLAYER_NAME_MAX
	edit.text_submitted.connect(func(value: String) -> void:
		Net.set_my_name(value)
		edit.release_focus())
	edit.focus_exited.connect(func() -> void:
		if edit.text.strip_edges() != Settings.player_name:
			Net.set_my_name(edit.text))
	row.add_child(edit)
	_name_edits.append(edit)
	return row


func _line_edit(placeholder: String, width: float) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.custom_minimum_size = Vector2(width, 52)
	edit.add_theme_font_override("font", UiKit.bold_font())
	edit.add_theme_font_size_override("font_size", 22)
	var style := UiKit.box(UiKit.PILL, 16, UiKit.SECONDARY_BORDER, 2)
	style.content_margin_left = 16
	style.content_margin_right = 16
	edit.add_theme_stylebox_override("normal", style)
	edit.add_theme_stylebox_override("focus", style)
	return edit


func _show_search(notice: String) -> void:
	_sync_name_edits()
	_room.visible = false
	_search.visible = true
	Net.start_discovery()
	_refresh_rooms()
	if notice != "":
		_status.visible = true
		_status.text = notice
		_status.add_theme_color_override("font_color", Color(1.0, 0.7, 0.62))


func _refresh_rooms() -> void:
	if not _search.visible:
		return
	for child in _rooms_box.get_children():
		child.queue_free()
	_status.add_theme_color_override("font_color", UiKit.TEXT_SOFT)
	_status.visible = Net.rooms.is_empty()
	if Net.rooms.is_empty():
		_status.text = "Buscando salas… Pide al anfitrión que toque «Crear sala»."
		return
	for ip: String in Net.rooms:
		var info: Dictionary = Net.rooms[ip]
		var full := int(info["players"]) >= Net.MAX_PLAYERS
		var b := UiKit.secondary_button("Sala de %s  ·  %d/%d" % [info["name"], info["players"], Net.MAX_PLAYERS],
			"people", _join.bind(ip))
		b.custom_minimum_size = Vector2(828, 62)
		b.font_size = 24
		b.disabled = full
		_rooms_box.add_child(b)


func _create_room() -> void:
	Net.stop_discovery()
	if Net.host_room() != OK:
		_show_search("No se pudo crear la sala (¿otra app usa el puerto %d?)." % Net.PORT)
		return
	_show_room()


func _join(ip: String) -> void:
	if ip == "" or _connecting:
		return
	if not ip.is_valid_ip_address():
		_show_search("Esa IP no es válida.")
		return
	_connecting = true
	_status.text = "Conectando con %s…" % ip
	if Net.join(ip) != OK:
		_connecting = false
		_show_search("No se pudo conectar.")


# --- Sala ---

func _build_room() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	_room_title = UiKit.title("Sala", 40)
	column.add_child(_room_title)
	_room_info = UiKit.label("", 19, UiKit.TEXT_SOFT)
	_room_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_room_info)
	column.add_child(_name_row())

	var teams := HBoxContainer.new()
	teams.alignment = BoxContainer.ALIGNMENT_CENTER
	teams.add_theme_constant_override("separation", 40)
	column.add_child(teams)
	for team in 2:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 10)
		teams.add_child(col)
		var header := UiKit.section("Equipo %s" % ["A", "B"][team], 24)
		header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(header)
		for k in 2:
			var slot := team * 2 + k
			var b := UiKit.choice_button("", Net.request_slot.bind(slot), Vector2(380, 70))
			b.font_size = 22
			col.add_child(b)
			_slot_buttons.append(b)

	_difficulty_row = HBoxContainer.new()
	_difficulty_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_difficulty_row.add_theme_constant_override("separation", 12)
	column.add_child(_difficulty_row)
	_difficulty_row.add_child(UiKit.label("Bots:", 21, UiKit.TEXT_SOFT))
	for i in Settings.DIFFICULTY_NAMES.size():
		var b := UiKit.choice_button(Settings.DIFFICULTY_NAMES[i], Net.set_difficulty.bind(i), Vector2(150, 56))
		_difficulty_row.add_child(b)
		_difficulty_buttons.append(b)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 16)
	column.add_child(actions)
	var leave := UiKit.secondary_button("Salir", "home", func() -> void:
		Net.leave()
		_show_search(""))
	leave.chevron = false
	actions.add_child(leave)
	_start_button = UiKit.primary_button("Empezar", "pistols", Net.start_match)
	_start_button.custom_minimum_size = Vector2(380, 84)
	actions.add_child(_start_button)
	_wait_label = UiKit.label("Esperando a que el anfitrión empiece…", 21, UiKit.TEXT_SOFT)
	actions.add_child(_wait_label)
	return column


func _sync_name_edits() -> void:
	for edit in _name_edits:
		if not edit.has_focus():
			edit.text = Settings.player_name


func _show_room() -> void:
	_sync_name_edits()
	_connecting = false
	Net.stop_discovery()
	_search.visible = false
	_room.visible = true
	_refresh_room()


func _refresh_room() -> void:
	if not _room.visible:
		return
	var host_name := Net.lobby_name(1) if Net.players.has(1) else ""
	_room_title.text = "Sala de %s" % host_name if host_name != "" else "Sala"
	if Net.is_host:
		var ips := Net.local_ips()
		_room_info.text = "Tu IP: %s  ·  Toca un puesto libre para cambiarte" % (", ".join(ips) if not ips.is_empty() else "sin red")
	else:
		_room_info.text = "Toca un puesto libre para cambiarte de equipo"
	var me := Net.my_id()
	for slot in _slot_buttons.size():
		var owner := Net.slot_owner(slot)
		var b := _slot_buttons[slot]
		if owner == 0:
			b.set_label("Bot  ·  libre")
		else:
			var label := Net.lobby_name(owner)
			if owner == me:
				label += "  (tú)"
			if owner == 1:
				label += "  ★"
			b.set_label(label)
		b.set_selected(owner == me)
		b.disabled = owner != 0 and owner != me
	for i in _difficulty_buttons.size():
		_difficulty_buttons[i].set_selected(i == Net.difficulty)
		_difficulty_buttons[i].disabled = not Net.is_host and i != Net.difficulty
	_start_button.visible = Net.is_host
	_wait_label.visible = not Net.is_host


func close() -> void:
	Net.stop_discovery()
	if not Net.in_match:
		Net.leave()
	closed.emit()
	queue_free()
