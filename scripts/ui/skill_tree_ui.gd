class_name SkillTreeUI
extends CanvasLayer

## UI del Árbol de Habilidades / Subclases (Fase 5):
## Permite elegir 1 rama (Maná o Furia) SIN RESPEC, instanciando las 4 habilidades QWER.

signal closed()

@onready var root_control: Control = $Root
@onready var header_label: Label = $Root/CenterContainer/Panel/Margin/VBox/HeaderLabel
@onready var branches_container: HBoxContainer = $Root/CenterContainer/Panel/Margin/VBox/BranchesBox
@onready var weapon_header_label: Label = $Root/CenterContainer/Panel/Margin/VBox/WeaponHeaderLabel
@onready var weapon_buttons_box: HBoxContainer = $Root/CenterContainer/Panel/Margin/VBox/WeaponButtonsBox
@onready var stat_points_label: Label = $Root/CenterContainer/Panel/Margin/VBox/StatPointsLabel
@onready var stat_buttons_box: HBoxContainer = $Root/CenterContainer/Panel/Margin/VBox/StatButtonsBox
@onready var close_button: Button = $Root/CenterContainer/Panel/Margin/VBox/CloseButton

var _gm: GameManager = null
var _player: Player = null


func _ready() -> void:
	visible = false
	root_control.visible = false
	close_button.pressed.connect(close_panel)


func bind(gm: GameManager, player: Player) -> void:
	_gm = gm
	_player = player


func open_panel() -> void:
	_rebuild_branches()
	visible = true
	root_control.visible = true


func close_panel() -> void:
	visible = false
	root_control.visible = false
	closed.emit()


func _rebuild_branches() -> void:
	for child in branches_container.get_children():
		branches_container.remove_child(child)
		child.queue_free()

	if not is_instance_valid(_player) or not is_instance_valid(_gm):
		return

	var has_chosen := not _gm.selected_subclass_id.is_empty()
	if has_chosen:
		header_label.text = "ÁRBOL DE SUBCLASE — %s (Rama bloqueada, SIN RESPEC)" % _player.get_class_display_name()
	else:
		header_label.text = "ELIGE TU RAMA DE SUBCLASE (%s) — SIN RESPEC (Maná o Furia)" % _player.get_class_display_name()

	var branches := SubclassData.get_subclasses_for(_player.hero_class)
	for sub in branches:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 14)
		margin.add_theme_constant_override("margin_right", 14)
		margin.add_theme_constant_override("margin_top", 12)
		margin.add_theme_constant_override("margin_bottom", 12)
		card.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 6)
		margin.add_child(vbox)

		var is_mana: bool = (int(sub["resource_type"]) == ResourceComponent.ResourceType.MANA)
		var res_label := "RECURSO: MANÁ (Regen. pasiva)" if is_mana else "RECURSO: FURIA (Al atacar / recibir daño)"

		var title := Label.new()
		title.text = "%s\n%s" % [str(sub["name"]).to_upper(), res_label]
		title.modulate = Color(0.42, 0.82, 1.0) if is_mana else Color(1.0, 0.48, 0.25)
		vbox.add_child(title)

		var summary := Label.new()
		summary.text = str(sub["summary"])
		summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(summary)

		if sub.has("weapons"):
			var weapons_arr := sub["weapons"] as Array
			var w_parts: PackedStringArray = []
			for w in weapons_arr:
				w_parts.append(str(w))
			var weapons_lbl := Label.new()
			weapons_lbl.text = "Armas permitidas: %s" % ", ".join(w_parts)
			weapons_lbl.modulate = Color(0.86, 0.86, 0.72)
			weapons_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vbox.add_child(weapons_lbl)

		var sep := HSeparator.new()
		vbox.add_child(sep)

		var abilities := sub["abilities"] as Dictionary
		var key_map := {"w": "2", "q": "Q", "e": "E", "r": "R"}
		for slot in ["w", "q", "e", "r"]:
			if not abilities.has(slot):
				continue
			var ab := abilities[slot] as Dictionary
			var ab_lbl := Label.new()
			var req_txt := " | Req. 100 Furia" if bool(ab.get("requires_full_fury", false)) else ""
			ab_lbl.text = "[%s] %s (Coste %d, CD %.1fs%s)\n%s" % [
				key_map[slot],
				ab["name"],
				int(ab["cost"]),
				float(ab["cooldown"]),
				req_txt,
				ab["desc"]
			]
			ab_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vbox.add_child(ab_lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 40)
		var sub_id := str(sub["id"])
		if has_chosen:
			btn.disabled = true
			btn.text = "RAMA ACTIVA" if _gm.selected_subclass_id == sub_id else "BLOQUEADA (SIN RESPEC)"
		else:
			btn.text = "ELEGIR %s (DEFINITIVO)" % str(sub["name"]).to_upper()
			btn.pressed.connect(_on_branch_selected.bind(sub_id))
		vbox.add_child(btn)

		branches_container.add_child(card)

	_rebuild_armory()
	_rebuild_stat_upgrades()


