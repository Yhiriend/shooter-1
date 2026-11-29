class_name MatchHud
extends Control
## HUD de la partida: marcador, reloj, rol, avisos de fase, munición y barra de interacción.

const COLOR_TEXT := Color(1, 1, 1)
const COLOR_OUTLINE := Color(0.12, 0.09, 0.18)
const COLOR_WIN := Color(0.55, 1.0, 0.6)
const COLOR_LOSE := Color(1.0, 0.5, 0.5)
const COLOR_SEED := MoonSeed.COLOR
const COLOR_BACK := Color(0.12, 0.09, 0.18, 0.75)

const INTERACT_LABELS := {
	"Sembrar": "Sembrando...",
	"Arrancar": "Arrancando...",
	"Rescatar": "Rescatando...",
}

const COLOR_ALLY := Color(0.55, 0.88, 0.78)
const COLOR_RIVAL := Color(1.0, 0.62, 0.55)
## Cuánto se ve cada línea del registro de bajas, y cuántas a la vez.
const FEED_TIME := 6.0
const FEED_LINES := 4

var _font: Font
const REDRAW_HZ := 30.0
var _redraw_accum := 1.0
## Registro de bajas: {"killer", "victim", "killer_team", "victim_team", "time"}.
var _feed: Array[Dictionary] = []
var _connected: MatchManager

## Borde rojo de la pantalla al recibir un impacto.
const HURT_FLASH_TIME := 0.4
const HURT_FLASH_ALPHA := 0.45
const HURT_BORDER := 90.0
const COLOR_HURT := Color(1.0, 0.2, 0.25)
var _hurt_time := 0.0
var _hurt_strength := 0.0
## Pawtner del jugador cuyo daño se escucha (cambia con la revancha o al cambiar de Pawtner).
var _hurt_source: Pawtner


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = ThemeDB.fallback_font


func _process(delta: float) -> void:
	var m := MatchManager.current
	if m and _connected != m:
		_connected = m
		m.pawtner_killed.connect(_on_killed)
		m.round_started.connect(func(_n: int) -> void: _feed.clear())
	if m and m.player != _hurt_source:
		_bind_hurt(m.player)
	_hurt_time = maxf(_hurt_time - delta, 0.0)
	for e in _feed:
		e["time"] -= delta
	_feed = _feed.filter(func(e: Dictionary) -> bool: return e["time"] > 0.0)
	# Texto y barras: a 30 Hz basta, y en pantallas de 120 Hz ahorra CPU.
	_redraw_accum += delta
	if _redraw_accum >= 1.0 / REDRAW_HZ:
		_redraw_accum = 0.0
		queue_redraw()


func _bind_hurt(p: Pawtner) -> void:
	if _hurt_source and is_instance_valid(_hurt_source) and _hurt_source.damaged.is_connected(_on_player_damaged):
		_hurt_source.damaged.disconnect(_on_player_damaged)
	_hurt_source = p
	_hurt_time = 0.0
	if p:
		p.damaged.connect(_on_player_damaged)


func _on_player_damaged(amount: float, _to_shield: float, _source: Pawtner) -> void:
	_hurt_time = HURT_FLASH_TIME
	_hurt_strength = clampf(0.45 + amount / 60.0, 0.45, 1.0)


## Viñeta roja: bandas concéntricas en el borde que se desvanecen hacia el centro.
## Barra de habilidades de PC, abajo al centro (mismo dibujo que los botones táctiles).
func _draw_ability_bar(kit: AbilityKit, screen: Vector2) -> void:
	var r := 30.0
	var gap := 22.0
	var total := AbilityKit.SLOTS.size() * r * 2.0 + (AbilityKit.SLOTS.size() - 1) * gap
	var x := screen.x * 0.5 - total * 0.5 + r
	for slot in AbilityKit.SLOTS:
		var state := PlayerController.ability_slot_state(kit, slot)
		state["time"] = Time.get_ticks_msec() / 1000.0
		AbilityIcons.draw_slot(self, Vector2(x, screen.y - r - 28.0), r, state)
		x += r * 2.0 + gap


func _draw_hurt(screen: Vector2) -> void:
	var a := HURT_FLASH_ALPHA * _hurt_strength * (_hurt_time / HURT_FLASH_TIME)
	const BANDS := 6
	var band := HURT_BORDER / BANDS
	for i in BANDS:
		var inset := band * i + band * 0.5
		var c := Color(COLOR_HURT, a * (1.0 - float(i) / BANDS))
		draw_rect(Rect2(Vector2(inset, inset), screen - Vector2(inset, inset) * 2.0), c, false, band)


