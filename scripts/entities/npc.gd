class_name CitadelNPC
extends StaticBody3D

## NPC Mercader junto al Núcleo (Fase 3):
## - Puede recibir daño y morir.
## - Si muere, se activa el reemplazo de la Caballería con penalización de estadísticas (gestionado por GameManager).
## - Preparado para abrir la tienda de ítems en Fase 5.

signal npc_damaged(current_health: float, max_health: float)
signal npc_died(npc: CitadelNPC)

@export var max_health: float = 150.0
@export var hit_flash_duration: float = 0.12

@onready var health_component: HealthComponent = $HealthComponent
@onready var collider: CollisionShape3D = $CollisionShape3D
@onready var merchant_visual: Node3D = $MerchantVisual
@onready var merchant_body: MeshInstance3D = $MerchantVisual/BodyMesh
@onready var cavalry_visual: Node3D = $CavalryVisual
@onready var status_label: Label3D = $StatusLabel

var _body_material: StandardMaterial3D
var _base_color: Color = Color(0.18, 0.72, 0.56)
var _cavalry_mode: bool = false


func _ready() -> void:
	add_to_group("npc")

	health_component.max_health = max_health
	health_component.reset_health()
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)

	if merchant_body.material_override is StandardMaterial3D:
		_body_material = merchant_body.material_override.duplicate() as StandardMaterial3D
		merchant_body.material_override = _body_material
		_base_color = _body_material.albedo_color

	cavalry_visual.visible = false
	_update_label()


func is_alive() -> bool:
	return not _cavalry_mode and health_component.is_alive()


func take_damage(amount: float, attacker: Node = null) -> void:
	if not is_alive():
		return
	health_component.take_damage(amount, attacker)
	_play_hit_flash()


func activate_cavalry_replacement(penalty_percent: float) -> void:
	_cavalry_mode = true
	merchant_visual.visible = false
	cavalry_visual.visible = true
	collider.disabled = true
	collision_layer = 0
	update_cavalry_penalty(penalty_percent)


func update_cavalry_penalty(penalty_percent: float) -> void:
	if not _cavalry_mode:
		return
	var pct := roundi(penalty_percent * 100.0)
	if pct > 0:
		status_label.text = "CABALLERÍA (-%d%% STATS)" % pct
		status_label.modulate = Color(1.0, 0.48, 0.25)
	else:
		status_label.text = "CABALLERÍA (Sin penalización)"
		status_label.modulate = Color(0.9, 0.9, 0.95)


func _on_health_changed(current: float, maximum: float) -> void:
	if not _cavalry_mode:
		_update_label()
		if current < maximum:
			npc_damaged.emit(current, maximum)


func _on_died(_killer: Node) -> void:
	status_label.text = "NPC CAÍDO"
	status_label.modulate = Color(1.0, 0.3, 0.3)
	npc_died.emit(self)


func _update_label() -> void:
	status_label.text = "MERCADER (NPC): %d / %d" % [
		ceili(health_component.current_health),
		ceili(health_component.max_health)
	]
	status_label.modulate = Color(0.55, 1.0, 0.82)


func _play_hit_flash() -> void:
	if _body_material == null or not is_alive():
		return
	_body_material.albedo_color = Color(1.0, 0.25, 0.25)
	var tween := create_tween()
	tween.tween_property(_body_material, "albedo_color", _base_color, hit_flash_duration)
