class_name Shop
extends Control
## Tienda de la fase de compra, en tres secciones: Armas, Escudo y Habilidades.
## Se porta un arma y un escudo (o ninguno). Lo comprado queda marcado; tocarlo lo devuelve,
## y elegir otra cosa de la misma sección devuelve la compra anterior.
## Se abre sola al empezar la fase de compra; botón «Tienda» o tecla B para reabrirla.

const TITLE_SIZE := 30
const SECTION_SIZE := 22

const ACCENT := UiKit.ACCENT
const TEXT_DIM := UiKit.TEXT_SOFT

var touch_controls: TouchControls

var _panel: PanelContainer
var _title: Label
var _credits_label: Label
var _spent_label: Label
var _weapon_cards: Array[ShopCard] = []
## Índice 0 = «Sin escudo»; 1.. = Economy.SHIELDS.
var _shield_cards: Array[ShopCard] = []
var _toggle: UiKit.KitButton
## Hay cambios tuyos (croquetas, compras) sin reflejar en la tienda.
var _dirty := false
var _abilities_row: HBoxContainer
## Ranuras de habilidad comprables, en el mismo orden que _ability_cards.
var _ability_slots: Array[String] = []
var _ability_cards: Array[ShopCard] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_set_open(false)
	var m := MatchManager.current
	if m:
		m.buy_phase_started.connect(func() -> void: _set_open(true))
		# Solo marca la tienda como desactualizada si el cambio es tuyo; se rehace una vez por
		# cuadro y solo si está abierta (antes se rehacía entera con cada croqueta de cualquier
		# Pawtner, también cerrada: tirones al empezar y terminar cada ronda).
		m.economy.credits_changed.connect(func(p: Pawtner, _c: int) -> void: _mark_dirty(p))
		m.economy.purchases_changed.connect(func(p: Pawtner) -> void: _mark_dirty(p))


func _mark_dirty(p: Pawtner) -> void:
	var m := MatchManager.current
	if m and p == m.player:
		_dirty = true


func _process(_delta: float) -> void:
	var m := MatchManager.current
	var buying := m != null and m.player != null and m.is_buy_phase()
	if not buying and _panel.visible:
		_set_open(false)
	_toggle.visible = buying and not _panel.visible
	if buying and _panel.visible:
		# El panel tapa el reloj del HUD: se muestra aquí el tiempo de compra restante.
		# En la práctica la tienda sigue abierta durante la ronda (sin tiempo límite).
		_title.text = "Tienda  ·  práctica" if is_inf(m.time_left) or m.practice and m.phase != MatchManager.Phase.BUY \
			else "Tienda  ·  %d s" % ceili(m.time_left)
	if buying and Input.is_action_just_pressed("shop"):
		_set_open(not _panel.visible)
	if _dirty and _panel.visible:
		_refresh()


func _set_open(open: bool) -> void:
	_panel.visible = open
	if touch_controls:
		touch_controls.set_sticks_enabled(not open)
	if open:
		_refresh()


# --- Construcción ---

