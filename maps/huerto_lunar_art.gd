class_name HuertoLunarArt
extends RefCounted
## Arte de Huerto Lunar, generado por código sobre la misma cuadrícula del greybox.
## Solo es visual: las colisiones, la visión y la navegación siguen saliendo de
## HuertoLunar.LAYOUT (ahí no se toca nada al cambiar el arte).
##
## Cada zona tiene su estilo:
##   - Campo: césped con caminos de arena por las rutas reales (spawns → pasillos → macetas).
##   - Macetas A y B: tierra arada con surcos, borde lila y su letra. A es el patio de
##     flores (macetones y jardineras) y B el huerto de zanahorias (cajas).
##   - Centro, invernadero: baldosas claras; sus paredes son jardineras con tomateras.
##   - Spawns: tarima de madera con alfombra del color del equipo y una huella.
##   - Coberturas altas: setos (tramos largos), cajas apiladas, pajares o macetones.
##   - Coberturas bajas: pacas de heno, jardineras de flores o cajas de zanahorias.
##   - Valla de tablas con postes; fuera, césped con árboles, arbustos y flores.
## Todo se junta en pocas mallas con colores por vértice (pocas llamadas de dibujo en móvil).

const SEED := 20261128
## Tamaño (m) de los bloques en que se parte el arte para que la cámara descarte lo que no ve.
const CHUNK_SIZE := 8.0

# Paleta: pastel cálido; lo saturado queda para equipos, habilidades y la Semilla Lunar.
const GRASS := Color(0.66, 0.82, 0.5)
const GRASS_OUTSIDE := Color(0.6, 0.77, 0.46)
const SAND := Color(0.95, 0.84, 0.64)
const STONE_GROUT := Color(0.66, 0.6, 0.78)
const SITE_EDGE := Color(0.72, 0.56, 0.95)
const SITE_LETTER := Color(0.98, 0.96, 1.0)
const SOIL := Color(0.6, 0.42, 0.3)
const SOIL_RIDGE := Color(0.68, 0.49, 0.35)
const GH_TILE := Color(0.8, 0.92, 0.85)
const GH_GROUT := Color(0.62, 0.8, 0.7)
const WOOD := Color(0.76, 0.56, 0.38)
const WOOD_DARK := Color(0.6, 0.42, 0.28)
const WOOD_LIGHT := Color(0.86, 0.68, 0.48)
const DECK := Color(0.82, 0.65, 0.46)
const HEDGE := Color(0.36, 0.6, 0.34)
const HEDGE_LIGHT := Color(0.46, 0.7, 0.4)
const LEAF := Color(0.42, 0.68, 0.36)
const HAY := Color(0.96, 0.83, 0.45)
const HAY_DARK := Color(0.85, 0.7, 0.34)
const POT := Color(0.86, 0.5, 0.36)
const CARROT := Color(1.0, 0.56, 0.2)
const TOMATO := Color(0.95, 0.32, 0.28)
const TRUNK := Color(0.55, 0.38, 0.26)
const FLOWER_COLORS: Array[Color] = [
	Color(1.0, 0.62, 0.72), Color(1.0, 0.95, 0.6), Color(0.98, 0.98, 1.0),
	Color(0.8, 0.66, 1.0), Color(1.0, 0.72, 0.45),
]

## Terreno de fuera: cuánto se extiende más allá de la valla.
const OUTSIDE_MARGIN := 26.0
## Los árboles del lado de la cámara (sur) quedan más lejos para no tapar el juego.
const TREE_MIN_GAP := 2.5
const TREE_MIN_GAP_SOUTH := 6.0

var _map: HuertoLunar
var _rng := RandomNumberGenerator.new()
## Mallas por capa: sólidos (proyectan sombra) y suelo/calcos (no la proyectan).
var _solid := SurfaceTool.new()
var _ground := SurfaceTool.new()
var _sphere_verts := PackedVector3Array()
var _path_cells := {}


