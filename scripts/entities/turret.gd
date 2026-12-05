class_name EngineerTurret
extends StaticBody3D

## Torreta desplegable del Ingeniero (Habilidad Q - Fase 4).
## Detecta al enemigo más cercano en rango, rota su cabezal y dispara proyectiles automáticamente.

signal turret_destroyed(turret: EngineerTurret)

@export var fire_range: float = 11.5
@export var fire_interval: float = 0.65
@export var attack_damage: float = 18.0
@export var lifetime: float = 25.0
@export var rotation_speed: float = 12.0
@export var projectile_scene: PackedScene

@onready var health_component: HealthComponent = $HealthComponent
@onready var head_pivot: Node3D = $HeadPivot
@onready var muzzle: Marker3D = $HeadPivot/Muzzle
@onready var status_label: Label3D = $StatusLabel

var owner_actor: Node = null
var _fire_timer: float = 0.2
var _remaining_lifetime: float = 25.0
var _overcharge_timer: float = 0.0
var _proton_timer: float = 0.0
var _proton_aura_accum: float = 0.0
var _head_material: StandardMaterial3D
var _base_head_color: Color = Color(0.95, 0.52, 0.16)


func _ready() -> void:
	add_to_group("turret")
	add_to_group("friendly")
	_remaining_lifetime = lifetime
	var head_mesh := get_node_or_null("HeadPivot/HeadMesh") as MeshInstance3D
	if head_mesh != null and head_mesh.material_override is StandardMaterial3D:
		_head_material = head_mesh.material_override.duplicate() as StandardMaterial3D
		head_mesh.material_override = _head_material
		_base_head_color = _head_material.albedo_color
	health_component.died.connect(_on_died)
	_update_label()


func initialize(deployer: Node, damage_multiplier: float = 1.0) -> void:
	owner_actor = deployer
	attack_damage = 18.0 * damage_multiplier
	_remaining_lifetime = lifetime


func apply_overcharge(duration: float = 8.0) -> void:
	## Sobre Carga (Ingeniero Maná): aumenta daño, defensa y velocidad de ataque de la torreta.
	_overcharge_timer = maxf(_overcharge_timer, duration)
	health_component.heal(45.0)
	health_component.add_shield(60.0, duration, false)
	_refresh_visual_state()


func apply_protons(duration: float = 10.0) -> void:
	## ¡Protones! (Ingeniero Maná): electricidad que rebota, aura DPS y mayor duración.
	_proton_timer = maxf(_proton_timer, duration)
	_remaining_lifetime += 10.0
	health_component.add_shield(50.0, duration, false)
	_refresh_visual_state()


func is_alive() -> bool:
	return health_component.is_alive()


func take_damage(amount: float, attacker: Node = null) -> void:
	var dmg_mult := 0.6 if _overcharge_timer > 0.0 else 1.0
	health_component.take_damage(amount * dmg_mult, attacker)


func _physics_process(delta: float) -> void:
	if not health_component.is_alive():
		return

	_remaining_lifetime -= delta
	if _remaining_lifetime <= 0.0:
		_destroy_turret()
		return

	var visual_dirty := false
	if _overcharge_timer > 0.0:
		_overcharge_timer = maxf(_overcharge_timer - delta, 0.0)
		if _overcharge_timer <= 0.0:
			visual_dirty = true
	if _proton_timer > 0.0:
		_proton_timer = maxf(_proton_timer - delta, 0.0)
		_proton_aura_accum += delta
		if _proton_aura_accum >= 0.5:
			_proton_aura_accum = 0.0
			_pulse_proton_aura(10.0)
		if _proton_timer <= 0.0:
			visual_dirty = true
	if visual_dirty:
		_refresh_visual_state()

	_update_label()

	if _fire_timer > 0.0:
		_fire_timer = maxf(_fire_timer - delta, 0.0)

	var target := _find_nearest_enemy()
	if not is_instance_valid(target):
		return

	var to_target := target.global_position - global_position
	to_target.y = 0.0
	if to_target.length_squared() > 0.001:
		var desired_yaw := atan2(-to_target.x, -to_target.z)
		head_pivot.rotation.y = lerp_angle(head_pivot.rotation.y, desired_yaw, clampf(rotation_speed * delta, 0.0, 1.0))

	if _fire_timer <= 0.0:
		_fire_at(target)


func _pulse_proton_aura(tick_dmg: float) -> void:
	var credit := owner_actor if is_instance_valid(owner_actor) else self
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not enemy.is_inside_tree() or not enemy.has_method("take_damage"):
			continue
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc == null or not hc.is_alive():
			continue
		var d := enemy.global_position - global_position
		d.y = 0.0
		if d.length() <= 4.6:
			enemy.take_damage(tick_dmg, credit)


func _refresh_visual_state() -> void:
	if _head_material == null:
		return
	if _proton_timer > 0.0:
		_head_material.albedo_color = Color(0.28, 0.88, 1.0)
		_head_material.emission_enabled = true
		_head_material.emission = Color(0.22, 0.85, 1.0)
		_head_material.emission_energy_multiplier = 2.0
	elif _overcharge_timer > 0.0:
		_head_material.albedo_color = Color(1.0, 0.72, 0.2)
		_head_material.emission_enabled = true
		_head_material.emission = Color(1.0, 0.55, 0.12)
		_head_material.emission_energy_multiplier = 1.6
	else:
		_head_material.albedo_color = _base_head_color
		_head_material.emission_enabled = false


func _find_nearest_enemy() -> Node3D:
	var best_enemy: Node3D = null
	var best_dist := fire_range

	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not enemy.is_inside_tree():
			continue
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc == null or not hc.is_alive():
			continue
		var diff := enemy.global_position - global_position
		diff.y = 0.0
		var dist := diff.length()
		if dist <= best_dist:
			best_dist = dist
			best_enemy = enemy

	return best_enemy


func _fire_at(target: Node3D) -> void:
	if projectile_scene == null:
		return

	var interval_scale := 0.62 if _overcharge_timer > 0.0 else 1.0
	_fire_timer = fire_interval * interval_scale
	var spawn_pos := muzzle.global_position
	var aim_dir := target.global_position - spawn_pos
	aim_dir.y = 0.0
	if aim_dir.length_squared() < 0.001:
		aim_dir = -head_pivot.global_basis.z
	else:
		aim_dir = aim_dir.normalized()

	var proj := projectile_scene.instantiate() as BasicAttackProjectile
	if proj == null:
		return

	get_tree().current_scene.add_child(proj)
	proj.global_position = spawn_pos
	var final_dmg := attack_damage * (1.45 if _overcharge_timer > 0.0 else 1.0)
	proj.initialize(aim_dir, final_dmg, self)
	if _proton_timer > 0.0:
		proj.configure_special(false, 2, 0.0, 0.0, Color(0.32, 0.92, 1.0), 1.6, 28.0)


func _on_died(_killer: Node) -> void:
	_destroy_turret()


func _destroy_turret() -> void:
	turret_destroyed.emit(self)
	queue_free()


func _update_label() -> void:
	var tags: PackedStringArray = []
	if _overcharge_timer > 0.0:
		tags.append("SOBRECARGA")
	if _proton_timer > 0.0:
		tags.append("PROTONES")
	var tag_str := (" [%s]" % "+".join(tags)) if not tags.is_empty() else ""
	status_label.text = "TORRETA%s (%ds)" % [tag_str, ceili(maxf(_remaining_lifetime, 0.0))]
