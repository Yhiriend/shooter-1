class_name AbilityIcons
extends RefCounted
## Iconos de las habilidades y del resto de botones, dibujados por código (sin texturas),
## y el dibujo completo de una ranura de habilidad: fondo redondeado con patita, icono,
## insignia con la tecla, puntitos de carga y anillo de la definitiva.
## Lo usan los botones táctiles (TouchButton) y la barra de habilidades de PC (MatchHud).

const OUTLINE := Color(0.14, 0.1, 0.2)
const SHADOW := Color(0.08, 0.05, 0.12, 0.35)
const ULT_COLOR := Color(1.0, 0.86, 0.4)
const PIP_ON := Color(1.0, 1.0, 1.0)
const PIP_OFF := Color(0.14, 0.1, 0.2, 0.55)

## Color de fondo de cada ranura.
const SLOT_COLORS := {
	"C": Color(0.5, 0.68, 0.98),
	"Q": Color(0.62, 0.55, 0.95),
	"E": Color(0.45, 0.82, 0.62),
	"X": Color(0.98, 0.72, 0.32),
}


## Ranura de habilidad completa en `center` con radio `r`.
## `state`: effect (int), slot (String), charges, max_charges, can_use (bool),
## ult_fill (0..1, solo X), pressed (bool), time (segundos, para el brillo).
static func draw_slot(ci: CanvasItem, center: Vector2, r: float, state: Dictionary) -> void:
	var slot: String = state.get("slot", "C")
	var can_use: bool = state.get("can_use", true)
	var pressed: bool = state.get("pressed", false)
	var base: Color = SLOT_COLORS.get(slot, Color(0.7, 0.6, 0.9))
	if pressed:
		base = base.lightened(0.2)
	var is_ult := slot == "X"
	var fill: float = state.get("ult_fill", 0.0)
	var ready := is_ult and fill >= 1.0 and can_use
	var t: float = state.get("time", 0.0)

	button_base(ci, center, r, base, pressed)
	draw_icon(ci, int(state.get("effect", -1)), center, r * 0.56)
	if not can_use:
		ci.draw_circle(center, r - 1.0, Color(0.12, 0.09, 0.18, 0.55))

	# Definitiva: anillo que se llena; lista, brilla y late.
	if is_ult:
		ci.draw_arc(center, r + 4.0, 0.0, TAU, 48, Color(OUTLINE, 0.55), 7.0, true)
		if fill > 0.0:
			ci.draw_arc(center, r + 4.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(fill, 0.0, 1.0), 48, ULT_COLOR, 5.0, true)
		if ready:
			var pulse := 0.5 + 0.5 * sin(t * 5.0)
			ci.draw_arc(center, r + 9.0 + pulse * 3.0, 0.0, TAU, 48, Color(ULT_COLOR, 0.35 + pulse * 0.4), 4.0, true)
	else:
		# Cargas: puntitos en el borde inferior.
		var max_charges: int = state.get("max_charges", 0)
		var charges: int = state.get("charges", 0)
		if max_charges > 0:
			var spread := 0.26
			for i in max_charges:
				var a := PI * 0.5 + (i - (max_charges - 1) * 0.5) * spread
				var p := center + Vector2(cos(a), sin(a)) * (r - 1.0)
				ci.draw_circle(p, r * 0.13 + 1.5, OUTLINE)
				ci.draw_circle(p, r * 0.13, PIP_ON if i < charges else PIP_OFF)

	# Insignia con la tecla.
	var badge := center + Vector2(r * 0.7, -r * 0.7)
	ci.draw_circle(badge, r * 0.3 + 2.0, Color(1, 1, 1, 0.9))
	ci.draw_circle(badge, r * 0.3, OUTLINE)
	text(ci, slot, badge, int(r * 0.36), Color.WHITE)


## Fondo de botón redondo: sombra, cuerpo, brillo arriba, borde y una patita de detalle.
static func button_base(ci: CanvasItem, center: Vector2, r: float, color: Color, pressed := false) -> void:
	var offset := Vector2(0, r * 0.06) if pressed else Vector2.ZERO
	ci.draw_circle(center + Vector2(0, r * 0.1), r, SHADOW)
	ci.draw_circle(center + offset, r, color.darkened(0.25))
	ci.draw_circle(center + offset, r - 4.0, color)
	ci.draw_circle(center + offset + Vector2(0, -r * 0.3), r * 0.62, Color(1, 1, 1, 0.12))
	paw(ci, center + offset + Vector2(-r * 0.62, -r * 0.5), r * 0.16, Color(1, 1, 1, 0.35))


