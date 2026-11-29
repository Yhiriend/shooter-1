class_name HuertoLunar
extends Node3D
## Huerto Lunar construido desde una cuadrícula de texto (1 celda = 1 m).
## Editar LAYOUT y volver a ejecutar: así se itera el mapa tras cada playtest.
## Aquí salen las colisiones, la visión y la navegación; el arte lo pone
## HuertoLunarArt sobre la misma cuadrícula (solo visual).
## Ver docs/GDD.md, sección «Mapa MVP: Huerto Lunar».
##
## Los colores COLOR_* son los del minimapa.
##
## Leyenda:
##   W  valla perimetral (tapa balas y visión)
##   #  cobertura alta   (tapa balas y visión)
##   :  cobertura baja   (tapa balas, no visión)
##   A  suelo de la Maceta A     B  suelo de la Maceta B
##   M  suelo del centro (invernadero)
##   d  spawn defensores         a  spawn atacantes
##   .  suelo normal

const CELL := 1.0
const FENCE_HEIGHT := 1.2
const HIGH_COVER_HEIGHT := 1.6
const LOW_COVER_HEIGHT := 0.6

## Coste extra de las celdas ocupadas por otro Pawtner en find_path_avoiding.
const AVOID_WEIGHT := 12.0
## Paso (m) con el que is_walk_clear revisa un segmento.
const WALK_CHECK_STEP := 0.3

const SOLID_CHARS := "W#:"
const VISION_BLOCKER_CHARS := "W#"

const COLOR_GROUND := Color(0.66, 0.82, 0.5)
const COLOR_FENCE := Color(0.72, 0.5, 0.35)
const COLOR_HIGH := Color(0.33, 0.52, 0.3)
const COLOR_LOW := Color(0.96, 0.83, 0.45)
const COLOR_SITE := Color(0.78, 0.66, 0.95)
const COLOR_MID := Color(0.75, 0.9, 0.8)
const COLOR_DEF := Color(0.55, 0.88, 0.78)
const COLOR_ATK := Color(1.0, 0.62, 0.55)
const COLOR_BARRIER := Color(0.55, 0.85, 1.0, 0.35)

## Barreras de la fase de compra (como en los tácticos: cada equipo prepara su lado).
## Los defensores se mueven por las filas < DEF_BARRIER_ROW (llegan a ambas macetas);
## los atacantes, por las filas >= ATK_BARRIER_ROW. Lo de en medio es tierra de nadie.
const DEF_BARRIER_ROW := 17
const ATK_BARRIER_ROW := 27
const BARRIER_HEIGHT := 2.0

const LAYOUT: Array[String] = [
	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
	"W......................dddddddddd......................W",
	"W......................dddddddddd......................W",
	"W......................dddddddddd......................W",
	"W..............######..............######..............W",
	"W..............#........................#..............W",
	"W..............#.....#............#.....#..............W",
	"W..............#........:......:........#..............W",
	"W.AAAAAAAAAAAA.#..........####..........#.BBBBBBBBBBBB.W",
	"W.AAAAAAAAAAAA.#...:......####......:...#.BBBBBBBBBBBB.W",
	"W.AAA##AAAAAAA.......:....####....:.......BBBBBBB##BBB.W",
	"W.AAAAAA::AAAA............####............BBBB::BBBBBB.W",
	"W.AAAAAAAAAAAA...####..##########..####...BBBBBBBBBBBB.W",
	"W.AAAAAAAA#AAA#..........................#BBB#BBBBBBBB.W",
	"W.AA:AAAAAAAAA#.....#..............#.....#BBBBBBBBB:BB.W",
	"W.AAAAAAAAAAAA#.....#MMMMMMMMMMMMMM#.....#BBBBBBBBBBBB.W",
	"W.............#.....#MMMMMM:MMMMMMM#.....#.............W",
	"W.######...###.......MMMMMMMMMMMMMM.......###...######.W",
	"W...............#....MMMM#MMMMMMM:M....#...............W",
	"W...............#...#M:MMMMMMMMMMMM#...#...............W",
	"W...............#....MMMMMMMMM#MMMM....#...............W",
	"W............:..#...#MMMMMMM:MMMMMM#...#..:............W",
	"W.....##........#...#MMMMMMMMMMMMMM#...#........##.....W",
	"W...............#...#..####..####..#...#...............W",
	"W...............#......................#...............W",
	"W..........#....#..........::..........#....#..........W",
	"W...............######............######...............W",
	"W...:...........#......................#...........:...W",
	"W...............#.........#..#.........#...............W",
	"W........:......#......................#......:........W",
	"W...............#.....#..........#.....#...............W",
	"W......................................................W",
	"W......................aaaaaaaaaa......................W",
	"W......................aaaaaaaaaa......................W",
	"W......................aaaaaaaaaa......................W",
	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
]

