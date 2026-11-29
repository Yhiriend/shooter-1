class_name Sfx
extends Node
## Sonido básico del juego, sintetizado al arrancar (no hay archivos de audio todavía).
## Efectos en el mundo con `Sfx.at(nombre, posición)`; de interfaz con `Sfx.ui(nombre)`.
## Para cambiar un sonido, editar su receta en `_build_sounds`. Ver docs/GDD.md, «Dirección de arte y audio».

const RATE := 22050
## Caché en disco de los sonidos sintetizados (ver _load_cache). Súbelo al cambiar una receta.
const CACHE_PATH := "user://sfx_cache.bin"
const CACHE_VERSION := 2
const POOL_3D := 20
const POOL_2D := 6
## Volumen de la música ambiental (dB).
const MUSIC_DB := -17.0
## Música según la fase: tranquila al comprar, con pulso en la acción, tensa con la semilla sembrada.
enum Music { CALM, ACTION, TENSION }
const MUSIC_KEYS := {Music.CALM: "music_calm", Music.ACTION: "music_action", Music.TENSION: "music_tension"}
const MUSIC_FADE := 1.5

## Sonido de cada habilidad al lanzarse, por efecto.
const ABILITY_SOUNDS := {
	AbilityData.Effect.YARN_REVEAL: "throw",
	AbilityData.Effect.BELL_FLASH: "throw",
	AbilityData.Effect.DASH: "dash",
	AbilityData.Effect.NIGHT_EYES: "ult",
	AbilityData.Effect.DECOY: "place",
	AbilityData.Effect.GROUND_SLAM: "slam",
	AbilityData.Effect.BURROW: "dig",
	AbilityData.Effect.BIG_LEAP: "leap",
	AbilityData.Effect.BAMBOO_WALL: "wall",
	AbilityData.Effect.HONEY_POOL: "honey",
	AbilityData.Effect.SMOKE: "smoke",
	AbilityData.Effect.BIG_SMOKE: "smoke",
	AbilityData.Effect.ORANGE_TRAP: "place",
	AbilityData.Effect.HOT_SPRING: "chime",
	AbilityData.Effect.WATCHER: "place",
	AbilityData.Effect.TOTAL_CALM: "chime",
}

static var current: Sfx
## Silencio temporal (el ensayo de la pantalla de carga no debe oirse).
static var muted := false
## Sonidos ya sintetizados en esta sesión (nombre -> datos PCM): sobrevive al cambio de escena.
static var _session_cache := {}

var _streams := {}
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _pool_2d: Array[AudioStreamPlayer] = []
var _next_3d := 0
var _next_2d := 0
var _listener: AudioListener3D
## Dos reproductores para el fundido cruzado entre pistas: _music suena, _music_old se apaga.
var _music: AudioStreamPlayer
var _music_old: AudioStreamPlayer
var _music_mode := Music.CALM
var _music_tween: Tween
## Lo llena el hilo de síntesis; se pasa a `_streams` en el hilo principal.
var _built := {}
var _task := -1


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.ensure_loaded()
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.bus = Settings.SFX_BUS
		p.unit_size = 9.0
		p.max_distance = 40.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.panning_strength = 0.6
		add_child(p)
		_pool_3d.append(p)
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = Settings.SFX_BUS
		add_child(p)
		_pool_2d.append(p)
	# El oído va en el punto del suelo que mira la cámara (no a 18 m de altura).
	_listener = AudioListener3D.new()
	add_child(_listener)
	_listener.make_current()
	_music = AudioStreamPlayer.new()
	_music_old = AudioStreamPlayer.new()
	for player in [_music, _music_old]:
		player.volume_db = MUSIC_DB
		player.bus = Settings.MUSIC_BUS
		add_child(player)
		# Bucle a mano: el bucle interno de AudioStreamWAV hecho por código cerraba el juego en Android
		# al volver al inicio (lee más allá del final del búfer).
		player.finished.connect(player.play)
	# Sintetizar lleva varios segundos (más en el móvil): se hace una sola vez y se guarda.
	# 1) Ya sintetizado en esta sesión (revancha, volver desde el menú): al instante.
	if not _session_cache.is_empty():
		_built = _session_cache.duplicate()
		_on_built.call_deferred()
		return
	# 2) Guardado en el dispositivo de una vez anterior: se lee en milisegundos.
	var cached := _load_cache()
	if not cached.is_empty():
		_session_cache = cached
		_built = cached.duplicate()
		_on_built.call_deferred()
		return
	# 3) Primera vez: se sintetiza en otro hilo y se guarda para las siguientes.
	_task = WorkerThreadPool.add_task(func() -> void:
		_build_sounds()
		_built["music_calm"] = _build_music_calm()
		_built["music_action"] = _build_music_action()
		_built["music_tension"] = _build_music_tension()
		_session_cache = _built.duplicate()
		_save_cache(_session_cache)
		_on_built.call_deferred())