## Huella de patita (almohadilla y cuatro deditos).
static func paw(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	ci.draw_circle(c + Vector2(0, s * 0.35), s * 0.55, color)
	for i in 4:
		var x := (-0.75 + i * 0.5) * s
		var y := -s * (0.35 + (0.2 if i == 1 or i == 2 else 0.0))
		ci.draw_circle(c + Vector2(x, y), s * 0.24, color)


static func text(ci: CanvasItem, value: String, center: Vector2, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := center + Vector2(-w * 0.5, size * 0.36)
	ci.draw_string(font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


# --- Iconos ---

## Icono de una habilidad, centrado en `c`, que cabe en un círculo de radio `s`.
static func draw_icon(ci: CanvasItem, effect: int, c: Vector2, s: float) -> void:
	match effect:
		AbilityData.Effect.YARN_REVEAL: _yarn(ci, c, s)
		AbilityData.Effect.BELL_FLASH: _bell(ci, c, s)
		AbilityData.Effect.DASH: _dash(ci, c, s)
		AbilityData.Effect.NIGHT_EYES: _eye(ci, c, s)
		AbilityData.Effect.DECOY: _carrot(ci, c, s)
		AbilityData.Effect.GROUND_SLAM: _slam(ci, c, s)
		AbilityData.Effect.BURROW: _burrow(ci, c, s)
		AbilityData.Effect.BIG_LEAP: _leap(ci, c, s)
		AbilityData.Effect.BAMBOO_WALL: _bamboo(ci, c, s)
		AbilityData.Effect.HONEY_POOL: _honey(ci, c, s)
		AbilityData.Effect.SMOKE: _cloud(ci, c, s, Color(0.88, 0.97, 0.88), false)
		AbilityData.Effect.BIG_SMOKE: _cloud(ci, c, s, Color(0.86, 0.8, 1.0), true)
		AbilityData.Effect.ORANGE_TRAP: _orange(ci, c, s)
		AbilityData.Effect.HOT_SPRING: _spring(ci, c, s)
		AbilityData.Effect.WATCHER: _bird(ci, c, s)
		AbilityData.Effect.TOTAL_CALM: _calm(ci, c, s)


## Iconos de los otros botones: "reload", "plant", "uproot", "rescue".
static func draw_symbol(ci: CanvasItem, symbol: String, c: Vector2, s: float) -> void:
	match symbol:
		"reload":
			ci.draw_arc(c, s * 0.7, -PI * 0.15, PI * 0.95, 20, OUTLINE, s * 0.32, true)
			ci.draw_arc(c, s * 0.7, -PI * 0.15, PI * 0.95, 20, Color.WHITE, s * 0.18, true)
			ci.draw_arc(c, s * 0.7, PI * 0.85, PI * 1.95, 20, OUTLINE, s * 0.32, true)
			ci.draw_arc(c, s * 0.7, PI * 0.85, PI * 1.95, 20, Color.WHITE, s * 0.18, true)
			for a: float in [PI * 0.95, PI * 1.95]:
				var tip := c + Vector2(cos(a), sin(a)) * s * 0.7
				var along := Vector2(-sin(a), cos(a))
				var out := Vector2(cos(a), sin(a))
				_poly(ci, [tip + along * s * 0.35, tip + out * s * 0.3, tip - out * s * 0.3], Color.WHITE)
		"plant":
			_seed(ci, c + Vector2(0, s * 0.25), s * 0.55)
			_leaf(ci, c + Vector2(0, -s * 0.15), s * 0.5, -0.6)
			_leaf(ci, c + Vector2(0, -s * 0.15), s * 0.5, PI + 0.6)
		"uproot":
			_seed(ci, c + Vector2(0, s * 0.2), s * 0.45)
			_poly(ci, [c + Vector2(-s * 0.4, -s * 0.35), c + Vector2(0, -s * 0.85), c + Vector2(s * 0.4, -s * 0.35)], Color.WHITE)
			_rect(ci, c + Vector2(0, -s * 0.25), Vector2(s * 0.25, s * 0.35), Color.WHITE)
		"rescue":
			_heart(ci, c, s * 0.85, Color(1.0, 0.55, 0.65))
		"ping":
			# Marcador de mapa: gota invertida con un punto.
			var tip := c + Vector2(0, s * 0.95)
			var pts := [tip]
			for i in 13:
				var a := PI * 0.85 - i * (PI * 1.7 / 12.0)
				pts.append(c + Vector2(cos(a), -sin(a) - 0.15) * s * 0.62)
			_poly(ci, pts, Color(1.0, 0.85, 0.35))
			ci.draw_circle(c + Vector2(0, -s * 0.15), s * 0.22, OUTLINE)


static func _yarn(ci: CanvasItem, c: Vector2, s: float) -> void:
	var col := Color(1.0, 0.6, 0.75)
	var line := col.darkened(0.35)
	# Hilo suelto que sale del ovillo, enrollado.
	var tail := PackedVector2Array()
	for i in 10:
		var t := i / 9.0
		tail.append(c + Vector2(s * (0.45 + t * 0.5), s * (0.55 + sin(t * PI * 1.5) * 0.2)))
	ci.draw_polyline(tail, OUTLINE, s * 0.18, true)
	ci.draw_polyline(tail, col, s * 0.09, true)
	_circle(ci, c, s * 0.72, col)
	# Vueltas del hilo cruzadas sobre la bola.
	ci.draw_arc(c + Vector2(-s * 0.35, -s * 0.2), s * 0.6, -0.3, 1.5, 12, line, s * 0.08, true)
	ci.draw_arc(c + Vector2(-s * 0.15, -s * 0.4), s * 0.7, 0.2, 1.4, 12, line, s * 0.08, true)
	ci.draw_arc(c + Vector2(s * 0.4, -s * 0.25), s * 0.65, 1.7, 3.3, 12, line, s * 0.08, true)


static func _bell(ci: CanvasItem, c: Vector2, s: float) -> void:
	var gold := Color(1.0, 0.82, 0.25)
	var pts := PackedVector2Array()
	for i in 13:
		var a := PI + i * PI / 12.0
		pts.append(c + Vector2(cos(a) * s * 0.55, sin(a) * s * 0.6 - s * 0.05))
	pts.append(c + Vector2(s * 0.8, s * 0.45))
	pts.append(c + Vector2(-s * 0.8, s * 0.45))
	_poly(ci, pts, gold)
	_circle(ci, c + Vector2(0, s * 0.62), s * 0.18, gold.darkened(0.3))
	for a: float in [-2.5, -1.57, -0.64]:
		var d := Vector2(cos(a), sin(a))
		ci.draw_line(c + d * s * 0.85, c + d * s * 1.05, Color.WHITE, s * 0.1, true)


static func _dash(ci: CanvasItem, c: Vector2, s: float) -> void:
	for k in 2:
		var x := c.x - s * 0.35 + k * s * 0.45
		_poly(ci, [Vector2(x - s * 0.25, c.y - s * 0.6), Vector2(x + s * 0.35, c.y), Vector2(x - s * 0.25, c.y + s * 0.6),
			Vector2(x - s * 0.05, c.y)], Color.WHITE)
	for k in 3:
		var y := c.y - s * 0.4 + k * s * 0.4
		ci.draw_line(Vector2(c.x - s * 1.0, y), Vector2(c.x - s * 0.7, y), Color(1, 1, 1, 0.7), s * 0.1, true)


static func _eye(ci: CanvasItem, c: Vector2, s: float) -> void:
	var pts := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		pts.append(c + Vector2(lerpf(-s * 0.9, s * 0.9, t), -sin(t * PI) * s * 0.5))
	for i in range(11, 0, -1):
		var t := i / 12.0
		pts.append(c + Vector2(lerpf(-s * 0.9, s * 0.9, t), sin(t * PI) * s * 0.5))
	_poly(ci, pts, Color(0.95, 0.92, 1.0))
	_circle(ci, c, s * 0.36, Color(0.62, 0.4, 1.0))
	_rect(ci, c, Vector2(s * 0.1, s * 0.5), OUTLINE)


## Iconos de la tienda: armas ("pistol", "shotgun", "rifle", igual que WeaponData.sound),
## escudos ("shield_none", "shield_light", "shield_heavy") y la croqueta de los precios ("coin").
static func draw_item(ci: CanvasItem, item: String, c: Vector2, s: float) -> void:
	match item:
		"pistol": _pistol(ci, c, s)
		"shotgun": _shotgun(ci, c, s)
		"rifle": _rifle(ci, c, s)
		"shield_none": _heart(ci, c, s * 0.75, Color(1.0, 0.55, 0.65))
		"shield_light": _shield(ci, c, s * 0.8, Color(0.62, 0.86, 1.0), false)
		"shield_heavy": _shield(ci, c, s * 0.95, Color(0.42, 0.62, 0.98), true)
		"coin": _coin(ci, c, s)


## Pistola de burbujas: cuerpo redondeado, depósito y una burbuja saliendo.
static func _pistol(ci: CanvasItem, c: Vector2, s: float) -> void:
	var body := Color(0.55, 0.85, 1.0)
	_rect(ci, c + Vector2(-s * 0.2, s * 0.35), Vector2(s * 0.3, s * 0.6), Color(0.4, 0.62, 0.95))  # empuñadura
	_rect(ci, c + Vector2(-s * 0.1, -s * 0.05), Vector2(s * 0.95, s * 0.42), body)
	_rect(ci, c + Vector2(s * 0.48, -s * 0.05), Vector2(s * 0.25, s * 0.22), Color(0.4, 0.62, 0.95))  # boquilla
	_circle(ci, c + Vector2(-s * 0.12, -s * 0.38), s * 0.2, Color(0.85, 0.95, 1.0))  # depósito
	_circle(ci, c + Vector2(s * 0.86, -s * 0.42), s * 0.17, Color(0.8, 0.95, 1.0, 0.9))  # burbuja
	ci.draw_circle(c + Vector2(s * 0.82, -s * 0.47), s * 0.05, Color.WHITE)


## Escopeta de confeti: dos cañones anchos y confeti que sale en abanico.
static func _shotgun(ci: CanvasItem, c: Vector2, s: float) -> void:
	_rect(ci, c + Vector2(-s * 0.62, s * 0.12), Vector2(s * 0.42, s * 0.36), Color(0.82, 0.55, 0.35))  # culata
	_rect(ci, c + Vector2(0.0, -s * 0.12), Vector2(s * 0.9, s * 0.22), Color(1.0, 0.62, 0.78))
	_rect(ci, c + Vector2(0.0, s * 0.12), Vector2(s * 0.9, s * 0.22), Color(0.95, 0.5, 0.7))
	var confetti := [Color(1.0, 0.9, 0.4), Color(0.55, 0.9, 1.0), Color(0.7, 1.0, 0.6), Color(1.0, 0.6, 0.8)]
	for i in 6:
		var a := -0.55 + i * 0.22
		var p := c + Vector2(s * 0.62, 0.0) + Vector2(cos(a), sin(a)) * s * (0.32 + (i % 2) * 0.16)
		_rect(ci, p, Vector2(s * 0.13, s * 0.13), confetti[i % confetti.size()])


## Rifle de semillas: cañón largo, mira encima y una semilla en vuelo.
static func _rifle(ci: CanvasItem, c: Vector2, s: float) -> void:
	_rect(ci, c + Vector2(-s * 0.7, s * 0.12), Vector2(s * 0.4, s * 0.32), Color(0.72, 0.5, 0.32))  # culata
	_rect(ci, c + Vector2(-s * 0.1, s * 0.05), Vector2(s * 0.85, s * 0.24), Color(0.5, 0.78, 0.42))
	_rect(ci, c + Vector2(s * 0.55, s * 0.0), Vector2(s * 0.55, s * 0.12), Color(0.4, 0.62, 0.34))  # cañón
	_rect(ci, c + Vector2(-s * 0.15, -s * 0.22), Vector2(s * 0.42, s * 0.16), Color(0.3, 0.3, 0.4))  # mira
	_ellipse(ci, c + Vector2(s * 0.98, -s * 0.32), Vector2(s * 0.13, s * 0.09), Color(0.95, 0.85, 0.5))  # semilla


## Escudo redondeado por abajo; el pesado lleva remaches y una banda.
static func _shield(ci: CanvasItem, c: Vector2, s: float, color: Color, heavy: bool) -> void:
	var pts := [c + Vector2(-s * 0.75, -s * 0.8), c + Vector2(s * 0.75, -s * 0.8), c + Vector2(s * 0.75, -s * 0.1)]
	for i in 9:
		var a := i * PI / 8.0
		pts.append(c + Vector2(cos(a) * s * 0.75, -s * 0.1 + sin(a) * s * 0.95))
	pts.append(c + Vector2(-s * 0.75, -s * 0.1))
	_poly(ci, pts, color)
	if heavy:
		ci.draw_line(c + Vector2(0, -s * 0.7), c + Vector2(0, s * 0.75), color.darkened(0.3), s * 0.18, true)
		for p: Vector2 in [Vector2(-0.5, -0.55), Vector2(0.5, -0.55), Vector2(-0.45, 0.25), Vector2(0.45, 0.25)]:
			ci.draw_circle(c + p * s, s * 0.08, Color(0.95, 0.95, 1.0))
	else:
		ci.draw_line(c + Vector2(-s * 0.5, -s * 0.45), c + Vector2(s * 0.5, -s * 0.45), Color(1, 1, 1, 0.6), s * 0.12, true)


## Croqueta de los precios: galleta redonda con tres miguitas.
static func _coin(ci: CanvasItem, c: Vector2, s: float) -> void:
	ci.draw_circle(c, s + 1.5, OUTLINE)
	ci.draw_circle(c, s, Color(0.88, 0.62, 0.35))
	for p: Vector2 in [Vector2(-0.35, -0.2), Vector2(0.3, -0.3), Vector2(0.05, 0.35)]:
		ci.draw_circle(c + p * s, s * 0.17, Color(0.62, 0.4, 0.22))


static func _carrot(ci: CanvasItem, c: Vector2, s: float) -> void:
	_leaf(ci, c + Vector2(0, -s * 0.45), s * 0.45, -PI * 0.5 - 0.4)
	_leaf(ci, c + Vector2(0, -s * 0.45), s * 0.45, -PI * 0.5 + 0.4)
	_poly(ci, [c + Vector2(-s * 0.4, -s * 0.45), c + Vector2(s * 0.4, -s * 0.45), c + Vector2(0, s * 0.95)], Color(1.0, 0.56, 0.2))
	for k in 2:
		var y := c.y - s * 0.1 + k * s * 0.35
		ci.draw_line(Vector2(c.x - s * 0.2 + k * s * 0.05, y), Vector2(c.x + s * 0.05, y), Color(0.75, 0.35, 0.1), s * 0.07, true)


static func _slam(ci: CanvasItem, c: Vector2, s: float) -> void:
	var dirt := Color(0.7, 0.5, 0.32)
	# Suelo con una grieta y terrones que saltan hacia fuera con líneas de movimiento.
	_rect(ci, c + Vector2(0, s * 0.65), Vector2(s * 1.8, s * 0.25), dirt)
	ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.15, s * 0.53), c + Vector2(0.05 * s, s * 0.65),
		c + Vector2(-s * 0.05, s * 0.77)]), OUTLINE, 2.5, true)
	var chunks := [Vector3(-0.6, -0.1, 0.2), Vector3(0.0, -0.55, 0.24), Vector3(0.6, -0.15, 0.18), Vector3(-0.25, -0.75, 0.13)]
	for k: Vector3 in chunks:
		var p := c + Vector2(k.x, k.y) * s
		var from := c + Vector2(k.x * 0.4, 0.45) * s
		ci.draw_line(from, p.lerp(from, 0.35), Color(1, 1, 1, 0.75), s * 0.07, true)
		_circle(ci, p, k.z * s, dirt.lightened(0.12))