func _build() -> void:
	# Estilo de la skill ui-expert (cuadro lila, negrita, botón principal lila).
	_panel = UiKit.panel_container(22, 18)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)

	# Cabecera: título a la izquierda, croquetas a la derecha.
	var header := HBoxContainer.new()
	column.add_child(header)
	_title = _label("Tienda", TITLE_SIZE, Color.WHITE)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	_credits_label = _label("", TITLE_SIZE, ACCENT)
	header.add_child(_credits_label)
	_spent_label = _label("", SECTION_SIZE - 2, TEXT_DIM)
	column.add_child(_spent_label)

	column.add_child(_label("ARMAS", SECTION_SIZE, ACCENT))
	var weapons_row := HBoxContainer.new()
	weapons_row.add_theme_constant_override("separation", 10)
	column.add_child(weapons_row)
	for i in Economy.WEAPONS.size():
		var card := _card(_on_weapon_pressed.bind(i))
		weapons_row.add_child(card)
		_weapon_cards.append(card)

	# Escudo y habilidades lado a lado, para que la tienda quepa en pantallas apaisadas.
	var lower := HBoxContainer.new()
	lower.add_theme_constant_override("separation", 28)
	column.add_child(lower)
	var shields_col := VBoxContainer.new()
	lower.add_child(shields_col)
	shields_col.add_child(_label("ESCUDO", SECTION_SIZE, ACCENT))
	var shields_row := HBoxContainer.new()
	shields_row.add_theme_constant_override("separation", 10)
	shields_col.add_child(shields_row)
	for i in Economy.SHIELDS.size() + 1:
		var card := _card(_on_shield_pressed.bind(i - 1))
		shields_row.add_child(card)
		_shield_cards.append(card)

	var abilities_col := VBoxContainer.new()
	lower.add_child(abilities_col)
	abilities_col.add_child(_label("HABILIDADES", SECTION_SIZE, ACCENT))
	_abilities_row = HBoxContainer.new()
	_abilities_row.add_theme_constant_override("separation", 10)
	abilities_col.add_child(_abilities_row)

	var done := UiKit.choice_button("Listo", _set_open.bind(false), Vector2(0, 60))
	done.font_size = 26
	done.set_selected(true)
	column.add_child(done)

	_toggle = UiKit.secondary_button("Tienda", "bag", _set_open.bind(true))
	_toggle.custom_minimum_size = Vector2(196, 72)
	_toggle.font_size = 24
	_toggle.chevron = false
	add_child(_toggle)
	# A la derecha del botón de pausa, que va a la derecha del minimapa (72 de ancho + margen).
	_toggle.position = Vector2(Minimap.right_x() + 84.0, 18)


func _card(callback: Callable) -> ShopCard:
	var b := ShopCard.new()
	b.pressed.connect(callback)
	return b


func _label(text: String, font_size: int, color: Color) -> Label:
	return UiKit.label(text, font_size, color)


# --- Estado ---

func _refresh() -> void:
	_dirty = false
	var m := MatchManager.current
	if m == null or m.player == null:
		return
	var p := m.player
	var eco := m.economy
	_credits_label.text = "%d croquetas" % eco.credits(p)
	var spent := eco.spent_this_round(p)
	_spent_label.text = ("Gastado esta ronda: %d  ·  toca lo comprado para devolverlo" % spent) if spent > 0 \
		else "Un arma y un escudo (o ninguno). Elegir otro reemplaza al anterior."

	var start_weapon := eco.weapon_at_round_start(p)
	for i in Economy.WEAPONS.size():
		var data := Economy.WEAPONS[i]
		var bought := eco.bought_weapon(p) == data
		var equipped := p.weapon.data == data
		var affordable := data == start_weapon or eco.can_afford_swap(p, "weapon", data.price)
		(_weapon_cards[i] as ShopCard).configure({
			"name": data.display_name, "item": data.sound, "price": data.price,
			"damage": _weapon_damage(data), "reach": data.max_range / 10.0,
			"bought": bought, "equipped": equipped and not bought,
			"unaffordable": not affordable and not equipped,
		})

	_refresh_abilities(p, eco)

	var bought_shield := eco.bought_shield(p)
	# «Sin escudo»: solo se puede elegir devolviendo el escudo comprado en esta ronda.
	var none_equipped := p.armor_index == -1
	(_shield_cards[0] as ShopCard).configure({
		"name": "Sin escudo", "item": "shield_none", "price": 0, "extra": "+0",
		"bought": false, "equipped": none_equipped,
		"unaffordable": not none_equipped and bought_shield == -1,
	})
	for i in Economy.SHIELDS.size():
		var item: Dictionary = Economy.SHIELDS[i]
		var price: int = item["price"]
		var bought := bought_shield == i
		var equipped := p.armor_index == i
		var affordable := eco.can_afford_swap(p, "shield", price)
		(_shield_cards[i + 1] as ShopCard).configure({
			"name": "%s: +%d vida, -%d %% daño" % [item["name"], int(item["amount"]), roundi(float(item["reduction"]) * 100.0)],
			"item": "shield_light" if i == 0 else "shield_heavy", "price": price,
			"extra": "+%d" % (ceili(p.shield) if equipped else int(item["amount"])),
			"bought": bought, "equipped": equipped and not bought,
			"unaffordable": not affordable and not equipped,
		})