## Caché de sonidos sintetizados en el dispositivo. Si cambia una receta, sube CACHE_VERSION
## para que se vuelva a sintetizar.
static func _load_cache() -> Dictionary:
	if not FileAccess.file_exists(CACHE_PATH):
		return {}
	var f := FileAccess.open(CACHE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var data: Variant = f.get_var()
	if not data is Dictionary or data.get("version", -1) != CACHE_VERSION or data.get("rate", 0) != RATE:
		return {}
	return data.get("sounds", {})


static func _save_cache(sounds: Dictionary) -> void:
	var f := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if f:
		f.store_var({"version": CACHE_VERSION, "rate": RATE, "sounds": sounds})


## true cuando ya se sintetizaron todos los sonidos y la música (la carga lo espera).
func is_ready() -> bool:
	return _task < 0 and not _streams.is_empty()


func _on_built() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for key: String in _built:
		_streams[key] = _make_stream(_built[key])
	_built.clear()
	_music.stream = _streams[MUSIC_KEYS[_music_mode]]
	_music.play()


func _prof_process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var forward := -cam.global_basis.z
	var origin := cam.global_position
	if absf(forward.y) > 0.01:
		origin += forward * (-origin.y / forward.y)
	var yaw := Vector3(forward.x, 0.0, forward.z)
	if yaw.length_squared() < 0.001:
		yaw = Vector3.FORWARD
	_listener.global_transform = Transform3D(Basis.looking_at(yaw.normalized(), Vector3.UP), origin + Vector3.UP)


## Sonido en el mundo (se oye más fuerte cerca y hacia su lado).
static func at(sound: String, pos: Vector3, volume_db := 0.0, pitch_jitter := 0.06) -> void:
	if muted or current == null or not current._streams.has(sound):
		return
	var p := current._pool_3d[current._next_3d]
	current._next_3d = (current._next_3d + 1) % POOL_3D
	p.stream = current._streams[sound]
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.global_position = pos
	p.play()


## Sonido de interfaz o aviso de partida (igual de fuerte en todas partes).
## Cambia la música con un fundido cruzado (no hace nada si ya suena esa).
static func music(mode: Music) -> void:
	if current:
		current._switch_music(mode)


func _switch_music(mode: Music) -> void:
	if mode == _music_mode:
		return
	_music_mode = mode
	var key: String = MUSIC_KEYS[mode]
	if not _streams.has(key):
		return  # aún se está sintetizando: _on_built arranca con la pista elegida
	var old := _music
	_music = _music_old
	_music_old = old
	_music.stream = _streams[key]
	_music.volume_db = -60.0
	_music.play()
	if _music_tween:
		_music_tween.kill()
	_music_tween = create_tween().set_parallel(true)
	_music_tween.tween_property(_music, "volume_db", MUSIC_DB, MUSIC_FADE)
	_music_tween.tween_property(_music_old, "volume_db", -60.0, MUSIC_FADE)
	_music_tween.chain().tween_callback(_music_old.stop)


static func ui(sound: String, volume_db := 0.0) -> void:
	if muted or current == null or not current._streams.has(sound):
		return
	var p := current._pool_2d[current._next_2d]
	current._next_2d = (current._next_2d + 1) % POOL_2D
	p.stream = current._streams[sound]
	p.volume_db = volume_db
	p.play()


static func ability(effect: AbilityData.Effect, is_ult: bool, pos: Vector3) -> void:
	at(ABILITY_SOUNDS.get(effect, "throw"), pos)
	if is_ult:
		at("ult", pos, 2.0, 0.0)


# --- Recetas ---

func _build_sounds() -> void:
	var b: PackedFloat32Array

	# Armas: pistola de burbujas (pop), escopeta de confeti (ráfaga), rifle de semillas (zumbido).
	b = _buf(0.12)
	_tone(b, 0.0, 0.1, 950.0, 280.0, 0.55, "sine", 0.002, 2.0)
	_noise(b, 0.0, 0.02, 0.25, 0.5, 2.0)
	_built["pistol"] = _wav(b)

	b = _buf(0.3)
	_noise(b, 0.0, 0.26, 0.6, 0.25, 2.5)
	_tone(b, 0.0, 0.18, 170.0, 55.0, 0.6, "sine", 0.002, 2.0)
	for i in 5:
		_tone(b, 0.03 + i * 0.03, 0.04, randf_range(1500.0, 2600.0), 1200.0, 0.12, "sine", 0.002, 1.5)
	_built["shotgun"] = _wav(b)

	b = _buf(0.22)
	_noise(b, 0.0, 0.015, 0.4, 0.7, 2.0)
	_tone(b, 0.0, 0.2, 1500.0, 180.0, 0.5, "tri", 0.002, 1.6)
	_built["rifle"] = _wav(b)

	b = _buf(0.22)
	_noise(b, 0.0, 0.012, 0.4, 0.6, 1.0)
	_noise(b, 0.14, 0.015, 0.45, 0.6, 1.0)
	_tone(b, 0.14, 0.06, 700.0, 900.0, 0.15, "square", 0.002, 2.0)
	_built["reload"] = _wav(b)

	# Ping del dúo: dos notas cortas que suben (se oye bien sin tapar el combate).
	b = _buf(0.26)
	_tone(b, 0.0, 0.1, 880.0, 880.0, 0.32, "sine", 0.004, 3.0)
	_tone(b, 0.09, 0.15, 1320.0, 1320.0, 0.32, "sine", 0.004, 3.0)
	_built["ping"] = _wav(b)

	# Impactos y caídas.
	b = _buf(0.1)
	_tone(b, 0.0, 0.09, 260.0, 150.0, 0.6, "tri", 0.002, 1.5)
	_noise(b, 0.0, 0.03, 0.2, 0.3, 2.0)
	_built["hit"] = _wav(b)

	b = _buf(0.05)
	_tone(b, 0.0, 0.045, 1700.0, 1700.0, 0.35, "sine", 0.001, 2.0)
	_built["hit_confirm"] = _wav(b)

	b = _buf(0.6)
	_tone(b, 0.0, 0.55, 700.0, 110.0, 0.5, "tri", 0.01, 1.2)
	_noise(b, 0.0, 0.35, 0.25, 0.12, 2.0)
	_built["death"] = _wav(b)

	b = _buf(0.05)
	_noise(b, 0.0, 0.045, 0.5, 0.08, 2.0)
	_built["step"] = _wav(b)

	# Habilidades.
	b = _buf(0.3)
	_noise(b, 0.0, 0.28, 0.4, 0.18, 1.0, 0.12)
	_built["throw"] = _wav(b)

	b = _buf(0.22)
	_noise(b, 0.0, 0.2, 0.45, 0.3, 1.2, 0.03)
	_tone(b, 0.0, 0.18, 300.0, 900.0, 0.15, "sine", 0.01, 1.0)
	_built["dash"] = _wav(b)

	b = _buf(0.45)
	_noise(b, 0.0, 0.4, 0.4, 0.2, 1.0, 0.05)
	_tone(b, 0.0, 0.4, 200.0, 600.0, 0.2, "sine", 0.02, 1.0)
	_built["leap"] = _wav(b)

	b = _buf(0.45)
	_tone(b, 0.0, 0.4, 110.0, 38.0, 0.8, "sine", 0.002, 1.5)
	_noise(b, 0.0, 0.3, 0.4, 0.1, 2.0)
	_built["slam"] = _wav(b)

	b = _buf(0.6)
	_noise(b, 0.0, 0.55, 0.6, 0.05, 1.0, 0.05)
	_built["dig"] = _wav(b)

	b = _buf(0.35)
	for i in 3:
		_tone(b, i * 0.09, 0.12, 190.0, 170.0, 0.45, "tri", 0.001, 3.0)
		_tone(b, i * 0.09, 0.08, 380.0, 340.0, 0.2, "sine", 0.001, 3.0)
	_built["wall"] = _wav(b)

	b = _buf(0.35)
	_tone(b, 0.0, 0.15, 180.0, 380.0, 0.4, "sine", 0.01, 1.0)
	_tone(b, 0.16, 0.15, 220.0, 420.0, 0.35, "sine", 0.01, 1.0)
	_built["honey"] = _wav(b)

	b = _buf(0.8)
	_noise(b, 0.0, 0.75, 0.5, 0.06, 1.2, 0.08)
	_built["smoke"] = _wav(b)

	b = _buf(0.15)
	_noise(b, 0.0, 0.02, 0.4, 0.5, 2.0)
	_tone(b, 0.0, 0.12, 520.0, 660.0, 0.3, "sine", 0.002, 2.0)
	_built["place"] = _wav(b)

	b = _buf(0.9)
	for f in [1320.0, 1980.0, 2640.0, 3300.0]:
		_tone(b, 0.0, 0.85, f, f, 0.18, "sine", 0.001, 2.5)
	_built["bell"] = _wav(b)

	b = _buf(0.2)
	_noise(b, 0.0, 0.02, 0.6, 0.6, 2.0)
	_tone(b, 0.0, 0.15, 320.0, 90.0, 0.4, "square", 0.001, 2.0)
	_built["trap"] = _wav(b)

	b = _buf(0.6)
	_arpeggio(b, [523.25, 659.25, 783.99], 0.08, 0.35, 0.3)
	_built["chime"] = _wav(b)

	b = _buf(1.0)
	_arpeggio(b, [392.0, 523.25, 659.25, 783.99, 1046.5], 0.07, 0.6, 0.28)
	_noise(b, 0.0, 0.9, 0.06, 0.9, 1.0, 0.3)
	_built["ult"] = _wav(b)

	# Objetivo y partida.
	b = _buf(0.3)
	_arpeggio(b, [659.25, 987.77], 0.08, 0.2, 0.3)
	_built["seed_pick"] = _wav(b)

	b = _buf(0.5)
	_arpeggio(b, [1046.5, 1318.5, 1568.0, 2093.0], 0.05, 0.3, 0.2)
	_built["clover"] = _wav(b)

	b = _buf(1.2)
	_arpeggio(b, [523.25, 783.99, 1046.5, 1318.5], 0.12, 0.8, 0.3)
	_built["plant"] = _wav(b)

	b = _buf(0.8)
	_arpeggio(b, [783.99, 659.25, 523.25, 392.0], 0.1, 0.35, 0.3)
	_built["uproot"] = _wav(b)

	b = _buf(0.5)
	_tone(b, 0.0, 0.18, 587.33, 587.33, 0.3, "tri", 0.005, 1.5)
	_tone(b, 0.2, 0.28, 880.0, 880.0, 0.3, "tri", 0.005, 1.5)
	_built["round_start"] = _wav(b)

	b = _buf(1.1)
	_arpeggio(b, [523.25, 659.25, 783.99, 1046.5], 0.13, 0.6, 0.3, "tri")
	_built["win"] = _wav(b)

	b = _buf(1.1)
	_arpeggio(b, [392.0, 311.13, 261.63], 0.18, 0.6, 0.3, "tri")
	_built["lose"] = _wav(b)

	b = _buf(0.04)
	_tone(b, 0.0, 0.035, 1100.0, 900.0, 0.3, "sine", 0.001, 2.0)
	_built["click"] = _wav(b)


## Acordes de la música tranquila y de la de acción (Do maj7 → La m7 → Fa maj7 → Sol).
const CHORDS_MAJOR := [
	[130.81, 196.0, 246.94, 329.63],
	[110.0, 164.81, 196.0, 261.63],
	[87.31, 174.61, 220.0, 329.63],
	[98.0, 146.83, 196.0, 293.66],
]
## Tensión (La m → Fa → Re m → Mi): menor y con la dominante al final.
const CHORDS_MINOR := [
	[110.0, 164.81, 220.0, 261.63],
	[87.31, 174.61, 220.0, 261.63],
	[73.42, 146.83, 220.0, 293.66],
	[82.41, 164.81, 207.65, 246.94],
]


## Compra: acordes suaves con una campanita por acorde, 12 s.
func _build_music_calm() -> PackedByteArray:
	var chord_time := 3.0
	var b := _buf(chord_time * CHORDS_MAJOR.size())
	_chord_pads(b, CHORDS_MAJOR, chord_time, 0.07)
	for i in CHORDS_MAJOR.size():
		var top: float = CHORDS_MAJOR[i][3] * 2.0
		_tone(b, i * chord_time + 1.0, 1.6, top, top, 0.05, "sine", 0.01, 2.0)
	return _wav(b)


## Acción: los mismos acordes más bajos, un bajo en corcheas y platillos suaves (100 bpm).
func _build_music_action() -> PackedByteArray:
	var chord_time := 2.4  # 4 tiempos a 100 bpm
	var b := _buf(chord_time * CHORDS_MAJOR.size())
	_chord_pads(b, CHORDS_MAJOR, chord_time, 0.05)
	var eighth := chord_time / 8.0
	for i in CHORDS_MAJOR.size():
		var root: float = CHORDS_MAJOR[i][0] * 0.5
		for k in 8:
			var t := i * chord_time + k * eighth
			var f := root * (1.5 if k % 4 == 3 else 1.0)
			_tone(b, t, eighth * 0.9, f, f, 0.16, "tri", 0.005, 1.5)
			_noise(b, t, 0.05, 0.05 if k % 2 == 1 else 0.025, 0.9, 3.0)
	return _wav(b)


## Semilla sembrada: menor, bajo más rápido (130 bpm), bombo como latido y arpegio arriba.
func _build_music_tension() -> PackedByteArray:
	var chord_time := 60.0 / 130.0 * 4.0
	var b := _buf(chord_time * CHORDS_MINOR.size())
	_chord_pads(b, CHORDS_MINOR, chord_time, 0.045)
	var eighth := chord_time / 8.0
	for i in CHORDS_MINOR.size():
		var chord: Array = CHORDS_MINOR[i]
		var root: float = chord[0] * 0.5
		for k in 8:
			var t := i * chord_time + k * eighth
			_tone(b, t, eighth * 0.8, root, root, 0.17, "square", 0.003, 2.0)
			# Latido: bombo en 1 y 1-y (dos golpes seguidos).
			if k == 0 or k == 1 or k == 4 or k == 5:
				var kick_amp := 0.32 if k % 4 == 0 else 0.2
				_tone(b, t, 0.14, 120.0, 45.0, kick_amp, "sine", 0.002, 2.5)
			_noise(b, t, 0.04, 0.04, 0.95, 3.0)
			var note: float = chord[(k % 3) + 1] * 2.0
			_tone(b, t, eighth * 0.7, note, note, 0.035, "sine", 0.004, 2.2)
	return _wav(b)


## Una nota larga y suave por cada nota de cada acorde (se solapan en el cambio: el bucle no salta).
func _chord_pads(b: PackedFloat32Array, chords: Array, chord_time: float, amp: float) -> void:
	for i in chords.size():
		for f: float in chords[i]:
			_pad(b, i * chord_time, chord_time, f, amp)


# --- Síntesis ---

func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


## Tono con barrido de frecuencia (exponencial) y envolvente: subida `attack` y caída (1-u)^decay.
func _tone(b: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, amp: float,
		wave := "sine", attack := 0.005, decay := 1.0) -> void:
	var i0 := int(start * RATE)
	var n := mini(int(dur * RATE), b.size() - i0)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var u := float(i) / n
		var f := f0 * pow(f1 / f0, u)
		phase += TAU * f / RATE
		var s := sin(phase)
		match wave:
			"square":
				s = 0.6 if s >= 0.0 else -0.6
			"tri":
				s = asin(s) * 0.6366
		var env := minf(t / maxf(attack, 0.0001), 1.0) * pow(1.0 - u, decay)
		b[i0 + i] += s * amp * env


## Ruido filtrado (pasa bajos de un polo; `cutoff` 0–1). `swell` > 0 hace que suba y baje (soplido).
func _noise(b: PackedFloat32Array, start: float, dur: float, amp: float, cutoff: float,
		decay := 1.0, swell := 0.0) -> void:
	var i0 := int(start * RATE)
	var n := mini(int(dur * RATE), b.size() - i0)
	var y := 0.0
	for i in n:
		var u := float(i) / n
		y += cutoff * (randf_range(-1.0, 1.0) - y)
		var env := pow(1.0 - u, decay)
		if swell > 0.0:
			env = sin(u * PI) * pow(1.0 - u * 0.5, decay)
		else:
			env *= minf(float(i) / (0.002 * RATE), 1.0)
		b[i0 + i] += y * amp * env * (1.0 + cutoff)


func _arpeggio(b: PackedFloat32Array, notes: Array, step: float, note_len: float, amp: float, wave := "sine") -> void:
	for i in notes.size():
		_tone(b, i * step, note_len, notes[i], notes[i], amp, wave, 0.004, 1.8)
		_tone(b, i * step, note_len, notes[i] * 2.0, notes[i] * 2.0, amp * 0.25, "sine", 0.004, 2.5)


## Nota larga y suave para la música; se extiende un poco por los dos lados (dando la vuelta al bucle).
func _pad(b: PackedFloat32Array, start: float, dur: float, f: float, amp: float) -> void:
	var overlap := 0.6
	var total := dur + overlap * 2.0
	var n := int(total * RATE)
	var i0 := int((start - overlap) * RATE)
	var phase := randf() * TAU
	for i in n:
		var u := float(i) / n
		phase += TAU * f / RATE
		var env := sin(u * PI)
		env *= env
		var tremolo := 0.85 + 0.15 * sin(TAU * 0.25 * float(i) / RATE)
		var s := sin(phase) + 0.2 * sin(phase * 2.0)
		var idx := posmod(i0 + i, b.size())
		b[idx] += s * amp * env * tremolo


## Muestras a PCM de 16 bits (en el hilo de síntesis).
func _wav(b: PackedFloat32Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(b.size() * 2)
	for i in b.size():
		bytes.encode_s16(i * 2, int(clampf(b[i], -1.0, 1.0) * 32767.0))
	return bytes


## El recurso de audio se crea en el hilo principal.
func _make_stream(bytes: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w

## Medido por Prof (perfilador de la prueba automática).
func _process(_delta: float) -> void:
	Prof.begin(&"sfx")
	_prof_process(_delta)
	Prof.end(&"sfx")