static func _burrow(ci: CanvasItem, c: Vector2, s: float) -> void:
	var dirt := Color(0.7, 0.5, 0.32)
	var pts := PackedVector2Array()
	for i in 13:
		var a := PI + i * PI / 12.0
		pts.append(c + Vector2(cos(a) * s * 0.9, sin(a) * s * 0.55 + s * 0.45))
	_poly(ci, pts, dirt)
	_circle(ci, c + Vector2(0, s * 0.4), s * 0.28, OUTLINE)
	ci.draw_arc(c + Vector2(0, -s * 0.1), s * 0.6, PI * 1.1, PI * 1.9, 12, Color.WHITE, s * 0.14, true)
	var tip := c + Vector2(cos(PI * 1.9), sin(PI * 1.9)) * s * 0.6 + Vector2(0, -s * 0.1)
	_poly(ci, [tip + Vector2(-s * 0.1, -s * 0.25), tip + Vector2(s * 0.3, s * 0.05), tip + Vector2(-s * 0.15, s * 0.2)], Color.WHITE)


static func _leap(ci: CanvasItem, c: Vector2, s: float) -> void:
	ci.draw_arc(c + Vector2(0, s * 0.4), s * 0.75, PI * 1.05, PI * 1.8, 14, Color.WHITE, s * 0.14, true)
	var tip := c + Vector2(0, s * 0.4) + Vector2(cos(PI * 1.8), sin(PI * 1.8)) * s * 0.75
	_poly(ci, [tip + Vector2(-s * 0.25, -s * 0.1), tip + Vector2(s * 0.15, -s * 0.3), tip + Vector2(s * 0.1, s * 0.15)], Color.WHITE)
	_star(ci, c + Vector2(s * 0.55, s * 0.6), s * 0.38, Color(1.0, 0.9, 0.45))