static var current: HuertoLunar

var cols := 0
var rows := 0
## Centro de cada zona, por carácter de la leyenda ("A", "B", "M", "a", "d").
var zone_centers := {}

## Celdas que tapan la visión, en una lista plana (fila * cols + columna): las fijas
## (valla y coberturas altas) más las de los muros de bambú mientras duran. La niebla la
## recorre sin usar la física. 0 = libre; >0 = tapada (cuenta muros superpuestos).
var vision_grid := PackedByteArray()

var _astar := AStarGrid2D.new()
var _barriers: Array[StaticBody3D] = []


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	_build()
	_build_navigation()
	# Después de la navegación: los caminos de arena siguen las rutas reales.
	HuertoLunarArt.new().build(self)


func cell_to_world(col: int, row: int) -> Vector3:
	return Vector3(
		(col - cols * 0.5 + 0.5) * CELL,
		0.0,
		(row - rows * 0.5 + 0.5) * CELL
	)


func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL + cols * 0.5), floori(p.z / CELL + rows * 0.5))


func is_cell_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < cols and cell.y < rows


func cell_char(cell: Vector2i) -> String:
	return LAYOUT[cell.y][cell.x] if is_cell_inside(cell) else "W"


func is_cell_solid(cell: Vector2i) -> bool:
	return SOLID_CHARS.contains(cell_char(cell))


func is_cell_vision_blocker(cell: Vector2i) -> bool:
	return VISION_BLOCKER_CHARS.contains(cell_char(cell))


## "A" o "B" si `pos` está sobre una maceta; "" si no.
func site_at(pos: Vector3) -> String:
	var ch := cell_char(world_to_cell(pos))
	return ch if ch == "A" or ch == "B" else ""


func zone_center(zone: String) -> Vector3:
	return zone_centers.get(zone, Vector3.ZERO)


## Punto de aparición `index` según el rol: 0 = atacantes, 1 = defensores.
func spawn_point(role: int, index: int) -> Vector3:
	var center := zone_center("a" if role == 0 else "d")
	return center + Vector3((index - 0.5) * 3.0, 0.0, 0.0)


## ¿`pos` está dentro de la zona de preparación del rol (0 = atacantes, 1 = defensores)?
func in_setup_zone(role: int, pos: Vector3) -> bool:
	var row := world_to_cell(pos).y
	return row >= ATK_BARRIER_ROW if role == 0 else row < DEF_BARRIER_ROW


## Lleva `pos` al borde de la zona de preparación del rol si se sale.
func clamp_to_setup_zone(role: int, pos: Vector3) -> Vector3:
	var edge := (ATK_BARRIER_ROW if role == 0 else DEF_BARRIER_ROW) - rows * 0.5
	var margin := 0.3
	if role == 0:
		pos.z = maxf(pos.z, edge * CELL + margin)
	else:
		pos.z = minf(pos.z, edge * CELL - margin)
	return pos


## Activa o quita las barreras de la fase de compra.
func set_barriers_active(active: bool) -> void:
	for b in _barriers:
		b.collision_layer = Layers.BARRIER if active else 0
		b.visible = active


## Camino por la cuadrícula (A*) entre dos puntos del mundo, como puntos en el suelo.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	var a := _nearest_free_cell(world_to_cell(from))
	var b := _nearest_free_cell(world_to_cell(to))
	var ids := _astar.get_id_path(a, b, true)
	for i in range(1, ids.size()):
		result.append(cell_to_world(ids[i].x, ids[i].y))
	if not result.is_empty() and b == world_to_cell(to):
		result[result.size() - 1] = Vector3(to.x, 0.0, to.z)
	return result


