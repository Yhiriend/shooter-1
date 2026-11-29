class_name UiKit
extends RefCounted
## Componentes y estilo de la interfaz de Pawtners (ver la skill ui-expert): paleta lila,
## esquinas muy redondeadas, relieve con borde inferior oscuro, texto en negrita con contorno
## e iconos dibujados por código (UiIcons). Las pantallas usan estos componentes en vez de
## crear estilos a mano, para que todo se vea igual.

const BG := Color(0.165, 0.12, 0.29)
const BG_TOP := Color(0.24, 0.16, 0.42)
const PRIMARY := Color(0.6, 0.36, 0.96)
const PRIMARY_LIGHT := Color(0.7, 0.5, 1.0)
const PRIMARY_DARK := Color(0.36, 0.18, 0.66)
const SECONDARY := Color(0.29, 0.2, 0.5)
const SECONDARY_BORDER := Color(0.45, 0.33, 0.72)
const PILL := Color(0.14, 0.09, 0.27, 0.88)
const OUTLINE := Color(0.11, 0.07, 0.2)
const ACCENT := Color(0.78, 0.6, 1.0)
const GOLD := Color(1.0, 0.77, 0.24)
const TEXT := Color(1, 1, 1)
const TEXT_SOFT := Color(0.86, 0.82, 0.95)
const SHADE := Color(0.04, 0.02, 0.09, 0.72)

## Tamaños de letra en negrita que usa la interfaz durante la partida (pausa, ajustes,
## tienda), por grosor de contorno: Warmup los rasteriza antes de jugar.
const BOLD_FONT_JOBS := {
	0: [16, 17, 18, 19, 20, 21, 22, 24, 26, 28, 30, 34, 38, 44],
	6: [22, 24, 26, 28, 34],
	8: [38, 44],
}

static var _bold: FontVariation


## Fuente base en negrita (FontVariation: no hace falta otro archivo de fuente).
static func bold_font() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.9
	return _bold