static func _bamboo(ci: CanvasItem, c: Vector2, s: float) -> void:
	var green := Color(0.55, 0.82, 0.38)
	for k in 3:
		var x := c.x + (k - 1) * s * 0.55
		var h := s * (1.7 if k == 1 else 1.45)
		_rect(ci, Vector2(x, c.y + s * 0.85 - h * 0.5), Vector2(s * 0.38, h), green)
		for j in 2:
			var y := c.y + s * 0.85 - h * (0.35 + j * 0.33)
			ci.draw_line(Vector2(x - s * 0.19, y), Vector2(x + s * 0.19, y), green.darkened(0.35), s * 0.08, true)


static func _honey(ci: CanvasItem, c: Vector2, s: float) -> void:
	var amber := Color(1.0, 0.72, 0.2)
	_ellipse(ci, c + Vector2(0, s * 0.55), Vector2(s * 0.9, s * 0.3), amber.darkened(0.1))
	var pts := PackedVector2Array()
	for i in 17:
		var a := i * TAU / 16.0
		var r := s * 0.42
		pts.append(c + Vector2(0, -s * 0.05) + Vector2(cos(a) * r, sin(a) * r))
	_poly(ci, pts, amber)
	_poly(ci, [c + Vector2(-s * 0.3, -s * 0.25), c + Vector2(0, -s * 0.9), c + Vector2(s * 0.3, -s * 0.25)], amber)
	_circle(ci, c + Vector2(-s * 0.13, -s * 0.12), s * 0.1, Color(1, 1, 1, 0.75))