func build(map: HuertoLunar) -> void:
	_map = map
	_rng.seed = SEED
	_solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	_prepare_sphere()
	_mark_paths()

	_build_ground()
	_build_site_letters()
	_build_spawn_rugs()
	_build_fence()
	_build_high_covers()
	_build_low_covers()
	_build_edge_flowers()
	_build_outside()

	_commit(_ground, "ArtGround", false)
	_commit(_solid, "ArtProps", true)


func _commit(st: SurfaceTool, node_name: String, shadows: bool) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.92
	# Sin descarte de caras: así no importa el orden de los vértices de cada primitiva.
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# En bloques de CHUNK_SIZE × CHUNK_SIZE m: así la cámara descarta lo que no ve (el mapa
	# entero más el terreno de fuera es mucho más grande que lo que cabe en pantalla).
	var arrays := st.commit_to_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	# Triángulos de cada bloque (los Packed*Array se copian por valor, así que primero se
	# reparten índices en Arrays y al final se arma cada malla de una vez).
	var chunks := {}  # Vector2i -> Array[int] (primer vértice de cada triángulo)
	for t in range(0, verts.size(), 3):
		var c := (verts[t] + verts[t + 1] + verts[t + 2]) / 3.0
		var key := Vector2i(floori(c.x / CHUNK_SIZE), floori(c.z / CHUNK_SIZE))
		if not chunks.has(key):
			chunks[key] = []
		(chunks[key] as Array).append(t)
	var parent := Node3D.new()
	parent.name = node_name
	_map.add_child(parent)
	for key: Vector2i in chunks:
		var tris: Array = chunks[key]
		var cv := PackedVector3Array()
		var cn := PackedVector3Array()
		var cc := PackedColorArray()
		cv.resize(tris.size() * 3)
		cn.resize(tris.size() * 3)
		cc.resize(tris.size() * 3)
		var i := 0
		for t: int in tris:
			for k in 3:
				cv[i] = verts[t + k]
				cn[i] = normals[t + k]
				cc[i] = colors[t + k]
				i += 1
		var surface := []
		surface.resize(Mesh.ARRAY_MAX)
		surface[Mesh.ARRAY_VERTEX] = cv
		surface[Mesh.ARRAY_NORMAL] = cn
		surface[Mesh.ARRAY_COLOR] = cc
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d_%d" % [node_name, key.x, key.y]
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


# --- Ayudas de la cuadrícula ---

func _ch(col: int, row: int) -> String:
	return _map.cell_char(Vector2i(col, row))


func _center(col: int, row: int) -> Vector3:
	return _map.cell_to_world(col, row)


func _jitter(c: Color, amount: float) -> Color:
	var k := 1.0 + _rng.randf_range(-amount, amount)
	return Color(c.r * k, c.g * k, c.b * k)


## Celdas por las que pasan las rutas principales (de spawns a macetas y al centro),
## ensanchadas a 3 m. Ahí el césped se vuelve camino de arena.
func _mark_paths() -> void:
	var routes := [["a", "A"], ["a", "B"], ["a", "M"], ["d", "A"], ["d", "B"], ["d", "M"]]
	for r in routes:
		var path := _map.find_path(_map.zone_center(r[0]), _map.zone_center(r[1]))
		for p in path:
			var cell := _map.world_to_cell(p)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					_path_cells[cell + Vector2i(dx, dy)] = true


# --- Suelo ---

func _build_ground() -> void:
	# Terreno exterior: una gran superficie de césped por debajo del área de juego.
	var half := Vector2(_map.cols * 0.5 + OUTSIDE_MARGIN, _map.rows * 0.5 + OUTSIDE_MARGIN)
	_quad(_ground, Vector3(0, -0.03, 0), half.x * 2.0, half.y * 2.0, GRASS_OUTSIDE)
	for row in _map.rows:
		for col in _map.cols:
			var ch := _ch(col, row)
			var c := _center(col, row)
			match ch:
				"A", "B":
					# Las dos macetas con tierra arada: el suelo de sembrar se reconoce igual en ambas.
					_soil(c, row)
					_site_edges(col, row, ch)
				"M":
					_tile(c, GH_GROUT, _jitter(GH_TILE, 0.02), 0.94)
				"a", "d":
					_planks(c, col, row)
				"#", ":" when _site_neighbour(col, row) != "":
					# Cobertura dentro de una maceta: debajo, la misma tierra arada.
					_soil(c, row)
				_:
					var base := SAND if _path_cells.has(Vector2i(col, row)) and ch == "." else GRASS
					# Damero suave: ayuda a leer distancias sin distraer.
					var checker := 0.025 if (col + row) % 2 == 0 else -0.025
					var color := _jitter(base, 0.03)
					color = Color(color.r * (1.0 + checker), color.g * (1.0 + checker), color.b * (1.0 + checker))
					_quad(_ground, c, 1.0, 1.0, color)