func _on_killed(killer: Pawtner, victim: Pawtner) -> void:
	_feed.append({
		"killer": killer.display_name if killer else "",
		"killer_team": killer.team if killer else -1,
		"victim": victim.display_name,
		"victim_team": victim.team,
		"time": FEED_TIME,
	})
	while _feed.size() > FEED_LINES:
		_feed.pop_front()


func _prof_draw() -> void:
	var m := MatchManager.current
	if m == null or m.player == null:
		return
	var screen := get_viewport_rect().size
	var w := screen.x
	var me := m.player.team

	# Marcador y reloj, arriba al centro.
	var role := "Atacas" if m.is_attacker(m.player) else "Defiendes"
	if m.practice:
		_text_centered("Modo práctica", Vector2(w * 0.5, 44), 30, COLOR_SEED)
		_text_centered("%s · %s · reaparición en 2 s · recursos infinitos" % [role, _practice_bots_text()],
			Vector2(w * 0.5, 80), 22)
	else:
		_text_centered("Nosotros %d  –  %d Rivales" % [m.score[me], m.score[1 - me]], Vector2(w * 0.5, 44), 30)
		_text_centered("Ronda %d · %s · %s" % [m.round_number, role, _clock(m.time_left)], Vector2(w * 0.5, 80), 24)

	# Estado del objetivo / avisos de fase en el centro.
	match m.phase:
		MatchManager.Phase.BUY:
			_text_centered("Fase de compra  %d" % ceili(m.time_left), Vector2(w * 0.5, screen.y * 0.3), 40)
			var goal := "Lleva la Semilla Lunar a una maceta" if m.is_attacker(m.player) else "Protege las macetas A y B"
			_text_centered(goal, Vector2(w * 0.5, screen.y * 0.3 + 44), 26)
		MatchManager.Phase.PLANTED:
			var plant := m.plant
			var text := "Semilla en %s · %s · %d s" % [plant.site, plant.stage_name(), ceili(plant.time_left())]
			_text_centered(text, Vector2(w * 0.5, 116), 24, COLOR_SEED)
			if plant.uproot_progress > 0.0:
				_bar(Rect2(w * 0.5 - 120, 128, 240, 10), plant.uproot_progress, COLOR_SEED)
		MatchManager.Phase.ROUND_END:
			var won := m.last_winner == me
			# Con repetición, el resultado sube para no tapar la jugada y abajo va el cartel.
			var y := 160.0 if KillReplay.active else screen.y * 0.3
			_text_centered("¡Ronda ganada!" if won else "Ronda perdida", Vector2(w * 0.5, y), 48,
				COLOR_WIN if won else COLOR_LOSE)
			_text_centered(m.last_reason, Vector2(w * 0.5, y + 46), 26)
			if KillReplay.active:
				var cy := screen.y * 0.84
				var label := "REPETICIÓN  ·  " + KillReplay.caption
				var tw := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
				draw_circle(Vector2(w * 0.5 - tw * 0.5 - 6.0, cy - 9.0), 8.0, COLOR_LOSE)
				_text_centered(label, Vector2(w * 0.5 + 12.0, cy), 26)
		MatchManager.Phase.MATCH_END:
			var won := m.score[me] > m.score[1 - me]
			_text_centered("¡Victoria!" if won else "Derrota", Vector2(w * 0.5, screen.y * 0.3), 56,
				COLOR_WIN if won else COLOR_LOSE)
			_text_centered("%d – %d" % [m.score[me], m.score[1 - me]], Vector2(w * 0.5, screen.y * 0.3 + 50), 26)

	# Registro de bajas, arriba a la izquierda (debajo del minimapa).
	var y := Minimap.bottom_y() + 34.0
	for e in _feed:
		var x := 24.0
		if e["killer"] != "":
			x = _text_part(e["killer"], Vector2(x, y), 22, _team_color(e["killer_team"], me))
			x = _text_part("  »  ", Vector2(x, y), 22, COLOR_TEXT)
		_text_part(e["victim"], Vector2(x, y), 22, _team_color(e["victim_team"], me))
		y += 30.0

	if m.player.carrying_seed:
		_text_centered("Llevas la Semilla Lunar", Vector2(w * 0.5, 116), 24, COLOR_SEED)

	# Munición (infinita: solo cuenta el cargador).
	var weapon := m.player.weapon
	var ammo := "Recargando..." if weapon.is_reloading else "%d / %d   ∞" % [weapon.ammo, weapon.data.magazine]
	_text_right(weapon.data.display_name, Vector2(w - 24, 44), 24)
	_text_right(ammo, Vector2(w - 24, 76), 28)
	_text_right("%d croquetas" % m.economy.credits(m.player), Vector2(w - 24, 108), 24, COLOR_SEED)

	# Habilidades (en móvil ya las muestran los botones táctiles): barra con iconos y teclas.
	var touch := get_tree().root.find_child("TouchControls", true, false) as TouchControls
	if (touch == null or not touch.is_touch_mode()) and m.player.kit.character and m.player.is_alive:
		_draw_ability_bar(m.player.kit, screen)

	if _hurt_time > 0.0:
		_draw_hurt(screen)
	_draw_ping_ui(m, screen)

	# Cegado (cascabel o siesta del bosque): la pantalla se vuelve blanca.
	if m.player.is_blinded():
		var alpha := clampf(m.player.blind_time_left() / 1.5, 0.0, 1.0) * 0.85
		draw_rect(Rect2(Vector2.ZERO, screen), Color(1, 1, 1, alpha))

	# Barra de la interacción en curso.
	if m.player.is_interacting:
		var label: String = INTERACT_LABELS.get(m.player.available_interaction, "")
		_text_centered(label, Vector2(w * 0.5, screen.y * 0.62), 26)
		_bar(Rect2(w * 0.5 - 140, screen.y * 0.62 + 12, 280, 16), m.player.interaction_progress, COLOR_SEED)


