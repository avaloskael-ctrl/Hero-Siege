class_name ShopBankUI
extends CanvasLayer

## UI de Tienda del NPC y Banco de Oro (1 transferencia por oleada) - Fase 5.

signal closed()

@onready var root_control: Control = $Root
@onready var gold_header_label: Label = $Root/CenterContainer/Panel/Margin/VBox/GoldHeaderLabel
@onready var shop_items_box: VBoxContainer = $Root/CenterContainer/Panel/Margin/VBox/Columns/ShopColumn/ShopItemsBox
@onready var owned_items_label: Label = $Root/CenterContainer/Panel/Margin/VBox/Columns/ShopColumn/OwnedItemsLabel
@onready var bank_status_label: Label = $Root/CenterContainer/Panel/Margin/VBox/Columns/BankColumn/BankStatusLabel
@onready var bank_allies_box: VBoxContainer = $Root/CenterContainer/Panel/Margin/VBox/Columns/BankColumn/BankAlliesBox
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
	if not is_instance_valid(_gm):
		return

	var vendor_status := "Mercader NPC Activo" if not _gm.cavalry_active else "Caballería Activa (+25% recargo)"
	gold_header_label.text = "TIENDA DEL NPC Y BANCO DE ORO | Tu Oro: %d | %s" % [_gm.player_gold, vendor_status]

	# --- TIENDA ---
	for child in shop_items_box.get_children():
		child.queue_free()

	for item in ItemData.get_shop_items():
		var item_id := str(item["id"])
		var cost := _gm.get_item_effective_cost(item_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.text = "%s — %s" % [item["name"], item["desc"]]
		row.add_child(info)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(115, 34)
		btn.text = "Comprar (%d)" % cost
		btn.disabled = (_gm.player_gold < cost)
		btn.pressed.connect(_on_buy_item.bind(item_id))
		row.add_child(btn)

		shop_items_box.add_child(row)

	var owned_text := ", ".join(_gm.saved_items) if not _gm.saved_items.is_empty() else "Ninguno todavía"
	owned_items_label.text = "Ítems permanentes (no se pierden al morir): %s" % owned_text

	# --- BANCO DE ORO (1 vez por oleada) ---
	var bank_ok := _gm.can_use_bank_transfer()
	bank_status_label.text = "Banco disponible (1 transferencia esta oleada)" if bank_ok else "Banco usado esta oleada (se reinicia en la siguiente)"
	bank_status_label.modulate = Color(0.55, 1.0, 0.72) if bank_ok else Color(1.0, 0.65, 0.35)

	for child in bank_allies_box.get_children():
		child.queue_free()

	for ally in _gm.get_allies():
		if not is_instance_valid(ally):
			continue
		var a_gold := _gm.get_ally_gold(ally)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)

		var lbl := Label.new()
		lbl.text = "%s — Oro individual: %d" % [ally.get_class_display_name(), a_gold]
		box.add_child(lbl)

		var btns := HBoxContainer.new()
		btns.add_theme_constant_override("separation", 8)

		var send_btn := Button.new()
		send_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		send_btn.text = "Enviar 50 Oro (+15% IA)"
		send_btn.disabled = (not bank_ok) or (_gm.player_gold < 50)
		send_btn.pressed.connect(_on_send_gold.bind(ally, 50))
		btns.add_child(send_btn)

		var pull_btn := Button.new()
		pull_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pull_btn.text = "Retirar hasta 40 Oro"
		pull_btn.disabled = (not bank_ok) or (a_gold <= 0)
		pull_btn.pressed.connect(_on_withdraw_gold.bind(ally, 40))
		btns.add_child(pull_btn)

		box.add_child(btns)
		bank_allies_box.add_child(box)


func _on_buy_item(item_id: String) -> void:
	if is_instance_valid(_gm):
		_gm.buy_item(item_id)


func _on_send_gold(ally: AllyAI, amount: int) -> void:
	if is_instance_valid(_gm):
		_gm.transfer_gold_to_ally(ally, amount)


func _on_withdraw_gold(ally: AllyAI, amount: int) -> void:
	if is_instance_valid(_gm):
		_gm.withdraw_gold_from_ally(ally, amount)