## «A» o «B» si alguna celda vecina (en cruz) es de esa maceta.
func _site_neighbour(col: int, row: int) -> String:
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var ch := _ch(col + d.x, row + d.y)
		if ch == "A" or ch == "B":
			return ch
	return ""


## Baldosa con junta: base oscura y losa interior más clara.
func _tile(c: Vector3, grout: Color, face: Color, inset: float) -> void:
	_quad(_ground, c, 1.0, 1.0, grout)
	_quad(_ground, c + Vector3.UP * 0.004, inset, inset, face)


## Tierra arada: surcos a lo ancho (cada fila alterna caballón y surco).
func _soil(c: Vector3, row: int) -> void:
	_quad(_ground, c, 1.0, 1.0, _jitter(SOIL, 0.03))
	for k in 2:
		var z := c.z - 0.25 + k * 0.5
		_box(_ground, Vector3(c.x, 0.02, z), Vector3(1.0, 0.04, 0.22), _jitter(SOIL_RIDGE, 0.03))


## Borde lila en el contorno de la maceta: deja claro dónde se puede sembrar.
func _site_edges(col: int, row: int, site: String) -> void:
	var c := _center(col, row) + Vector3.UP * 0.008
	var w := 0.14
	if _ch(col, row - 1) != site and not _map.is_cell_solid(Vector2i(col, row - 1)):
		_quad(_ground, c + Vector3(0, 0, -0.5 + w * 0.5), 1.0, w, SITE_EDGE)
	if _ch(col, row + 1) != site and not _map.is_cell_solid(Vector2i(col, row + 1)):
		_quad(_ground, c + Vector3(0, 0, 0.5 - w * 0.5), 1.0, w, SITE_EDGE)
	if _ch(col - 1, row) != site and not _map.is_cell_solid(Vector2i(col - 1, row)):
		_quad(_ground, c + Vector3(-0.5 + w * 0.5, 0, 0), w, 1.0, SITE_EDGE)
	if _ch(col + 1, row) != site and not _map.is_cell_solid(Vector2i(col + 1, row)):
		_quad(_ground, c + Vector3(0.5 - w * 0.5, 0, 0), w, 1.0, SITE_EDGE)


## Tarima de los spawns: 4 tablas por celda, a lo largo, con tonos alternos.
func _planks(c: Vector3, col: int, row: int) -> void:
	_quad(_ground, c, 1.0, 1.0, WOOD_DARK)
	for k in 4:
		var z := c.z - 0.375 + k * 0.25
		var tone := DECK if (k + col / 3) % 2 == 0 else WOOD_LIGHT
		_quad(_ground, Vector3(c.x, 0.004, z), 1.0, 0.22, _jitter(tone, 0.03))


## Letras grandes pintadas en el suelo de cada maceta.
func _build_site_letters() -> void:
	for site in ["A", "B"]:
		# Por encima de los surcos de la tierra arada (0,04 m).
		var c := _map.zone_center(site) + Vector3(0, 0.05, 1.5)
		var h := 2.4
		var t := 0.42
		if site == "A":
			# Dos trazos inclinados y el travesaño.
			var lean := atan2(0.55, h)
			_box(_ground, c + Vector3(-0.55, 0, 0), Vector3(t, 0.01, h * 1.02), SITE_LETTER, -lean)
			_box(_ground, c + Vector3(0.55, 0, 0), Vector3(t, 0.01, h * 1.02), SITE_LETTER, lean)
			_box(_ground, c + Vector3(0, 0, 0.25), Vector3(1.2, 0.01, t * 0.9), SITE_LETTER)
		else:
			_box(_ground, c + Vector3(-0.6, 0, 0), Vector3(t, 0.01, h), SITE_LETTER)
			for z in [-h * 0.5 + t * 0.5, 0.0, h * 0.5 - t * 0.5]:
				_box(_ground, c + Vector3(-0.05, 0, z), Vector3(1.1, 0.01, t), SITE_LETTER)
			_box(_ground, c + Vector3(0.55, 0, -h * 0.25), Vector3(t, 0.01, h * 0.5 - t), SITE_LETTER)
			_box(_ground, c + Vector3(0.6, 0, h * 0.25), Vector3(t, 0.01, h * 0.5 - t), SITE_LETTER)


