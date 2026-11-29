class_name Warmup
extends Node
## Ensayo de precalentamiento, tapado por la pantalla de carga antes de la primera partida.
##
## Los tirones del primer combate venían de compilar shaders y pipelines de Vulkan (y de
## crear recursos) la primera vez que algo se dibuja. Eso solo ocurre cuando el objeto está
## en cámara, así que aquí se dibuja todo de verdad, con el código real del juego: dos
## Pawtners de cada personaje frente a la cámara lanzan sus 4 habilidades, disparan las 3
## armas, reciben impactos y uno cae; aparecen la planta, la semilla y las ondas de sonido.
## Al final se mide cuánto tarda un cuadro con todo eso en pantalla (el peor caso) para la
## calidad automática, y se borra todo lo creado: la partida empieza limpia.

signal progress(ratio: float, status: String)

const PAWTNER_SCENE := preload("res://pawtners/pawtner.tscn")
## Cuadros que se espera entre pasos (para que cada cosa llegue a dibujarse).
const STEP_FRAMES := 3
## Espera final: los objetos lanzados vuelan ~0,5 s antes de su efecto al caer.
const SETTLE_SECONDS := 0.8
## Tamaños de letra y grosores de contorno que usa la interfaz (HUD, etiquetas, tienda,
## números de daño, botones) y los caracteres que aparecen en ella.
## Solo las combinaciones tamaño/contorno que se usan de verdad (cada una rasteriza y guarda
## sus glifos: precalentar todas las combinaciones posibles gastaba ~85 MB de más).
## Contorno 0: botones y etiquetas; 8: HUD; 6 y 4: etiquetas sobre la cabeza, minimapa y
## pantallas; 7: números de daño (siempre a tamaño 40).
const FONT_JOBS := {
	0: [14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 26, 28, 30, 32, 34, 36, 40, 44, 48, 56, 64, 68],
	8: [18, 20, 22, 24, 26, 28, 30, 40, 48, 56],
	6: [17, 20, 22],
	4: [15, 16, 18, 20],
	7: [40],
}
const FONT_GLYPHS := "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZáéíóúñÁÉÍÓÚÑ¡!¿?·–-%()/:.,+«»∞"
## Cuadros que se miden para el modo Auto (tras compilar, con los efectos aún en pantalla).
const BENCH_FRAMES := 30

## Mediana del tiempo de cuadro medida (ms), para Settings.choose_auto_quality.
var frame_ms := 0.0
var _map: HuertoLunar
var _camera: TopDownCamera
var _before := {}  # instance_id de los hijos del mapa antes del ensayo
var _extra: Array = []  # nodos del ensayo que cuelgan de otros nodos


func run(map: HuertoLunar, camera: TopDownCamera, seed: MoonSeed) -> void:
	_map = map
	_camera = camera
	var t0 := Time.get_ticks_msec()
	var perception := Perception.current
	perception.reveal_all = true
	Sfx.muted = true
	for child in _map.get_children():
		_before[child.get_instance_id()] = true

	progress.emit(0.0, "Preparando sonidos…")
	while Sfx.current and not Sfx.current.is_ready():
		await get_tree().process_frame
	var t_audio := Time.get_ticks_msec()

	var center := _map.nearest_free_point(_map.zone_center("M"))
	# Cámara fija en el centro del ensayo (no sigue a nadie que salte o se entierre).
	var marker := Node3D.new()
	marker.name = "WarmupCamera"
	_map.add_child(marker)
	marker.global_position = center
	_camera.set_target(marker)
	progress.emit(0.1, "Preparando a los Pawtners…")
	await _rehearse_all(center)

	progress.emit(0.68, "Preparando textos…")
	await _warm_fonts()
	progress.emit(0.72, "Preparando el huerto…")
	await _rehearse_objective(center, seed)
	await get_tree().create_timer(SETTLE_SECONDS).timeout
	var t_rehearsal := Time.get_ticks_msec()

	progress.emit(0.9, "Midiendo tu dispositivo…")
	await _benchmark()

	_cleanup(seed)
	perception.reveal_all = false
	Sfx.muted = false
	print("Carga: sonidos %d ms · ensayo %d ms · cuadro con todo en pantalla %.1f ms (mediana)" % [
		t_audio - t0, t_rehearsal - t_audio, frame_ms])
	progress.emit(1.0, "¡Listo!")


