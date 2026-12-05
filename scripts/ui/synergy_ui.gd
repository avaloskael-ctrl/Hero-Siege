class_name SynergyUI
extends CanvasLayer

## UI de Sinergias Adaptativas Permanentes (1 cada 2 puertas cerradas = 4 por run, sin repetir).
## Muestra las 4 clases únicas del escuadrón (Jugador + 3 Compañeros IA).

signal closed()

@onready var root_control: Control = $Root
@onready var header_label: Label = $Root/CenterContainer/Panel/Margin/VBox/HeaderLabel
@onready var allies_cards_box: HBoxContainer = $Root/CenterContainer/Panel/Margin/VBox/AlliesCardsBox
@onready var active_synergies_label: Label = $Root/CenterContainer/Panel/Margin/VBox/ActiveSynergiesLabel
@onready var close_button: Button = $Root/CenterContainer/Panel/Margin/VBox/CloseButton

var _gm: GameManager = null


func _ready() -> void:
	visible = false
	root_control.visible = false
	close_button.pressed.connect(close_panel)


func bind(gm: GameManager) -> void:
	_gm = gm
	if is_instance_valid(_gm):
		_gm.state_updated.connect(_on_state_updated)


func open_panel() -> void:
	_rebuild()
	visible = true
	root_control.visible = true


func close_panel() -> void:
	visible = false
	root_control.visible = false
	closed.emit()


func _on_state_updated() -> void:
	if visible:
		_rebuild()


func _rebuild() -> void:
	for child in allies_cards_box.get_children():
		allies_cards_box.remove_child(child)
		child.queue_free()

	if not is_instance_valid(_gm):
		return

	var pending := _gm.pending_synergy_choices
	if pending > 0:
		header_label.text = "SINERGIA ADAPTATIVA (%d/%d por run — Pendientes: %d) — ELIGE UNA SIN REPETIR" % [
			_gm.saved_synergies.size(),
			_gm.max_synergies_per_run,
			pending
		]
		header_label.modulate = Color(1.0, 0.88, 0.32)
	else:
		header_label.text = "SINERGIAS ADAPTATIVAS (%d/%d por run — 1 cada 2 puertas cerradas, sin repetir)" % [
			_gm.saved_synergies.size(),
			_gm.max_synergies_per_run
		]
		header_label.modulate = Color(0.85, 0.9, 1.0)

	var squad_classes := _gm.get_squad_classes_for_synergy()
	for cls in squad_classes:
		var syn := SynergyData.get_synergy_for_class(cls)
		if syn.is_empty():
			continue
		var already_picked := _gm.has_synergy_for_class(cls)

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 10)
		margin.add_theme_constant_override("margin_right", 10)
		margin.add_theme_constant_override("margin_top", 10)
		margin.add_theme_constant_override("margin_bottom", 10)
		card.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 8)
		margin.add_child(vbox)

		var title := Label.new()
		title.text = "%s\n%s" % [syn["ally_name"], str(syn["title"]).to_upper()]
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.modulate = Color(0.55, 1.0, 0.72) if already_picked else Color(1.0, 1.0, 1.0)
		vbox.add_child(title)

		var desc := Label.new()
		desc.text = str(syn["desc"])
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(desc)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 40)
		if already_picked:
			btn.text = "YA ELEGIDA"
			btn.disabled = true
		elif pending > 0:
			btn.text = "ELEGIR SINERGIA"
			btn.disabled = false
			btn.pressed.connect(_on_select_synergy.bind(cls))
		else:
			btn.text = "Bloqueada (cierra 2 puertas)"
			btn.disabled = true
		vbox.add_child(btn)

		allies_cards_box.add_child(card)

	var lines: PackedStringArray = []
	for s in _gm.saved_synergies:
		lines.append("%s (%s)" % [s["ally_name"], s["title"]])
	active_synergies_label.text = "Sinergias activas (%d/%d): %s" % [
		_gm.saved_synergies.size(),
		_gm.max_synergies_per_run,
		", ".join(lines) if not lines.is_empty() else "Ninguna"
	]


func _on_select_synergy(target_class: CharacterClassData.HeroClass) -> void:
	if is_instance_valid(_gm) and _gm.choose_synergy_for_class(target_class):
		_rebuild()
		if _gm.pending_synergy_choices <= 0:
			close_panel()
