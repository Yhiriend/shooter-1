class_name UiIcons
extends RefCounted
## Iconos de los menús, dibujados por código (sin texturas), en el estilo de AbilityIcons:
## formas redondeadas con contorno oscuro. Ver la skill ui-expert.
##   gear, info, pistols, people, sliders, crosshair, trophy, chevron, sparkle, paw,
##   pause, play, home, swap, bag, wifi, check, share

const OUTLINE := Color(0.11, 0.07, 0.2)


## Dibuja el icono `name` centrado en `c`, que cabe en un cuadrado de lado ~2·s.
static func draw(ci: CanvasItem, name: String, c: Vector2, s: float, color := Color.WHITE) -> void:
	match name:
		"pause":
			ci.draw_rect(Rect2(c + Vector2(-0.55, -0.7) * s, Vector2(0.38, 1.4) * s), color)
			ci.draw_rect(Rect2(c + Vector2(0.17, -0.7) * s, Vector2(0.38, 1.4) * s), color)
		"play":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.5, -0.75) * s,
				c + Vector2(0.75, 0) * s, c + Vector2(-0.5, 0.75) * s]), color)
		"home": _home(ci, c, s, color)
		"swap": _swap(ci, c, s, color)
		"bag": _bag(ci, c, s, color)
		"wifi": _wifi(ci, c, s, color)
		"share":
			# Tres puntos unidos (compartir).
			var a := c + Vector2(0.55, -0.6) * s
			var b := c + Vector2(-0.6, 0.0) * s
			var d := c + Vector2(0.55, 0.6) * s
			ci.draw_line(a, b, color, s * 0.16, true)
			ci.draw_line(b, d, color, s * 0.16, true)
			for q: Vector2 in [a, b, d]:
				ci.draw_circle(q, s * 0.3, color)
		"check":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-0.7, 0) * s, c + Vector2(-0.2, 0.5) * s,
				c + Vector2(0.75, -0.55) * s]), color, s * 0.3, true)
		"gear": _gear(ci, c, s, color)
		"info": _info(ci, c, s, color)
		"pistols": _pistols(ci, c, s, color)
		"people": _people(ci, c, s, color)
		"sliders": _sliders(ci, c, s, color)
		"crosshair": _crosshair(ci, c, s, color)
		"trophy": _trophy(ci, c, s)
		"chevron": _chevron(ci, c, s, color)
		"sparkle": _sparkle(ci, c, s, color)
		"paw": AbilityIcons.paw(ci, c, s, color)


static func _gear(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	var teeth := 8
	for i in teeth:
		var a := i * TAU / teeth
		var d := Vector2(cos(a), sin(a))
		var n := d.orthogonal()
		ci.draw_colored_polygon(PackedVector2Array([
			c + d * s * 0.55 + n * s * 0.2, c + d * s * 0.95 + n * s * 0.15,
			c + d * s * 0.95 - n * s * 0.15, c + d * s * 0.55 - n * s * 0.2]), color)
	ci.draw_circle(c, s * 0.68, color)
	ci.draw_circle(c, s * 0.3, OUTLINE)


static func _info(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	ci.draw_circle(c + Vector2(0, -s * 0.62), s * 0.18, color)
	var r := Rect2(c + Vector2(-s * 0.16, -s * 0.28), Vector2(s * 0.32, s * 1.05))
	ci.draw_rect(r, color)
	ci.draw_rect(Rect2(c + Vector2(-s * 0.32, -s * 0.28), Vector2(s * 0.3, s * 0.16)), color)
	ci.draw_rect(Rect2(c + Vector2(-s * 0.32, s * 0.62), Vector2(s * 0.64, s * 0.16)), color)


## Pistola de juguete apuntando a la derecha (una sola: las cruzadas no se leían en pequeño).
static func _pistols(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	# Corredera con punta redondeada, empuñadura inclinada y guardamonte.
	ci.draw_rect(Rect2(c + Vector2(-0.9, -0.55) * s, Vector2(1.6, 0.42) * s), color)
	ci.draw_circle(c + Vector2(0.7, -0.34) * s, s * 0.21, color)
	ci.draw_rect(Rect2(c + Vector2(0.78, -0.47) * s, Vector2(0.18, 0.26) * s), color)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.88, -0.15) * s, c + Vector2(-0.3, -0.15) * s,
		c + Vector2(-0.45, 0.85) * s, c + Vector2(-0.98, 0.78) * s]), color)
	ci.draw_arc(c + Vector2(-0.12, -0.13) * s, s * 0.22, 0.0, PI, 10, color, s * 0.12, true)
	ci.draw_circle(c + Vector2(-0.6, -0.72) * s, s * 0.1, color)  # mira