static func box(color: Color, radius: int, border := Color.TRANSPARENT, border_width := 0,
		bottom := 0, shadow := 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.border_color = border
	b.set_border_width_all(border_width)
	if bottom > 0:
		b.border_width_bottom = bottom
	if shadow > 0:
		b.shadow_color = Color(0.05, 0.02, 0.12, 0.45)
		b.shadow_size = shadow
		b.shadow_offset = Vector2(0, shadow * 0.5)
	b.anti_aliasing = true
	return b


## Botón grande de la acción principal (uno por pantalla): lila vivo con relieve, icono a la
## izquierda tras una línea divisoria, texto en negrita y flecha.
static func primary_button(text: String, icon: String, action: Callable) -> KitButton:
	var b := KitButton.new()
	b.setup(text, icon, KitButton.Kind.PRIMARY, action)
	b.custom_minimum_size = Vector2(560, 104)
	return b


## Botón secundario: lila oscuro con borde claro, icono, texto y flecha.
static func secondary_button(text: String, icon: String, action: Callable) -> KitButton:
	var b := KitButton.new()
	b.setup(text, icon, KitButton.Kind.SECONDARY, action)
	b.custom_minimum_size = Vector2(272, 84)
	return b


## Cuadrado redondeado con un icono, para esquinas (ajustes, información, pausa).
static func icon_button(icon: String, action: Callable) -> KitButton:
	var b := KitButton.new()
	b.setup("", icon, KitButton.Kind.SECONDARY, action)
	b.custom_minimum_size = Vector2(72, 72)
	return b


## Opción de un grupo (dificultad, calidad) o interruptor: texto centrado, sin flecha. Con
## `set_selected(true)` se pinta lila vivo; si no, lila oscuro.
static func choice_button(text: String, action: Callable, size := Vector2(190, 64)) -> KitButton:
	var b := KitButton.new()
	b.setup(text, "", KitButton.Kind.CHOICE, action)
	b.custom_minimum_size = size
	return b


## Píldora informativa: icono y texto sobre fondo lila muy oscuro.
static func pill(text: String, icon: String, size := 22) -> PanelContainer:
	var p := PanelContainer.new()
	var style := box(PILL, 40, SECONDARY_BORDER, 2)
	style.content_margin_left = 18
	style.content_margin_right = 22
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	p.add_child(row)
	if icon != "":
		row.add_child(icon_rect(icon, Vector2(30, 30), TEXT))
	row.add_child(label(text, size, TEXT))
	return p


## Etiqueta en negrita con contorno oscuro.
static func label(text: String, size: int, color := TEXT, outline := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", bold_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", OUTLINE)
		l.add_theme_constant_override("outline_size", outline)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## Título de un panel: grande, blanco, centrado y con contorno.
static func title(text: String, size := 44) -> Label:
	var l := label(text, size, TEXT, 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Encabezado de sección dentro de un panel (lila claro).
static func section(text: String, size := 22) -> Label:
	return label(text, size, ACCENT)


## Control pequeño que dibuja un icono de UiIcons (para meter en contenedores).
static func icon_rect(icon: String, size: Vector2, color := TEXT) -> Control:
	var c := Control.new()
	c.custom_minimum_size = size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: UiIcons.draw(c, icon, size * 0.5, minf(size.x, size.y) * 0.45, color))
	return c


## Fondo de panel modal (ajustes, información, pausa, tienda).
static func panel() -> StyleBoxFlat:
	return box(Color(BG, 0.97), 28, SECONDARY_BORDER, 3, 0, 18)


## Panel modal con márgenes interiores, listo para meterle una columna.
static func panel_container(margin_x := 36, margin_y := 26) -> PanelContainer:
	var p := PanelContainer.new()
	var style := panel()
	style.content_margin_left = margin_x
	style.content_margin_right = margin_x
	style.content_margin_top = margin_y
	style.content_margin_bottom = margin_y
	p.add_theme_stylebox_override("panel", style)
	return p


## Velo oscuro a pantalla completa detrás de un panel modal.
static func shade() -> ColorRect:
	var r := ColorRect.new()
	r.color = SHADE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


## Da el estilo de la interfaz a un HSlider: riel oscuro redondeado, parte llena lila y
## perilla blanca con borde.
static func style_slider(s: HSlider) -> void:
	var rail := box(PILL, 10, SECONDARY_BORDER, 2)
	rail.content_margin_top = 7
	rail.content_margin_bottom = 7
	s.add_theme_stylebox_override("slider", rail)
	var fill := box(PRIMARY, 10)
	fill.content_margin_top = 7
	fill.content_margin_bottom = 7
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.add_theme_icon_override("grabber", _knob(false))
	s.add_theme_icon_override("grabber_highlight", _knob(true))


static var _knobs := {}

static func _knob(highlight: bool) -> Texture2D:
	if _knobs.has(highlight):
		return _knobs[highlight]
	var n := 34
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) * 0.5 - Vector2(0.5, 0.5)
	for y in n:
		for x in n:
			var d := Vector2(x, y).distance_to(c)
			var col := Color(0, 0, 0, 0)
			if d <= 16.0:
				col = OUTLINE
			if d <= 13.0:
				col = PRIMARY_LIGHT if highlight else TEXT
			col.a *= clampf(16.5 - d, 0.0, 1.0)
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_knobs[highlight] = tex
	return tex


