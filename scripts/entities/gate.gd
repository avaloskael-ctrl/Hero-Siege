class_name Gate
extends StaticBody3D

## Puerta defensiva de una ruta del embudo (Fase 2).
## Tiene vida destruible (HealthComponent) y estado is_sealed (sellada permanentemente por aldeanos en Fase 3).

signal gate_damaged(gate: Gate, current_health: float, max_health: float)
signal gate_destroyed(gate: Gate)
signal gate_sealed(gate: Gate)

const LAYER_GATE := 32        # Capa 6: bloquea a Enemigos, deja pasar a Jugador y proyectiles aliados.
const LAYER_SEALED_NAV := 64  # Capa 7: incluida en la máscara del NavigationMesh para desviar enemigos al sellar.

@export var gate_id: int = 1
@export var max_health: float = 250.0
@export var is_sealed: bool = false
@export var gate_width: float = 4.6
@export var hit_flash_duration: float = 0.12

@onready var health_component: HealthComponent = $HealthComponent
@onready var door_collider: CollisionShape3D = $DoorCollider
@onready var door_mesh: MeshInstance3D = $DoorMesh
@onready var status_label: Label3D = $StatusLabel

var _door_material: StandardMaterial3D
var _intact_color: Color = Color(0.55, 0.36, 0.2)
var _sealed_color: Color = Color(0.95, 0.78, 0.25)
var _destroyed: bool = false
var _sealed_boss_hp: float = 220.0
var _proton_timer: float = 0.0
var _proton_dps: float = 0.0
var _proton_tick_accum: float = 0.0
var _proton_owner: Node = null


func _ready() -> void:
	add_to_group("gate")

	health_component.max_health = max_health
	health_component.reset_health()
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)

	if door_mesh.material_override is StandardMaterial3D:
		_door_material = door_mesh.material_override.duplicate() as StandardMaterial3D
		door_mesh.material_override = _door_material
		_intact_color = _door_material.albedo_color

	_apply_state_visuals_and_collision()


func _physics_process(delta: float) -> void:
	if _proton_timer <= 0.0 or _destroyed:
		return
	_proton_timer = maxf(_proton_timer - delta, 0.0)
	_proton_tick_accum += delta
	if _proton_tick_accum >= 0.5:
		var tick_dmg := _proton_dps * _proton_tick_accum
		_proton_tick_accum = 0.0
		var credit := _proton_owner if is_instance_valid(_proton_owner) else null
		for node in get_tree().get_nodes_in_group("enemy"):
			var enemy := node as Node3D
			if enemy == null or not enemy.is_inside_tree() or not enemy.has_method("take_damage"):
				continue
			var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
			if hc == null or not hc.is_alive():
				continue
			var diff := enemy.global_position - get_closest_attack_point(enemy.global_position)
			diff.y = 0.0
			if diff.length() <= 4.0:
				enemy.take_damage(tick_dmg, credit)
	if _proton_timer <= 0.0:
		_proton_dps = 0.0
		_apply_state_visuals_and_collision()


func apply_proton_charge(duration: float, dps: float, bonus_shield: float, caster: Node = null) -> void:
	## ¡Protones! (Ingeniero Maná): carga estructuras con daño eléctrico por segundo y más durabilidad.
	if _destroyed:
		return
	_proton_timer = maxf(_proton_timer, duration)
	_proton_dps = maxf(_proton_dps, dps)
	_proton_owner = caster
	health_component.add_shield(bonus_shield, duration, false)
	if is_sealed:
		_sealed_boss_hp += bonus_shield
	if _door_material != null:
		_door_material.emission_enabled = true
		_door_material.emission = Color(0.25, 0.88, 1.0)
		_door_material.emission_energy_multiplier = 1.6
	_update_status_label()


func is_intact() -> bool:
	return not _destroyed and health_component.is_alive()


func is_attackable() -> bool:
	return not is_sealed and is_intact()


func is_blocking() -> bool:
	return is_sealed or is_intact()