## Alfombra del color del equipo sobre la tarima, con una huella en el centro.
func _build_spawn_rugs() -> void:
	for zone in ["d", "a"]:
		var color := HuertoLunar.COLOR_DEF if zone == "d" else HuertoLunar.COLOR_ATK
		var min_c := Vector2i(999, 999)
		var max_c := Vector2i(-1, -1)
		for row in _map.rows:
			for col in _map.cols:
				if _ch(col, row) == zone:
					min_c = Vector2i(mini(min_c.x, col), mini(min_c.y, row))
					max_c = Vector2i(maxi(max_c.x, col), maxi(max_c.y, row))
		var a := _center(min_c.x, min_c.y)
		var b := _center(max_c.x, max_c.y)
		var mid := (a + b) * 0.5 + Vector3.UP * 0.01
		var size := Vector2(b.x - a.x + 1.0, b.z - a.z + 1.0) - Vector2(1.2, 0.8)
		_quad(_ground, mid, size.x, size.y, color.darkened(0.12))
		_quad(_ground, mid + Vector3.UP * 0.002, size.x - 0.3, size.y - 0.3, color)
		_paw(mid + Vector3.UP * 0.004, 0.55, color.lightened(0.45))


func _paw(c: Vector3, s: float, color: Color) -> void:
	_disc(_ground, c + Vector3(0, 0, 0.15) * s, 0.42 * s, color)
	for i in 4:
		var x := (-0.6 + i * 0.4) * s
		var z := (-0.45 - (0.12 if i == 1 or i == 2 else 0.0)) * s
		_disc(_ground, c + Vector3(x, 0, z), 0.17 * s, color)


# --- Valla ---

func _build_fence() -> void:
	var h := HuertoLunar.FENCE_HEIGHT
	for row in _map.rows:
		for col in _map.cols:
			if _ch(col, row) != "W":
				continue
			var c := _center(col, row)
			# Tablas: dos por celda con tonos alternos y alturas apenas distintas.
			var along_x := row == 0 or row == _map.rows - 1
			for k in 2:
				var off := -0.25 + k * 0.5
				var ph := h - 0.06 + _rng.randf_range(0.0, 0.08)
				var pc := c + (Vector3(off, 0, 0) if along_x else Vector3(0, 0, off))
				var size := Vector3(0.48, ph, 0.9) if along_x else Vector3(0.9, ph, 0.48)
				_box(_solid, pc + Vector3.UP * ph * 0.5, size, _jitter(WOOD if (col + row + k) % 2 == 0 else WOOD_LIGHT, 0.04))
			# Travesaño y postes cada 2 celdas.
			var rail := Vector3(1.0, 0.12, 1.02) if along_x else Vector3(1.02, 0.12, 1.0)
			_box(_solid, c + Vector3.UP * (h * 0.62), rail, WOOD_DARK)
			if (col + row) % 2 == 0:
				_box(_solid, c + Vector3.UP * (h + 0.12) * 0.5, Vector3(0.3, h + 0.12, 1.06) if along_x else Vector3(1.06, h + 0.12, 0.3), WOOD_DARK)
				_box(_solid, c + Vector3.UP * (h + 0.15), Vector3(0.36, 0.06, 1.1) if along_x else Vector3(1.1, 0.06, 0.36), WOOD_LIGHT)


# --- Coberturas ---