## Como find_path, pero rodeando a los Pawtners de `avoid`: las celdas que toca su cuerpo
## (contando el ancho de quien camina, `clearance`) se tratan como bloqueadas, así el camino
## busca otra vía en lugar de pasar a través de ellos. Si así no queda ningún camino (p. ej.
## el único paso está ocupado), esas celdas solo cuestan más. Lo usan los bots.
func find_path_avoiding(from: Vector3, to: Vector3, avoid: Array[Vector3], clearance := 0.8) -> PackedVector3Array:
	var cells: Array[Vector2i] = []
	var start := world_to_cell(from)
	var goal := world_to_cell(to)
	for p in avoid:
		var c := world_to_cell(p)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var cell := c + Vector2i(dx, dy)
				if cell == start or cell == goal or not is_cell_inside(cell) or _astar.is_point_solid(cell):
					continue
				# ¿El cuadrado de la celda toca el círculo de `clearance` alrededor del Pawtner?
				var center := cell_to_world(cell.x, cell.y)
				var dx_m := maxf(absf(p.x - center.x) - CELL * 0.5, 0.0)
				var dz_m := maxf(absf(p.z - center.z) - CELL * 0.5, 0.0)
				if dx_m * dx_m + dz_m * dz_m < clearance * clearance and not cells.has(cell):
					cells.append(cell)
	for cell in cells:
		_astar.set_point_solid(cell, true)
	var result := find_path(from, to)
	for cell in cells:
		_astar.set_point_solid(cell, false)
	if result.is_empty() and not cells.is_empty():
		# Sin otra vía: pasar igual, pero prefiriendo el borde libre.
		for cell in cells:
			_astar.set_point_weight_scale(cell, AVOID_WEIGHT)
		result = find_path(from, to)
		for cell in cells:
			_astar.set_point_weight_scale(cell, 1.0)
	return result


## ¿Se puede caminar en línea recta de `from` a `to` sin chocar con coberturas, valla ni
## muros de bambú? Revisa el segmento y dos paralelos a `clearance` m (el ancho del cuerpo).
## Sirve para suavizar los caminos de los bots (saltar puntos intermedios).
func is_walk_clear(from: Vector3, to: Vector3, clearance := 0.4) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var length := a.distance_to(b)
	if length < 0.01:
		return true
	var dir := (b - a) / length
	var side := Vector2(-dir.y, dir.x) * clearance
	var steps := ceili(length / WALK_CHECK_STEP)
	for i in range(1, steps + 1):
		var p := a + dir * minf(i * WALK_CHECK_STEP, length)
		for offset: Vector2 in [Vector2.ZERO, side, -side]:
			var q := p + offset
			var cell := Vector2i(floori(q.x / CELL + cols * 0.5), floori(q.y / CELL + rows * 0.5))
			if not is_cell_inside(cell) or _astar.is_point_solid(cell):
				return false
	return true


## Marca celdas como bloqueadas (o las libera) para los caminos de los bots,
## por ejemplo mientras existe un muro de bambú. Las celdas sólidas del mapa no cambian.
## Muros de bambú: bloquean el paso (caminos A*) y la visión (vision_grid).
func set_cells_blocked(cells: Array[Vector2i], blocked: bool) -> void:
	for cell in cells:
		if is_cell_inside(cell) and not is_cell_solid(cell):
			_astar.set_point_solid(cell, blocked)
			var idx := cell.y * cols + cell.x
			vision_grid[idx] = clampi(vision_grid[idx] + (1 if blocked else -1), 0, 255)


## Celda libre más cercana a `pos`, como punto del mundo.
func nearest_free_point(pos: Vector3) -> Vector3:
	var cell := _nearest_free_cell(world_to_cell(pos))
	return cell_to_world(cell.x, cell.y)


## ¿`pos` cae en una celda transitable?
func is_point_free(pos: Vector3) -> bool:
	var cell := world_to_cell(pos)
	return is_cell_inside(cell) and not is_cell_solid(cell)


