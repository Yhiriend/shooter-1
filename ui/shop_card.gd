class_name ShopCard
extends Button
## Tarjeta de la tienda con icono en vez de texto: el arma, escudo o habilidad dibujado en
## grande; debajo, barritas de daño y alcance (armas), la vida extra (escudos) o las cargas
## (habilidades); el precio con una croqueta; y en la esquina un ✓ si está equipado o una
## flecha si lo compraste en esta ronda (tocar lo devuelve). Atenuada si no te alcanza.
## Solo se redibuja y cambia de estilo cuando cambia algo (ver configure()).

const SIZE := Vector2(140, 118)
const ICON_RADIUS := 27.0
const CARD_COLOR := Color(0.28, 0.22, 0.40)
const CARD_HOVER := Color(0.36, 0.28, 0.50)
const CARD_DIM := Color(0.20, 0.17, 0.26)
const CARD_BOUGHT := Color(0.42, 0.28, 0.58)
const ACCENT := Color(0.78, 0.55, 1.0)
const EQUIPPED := Color(0.45, 0.85, 0.55)
const TEXT := Color(1, 1, 1)
const TEXT_DIM := Color(0.75, 0.72, 0.82)
const PRICE_SHORT := Color(1.0, 0.55, 0.55)
const BAR_BACK := Color(0.14, 0.1, 0.2, 0.7)
const BAR_DAMAGE := Color(1.0, 0.62, 0.45)
const BAR_RANGE := Color(0.55, 0.85, 1.0)

## Lo que muestra (lo pone configure()): "item" (AbilityIcons.draw_item) o "effect"/"slot"
## para habilidades; price (0 = gratis), free_label, bought, equipped, unaffordable;
## damage y reach (0..1, armas), extra ("+25", escudos), charges/max_charges (habilidades).
var _data := {}
var _key := ""


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = SIZE
	text = ""


func configure(data: Dictionary) -> void:
	var key := str(data)
	if key == _key:
		return
	_key = key
	var was_state := [_data.get("bought", false), _data.get("equipped", false), _data.get("unaffordable", false)]
	_data = data
	disabled = data.get("unaffordable", false)
	tooltip_text = data.get("name", "")
	# Atenuada si no alcanza (se ve igual, más apagada).
	modulate = Color(1, 1, 1, 0.55) if disabled else Color.WHITE
	var state := [data.get("bought", false), data.get("equipped", false), data.get("unaffordable", false)]
	if state != was_state or not has_theme_stylebox_override("normal"):
		_apply_style()
	queue_redraw()


func _apply_style() -> void:
	var bought: bool = _data.get("bought", false)
	var equipped: bool = _data.get("equipped", false)
	var base := CARD_BOUGHT if bought else CARD_COLOR
	var border := ACCENT if bought else (EQUIPPED if equipped else Color.TRANSPARENT)
	var width := 4 if bought or equipped else 0
	add_theme_stylebox_override("normal", _box(base, border, width))
	add_theme_stylebox_override("hover", _box(base.lightened(0.08) if bought else CARD_HOVER, border, width))
	add_theme_stylebox_override("pressed", _box(CARD_HOVER.lightened(0.1), border, width))
	add_theme_stylebox_override("disabled", _box(CARD_DIM, Color.TRANSPARENT, 0))


static func _box(color: Color, border: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(16)
	box.border_color = border
	box.set_border_width_all(width)
	return box


func _draw() -> void:
	if _data.is_empty():
		return
	var dim: bool = _data.get("unaffordable", false)
	var w := size.x
	var icon_c := Vector2(w * 0.5, 40.0)

	if _data.has("effect"):
		var slot: String = _data.get("slot", "C")
		AbilityIcons.button_base(self, icon_c, ICON_RADIUS + 4.0, AbilityIcons.SLOT_COLORS.get(slot, ACCENT))
		AbilityIcons.draw_icon(self, _data["effect"], icon_c, ICON_RADIUS * 0.72)
		# Tecla en un circulito arriba a la izquierda.
		draw_circle(Vector2(18, 18), 12.0, AbilityIcons.OUTLINE)
		AbilityIcons.text(self, slot, Vector2(18, 17), 18, TEXT)
	else:
		AbilityIcons.draw_item(self, _data.get("item", ""), icon_c, ICON_RADIUS)

	# Fila de información bajo el icono.
	var info_y := 78.0
	if _data.has("damage"):
		_bar(Vector2(w * 0.5 - 52, info_y - 6), _data["damage"], BAR_DAMAGE, "star")
		_bar(Vector2(w * 0.5 - 52, info_y + 6), _data["reach"], BAR_RANGE, "arrow")
	elif _data.has("charges"):
		var n: int = _data["max_charges"]
		for i in n:
			var p := Vector2(w * 0.5 + (i - (n - 1) * 0.5) * 18.0, info_y)
			draw_circle(p, 7.0, AbilityIcons.OUTLINE)
			draw_circle(p, 5.0, AbilityIcons.PIP_ON if i < _data["charges"] else AbilityIcons.PIP_OFF)
	elif _data.has("extra"):
		AbilityIcons.text(self, _data["extra"], Vector2(w * 0.5, info_y), 20, TEXT)

	# Precio al pie: croqueta + número (rojo si no alcanza), o «Gratis».
	var foot := Vector2(w * 0.5, size.y - 16.0)
	var price: int = _data.get("price", 0)
	if price <= 0:
		AbilityIcons.text(self, _data.get("free_label", "Gratis"), foot, 18, TEXT_DIM)
	else:
		var label := str(price)
		var tw := ThemeDB.fallback_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var start := foot.x - (tw + 22.0) * 0.5
		AbilityIcons.draw_item(self, "coin", Vector2(start + 8.0, foot.y), 8.0)
		AbilityIcons.text(self, label, Vector2(start + 22.0 + tw * 0.5, foot.y), 20, PRICE_SHORT if dim else TEXT)

	# Distintivo de la esquina: ✓ equipado, flecha = comprado en esta ronda (tocar devuelve).
	var badge := Vector2(w - 18.0, 18.0)
	if _data.get("bought", false):
		draw_circle(badge, 13.0, AbilityIcons.OUTLINE)
		draw_circle(badge, 11.0, ACCENT)
		draw_arc(badge, 5.5, -PI * 0.1, PI * 1.25, 12, TEXT, 2.5, true)
		draw_colored_polygon(PackedVector2Array([badge + Vector2(-9, -2), badge + Vector2(-3, -2), badge + Vector2(-6, 3)]), TEXT)
	elif _data.get("equipped", false):
		draw_circle(badge, 13.0, AbilityIcons.OUTLINE)
		draw_circle(badge, 11.0, EQUIPPED)
		draw_polyline(PackedVector2Array([badge + Vector2(-5, 0), badge + Vector2(-1, 4), badge + Vector2(6, -4)]), TEXT, 3.0, true)


## Barrita de estadística (0..1) con su iconito: estrella = daño, flecha = alcance.
func _bar(pos: Vector2, value: float, color: Color, glyph: String) -> void:
	var g := pos + Vector2(6, 0)
	if glyph == "star":
		AbilityIcons._star(self, g, 6.0, color)
	else:
		draw_line(g + Vector2(-6, 0), g + Vector2(5, 0), color, 3.0, true)
		draw_colored_polygon(PackedVector2Array([g + Vector2(7, 0), g + Vector2(2, -4), g + Vector2(2, 4)]), color)
	var r := Rect2(pos + Vector2(18, -4), Vector2(86, 8))
	draw_rect(r, BAR_BACK)
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(value, 0.05, 1.0), r.size.y)), color)