## Agrupa las coberturas altas en bloques conectados y elige un estilo por bloque.
func _build_high_covers() -> void:
	var seen := {}
	var gh := _greenhouse_rect().grow(2)
	for row in _map.rows:
		for col in _map.cols:
			var cell := Vector2i(col, row)
			if _ch(col, row) != "#" or seen.has(cell):
				continue
			var group := _flood(cell, "#", seen)
			var near_gh := false
			for g in group:
				if gh.has_point(g):
					near_gh = true
			if group.size() >= 2:
				for g in group:
					if near_gh:
						_planter_wall(g, group)
					else:
						_hedge(g, group)
			else:
				_single_high(cell)


func _greenhouse_rect() -> Rect2i:
	var r := Rect2i()
	var first := true
	for row in _map.rows:
		for col in _map.cols:
			if _ch(col, row) == "M":
				if first:
					r = Rect2i(col, row, 1, 1)
					first = false
				else:
					r = r.expand(Vector2i(col, row)).expand(Vector2i(col + 1, row + 1))
	return r


func _flood(start: Vector2i, ch: String, seen: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var stack: Array[Vector2i] = [start]
	seen[start] = true
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		out.append(c)
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if not seen.has(n) and _map.cell_char(n) == ch:
				seen[n] = true
				stack.append(n)
	return out


## Caja que ocupa la celda y llega al borde por los lados que siguen el bloque.
func _cell_extent(cell: Vector2i, group: Array[Vector2i], inset: float) -> Array:
	var x0 := -0.5 + (0.0 if group.has(cell + Vector2i.LEFT) else inset)
	var x1 := 0.5 - (0.0 if group.has(cell + Vector2i.RIGHT) else inset)
	var z0 := -0.5 + (0.0 if group.has(cell + Vector2i.UP) else inset)
	var z1 := 0.5 - (0.0 if group.has(cell + Vector2i.DOWN) else inset)
	return [Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5), Vector2(x1 - x0, z1 - z0)]


func _hedge(cell: Vector2i, group: Array[Vector2i]) -> void:
	var c := _center(cell.x, cell.y)
	var ext := _cell_extent(cell, group, 0.05)
	var off: Vector3 = ext[0]
	var size: Vector2 = ext[1]
	var h := HuertoLunar.HIGH_COVER_HEIGHT - 0.2
	_box(_solid, c + off + Vector3.UP * h * 0.5, Vector3(size.x, h, size.y), _jitter(HEDGE, 0.05))
	# Copa abultada: bolas de hojas encima.
	for k in 2:
		var p := c + off + Vector3(_rng.randf_range(-0.25, 0.25), h, _rng.randf_range(-0.25, 0.25))
		var r := _rng.randf_range(0.32, 0.42)
		_blob(_solid, p, Vector3(r, r * 0.7, r), _jitter(HEDGE_LIGHT, 0.06))
	if _rng.randf() < 0.35:
		var fp := c + Vector3(_rng.randf_range(-0.3, 0.3), h + 0.28, _rng.randf_range(-0.3, 0.3))
		_blob(_solid, fp, Vector3.ONE * 0.08, FLOWER_COLORS[_rng.randi() % FLOWER_COLORS.size()])


## Paredes del invernadero: jardinera de madera con tomateras.
func _planter_wall(cell: Vector2i, group: Array[Vector2i]) -> void:
	var c := _center(cell.x, cell.y)
	var ext := _cell_extent(cell, group, 0.04)
	var off: Vector3 = ext[0]
	var size: Vector2 = ext[1]
	var box_h := 0.7
	_box(_solid, c + off + Vector3.UP * box_h * 0.5, Vector3(size.x, box_h, size.y), _jitter(WOOD, 0.04))
	_box(_solid, c + off + Vector3.UP * box_h, Vector3(size.x + 0.04, 0.06, size.y + 0.04), WOOD_DARK)
	var leaves_h := HuertoLunar.HIGH_COVER_HEIGHT - box_h
	_box(_solid, c + off + Vector3.UP * (box_h + leaves_h * 0.5), Vector3(size.x * 0.86, leaves_h, size.y * 0.86), _jitter(LEAF, 0.06))
	for k in 2:
		var p := c + off + Vector3(_rng.randf_range(-0.25, 0.25), HuertoLunar.HIGH_COVER_HEIGHT, _rng.randf_range(-0.25, 0.25))
		_blob(_solid, p, Vector3(0.3, 0.22, 0.3), _jitter(LEAF.lightened(0.1), 0.06))
	for k in 3:
		var side := Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(box_h + 0.2, 1.5), _rng.randf_range(-0.4, 0.4))
		_blob(_solid, c + off + side, Vector3.ONE * 0.09, TOMATO)