func _rebuild_armory() -> void:
	if not is_instance_valid(weapon_buttons_box) or not is_instance_valid(_player):
		return
	for child in weapon_buttons_box.get_children():
		weapon_buttons_box.remove_child(child)
		child.queue_free()

	var current_w := WeaponData.get_weapon(_player.equipped_weapon_id)
	var style_txt := "Largo Alcance" if str(current_w.get("style", "melee")) == "ranged" else "Corto Alcance"
	weapon_header_label.text = "ARMERÍA — Equipada: %s [%s] — %s" % [
		str(current_w.get("name", "")),
		style_txt,
		str(current_w.get("desc", ""))
	]
	weapon_header_label.modulate = Color(1.0, 0.88, 0.45)

	for wid in _player.get_allowed_weapon_ids():
		var w := WeaponData.get_weapon(wid)
		var is_eq := (wid == _player.equipped_weapon_id)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		btn.text = ("★ " if is_eq else "") + str(w["name"])
		btn.disabled = is_eq
		btn.tooltip_text = str(w["desc"])
		btn.pressed.connect(_on_weapon_selected.bind(wid))
		weapon_buttons_box.add_child(btn)


func _on_weapon_selected(weapon_id: String) -> void:
	if is_instance_valid(_player) and _player.equip_weapon(weapon_id):
		if is_instance_valid(_gm):
			_gm.status_message.emit("Arma equipada: %s." % _player.get_equipped_weapon_name())
		_rebuild_armory()


func _rebuild_stat_upgrades() -> void:
	if not is_instance_valid(stat_buttons_box) or not is_instance_valid(_gm):
		return
	for child in stat_buttons_box.get_children():
		stat_buttons_box.remove_child(child)
		child.queue_free()

	stat_points_label.text = "MEJORAS PERMANENTES DEL ÁRBOL — Puntos disponibles: %d (ganas +1 al sobrevivir oleadas o subir nivel)" % _gm.stat_points
	stat_points_label.modulate = Color(0.55, 1.0, 0.72) if _gm.stat_points > 0 else Color(0.75, 0.78, 0.85)

	var defs: Array[Dictionary] = [
		{"key": "health", "title": "+35 Vida Máx."},
		{"key": "damage", "title": "+10% Daño"},
		{"key": "resistance", "title": "+6% Resistencias"},
		{"key": "agility", "title": "+8% Vel. / -6% CD"},
	]
	for d in defs:
		var k := str(d["key"])
		var lvl := int(_gm.stat_upgrade_levels.get(k, 0))
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 42)
		btn.text = "%s\n(Nv.%d)" % [str(d["title"]), lvl]
		btn.disabled = (_gm.stat_points <= 0)
		btn.pressed.connect(_on_stat_upgrade_pressed.bind(k))
		stat_buttons_box.add_child(btn)


func _on_stat_upgrade_pressed(stat_key: String) -> void:
	if is_instance_valid(_gm) and _gm.spend_stat_point(stat_key):
		_rebuild_stat_upgrades()


func _on_branch_selected(subclass_id: String) -> void:
	if is_instance_valid(_gm) and _gm.choose_player_subclass(subclass_id):
		_rebuild_branches()
		close_panel()