static func _cloud(ci: CanvasItem, c: Vector2, s: float, color: Color, sleepy: bool) -> void:
	var blobs := [Vector3(-0.45, 0.15, 0.4), Vector3(0.0, -0.15, 0.5), Vector3(0.45, 0.15, 0.4), Vector3(0.0, 0.3, 0.42)]
	for b: Vector3 in blobs:
		ci.draw_circle(c + Vector2(b.x, b.y) * s, b.z * s + 2.5, OUTLINE)
	for b: Vector3 in blobs:
		ci.draw_circle(c + Vector2(b.x, b.y) * s, b.z * s, color)
	if sleepy:
		text(ci, "z", c + Vector2(s * 0.55, -s * 0.75), int(s * 0.55), Color.WHITE)
		text(ci, "z", c + Vector2(s * 0.9, -s * 1.0), int(s * 0.4), Color.WHITE)


static func _orange(ci: CanvasItem, c: Vector2, s: float) -> void:
	_circle(ci, c + Vector2(0, s * 0.1), s * 0.7, Color(1.0, 0.6, 0.15))
	_circle(ci, c + Vector2(-s * 0.22, -s * 0.12), s * 0.14, Color(1, 1, 1, 0.5))
	_leaf(ci, c + Vector2(0, -s * 0.58), s * 0.45, -0.5)
	for k in 5:
		var a := PI * 0.1 + k * PI * 0.2
		var d := Vector2(cos(a), sin(a))
		_poly(ci, [c + Vector2(0, s * 0.1) + d * s * 0.7 + d.orthogonal() * s * 0.1,
			c + Vector2(0, s * 0.1) + d * s * 0.95, c + Vector2(0, s * 0.1) + d * s * 0.7 - d.orthogonal() * s * 0.1], Color.WHITE)


