class_name Core
extends StaticBody3D

## Núcleo de la Ciudadela (Fase 1): objetivo principal de los enemigos con sistema de vida.

signal core_damaged(current_health: float, max_health: float)
signal core_destroyed()

@export var hit_flash_duration: float = 0.12
@export var idle_rotation_speed: float = 0.6

@onready var health_component: HealthComponent = $HealthComponent
@onready var crystal_mesh: MeshInstance3D = $CrystalMesh
@onready var health_label: Label3D = $HealthLabel

var _crystal_material: StandardMaterial3D
var _base_color: Color = Color(0.2, 0.72, 1.0)
var _destroyed: bool = false


func _ready() -> void:
	add_to_group("core")

	if crystal_mesh.material_override is StandardMaterial3D:
		_crystal_material = crystal_mesh.material_override.duplicate() as StandardMaterial3D
		crystal_mesh.material_override = _crystal_material
		_base_color = _crystal_material.albedo_color

	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)
	_update_health_label(health_component.current_health, health_component.max_health)


func _process(delta: float) -> void:
	if not _destroyed:
		crystal_mesh.rotate_y(idle_rotation_speed * delta)


func is_destroyed() -> bool:
	return _destroyed


func take_damage(amount: float, attacker: Node = null) -> void:
	if _destroyed:
		return
	health_component.take_damage(amount, attacker)
	_play_hit_flash()


func _on_health_changed(current: float, maximum: float) -> void:
	_update_health_label(current, maximum)
	core_damaged.emit(current, maximum)


func _on_died(_killer: Node) -> void:
	_destroyed = true
	if _crystal_material != null:
		_crystal_material.albedo_color = Color(0.2, 0.2, 0.22)
		_crystal_material.emission_enabled = false
	health_label.text = "NÚCLEO DESTRUIDO"
	health_label.modulate = Color(1.0, 0.3, 0.3)
	core_destroyed.emit()


func _update_health_label(current: float, maximum: float) -> void:
	health_label.text = "NÚCLEO: %d / %d" % [ceili(current), ceili(maximum)]


func _play_hit_flash() -> void:
	if _crystal_material == null or _destroyed:
		return
	_crystal_material.albedo_color = Color(1.0, 0.25, 0.25)
	var tween := create_tween()
	tween.tween_property(_crystal_material, "albedo_color", _base_color, hit_flash_duration)