func _refresh_abilities(p: Pawtner, eco: Economy) -> void:
	if _ability_cards.is_empty() and p.kit.character:
		for a in p.kit.character.abilities:
			if a.price > 0 and a.slot != "X":
				var card := _card(_on_ability_pressed.bind(a.slot))
				_abilities_row.add_child(card)
				_ability_cards.append(card)
				_ability_slots.append(a.slot)
	for i in _ability_cards.size():
		var slot := _ability_slots[i]
		var a := p.kit.ability(slot)
		var charges: int = p.kit.charges.get(slot, 0)
		var bought := eco.bought_ability_count(p, slot)
		var full := charges >= a.max_charges
		(_ability_cards[i] as ShopCard).configure({
			"name": a.display_name, "effect": a.effect, "slot": slot, "price": a.price,
			"charges": charges, "max_charges": a.max_charges,
			"bought": bought > 0, "equipped": full and bought == 0,
			"unaffordable": not full and not eco.can_afford(p, a.price),
		})


func _on_ability_pressed(slot: String) -> void:
	_purchase("ability", ["C", "Q", "E"].find(slot))


## Compra o devuelve. En un cliente la pide al anfitrión (la respuesta llega con las
## croquetas y compras actualizadas, ver NetMatch); si no, la aplica aquí.
func _purchase(category: String, arg: int) -> void:
	Sfx.ui("click", -6.0)
	var m := MatchManager.current
	if m == null or m.player == null or not m.is_buy_phase():
		return
	if Net.online:
		Net.send_action("shop", [category, arg])
	else:
		apply_purchase(m, m.player, category, arg)
	_refresh()


## Aplica una compra de la tienda a `p`: tocar lo comprado lo devuelve; elegir otra cosa de la
## misma sección la reemplaza. `arg`: arma (índice en Economy.WEAPONS), escudo (-1 = sin
## escudo) o habilidad (0 = C, 1 = Q, 2 = E).
static func apply_purchase(m: MatchManager, p: Pawtner, category: String, arg: int) -> void:
	if not m.is_buy_phase() or not p.is_alive:
		return
	var eco := m.economy
	match category:
		"weapon":
			var data := Economy.WEAPONS[clampi(arg, 0, Economy.WEAPONS.size() - 1)]
			if eco.bought_weapon(p) == data:
				eco.sell_weapon(p)
			else:
				eco.buy_weapon(p, data)
		"shield":
			if arg < 0 or eco.bought_shield(p) == arg:
				eco.sell_shield(p)
			else:
				eco.buy_shield(p, clampi(arg, 0, Economy.SHIELDS.size() - 1))
		"ability":
			var slot: String = ["C", "Q", "E"][clampi(arg, 0, 2)]
			var a := p.kit.ability(slot)
			if a == null:
				return
			if p.kit.charges.get(slot, 0) >= a.max_charges:
				eco.sell_ability(p, slot)
			else:
				eco.buy_ability(p, slot)


## Daño por disparo para la barrita de la tarjeta (0..1): 100 = mata de un disparo. Con raíz
## para que la pistola (10) no quede invisible al lado de la escopeta (6 × 17).
func _weapon_damage(data: WeaponData) -> float:
	return sqrt(clampf(data.damage * data.pellets / 100.0, 0.0, 1.0))


# --- Acciones ---

func _on_weapon_pressed(i: int) -> void:
	_purchase("weapon", i)


## `i` = -1 para «Sin escudo».
func _on_shield_pressed(i: int) -> void:
	_purchase("shield", i)