## Cobertura alta suelta: según la zona, macetón, cajas apiladas o pajar.
func _single_high(cell: Vector2i) -> void:
	var c := _center(cell.x, cell.y)
	var zone := _zone_near(cell)
	match zone:
		"A", "M":
			# Macetón con arbolito.
			_cyl(_solid, c, 0.42, 0.75, POT, 10)
			_cyl(_solid, c + Vector3.UP * 0.75, 0.46, 0.1, POT.darkened(0.15), 10)
			_cyl(_solid, c + Vector3.UP * 0.8, 0.06, 0.4, TRUNK, 6)
			_blob(_solid, c + Vector3.UP * 1.35, Vector3(0.5, 0.42, 0.5), _jitter(LEAF, 0.05))
			if zone == "A":
				for k in 4:
					var a := k * TAU / 4.0 + 0.4
					_blob(_solid, c + Vector3(cos(a) * 0.38, 1.4, sin(a) * 0.38), Vector3.ONE * 0.09, FLOWER_COLORS[k % FLOWER_COLORS.size()])
		"B":
			_crate(c + Vector3(0, 0, 0), 0.9, 0.8, 0.0)
			_crate(c + Vector3(0.02, 0.8, 0.02), 0.78, 0.8, 0.25)
		_:
			# Pajar redondo.
			_cyl(_solid, c, 0.47, 1.1, _jitter(HAY, 0.04), 12)
			_blob(_solid, c + Vector3.UP * 1.1, Vector3(0.47, 0.5, 0.47), _jitter(HAY, 0.04))
			for y in [0.3, 0.75]:
				_cyl(_solid, c + Vector3.UP * y, 0.48, 0.07, HAY_DARK, 12)


func _build_low_covers() -> void:
	for row in _map.rows:
		for col in _map.cols:
			if _ch(col, row) != ":":
				continue
			var c := _center(col, row)
			var h := HuertoLunar.LOW_COVER_HEIGHT
			match _zone_near(Vector2i(col, row)):
				"A":
					# Jardinera de piedra con flores.
					_box(_solid, c + Vector3.UP * h * 0.4, Vector3(0.94, h * 0.8, 0.94), STONE_GROUT)
					_box(_solid, c + Vector3.UP * h * 0.82, Vector3(0.8, 0.06, 0.8), SOIL)
					for k in 6:
						var p := c + Vector3(_rng.randf_range(-0.3, 0.3), h * 0.92, _rng.randf_range(-0.3, 0.3))
						_blob(_solid, p, Vector3(0.12, 0.09, 0.12), FLOWER_COLORS[_rng.randi() % FLOWER_COLORS.size()])
				"B":
					# Caja de zanahorias.
					_crate(c, 0.92, h * 0.85, 0.0)
					for k in 4:
						var p := c + Vector3(-0.27 + k * 0.18, h * 0.85, _rng.randf_range(-0.15, 0.15))
						_cyl(_solid, p, 0.06, 0.1, CARROT, 6)
						_blob(_solid, p + Vector3.UP * 0.16, Vector3(0.06, 0.1, 0.06), LEAF)
				_:
					# Paca de heno.
					_box(_solid, c + Vector3.UP * h * 0.5, Vector3(0.96, h, 0.8), _jitter(HAY, 0.04))
					for x in [-0.25, 0.25]:
						_box(_solid, c + Vector3(x, h * 0.5, 0), Vector3(0.06, h + 0.01, 0.82), HAY_DARK)


