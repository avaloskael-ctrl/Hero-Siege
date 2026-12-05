class_name SquadSelectionUI
extends CanvasLayer

## Pantalla de selección de clase (1 de 5) y compañeros IA (3 de las 4 clases restantes) - Fase 4.

signal squad_confirmed(player_class: CharacterClassData.HeroClass, ally_classes: Array[CharacterClassData.HeroClass])

@onready var root_control: Control = $Root
@onready var player_buttons_box: HBoxContainer = $Root/CenterContainer/Panel/Margin/VBox/PlayerClassButtons
@onready var class_info_label: Label = $Root/CenterContainer/Panel/Margin/VBox/ClassInfoLabel
@onready var ally_buttons_box: HBoxContainer = $Root/CenterContainer/Panel/Margin/VBox/AllyClassButtons
@onready var ally_count_label: Label = $Root/CenterContainer/Panel/Margin/VBox/AllyCountLabel
@onready var confirm_button: Button = $Root/CenterContainer/Panel/Margin/VBox/ConfirmButton

var selected_player_class: CharacterClassData.HeroClass = CharacterClassData.HeroClass.TANK
var selected_ally_classes: Array[CharacterClassData.HeroClass] = []

var _player_buttons: Dictionary = {}
var _ally_buttons: Dictionary = {}


func _ready() -> void:
	confirm_button.pressed.connect(_on_confirm_pressed)
	_build_player_buttons()
	_select_player_class(CharacterClassData.HeroClass.TANK)


func _build_player_buttons() -> void:
	for child in player_buttons_box.get_children():
		child.queue_free()
	_player_buttons.clear()

	for cls in CharacterClassData.get_all_classes():
		var cfg := CharacterClassData.get_config(cls)
		var btn := Button.new()
		btn.toggle_mode = true
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(115, 52)
		btn.text = "%s\n[Q: %s]" % [cfg["name"], cfg["q_name"]]
		btn.pressed.connect(_select_player_class.bind(cls))
		player_buttons_box.add_child(btn)
		_player_buttons[cls] = btn


func _select_player_class(cls: CharacterClassData.HeroClass) -> void:
	selected_player_class = cls

	for key in _player_buttons.keys():
		var btn := _player_buttons[key] as Button
		btn.button_pressed = (key == selected_player_class)

	var cfg := CharacterClassData.get_config(selected_player_class)
	class_info_label.text = "%s | HP: %d | Recurso: Maná o Furia (elección en Subclase - Fase 5)\nHabilidad [Q] %s (CD %.1fs): %s" % [
		cfg["name"],
		int(cfg["max_health"]),
		cfg["q_name"],
		float(cfg["q_cooldown"]),
		cfg["q_desc"]
	]

	selected_ally_classes = CharacterClassData.get_default_allies_for(selected_player_class)
	_rebuild_ally_buttons()
	_refresh_ally_state()


func _rebuild_ally_buttons() -> void:
	for child in ally_buttons_box.get_children():
		child.queue_free()
	_ally_buttons.clear()

	for cls in CharacterClassData.get_all_classes():
		if cls == selected_player_class:
			continue
		var cfg := CharacterClassData.get_config(cls)
		var btn := Button.new()
		btn.toggle_mode = true
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(130, 48)
		btn.text = "%s\n[Q: %s]" % [cfg["name"], cfg["q_name"]]
		btn.button_pressed = selected_ally_classes.has(cls)
		btn.toggled.connect(_on_ally_toggled.bind(cls))
		ally_buttons_box.add_child(btn)
		_ally_buttons[cls] = btn


func _on_ally_toggled(toggled_on: bool, cls: CharacterClassData.HeroClass) -> void:
	if toggled_on:
		if not selected_ally_classes.has(cls):
			if selected_ally_classes.size() >= 3:
				# Reemplaza el más antiguo para mantener una selección fluida de exactamente 3 aliados.
				var removed := selected_ally_classes.pop_front() as CharacterClassData.HeroClass
				if _ally_buttons.has(removed):
					(_ally_buttons[removed] as Button).set_pressed_no_signal(false)
			selected_ally_classes.append(cls)
	else:
		selected_ally_classes.erase(cls)

	_refresh_ally_state()


func _refresh_ally_state() -> void:
	ally_count_label.text = "Compañeros IA seleccionados: %d / 3" % selected_ally_classes.size()
	confirm_button.disabled = (selected_ally_classes.size() != 3)


func _on_confirm_pressed() -> void:
	if selected_ally_classes.size() != 3:
		return
	visible = false
	root_control.visible = false
	var allies_copy: Array[CharacterClassData.HeroClass] = []
	allies_copy.append_array(selected_ally_classes)
	squad_confirmed.emit(selected_player_class, allies_copy)