## Una pareja por personaje, todas a la vez y dentro del encuadre: un caster del equipo 0 y
## un blanco del 1. Cada caster lanza sus 4 habilidades hacia su blanco, dispara las 3 armas
## y lo daña (destello y números).
func _rehearse_all(center: Vector3) -> void:
	var casters: Array[Pawtner] = []
	var targets: Array[Pawtner] = []
	var count := Roster.CHARACTERS.size()
	for i in count:
		var x := (i - (count - 1) * 0.5) * 3.0
		casters.append(_spawn(Roster.CHARACTERS[i], 0, center + Vector3(x, 0.0, 1.5)))
		targets.append(_spawn(Roster.CHARACTERS[i], 1, center + Vector3(x, 0.0, -1.5)))
	await _frames(STEP_FRAMES)
	var slots := AbilityKit.SLOTS
	for s in slots.size():
		var slot: String = slots[s]
		progress.emit(0.15 + 0.45 * float(s) / slots.size(), "Preparando habilidades (%s)…" % slot)
		for i in count:
			var caster := casters[i]
			var a := caster.kit.ability(slot)
			if a == null:
				continue
			if slot == "X":
				caster.kit.add_ult_point(caster.kit.ult_cost())
			else:
				caster.kit.add_charge(slot, a.max_charges)
			caster.aim_point = targets[i].global_position
			caster.kit.cast(slot, targets[i].global_position)
		await _frames(STEP_FRAMES)
	progress.emit(0.6, "Preparando armas…")
	for w in Economy.WEAPONS:
		for i in count:
			casters[i].equip(w)
			casters[i].aim_point = targets[i].global_position
			casters[i].weapon.call("_fire")
		await _frames(2)
	for i in count:
		targets[i].take_damage(15.0, casters[i])
	await _frames(STEP_FRAMES)


## Lo que aparece una vez por ronda o menos: muerte y peluche, planta, semilla, ondas.
func _rehearse_objective(center: Vector3, seed: MoonSeed) -> void:
	var victim := _spawn(Roster.CHARACTERS[0], 1, center + Vector3(0.0, 0.0, 2.5))
	await _frames(2)
	victim.take_damage(9999.0, null)
	var plush := Plush.new()
	plush.setup(victim, 2.0)
	_map.add_child(plush)
	plush.global_position = victim.global_position
	var plant := MoonPlant.new()
	plant.setup("A", 0)
	_map.add_child(plant)
	plant.global_position = center + Vector3(2.5, 0.0, 1.5)
	if seed:
		seed.drop(center + Vector3(-2.5, 0.0, -1.0))
	Perception.current.call("_spawn_noise_ring", center + Vector3(0.0, 0.0, -2.5))
	# Un trazo de la repetición.
	var replay := _map.get_node_or_null("KillReplay")
	if replay:
		replay.call("_tracer", {"from": center + Vector3(-3, 0.45, 2), "dir": Vector3.RIGHT, "color": Color.WHITE, "range": 6.0})
	await _frames(STEP_FRAMES)


## Rasteriza de antemano los glifos de los tamaños de letra y contornos que usa la interfaz
## (cada combinación nueva se rasterizaba al primer uso: ~90 ms el primer cuadro del HUD).
func _warm_fonts() -> void:
	var canvas := Control.new()
	canvas.name = "WarmupFonts"
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font := ThemeDB.fallback_font
	canvas.draw.connect(func() -> void:
		var y := 20.0
		for outline: int in FONT_JOBS:
			for size: int in FONT_JOBS[outline]:
				if outline > 0:
					canvas.draw_string_outline(font, Vector2(4, y), FONT_GLYPHS, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline)
				canvas.draw_string(font, Vector2(4, y), FONT_GLYPHS, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
				y += 2.0
		# Negrita de UiKit (pausa, ajustes, tienda).
		var bold := UiKit.bold_font()
		for outline: int in UiKit.BOLD_FONT_JOBS:
			for size: int in UiKit.BOLD_FONT_JOBS[outline]:
				if outline > 0:
					canvas.draw_string_outline(bold, Vector2(4, y), FONT_GLYPHS, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline)
				canvas.draw_string(bold, Vector2(4, y), FONT_GLYPHS, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
				y += 2.0)
	add_child(canvas)
	await _frames(2)
	canvas.queue_free()


## Mediana del tiempo de cuadro con todo lo del ensayo aún en pantalla. Sin el límite de
## FPS: con él, ningún cuadro baja de 16,7 ms y la medición quedaría pegada al umbral.
func _benchmark() -> void:
	var max_fps := Engine.max_fps
	Engine.max_fps = 0
	await get_tree().process_frame
	var samples := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	for i in BENCH_FRAMES:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		samples.append((now - last) / 1000.0)
		last = now
	Engine.max_fps = max_fps
	samples.sort()
	frame_ms = samples[samples.size() / 2]


func _spawn(c: CharacterData, team: int, pos: Vector3) -> Pawtner:
	var p := PAWTNER_SCENE.instantiate() as Pawtner
	p.name = "Warmup_%s_%d" % [c.display_name, team]
	p.character = c
	p.display_name = c.display_name
	p.team = team
	p.weapon_data = Economy.PISTOL
	_map.add_child(p)
	p.global_position = pos
	p.reset_physics_interpolation()
	p.aim_point = pos + Vector3.FORWARD
	return p


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Borra todo lo que el ensayo agregó al mapa (Pawtners, efectos, proyectiles, peluche,
## planta…) y deja la semilla como estaba.
func _cleanup(seed: MoonSeed) -> void:
	_camera.set_target(null)
	for node in _extra:
		if is_instance_valid(node):
			node.queue_free()
	for child in _map.get_children():
		if not _before.has(child.get_instance_id()):
			child.queue_free()
	for node in get_tree().get_nodes_in_group(AbilityEffects.GROUP):
		node.queue_free()
	if seed:
		seed.clear()