static func _spring(ci: CanvasItem, c: Vector2, s: float) -> void:
	_ellipse(ci, c + Vector2(0, s * 0.5), Vector2(s * 0.95, s * 0.36), Color(0.55, 0.85, 1.0))
	for k in 3:
		var x := c.x + (k - 1) * s * 0.45
		var pts := PackedVector2Array()
		for i in 9:
			var t := i / 8.0
			pts.append(Vector2(x + sin(t * TAU) * s * 0.12, c.y + s * 0.15 - t * s * 0.95))
		ci.draw_polyline(pts, OUTLINE, s * 0.2, true)
		ci.draw_polyline(pts, Color.WHITE, s * 0.1, true)


static func _bird(ci: CanvasItem, c: Vector2, s: float) -> void:
	var blue := Color(0.55, 0.8, 1.0)
	_circle(ci, c + Vector2(0, s * 0.15), s * 0.6, blue)
	_circle(ci, c + Vector2(s * 0.15, -s * 0.45), s * 0.38, blue)
	_poly(ci, [c + Vector2(s * 0.45, -s * 0.55), c + Vector2(s * 0.85, -s * 0.42), c + Vector2(s * 0.45, -s * 0.3)], Color(1.0, 0.65, 0.2))
	_circle(ci, c + Vector2(s * 0.25, -s * 0.52), s * 0.08, OUTLINE)
	_ellipse(ci, c + Vector2(-s * 0.15, s * 0.2), Vector2(s * 0.35, s * 0.2), blue.darkened(0.2))