## Botón de la interfaz: el estilo (principal, secundario, de icono u opción) y el contenido
## dibujado. Los estilos se crean una vez; `set_selected` y `set_label` solo cambian estado.
class KitButton extends Button:
	enum Kind { PRIMARY, SECONDARY, CHOICE }

	var font_size := 0  ## 0 = el de su tipo
	var chevron := true  ## flecha › a la derecha (botones con texto e icono)
	var _text := ""
	var _icon := ""
	var _kind := Kind.SECONDARY
	var _selected := false
	var _styles_off: Array[StyleBox] = []
	var _styles_on: Array[StyleBox] = []

	func setup(text_value: String, icon: String, kind: Kind, action: Callable) -> void:
		_text = text_value
		_icon = icon
		_kind = kind
		focus_mode = Control.FOCUS_NONE
		text = ""
		var primary := kind == Kind.PRIMARY
		var radius := 34 if primary else (20 if kind == Kind.CHOICE else 26)
		_styles_off = _states(UiKit.PRIMARY if primary else UiKit.SECONDARY,
			UiKit.PRIMARY_DARK if primary else UiKit.SECONDARY_BORDER, radius)
		_styles_on = _states(UiKit.PRIMARY, UiKit.PRIMARY_DARK, radius) if kind == Kind.CHOICE else _styles_off
		_apply()
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		pressed.connect(func() -> void: Sfx.ui("click", -6.0))
		pressed.connect(action)

	## Estilos normal, hover, pressed y disabled. El borde inferior más grueso hace de
	## «canto»: al pulsar, el botón «baja».
	func _states(base: Color, border: Color, radius: int) -> Array[StyleBox]:
		var dim := UiKit.box(base.darkened(0.35), radius, border.darkened(0.3), 3, 9, 0)
		return [UiKit.box(base, radius, border, 3, 9, 10), UiKit.box(base.lightened(0.08), radius, border, 3, 9, 10),
			UiKit.box(base.darkened(0.06), radius, border, 3, 4, 4), dim]

	func _apply() -> void:
		var s := _styles_on if _selected else _styles_off
		add_theme_stylebox_override("normal", s[0])
		add_theme_stylebox_override("hover", s[1])
		add_theme_stylebox_override("pressed", s[2])
		add_theme_stylebox_override("disabled", s[3])

	func set_selected(on: bool) -> void:
		if on == _selected:
			return
		_selected = on
		_apply()
		queue_redraw()

	func set_label(value: String) -> void:
		if value == _text:
			return
		_text = value
		queue_redraw()

	func _draw() -> void:
		var h := size.y
		var down := 4.0 if is_pressed() else 0.0
		var primary := _kind == Kind.PRIMARY
		var icon_size := h * (0.3 if primary else 0.24)
		var alpha := 0.5 if disabled else 1.0
		if _text == "":
			UiIcons.draw(self, _icon, size * 0.5 + Vector2(0, down - 2), icon_size * 1.1, Color(1, 1, 1, alpha))
			return
		var font := UiKit.bold_font()
		var fs := font_size if font_size > 0 else (34 if primary else (24 if _kind == Kind.CHOICE else 28))
		var cy := h * 0.5 - 3.0 + down
		if _kind == Kind.CHOICE:
			var w := font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var b := Vector2((size.x - w) * 0.5, cy + fs * 0.36)
			draw_string_outline(font, b + Vector2(0, 2), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(UiKit.OUTLINE, 0.5 * alpha))
			draw_string(font, b, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiKit.TEXT, alpha))
			return
		var x := h * 0.45
		if _icon != "":
			UiIcons.draw(self, _icon, Vector2(x + icon_size, cy), icon_size, Color(1, 1, 1, alpha))
			x += icon_size * 2.0 + 16.0
			if primary:
				draw_line(Vector2(x, h * 0.26 + down), Vector2(x, h * 0.66 + down), Color(1, 1, 1, 0.45), 2.0)
				x += 22.0
		var baseline := Vector2(x, cy + fs * 0.36)
		draw_string_outline(font, baseline + Vector2(0, 2), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(UiKit.OUTLINE, 0.5 * alpha))
		draw_string(font, baseline, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiKit.TEXT, alpha))
		if chevron:
			UiIcons.draw(self, "chevron", Vector2(size.x - h * 0.42, cy), h * 0.12, Color(1, 1, 1, 0.75 * alpha))