func get_closest_attack_point(from_position: Vector3) -> Vector3:
	## Devuelve el punto más cercano sobre el ancho de la puerta para calcular distancia de ataque cuerpo a cuerpo.
	if not is_inside_tree():
		return position
	var local_pos := to_local(from_position)
	var half_width := maxf(gate_width * 0.5 - 0.35, 0.2)
	local_pos.x = clampf(local_pos.x, -half_width, half_width)
	local_pos.y = 0.0
	local_pos.z = clampf(local_pos.z, -0.5, 0.5)
	return to_global(local_pos)


func take_damage(amount: float, attacker: Node = null) -> void:
	if is_sealed or _destroyed:
		return
	health_component.take_damage(amount, attacker)
	_play_hit_flash()


func take_boss_fury_damage(amount: float, attacker: Node = null) -> void:
	## El Jefe Final en Fase 2 (Furia) puede quebrar incluso puertas selladas tras varios golpes, frenándolo en su marcha.
	if _destroyed:
		return
	if not is_sealed:
		take_damage(amount, attacker)
		return
	_sealed_boss_hp = maxf(_sealed_boss_hp - amount, 0.0)
	_play_hit_flash()
	if _sealed_boss_hp <= 0.0:
		is_sealed = false
		_destroyed = true
		_apply_state_visuals_and_collision()
		gate_destroyed.emit(self)
	else:
		status_label.text = "PUERTA #%d SELLADA (SELLO: %d)" % [gate_id, ceili(_sealed_boss_hp)]


func seal() -> void:
	if is_sealed:
		return
	is_sealed = true
	_destroyed = false
	_sealed_boss_hp = 220.0
	health_component.reset_health()
	_apply_state_visuals_and_collision()
	gate_sealed.emit(self)


func repair(amount: float) -> void:
	if is_sealed or _destroyed:
		return
	health_component.heal(amount)


func _on_health_changed(current: float, maximum: float) -> void:
	_update_status_label()
	if not is_sealed and current < maximum:
		gate_damaged.emit(self, current, maximum)


func _on_died(_killer: Node) -> void:
	if is_sealed:
		return
	_destroyed = true
	_apply_state_visuals_and_collision()
	gate_destroyed.emit(self)


func _apply_state_visuals_and_collision() -> void:
	if is_sealed:
		collision_layer = LAYER_GATE | LAYER_SEALED_NAV
		door_collider.disabled = false
		door_mesh.visible = true
		if _door_material != null:
			_door_material.albedo_color = _sealed_color
			_door_material.emission_enabled = true
			_door_material.emission = Color(0.95, 0.72, 0.18)
			_door_material.emission_energy_multiplier = 1.4
	elif _destroyed:
		collision_layer = 0
		door_collider.disabled = true
		door_mesh.visible = false
	else:
		collision_layer = LAYER_GATE
		door_collider.disabled = false
		door_mesh.visible = true
		if _door_material != null:
			_door_material.albedo_color = _intact_color
			_door_material.emission_enabled = false

	_update_status_label()


func _update_status_label() -> void:
	if is_sealed:
		status_label.text = "PUERTA #%d: SELLADA" % gate_id
		status_label.modulate = Color(1.0, 0.88, 0.35)
	elif _destroyed:
		status_label.text = "PUERTA #%d: DESTRUIDA" % gate_id
		status_label.modulate = Color(0.65, 0.65, 0.68)
	else:
		status_label.text = "PUERTA #%d: %d / %d" % [
			gate_id,
			ceili(health_component.current_health),
			ceili(health_component.max_health)
		]
		status_label.modulate = Color(1.0, 1.0, 1.0)


func _play_hit_flash() -> void:
	if _door_material == null or is_sealed or _destroyed:
		return
	_door_material.albedo_color = Color(1.0, 0.3, 0.25)
	var tween := create_tween()
	tween.tween_property(_door_material, "albedo_color", _intact_color, hit_flash_duration)