static func _calm(ci: CanvasItem, c: Vector2, s: float) -> void:
	var pts := PackedVector2Array([c + Vector2(-s * 0.75, -s * 0.7), c + Vector2(s * 0.75, -s * 0.7),
		c + Vector2(s * 0.7, s * 0.1), c + Vector2(0, s * 0.85), c + Vector2(-s * 0.7, s * 0.1)])
	_poly(ci, pts, Color(0.62, 0.95, 0.72))
	_heart(ci, c + Vector2(0, -s * 0.05), s * 0.45, Color(1.0, 0.55, 0.65))


# --- Formas con contorno ---

static func _poly(ci: CanvasItem, pts: Array, color: Color) -> void:
	var packed := PackedVector2Array(pts)
	ci.draw_colored_polygon(packed, color)
	var closed := packed.duplicate()
	closed.append(packed[0])
	ci.draw_polyline(closed, OUTLINE, 2.5, true)


static func _circle(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	ci.draw_circle(c, r + 2.5, OUTLINE)
	ci.draw_circle(c, r, color)


static func _ellipse(ci: CanvasItem, c: Vector2, radii: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var a := i * TAU / 24.0
		pts.append(c + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	_poly(ci, pts, color)


static func _rect(ci: CanvasItem, c: Vector2, size: Vector2, color: Color) -> void:
	var h := size * 0.5
	_poly(ci, [c + Vector2(-h.x, -h.y), c + Vector2(h.x, -h.y), c + Vector2(h.x, h.y), c + Vector2(-h.x, h.y)], color)


static func _leaf(ci: CanvasItem, base: Vector2, length: float, angle: float) -> void:
	var d := Vector2(cos(angle), sin(angle))
	var n := d.orthogonal()
	_poly(ci, [base, base + d * length * 0.5 + n * length * 0.25, base + d * length, base + d * length * 0.5 - n * length * 0.25],
		Color(0.45, 0.78, 0.35))


static func _seed(ci: CanvasItem, c: Vector2, s: float) -> void:
	_ellipse(ci, c, Vector2(s * 0.6, s * 0.75), Color(0.8, 0.62, 1.0))
	ci.draw_circle(c + Vector2(-s * 0.18, -s * 0.25), s * 0.15, Color(1, 1, 1, 0.6))


static func _heart(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 32:
		var t := i * TAU / 32.0
		var x := 16.0 * pow(sin(t), 3.0)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(c + Vector2(x, y) * s / 17.0)
	_poly(ci, pts, color)


static func _star(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + i * PI / 5.0
		var r := s if i % 2 == 0 else s * 0.45
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	_poly(ci, pts, color)