## Resumen de la configuración de la sala para el HUD («rivales quietos», «rivales atacan»...).
func _practice_bots_text() -> String:
	if GameMode.enemies_move and GameMode.enemies_attack:
		return "rivales juegan"
	if GameMode.enemies_move:
		return "rivales se mueven"
	if GameMode.enemies_attack:
		return "rivales quietos que disparan"
	return "rivales quietos"


## Menú radial del ping mientras se arrastra, y el aviso de respuesta del compañero bot.
func _draw_ping_ui(m: MatchManager, screen: Vector2) -> void:
	var pc := m.player.get_node_or_null("PlayerController") as PlayerController
	if pc and pc.ping_menu_open:
		var c := pc.ping_menu_center
		var options := {Pings.Kind.ENEMY: Vector2(0, -1), Pings.Kind.GOING: Vector2(1, 0), Pings.Kind.CAREFUL: Vector2(-1, 0)}
		for kind: Pings.Kind in options:
			var p: Vector2 = c + options[kind] * 105.0
			var chosen := kind == pc.ping_menu_choice
			var color: Color = Pings.COLORS[kind]
			draw_circle(p, 44.0 if chosen else 38.0, COLOR_OUTLINE)
			draw_circle(p, 40.0 if chosen else 34.0, color if chosen else Color(color, 0.55))
			_text_centered(Pings.NAMES[kind], p + Vector2(0, 8), 20 if chosen else 18, COLOR_TEXT)
	var pings := Pings.current
	if pings and not pings.ack.is_empty():
		var a := clampf((2.2 - float(pings.ack["age"])) / 0.4, 0.0, 1.0)
		_text_centered(pings.ack["text"], Vector2(screen.x * 0.5, screen.y * 0.7), 26, Color(pings.ack["color"], a))


func _team_color(team: int, me: int) -> Color:
	return COLOR_ALLY if team == me else COLOR_RIVAL


## Dibuja un texto y devuelve dónde termina (para encadenar colores en una línea).
func _text_part(text: String, baseline: Vector2, font_size: int, color: Color) -> float:
	_text(text, baseline, font_size, color)
	return baseline.x + _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _clock(seconds: float) -> String:
	if is_inf(seconds):
		return "∞"
	var s := maxi(ceili(seconds), 0)
	return "%d:%02d" % [s / 60, s % 60]


func _bar(rect: Rect2, ratio: float, color: Color) -> void:
	draw_rect(rect.grow(2.0), COLOR_BACK)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y)), color)


func _text(text: String, baseline: Vector2, font_size: int, color := COLOR_TEXT) -> void:
	draw_string_outline(_font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, COLOR_OUTLINE)
	draw_string(_font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _text_centered(text: String, baseline: Vector2, font_size: int, color := COLOR_TEXT) -> void:
	var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_text(text, baseline - Vector2(tw * 0.5, 0.0), font_size, color)


func _text_right(text: String, baseline: Vector2, font_size: int, color := COLOR_TEXT) -> void:
	var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_text(text, baseline - Vector2(tw, 0.0), font_size, color)

## Medido por Prof (perfilador de la prueba automática).
func _draw() -> void:
	Prof.begin(&"ui.hud_draw")
	_prof_draw()
	Prof.end(&"ui.hud_draw")
