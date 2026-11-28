extends SceneTree
## Genera los iconos del lanzador en ui/icon/ a partir del retrato de Mochi.
## Uso (con ventana, no headless):
##   Godot --path . -s <ruta absoluta>/tools/render_icon.gd
## Salen: icon.png (1024, icono del proyecto), icon_192.png (lanzador clásico de Android),
## icon_background.png e icon_foreground.png (432, icono adaptativo de Android 8+).

const OUT := "res://ui/icon/"
const SIZE := 1024
const TOP := Color(0.7, 0.5, 1.0)
const BOTTOM := Color(1.0, 0.62, 0.76)

var _viewport: SubViewport
var _canvas: Control
var _mode := "full"  # "full", "background", "foreground"
var _portrait: Texture2D


func _initialize() -> void:
	_portrait = load("res://pawtners/portraits/mochi.png")
	# Se dibuja en un SubViewport del tamaño exacto (la ventana puede quedar limitada por la pantalla).
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(SIZE, SIZE)
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(_viewport)
	_canvas = Control.new()
	_canvas.size = Vector2(SIZE, SIZE)
	_canvas.draw.connect(_draw_icon)
	_viewport.add_child(_canvas)
	_run.call_deferred()


func _run() -> void:
	var full := await _capture("full")
	full.save_png(OUT + "icon.png")
	var small := full.duplicate() as Image
	small.resize(192, 192, Image.INTERPOLATE_LANCZOS)
	small.save_png(OUT + "icon_192.png")
	var bg := await _capture("background")
	bg.resize(432, 432, Image.INTERPOLATE_LANCZOS)
	bg.save_png(OUT + "icon_background.png")
	var fg := await _capture("foreground")
	fg.resize(432, 432, Image.INTERPOLATE_LANCZOS)
	fg.save_png(OUT + "icon_foreground.png")
	print("iconos generados en ", OUT)
	quit()


func _capture(mode: String) -> Image:
	_mode = mode
	_canvas.queue_redraw()
	for i in 3:
		await process_frame
	var img := _viewport.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _draw_icon() -> void:
	var s := float(SIZE)
	if _mode != "foreground":
		# Degradado lila → rosa, un brillo en el centro y patitas suaves.
		_canvas.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s, 0), Vector2(s, s), Vector2(0, s)]),
			PackedColorArray([TOP, TOP, BOTTOM, BOTTOM]))
		for i in 6:
			_canvas.draw_circle(Vector2(s * 0.5, s * 0.52), s * (0.42 - i * 0.05), Color(1, 1, 1, 0.035))
		var paws := [Vector3(0.14, 0.16, -0.4), Vector3(0.84, 0.13, 0.3), Vector3(0.1, 0.8, 0.2),
			Vector3(0.88, 0.84, -0.3), Vector3(0.5, 0.07, 0.1), Vector3(0.3, 0.93, -0.2), Vector3(0.72, 0.93, 0.4)]
		for p: Vector3 in paws:
			_canvas.draw_set_transform(Vector2(p.x, p.y) * s, p.z, Vector2.ONE)
			AbilityIcons.paw(_canvas, Vector2.ZERO, s * 0.05, Color(1, 1, 1, 0.22))
		_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _mode != "background":
		# Cabeza de Mochi con el borde inferior del retrato pegado al borde del icono (ahí el
		# cuerpo queda cortado y lo tapa la máscara del sistema). En el adaptativo, la cara cae
		# dentro de la zona segura (66 % central), que se ve con cualquier forma de máscara.
		var head := s * (0.9 if _mode == "full" else 0.6)
		# Adaptativo: el borde inferior queda justo fuera de la zona visible (0,833 del lienzo).
		var bottom := s if _mode == "full" else s * 0.87
		var rect := Rect2(Vector2((s - head) * 0.5, bottom - head), Vector2(head, head))
		_canvas.draw_texture_rect(_portrait, rect, false)