## Caja de madera con tablas y marco más oscuro.
func _crate(base: Vector3, size: float, h: float, yaw: float) -> void:
	_box(_solid, base + Vector3.UP * h * 0.5, Vector3(size, h, size), _jitter(WOOD_LIGHT, 0.04), yaw)
	var b := Basis(Vector3.UP, yaw)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var off := b * Vector3(x * (size * 0.5 - 0.04), 0, z * (size * 0.5 - 0.04))
			_box(_solid, base + off + Vector3.UP * h * 0.5, Vector3(0.1, h + 0.01, 0.1), WOOD_DARK, yaw)
	_box(_solid, base + Vector3.UP * h * 0.5, Vector3(size + 0.01, 0.1, size + 0.01), WOOD_DARK, yaw)


## Zona más cercana a una celda («A», «B», «M» o «» si es campo), mirando 2 celdas alrededor.
func _zone_near(cell: Vector2i) -> String:
	for r in range(0, 3):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var ch := _map.cell_char(cell + Vector2i(dx, dy))
				if ch == "A" or ch == "B" or ch == "M":
					return ch
	return ""


# --- Detalles ---

## Florecitas y matas bajas (sin colisión) junto a la valla y las coberturas del campo.
## Son pequeñas y planas para no confundirse con coberturas.
func _build_edge_flowers() -> void:
	for row in _map.rows:
		for col in _map.cols:
			var cell := Vector2i(col, row)
			if _ch(col, row) != "." or _path_cells.has(cell):
				continue
			var near_wall := false
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if _map.is_cell_solid(cell + d):
					near_wall = true
			if not near_wall or _rng.randf() > 0.3:
				continue
			var c := _center(col, row)
			for k in _rng.randi_range(1, 2):
				var p := c + Vector3(_rng.randf_range(-0.4, 0.4), 0.0, _rng.randf_range(-0.4, 0.4))
				_disc(_ground, p + Vector3.UP * 0.006, 0.09, FLOWER_COLORS[_rng.randi() % FLOWER_COLORS.size()])
				_disc(_ground, p + Vector3.UP * 0.008, 0.035, Color(1.0, 0.9, 0.4))


## Fuera de la valla: árboles, arbustos y flores en una franja alrededor del mapa.
func _build_outside() -> void:
	var half := Vector2(_map.cols * 0.5, _map.rows * 0.5)
	var placed: Array[Vector2] = []
	var attempts := 0
	while placed.size() < 90 and attempts < 3000:
		attempts += 1
		var p := Vector2(_rng.randf_range(-half.x - OUTSIDE_MARGIN + 2, half.x + OUTSIDE_MARGIN - 2),
			_rng.randf_range(-half.y - OUTSIDE_MARGIN + 2, half.y + OUTSIDE_MARGIN - 2))
		var gap_x := absf(p.x) - half.x
		var gap_z := p.y - half.y if p.y > 0.0 else -p.y - half.y
		var min_gap := TREE_MIN_GAP_SOUTH if p.y > 0.0 and gap_z > gap_x else TREE_MIN_GAP
		if maxf(gap_x, gap_z) < min_gap:
			continue
		var ok := true
		for q in placed:
			if q.distance_to(p) < 2.6:
				ok = false
				break
		if not ok:
			continue
		placed.append(p)
		_tree(Vector3(p.x, 0, p.y))
	# Arbustos y flores, más cerca de la valla (bajos: no tapan).
	for i in 160:
		var side := _rng.randi() % 4
		var gap := _rng.randf_range(0.8, 6.0)
		var p: Vector3
		match side:
			0: p = Vector3(_rng.randf_range(-half.x, half.x), 0, -half.y - gap)
			1: p = Vector3(_rng.randf_range(-half.x, half.x), 0, half.y + gap)
			2: p = Vector3(-half.x - gap, 0, _rng.randf_range(-half.y, half.y))
			_: p = Vector3(half.x + gap, 0, _rng.randf_range(-half.y, half.y))
		if i % 3 == 0:
			var r := _rng.randf_range(0.35, 0.6)
			_blob(_solid, p + Vector3.UP * r * 0.5, Vector3(r, r * 0.75, r), _jitter(HEDGE_LIGHT, 0.08))
		else:
			_blob(_ground, p + Vector3.UP * 0.08, Vector3.ONE * 0.08, FLOWER_COLORS[_rng.randi() % FLOWER_COLORS.size()])