static func _people(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	for p: Vector3 in [Vector3(-0.55, 0.0, 0.8), Vector3(0.55, 0.0, 0.8), Vector3(0.0, 0.08, 1.0)]:
		var o := c + Vector2(p.x, p.y) * s
		var k := p.z
		ci.draw_circle(o + Vector2(0, -0.42 * s * k), s * 0.26 * k, color)
		var pts := PackedVector2Array()
		for i in 13:
			var a := PI + i * PI / 12.0
			pts.append(o + Vector2(cos(a) * 0.48, 0.55 + sin(a) * 0.45) * s * k)
		ci.draw_colored_polygon(pts, color)


static func _sliders(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	for i in 3:
		var y := c.y + (i - 1) * s * 0.62
		ci.draw_line(Vector2(c.x - s * 0.85, y), Vector2(c.x + s * 0.85, y), color, s * 0.14, true)
		var knob: float = c.x + [-0.35, 0.4, -0.05][i] * s
		ci.draw_circle(Vector2(knob, y), s * 0.22, color)
		ci.draw_circle(Vector2(knob, y), s * 0.1, OUTLINE)


static func _crosshair(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	ci.draw_arc(c, s * 0.62, 0.0, TAU, 28, color, s * 0.14, true)
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		ci.draw_line(c + d * s * 0.35, c + d * s * 0.95, color, s * 0.14, true)
	ci.draw_circle(c, s * 0.12, color)


static func _trophy(ci: CanvasItem, c: Vector2, s: float) -> void:
	var gold := Color(1.0, 0.77, 0.24)
	var dark := Color(0.82, 0.55, 0.12)
	ci.draw_arc(c + Vector2(-s * 0.55, -s * 0.3), s * 0.28, PI * 0.5, PI * 1.5, 12, dark, s * 0.12, true)
	ci.draw_arc(c + Vector2(s * 0.55, -s * 0.3), s * 0.28, -PI * 0.5, PI * 0.5, 12, dark, s * 0.12, true)
	var cup := PackedVector2Array()
	cup.append(c + Vector2(-s * 0.6, -s * 0.7))
	cup.append(c + Vector2(s * 0.6, -s * 0.7))
	for i in 9:
		var a := i * PI / 8.0
		cup.append(c + Vector2(cos(a) * s * 0.6, -s * 0.2 + sin(a) * s * 0.42))
	ci.draw_colored_polygon(cup, gold)
	ci.draw_rect(Rect2(c + Vector2(-s * 0.12, s * 0.2), Vector2(s * 0.24, s * 0.35)), dark)
	ci.draw_rect(Rect2(c + Vector2(-s * 0.42, s * 0.55), Vector2(s * 0.84, s * 0.2)), gold)
	ci.draw_circle(c + Vector2(-s * 0.2, -s * 0.45), s * 0.1, Color(1, 1, 1, 0.6))


static func _chevron(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.3, -s * 0.55), c + Vector2(s * 0.3, 0),
		c + Vector2(-s * 0.3, s * 0.55)]), color, s * 0.24, true)


## Destello de cuatro puntas (decoración del logo y del trofeo).
static func _sparkle(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := -PI * 0.5 + i * PI / 4.0
		var r := s if i % 2 == 0 else s * 0.3
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	ci.draw_colored_polygon(pts, color)


static func _home(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.9) * s, c + Vector2(0.95, -0.05) * s,
		c + Vector2(-0.95, -0.05) * s]), color)
	ci.draw_rect(Rect2(c + Vector2(-0.65, -0.1) * s, Vector2(1.3, 0.9) * s), color)
	ci.draw_rect(Rect2(c + Vector2(-0.18, 0.3) * s, Vector2(0.36, 0.5) * s), OUTLINE)


## Dos flechas en círculo (cambiar de Pawtner).
static func _swap(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	for k: float in [0.0, PI]:
		ci.draw_arc(c, s * 0.62, k + 0.35, k + PI - 0.35, 12, color, s * 0.2, true)
		var tip := c + Vector2(cos(k + PI - 0.35), sin(k + PI - 0.35)) * s * 0.62
		var d := Vector2(cos(k + PI - 0.35 + PI * 0.5), sin(k + PI - 0.35 + PI * 0.5))
		ci.draw_colored_polygon(PackedVector2Array([tip + d * s * 0.35, tip + d.orthogonal() * s * 0.3,
			tip - d.orthogonal() * s * 0.3]), color)


## Bolsa de la tienda con asa.
static func _bag(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	ci.draw_arc(c + Vector2(0, -0.35) * s, s * 0.32, PI, TAU, 12, color, s * 0.16, true)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.75, -0.3) * s, c + Vector2(0.75, -0.3) * s,
		c + Vector2(0.85, 0.85) * s, c + Vector2(-0.85, 0.85) * s]), color)
	ci.draw_circle(c + Vector2(0, 0.25) * s, s * 0.14, OUTLINE)


static func _wifi(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	var o := c + Vector2(0, 0.6) * s
	for i in 3:
		var r := s * (0.45 + i * 0.4)
		ci.draw_arc(o, r, -PI * 0.75, -PI * 0.25, 12, color, s * 0.18, true)
	ci.draw_circle(o, s * 0.15, color)