## Celda libre al azar a menos de `radius` celdas de `center`.
func random_free_point_near(center: Vector3, radius: int) -> Vector3:
	var c := world_to_cell(center)
	for attempt in 20:
		var cell := c + Vector2i(randi_range(-radius, radius), randi_range(-radius, radius))
		if is_cell_inside(cell) and not is_cell_solid(cell):
			return cell_to_world(cell.x, cell.y)
	return center


func _build_navigation() -> void:
	_astar.region = Rect2i(0, 0, cols, rows)
	_astar.cell_size = Vector2(CELL, CELL)
	# No corta esquinas: evita que los bots se traben en el borde de una cobertura.
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	for row in rows:
		for col in cols:
			if is_cell_solid(Vector2i(col, row)):
				_astar.set_point_solid(Vector2i(col, row))


func _nearest_free_cell(cell: Vector2i) -> Vector2i:
	if is_cell_inside(cell) and not is_cell_solid(cell):
		return cell
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := cell + Vector2i(dx, dy)
				if is_cell_inside(c) and not is_cell_solid(c):
					return c
	return cell.clamp(Vector2i.ZERO, Vector2i(cols - 1, rows - 1))


func _build() -> void:
	rows = LAYOUT.size()
	cols = LAYOUT[0].length()

	var cells := {}  # carácter -> Array[Vector3]
	for row in rows:
		var line := LAYOUT[row]
		assert(line.length() == cols, "Huerto Lunar: la fila %d mide %d, se esperaban %d" % [row, line.length(), cols])
		for col in cols:
			var ch := line[col]
			if ch == ".":
				continue
			if not cells.has(ch):
				cells[ch] = []
			cells[ch].append(cell_to_world(col, row))

	vision_grid.resize(cols * rows)
	for row in rows:
		for col in cols:
			vision_grid[row * cols + col] = 1 if VISION_BLOCKER_CHARS.contains(LAYOUT[row][col]) else 0

	_add_ground()
	for ch: String in cells:
		var list: Array = cells[ch]
		match ch:
			"W":
				_add_blocks(list, FENCE_HEIGHT, true)
			"#":
				_add_blocks(list, HIGH_COVER_HEIGHT, true)
			":":
				_add_blocks(list, LOW_COVER_HEIGHT, false)
			"A", "B", "M", "d", "a":
				zone_centers[ch] = _average(list)
			_:
				push_warning("Huerto Lunar: carácter desconocido '%s'" % ch)
	_add_barrier(DEF_BARRIER_ROW)
	_add_barrier(ATK_BARRIER_ROW)


## Pared translúcida en el borde superior de la fila `row`, de valla a valla.
func _add_barrier(row: int) -> void:
	var size := Vector3((cols - 2) * CELL, BARRIER_HEIGHT, 0.15)
	var body := StaticBody3D.new()
	body.name = "Barrier_%d" % row
	body.collision_layer = Layers.BARRIER
	body.collision_mask = 0
	body.position = Vector3(0.0, BARRIER_HEIGHT * 0.5, (row - rows * 0.5) * CELL)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = COLOR_BARRIER
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)
	_barriers.append(body)


func _add_ground() -> void:
	var size := Vector3(cols * CELL, 0.2, rows * CELL)
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = Layers.WORLD
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = -0.1
	body.add_child(col)
	add_child(body)


## Colisiones de una clase de bloque (valla o cobertura). Lo visible lo pone HuertoLunarArt.
func _add_blocks(positions: Array, height: float, blocks_vision: bool) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(CELL, height, CELL)

	var body := StaticBody3D.new()
	body.name = "Cover_%s" % ("High" if blocks_vision else "Low")
	body.collision_layer = Layers.WORLD | (Layers.VISION_BLOCKER if blocks_vision else 0)

	for p: Vector3 in positions:
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = p + Vector3(0.0, height * 0.5, 0.0)
		body.add_child(col)
	add_child(body)


func _average(positions: Array) -> Vector3:
	var sum := Vector3.ZERO
	for p: Vector3 in positions:
		sum += p
	return sum / positions.size()