func _tree(base: Vector3) -> void:
	var h := _rng.randf_range(1.2, 1.8)
	_cyl(_solid, base, 0.18, h, TRUNK, 6)
	var green := _jitter(LEAF if _rng.randf() < 0.6 else HEDGE_LIGHT, 0.08)
	var r := _rng.randf_range(0.9, 1.3)
	_blob(_solid, base + Vector3.UP * (h + r * 0.6), Vector3(r, r * 0.85, r), green)
	for k in 2:
		var a := _rng.randf() * TAU
		var rr := r * _rng.randf_range(0.55, 0.7)
		_blob(_solid, base + Vector3(cos(a) * r * 0.55, h + r * 0.45, sin(a) * r * 0.55), Vector3(rr, rr * 0.85, rr), green.lightened(0.06))


# --- Primitivas con color por vértice ---

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal(n)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## Cuadrado plano mirando hacia arriba.
func _quad(st: SurfaceTool, c: Vector3, sx: float, sz: float, color: Color) -> void:
	var hx := sx * 0.5
	var hz := sz * 0.5
	var a := c + Vector3(-hx, 0, -hz)
	var b := c + Vector3(hx, 0, -hz)
	var d := c + Vector3(-hx, 0, hz)
	var e := c + Vector3(hx, 0, hz)
	_tri(st, a, b, e, Vector3.UP, color)
	_tri(st, a, e, d, Vector3.UP, color)


## Disco plano mirando hacia arriba.
func _disc(st: SurfaceTool, c: Vector3, r: float, color: Color) -> void:
	var n := 10
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		_tri(st, c, c + Vector3(cos(a1), 0, sin(a1)) * r, c + Vector3(cos(a0), 0, sin(a0)) * r, Vector3.UP, color)


## Caja centrada en `c`, girada `yaw` en Y. Sin cara inferior (nunca se ve).
func _box(st: SurfaceTool, c: Vector3, size: Vector3, color: Color, yaw := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw)
	var h := size * 0.5
	var faces := [
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK, h.y, h.x, h.z],
		[Vector3.RIGHT, Vector3.BACK, Vector3.UP, h.x, h.z, h.y],
		[Vector3.LEFT, Vector3.FORWARD, Vector3.UP, h.x, h.z, h.y],
		[Vector3.BACK, Vector3.LEFT, Vector3.UP, h.z, h.x, h.y],
		[Vector3.FORWARD, Vector3.RIGHT, Vector3.UP, h.z, h.x, h.y],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var o: Vector3 = c + b * (n * float(f[3]))
		var du: Vector3 = b * (u * float(f[4]))
		var dv: Vector3 = b * (v * float(f[5]))
		var nn := b * n
		var p0 := o - du - dv
		var p1 := o + du - dv
		var p2 := o + du + dv
		var p3 := o - du + dv
		_tri(st, p0, p1, p2, nn, color)
		_tri(st, p0, p2, p3, nn, color)


## Cilindro de base en `base` (con tapa superior).
func _cyl(st: SurfaceTool, base: Vector3, r: float, h: float, color: Color, sides := 8) -> void:
	var top := base + Vector3.UP * h
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var n := ((d0 + d1) * 0.5).normalized()
		_tri(st, base + d0 * r, top + d1 * r, base + d1 * r, n, color)
		_tri(st, base + d0 * r, top + d0 * r, top + d1 * r, n, color)
		_tri(st, top, top + d0 * r, top + d1 * r, Vector3.UP, color.lightened(0.04))


## Esfera achatada de pocos polígonos (copas, arbustos, flores).
func _blob(st: SurfaceTool, c: Vector3, radius: Vector3, color: Color) -> void:
	for i in range(0, _sphere_verts.size(), 3):
		var a := _sphere_verts[i]
		var b := _sphere_verts[i + 1]
		var d := _sphere_verts[i + 2]
		var n := (a + b + d).normalized()
		_tri(st, c + a * radius, c + b * radius, c + d * radius, n, color)


## Triángulos de una esfera unitaria low-poly (se reutilizan en cada _blob).
func _prepare_sphere() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in idx:
		_sphere_verts.append(verts[i])
